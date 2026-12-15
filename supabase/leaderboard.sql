-- ============================================================================
-- POLI-TETRIS — LEADERBOARD COM VALIDAÇÃO ANTITRAPAÇA (SUPABASE / POSTGRES)
-- ----------------------------------------------------------------------------
-- Cole este arquivo inteiro no SQL Editor do Supabase e clique em "Run".
-- Ele pode ser executado de novo sem problemas (é idempotente).
--
-- Fluxo de uma partida ranqueada:
--   1. create_run(difficulty)          -> servidor sorteia a semente das peças
--   2. begin_run(run_id)               -> no 1º drop: servidor marca o horário
--   3. finish_run(run_id, ms, events)  -> na vitória: servidor REJOGA o log
--                                         (peças, fusões, tempos) e valida
--   4. publish_score(run_id, name)     -> jogador escolhe o nome e publica
--
-- O navegador NUNCA escreve direto nas tabelas: só chama essas funções.
--
-- IMPORTANTE: _pt_config e _pt_pool precisam bater com DIFFICULTIES e
-- pickRandomSpawnSides() do index.html. Se mudar a regra no jogo, mude aqui.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- TABELAS
-- ---------------------------------------------------------------------------
create table if not exists public.runs (
    id           uuid primary key default gen_random_uuid(),
    difficulty   text not null check (difficulty in ('easy', 'medium', 'hard')),
    seed         bigint not null,
    ip_hash      text,
    created_at   timestamptz not null default now(),
    started_at   timestamptz,
    finished_at  timestamptz,
    time_ms      integer,
    drops        integer,
    merges       integer,
    status       text not null default 'created'
                 check (status in ('created', 'started', 'verified', 'rejected', 'published')),
    reject_reason text
);

create index if not exists runs_ip_created_idx on public.runs (ip_hash, created_at);
create index if not exists runs_created_idx on public.runs (created_at);

create table if not exists public.scores (
    id          bigint generated always as identity primary key,
    run_id      uuid not null unique references public.runs (id) on delete cascade,
    name        text not null,
    difficulty  text not null check (difficulty in ('easy', 'medium', 'hard')),
    time_ms     integer not null check (time_ms > 0),
    merges      integer not null,
    created_at  timestamptz not null default now()
);

create index if not exists scores_rank_idx on public.scores (difficulty, time_ms);

-- RLS: ninguém lê "runs" (lá ficam semente e IP). "scores" é só leitura pública.
alter table public.runs   enable row level security;
alter table public.scores enable row level security;

revoke all on public.runs   from anon, authenticated;
revoke all on public.scores from anon, authenticated;
grant select on public.scores to anon, authenticated;

drop policy if exists "scores leitura publica" on public.scores;
create policy "scores leitura publica" on public.scores
    for select to anon, authenticated using (true);

-- Ranking: melhor tempo de cada nome por dificuldade
create or replace view public.leaderboard
with (security_invoker = on) as
select distinct on (difficulty, lower(name))
       name, difficulty, time_ms, merges, created_at
from public.scores
order by difficulty, lower(name), time_ms asc, created_at asc;

grant select on public.leaderboard to anon, authenticated;

-- ---------------------------------------------------------------------------
-- FUNÇÕES INTERNAS (espelham a lógica do jogo)
-- ---------------------------------------------------------------------------

