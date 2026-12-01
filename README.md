# POLI-TETRIS 🔺🔷⭕

Um jogo educativo de matemática no navegador com física 2D em tempo real e visual retrô inspirado no Tetris clássico. O objetivo é simples e desafiador: **fundir polígonos iguais somando seus lados até alcançar o Círculo (∞) no menor tempo possível.**

## 🎮 Como Jogar

1. **Escolha a posição** movendo o cursor (ou tocando na tela) e solte o polígono no poço.
2. **Gravidade e Física:** Não há controle de velocidade na queda — as peças caem, giram, quicam e se empilham de forma dinâmica.
3. **Fusão de Polígonos:** Quando dois polígonos com o **mesmo número de lados** se encostam, eles se fundem em um novo polígono com a soma dos seus lados (`3 + 3 = 6`, `4 + 4 = 8`, `5 + 5 = 10` e assim por diante).
4. **Objetivo:** Quanto maior o número de lados, maior o polígono. Continue fundindo até atingir o limite da dificuldade escolhida para formar o **Círculo (∞)** e vencer a partida.
5. **Contra o Tempo:** O cronômetro corre de forma crescente a partir da primeira peça solta. O seu melhor tempo em cada dificuldade fica salvo localmente no navegador.

## 🏆 Níveis de Dificuldade

| Nível | Meta para o Círculo |
| :--- | :--- |
| **Fácil** | 100 lados |
| **Médio** | 500 lados |
| **Difícil** | 1000 lados |

## ✨ Recursos

- **Física 2D Real:** Desenvolvido com [Matter.js](https://brm.io/matter-js/) para colisões, rotações e empilhamento realistas.
- **Visual Retrô:** Estética de arcade antigo com bordas de tijolos, efeito CRT (scanlines) e tipografia pixelada.
- **Áudio 8-bit:** Efeitos sonoros sintetizados diretamente no navegador via Web Audio API (com botão de mudo).
- **Zero Dependências de Instalação:** Todo o jogo roda em um único arquivo HTML (`poli_tetris.html`).

## 🚀 Como Executar

Não é necessário instalar nada ou configurar servidor:

1. Faça o download ou clone este repositório:
   ```bash
   git clone https://github.com/seu-usuario/poli-tetris.git
   ```
2. Abra o arquivo `poli_tetris.html` diretamente no seu navegador.

## 🛠️ Tecnologias Utilizadas

- HTML5 & CSS3
- JavaScript (ES6+)
- [Matter.js](https://brm.io/matter-js/) (Motor de física 2D)
- Web Audio API (Efeitos sonoros 8-bit)

## 📄 Licença

Este projeto está sob a licença MIT. Veja o arquivo [LICENSE](LICENSE) para mais detalhes.
