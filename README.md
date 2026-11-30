# Glutão Neon

Jogo de labirinto com perseguição para macOS (Apple Silicon). Ele segue as **regras do Pac-Man do Atari 2600 (1982)**, mas o nome, os personagens, o labirinto, a arte e os sons são originais.

## Rodar
```bash
./build.sh                       # só precisa das Command Line Tools (swiftc)
open "build/Glutao Neon.app"     # ou arraste para /Applications
```

## Regras (baseadas no 2600)
| Item | Regra |
|---|---|
| Variações | 8 jogos: jogador lento (1–4) ou rápido (5–8) × sentinelas em trote / corrida / rastejando / caminhada. Os jogos 3 e 7 são os mais fáceis (para crianças) e o 6 é o mais difícil |
| Dificuldade A/B | Em B, o energizador e a vitamina duram mais |
| Pontos | pastilha 1 · energizador 5 · sentinelas 20/40/80/160 em sequência · vitamina 100 |
| Progressão | as sentinelas ficam mais rápidas a cada rodada; o jogador mantém a mesma velocidade |
| Vidas | 4 vidas; +1 a cada labirinto limpo (máximo de 9) |
| Labirinto | horizontal, com túneis nas bordas de cima e de baixo; a vitamina aparece abaixo do ninho |
| 2 jogadores | alternam a cada vida perdida |

Todos os números ficam em `struct Rules` (Sources/GameScene.swift).

## Sensação de fliperama
- **Curva antecipada:** dá para virar até ~1/3 de casa antes ou depois do cruzamento, sem parar.
- **Engasgo ao comer:** o jogador perde 1 quadro por pastilha e 3 por energizador.
- **IA FLIPERAMA** (padrão; tecla I ou ○ alterna para a **IA ATARI 2600**):
  | Sentinela | Personalidade |
  |---|---|
  | Brasa (vermelha) | persegue de longe e foge para o canto quando chega perto |
  | Ametista (roxa) | mira 4 casas à sua frente |
  | Lima (verde) | flanqueia usando a posição da Âmbar |
  | Âmbar (laranja) | vai direto em você |
- **Ciclo de caça e recuo:** as sentinelas alternam entre recuar para os cantos e caçar (7/20/7/20/5/20/5 s na rodada 1, com recuos menores depois) e dão meia-volta a cada troca. O relógio para enquanto elas estão vulneráveis.
- **Dois visuais** (tecla V ou SHARE): **NEON** (bloom, partículas) e **RETRÔ** (pixel art 8 bits original com scanlines).
- **Animações:** a boca mastiga conforme a distância andada, o Glutão pisca, os olhos das sentinelas apontam para onde elas vão, e elas tremem quando estão vulneráveis.

## Controles
| | Teclado | DualShock / DualSense |
|---|---|---|
| Mover | Setas / WASD | D-pad / analógico esquerdo |
| Começar | Enter | ✕ |
| Pausa | Esc / P | OPTIONS |
| Escolher o jogo (no título) | ← → ou 1–8 | ← → / L1 R1 |
| 1 ou 2 jogadores | ↑ ↓ | ↑ ↓ |
| Dificuldade | D | ▢ |
| Som | M | △ |
| IA fliperama / 2600 (no título) | I | ○ |
| Visual neon / retrô | V | SHARE |
| Voltar ao título (na pausa) | Q | ○ |

No controle, a barra de luz muda de cor conforme o jogo (verde normal, azul com energizador, vermelho na morte) e há vibração ao comer um energizador ou uma sentinela e ao morrer. Para parear o DualShock: Ajustes do Sistema → Bluetooth, segurando SHARE + PS até a luz piscar.

## Visual
SpriteKit sobre Metal, com 120 fps (ProMotion), bloom em tela cheia (CIBloom), labirinto em tubos de neon (união de CGPath), fundo em shader animado e partículas. Áudio sintetizado em tempo real (AVAudioEngine).

## Créditos
Emojis: [Noto Emoji](https://github.com/googlefonts/noto-emoji), Google LLC, licença aberta (OFL 1.1 / Apache 2.0; textos em `Resources/NotoEmoji`).

## Autoteste
`"build/Glutao Neon.app/Contents/MacOS/GlutaoNeon" --selftest 6` faz um robô jogar sem janela e mostra no log as mudanças de estado: rodadas, mortes e fim de jogo.