-- Gerador pseudoaleatório xorshift32 — idêntico ao xorshift32() do index.html
create or replace function public._pt_xorshift(x bigint)
returns bigint language sql immutable as $$
    with a as (select x # ((x << 13) & 4294967295) as v),
         b as (select v # (v >> 17) as v from a)
    select v # ((v << 5) & 4294967295) from b;
$$;

-- Sorteia um item do pool — idêntico a pickFromPool() do index.html
create or replace function public._pt_pick(rng bigint, pool int[])
returns int language sql immutable as $$
    select pool[(((rng * array_length(pool, 1)) >> 32) + 1)::int];
$$;

-- Meta e peças extras de cada dificuldade
create or replace function public._pt_config(diff text, out target int, out extra int[])
language sql immutable as $$
    select case diff when 'easy' then 300 when 'medium' then 1500 else 4000 end,
           case diff when 'easy' then '{}'::int[] when 'medium' then '{7}'::int[] else '{7,11,13}'::int[] end;
$$;

-- Pool de spawn — mesma ordem de pickRandomSpawnSides() no index.html
create or replace function public._pt_pool(max_sides int, target int, extra int[])
returns int[] language plpgsql immutable as $$
declare
    pool int[] := '{3,4,5}';
begin
    if max_sides * 100 >= target * 6  then pool := pool || '{3,4,5,6,8,10}'::int[]; end if;
    if max_sides * 5   >= target      then pool := pool || '{6,8,10,12,16,20}'::int[]; end if;
    if max_sides * 100 >= target * 45 and target >= 1500 then
        pool := pool || '{12,16,20,24,30,40}'::int[];
    end if;
    return pool || extra;
end;
$$;

-- Hash do IP do cliente (só para limitar abuso; o IP em si não é guardado)
create or replace function public._pt_ip_hash()
returns text language sql stable as $$
    select md5(coalesce(
        split_part(current_setting('request.headers', true)::json ->> 'x-forwarded-for', ',', 1),
        'unknown'
    ));
$$;

-- ---------------------------------------------------------------------------
-- 1) CRIAR PARTIDA
-- ---------------------------------------------------------------------------
create or replace function public.create_run(p_difficulty text)
returns json language plpgsql security definer set search_path = public as $$
declare
    v_ip   text := _pt_ip_hash();
    v_seed bigint := floor(random() * 4294967294)::bigint + 1;  -- nunca 0
    v_id   uuid;
begin
    if p_difficulty not in ('easy', 'medium', 'hard') then
        raise exception 'dificuldade invalida';
    end if;

    -- Limite: 60 partidas por IP a cada 10 minutos (evita "caçar" sementes boas)
    if (select count(*) from runs where ip_hash = v_ip and created_at > now() - interval '10 minutes') >= 60 then
        raise exception 'muitas partidas, aguarde alguns minutos';
    end if;

    -- Faxina: partidas antigas que nunca foram publicadas
    delete from runs where created_at < now() - interval '1 day' and status <> 'published';

    insert into runs (difficulty, seed, ip_hash)
    values (p_difficulty, v_seed, v_ip)
    returning id into v_id;

    return json_build_object('run_id', v_id, 'seed', v_seed);
end;
$$;

-- ---------------------------------------------------------------------------
-- 2) INICIAR CRONÔMETRO (chamado no 1º drop — o servidor anota a hora real)
-- ---------------------------------------------------------------------------
create or replace function public.begin_run(p_run_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
    update runs set started_at = now(), status = 'started'
    where id = p_run_id and status = 'created' and created_at > now() - interval '2 hours';
    return found;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3) FINALIZAR — rejoga o log de eventos e valida tudo
