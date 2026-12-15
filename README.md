# POLI-TETRIS

Um jogo educativo de matemática no navegador com física 2D em tempo real e visual retrô inspirado no Tetris clássico. O objetivo é simples e desafiador: **fundir polígonos com lados múltiplos somando seus lados até alcançar o Círculo (∞) no menor tempo possível.**

## 🎮 Como Jogar

1. **Escolha a posição** movendo o cursor (ou tocando na tela) e solte o polígono no poço.
2. **Gravidade e Física:** Não há controle de velocidade na queda — as peças caem, giram, quicam e se empilham de forma dinâmica.
3. **Fusão de Polígonos:** Quando dois polígonos se encostam e o número de lados de um é **múltiplo** do outro, eles se fundem em um novo polígono com a soma dos seus lados (`3 + 6 = 9`, `4 + 12 = 16`, `5 + 5 = 10` e assim por diante). Peças como `3` e `4` não combinam.
4. **Peso:** Polígonos maiores são mais pesados — quando esbarram em peças menores, eles as arremessam pela arena.
5. **Objetivo:** Quanto maior o número de lados, maior o polígono. Continue fundindo até atingir o limite da dificuldade escolhida para formar o **Círculo (∞)** e vencer a partida.
6. **Contra o Tempo:** O cronômetro corre de forma crescente a partir da primeira peça solta. O seu melhor tempo em cada dificuldade fica salvo localmente no navegador.

## 🏆 Níveis de Dificuldade

| Nível | Meta para o Círculo | Gravidade | Tempo na linha limite | Peças primas extras |
| :--- | :--- | :--- | :--- | :--- |
| **Fácil** | 300 lados | 1.30 | 2,5 s | — |
| **Médio** | 1500 lados | 1.45 | 2,0 s | 7 |
| **Difícil** | 4000 lados | 1.60 | 1,5 s | 7, 11, 13 |

## ✨ Recursos

- **Física 2D Real:** Desenvolvido com [Matter.js](https://brm.io/matter-js/) para colisões, rotações e empilhamento realistas.
- **Visual Retrô:** Estética de arcade antigo com bordas de tijolos, efeito CRT (scanlines) e tipografia pixelada.
- **Áudio 8-bit:** Efeitos sonoros sintetizados diretamente no navegador via Web Audio API (com botão de mudo).
- **Zero Dependências de Instalação:** Todo o jogo roda em um único arquivo HTML (`index.html`).
- **Ranking Online:** Leaderboard global via [Supabase](https://supabase.com/), com validação antitrapaça no servidor (veja abaixo).

## 🏅 Ranking Online e Antitrapaça

O navegador nunca grava pontuações diretamente: ele só chama funções do banco (`supabase/leaderboard.sql`), que validam a partida antes de aceitá-la.

- **Semente do servidor:** a sequência de peças vem de uma semente sorteada pelo servidor; cada peça solta precisa ser exatamente a sorteada.
- **Relógio do servidor:** o servidor anota o horário real do 1º drop e da vitória. Não dá para enviar um tempo menor que o tempo que de fato passou.
- **Replay do log:** todos os drops e fusões são enviados e rejogados no banco. As fusões precisam ser válidas (lados múltiplos, com peças que existem no poço), os drops respeitam o intervalo mínimo de 350 ms e a meta precisa ter sido alcançada.
- **Uso único e prazo:** cada partida só pode ser enviada uma vez e expira.
- **Limite de partidas por IP:** dificulta testar sementes até achar uma favorável.
- **No cliente:** o código roda isolado (sem variáveis acessíveis pelo console), as regras ficam congeladas e eventos de entrada sintéticos (`isTrusted = false`) são ignorados.

Para configurar: rode `supabase/leaderboard.sql` no SQL Editor do Supabase e preencha `SUPABASE_URL` e `SUPABASE_KEY` no topo do script do `index.html`.

## 🚀 Como Executar

Não é necessário instalar nada ou configurar servidor:

1. Acesse o site do Poli-Tetris para jogar:
   ```bash
   ggperroni.github.io/politetris/
   ```
2. É só isso! Divirta-se!!

## 🛠️ Tecnologias Utilizadas

- HTML5 & CSS3
- JavaScript (ES6+)
- [Matter.js](https://brm.io/matter-js/) (Motor de física 2D)
- Web Audio API (Efeitos sonoros 8-bit)

## 📄 Licença

Este projeto está sob a licença MIT. Veja o arquivo [LICENSE](LICENSE) para mais detalhes.