--    p_events: [[0, ms, lados]]      = peça solta
--              [1, ms, ladosA, ladosB] = fusão
-- ---------------------------------------------------------------------------
create or replace function public.finish_run(p_run_id uuid, p_time_ms int, p_events jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare
    r            runs%rowtype;
    cfg          record;
    server_ms    bigint;
    rng          bigint;
    pool         int[];
    cur_piece    int;
    next_piece   int;
    max_sides    int := 3;
    bag          jsonb := '{}'::jsonb;  -- peças vivas no poço: {"lados": quantidade}
    ev           jsonb;
    ev_idx       bigint;
    n_events     int;
    kind         int;
    ms           int;
    last_ms      int := -1;
    last_drop_ms int := null;
    a            int;
    b            int;
    s            int;
    n_drops      int := 0;
    n_merges     int := 0;
    won          boolean := false;
    reason       text := null;
begin
    select * into r from runs where id = p_run_id for update;
    if not found then raise exception 'partida inexistente'; end if;
    if r.status <> 'started' or r.started_at is null then raise exception 'partida em estado invalido'; end if;

    server_ms := floor(extract(epoch from (now() - r.started_at)) * 1000);
    select * into cfg from _pt_config(r.difficulty);

    <<validate>>
    begin
        if jsonb_typeof(p_events) <> 'array' then reason := 'log invalido'; exit validate; end if;
        n_events := jsonb_array_length(p_events);
        if n_events = 0 or n_events > 8000 then reason := 'log com tamanho invalido'; exit validate; end if;
        if p_time_ms is null or p_time_ms <= 0 then reason := 'tempo invalido'; exit validate; end if;

        -- Relógio do servidor: o tempo informado não pode ser menor que o tempo
        -- real decorrido entre begin_run e agora (tolerância para latência de rede).
        if p_time_ms < server_ms - 5000 - server_ms * 0.02 then
            reason := 'tempo menor que o tempo real decorrido'; exit validate;
        end if;
        if p_time_ms > server_ms + 15000 then
            reason := 'tempo maior que o tempo real decorrido'; exit validate;
        end if;

        -- Sequência de peças determinada pela semente do servidor
        rng := r.seed;
        pool := _pt_pool(max_sides, cfg.target, cfg.extra);
        rng := _pt_xorshift(rng); cur_piece  := _pt_pick(rng, pool);
        rng := _pt_xorshift(rng); next_piece := _pt_pick(rng, pool);

        for ev, ev_idx in select e, i from jsonb_array_elements(p_events) with ordinality as t(e, i) loop
            if won then reason := 'eventos depois da vitoria'; exit validate; end if;
            if jsonb_typeof(ev) <> 'array' then reason := 'evento invalido'; exit validate; end if;

            kind := (ev ->> 0)::int;
            ms   := (ev ->> 1)::int;
            if ms is null or ms < last_ms or ms > p_time_ms then
                reason := 'tempo fora de ordem no evento ' || ev_idx; exit validate;
            end if;
            last_ms := ms;

            if kind = 0 then
                -- PEÇA SOLTA: precisa ser exatamente a peça sorteada pela semente
                s := (ev ->> 2)::int;
                if s is distinct from cur_piece then
                    reason := 'peca diferente da sorteada no evento ' || ev_idx; exit validate;
                end if;
                if last_drop_ms is null and ms <> 0 then
                    reason := 'cronometro nao iniciou no primeiro drop'; exit validate;
                end if;
                -- Intervalo mínimo entre drops (jogo usa 350 ms)
                if last_drop_ms is not null and ms - last_drop_ms < 330 then
                    reason := 'drops rapidos demais no evento ' || ev_idx; exit validate;
                end if;
                last_drop_ms := ms;
                n_drops := n_drops + 1;
                bag := bag || jsonb_build_object(s::text, coalesce((bag ->> s::text)::int, 0) + 1);

                cur_piece := next_piece;
                pool := _pt_pool(max_sides, cfg.target, cfg.extra);
                rng := _pt_xorshift(rng);
                next_piece := _pt_pick(rng, pool);

            elsif kind = 1 then
                -- FUSÃO: as duas peças precisam existir e ser múltiplas uma da outra
                a := (ev ->> 2)::int;
                b := (ev ->> 3)::int;
                if a is null or b is null or a < 3 or b < 3
                   or greatest(a, b) % least(a, b) <> 0 then
                    reason := 'fusao invalida no evento ' || ev_idx; exit validate;
                end if;
                if a = b then
                    if coalesce((bag ->> a::text)::int, 0) < 2 then
                        reason := 'fusao com pecas inexistentes no evento ' || ev_idx; exit validate;
                    end if;
                    bag := bag || jsonb_build_object(a::text, (bag ->> a::text)::int - 2);
                else
                    if coalesce((bag ->> a::text)::int, 0) < 1 or coalesce((bag ->> b::text)::int, 0) < 1 then
                        reason := 'fusao com pecas inexistentes no evento ' || ev_idx; exit validate;
                    end if;
                    bag := bag || jsonb_build_object(a::text, (bag ->> a::text)::int - 1)
                               || jsonb_build_object(b::text, (bag ->> b::text)::int - 1);
                end if;
                n_merges := n_merges + 1;
                if a + b > max_sides then max_sides := a + b; end if;
                if a + b >= cfg.target then
                    won := true;  -- o círculo não entra mais em fusões
                else
                    bag := bag || jsonb_build_object((a + b)::text, coalesce((bag ->> (a + b)::text)::int, 0) + 1);
                end if;
            else
                reason := 'tipo de evento desconhecido'; exit validate;
            end if;
        end loop;

        if not won then reason := 'meta nao alcancada'; exit validate; end if;
        if p_time_ms - last_ms > 1500 then reason := 'tempo final nao bate com o log'; exit validate; end if;
    exception when others then
        reason := 'log malformado';
    end validate;

    if reason is not null then
        update runs set status = 'rejected', reject_reason = reason, finished_at = now()
        where id = p_run_id;
        return json_build_object('ok', false, 'reason', reason);
    end if;

    update runs set status = 'verified', finished_at = now(), time_ms = p_time_ms,
                    drops = n_drops, merges = n_merges
    where id = p_run_id;
    return json_build_object('ok', true, 'time_ms', p_time_ms);
end;
$$;

-- ---------------------------------------------------------------------------
-- 4) PUBLICAR NO RANKING (com nome)
-- ---------------------------------------------------------------------------
create or replace function public.publish_score(p_run_id uuid, p_name text)
returns json language plpgsql security definer set search_path = public as $$
declare
    r      runs%rowtype;
    v_name text := upper(btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g')));
    v_rank int;
begin
    if v_name !~ '^[A-Z0-9ÀÁÂÃÇÉÊÍÓÔÕÚÜ _.-]{2,12}$' then
        raise exception 'nome invalido (2 a 12 letras, numeros, espaco, _ . -)';
    end if;

    select * into r from runs where id = p_run_id for update;
    if not found or r.status <> 'verified' then raise exception 'partida nao verificada'; end if;
    if r.finished_at < now() - interval '30 minutes' then raise exception 'prazo para publicar expirou'; end if;

    insert into scores (run_id, name, difficulty, time_ms, merges)
    values (r.id, v_name, r.difficulty, r.time_ms, r.merges);
    update runs set status = 'published' where id = r.id;

    select count(*) + 1 into v_rank from leaderboard
    where difficulty = r.difficulty and time_ms < r.time_ms;

    return json_build_object('ok', true, 'rank', v_rank);
end;
$$;

-- ---------------------------------------------------------------------------
-- PERMISSÕES: o navegador (anon) só pode chamar as 4 funções públicas
-- ---------------------------------------------------------------------------
revoke all on function public._pt_xorshift(bigint)            from public, anon, authenticated;
revoke all on function public._pt_pick(bigint, int[])          from public, anon, authenticated;
revoke all on function public._pt_config(text)                from public, anon, authenticated;
revoke all on function public._pt_pool(int, int, int[])       from public, anon, authenticated;
revoke all on function public._pt_ip_hash()                   from public, anon, authenticated;
revoke all on function public.create_run(text)                from public;
revoke all on function public.begin_run(uuid)                 from public;
revoke all on function public.finish_run(uuid, int, jsonb)    from public;
revoke all on function public.publish_score(uuid, text)       from public;

grant execute on function public.create_run(text)             to anon, authenticated;
grant execute on function public.begin_run(uuid)              to anon, authenticated;
grant execute on function public.finish_run(uuid, int, jsonb) to anon, authenticated;
grant execute on function public.publish_score(uuid, text)    to anon, authenticated;
