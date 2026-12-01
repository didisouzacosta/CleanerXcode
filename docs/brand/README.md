# Marca do CleanerXcode

Manual de marca 1.0 (dezembro de 2026). A fonte é o Figma, página
**"11 · Marca"** do arquivo de design do projeto
(<https://www.figma.com/design/n2zvygzbWufumwsOYd1PAj/?node-id=126-2>):

- **Biblioteca da marca:** os componentes `Logo/Símbolo`, `Logo/Assinatura`,
  `Logo/Ícone do app` e `Logo/Ícone do app · Reduzido`.
- **Manual de marca:** conceito, construção, versões, assinatura, cores,
  tipografia, área de proteção, tamanho mínimo, ícone do app e barra de menus,
  fundos e usos incorretos.

`manual/` guarda um print de cada um, para consulta sem abrir o Figma.

## Símbolo: "Espaço liberado"

Um anel de armazenamento em seis segmentos, do azul-marinho ao azul-céu, com o
último quarto vazio (o espaço que o app devolve ao disco) e um brilho de quatro
pontas no centro. É da mesma família visual do Timbre: placa clara, um único
símbolo geométrico em faixas tonais e muito respiro.

## Arquivos em `vetor/`

| Arquivo | Uso |
| --- | --- |
| `cleanerxcode-simbolo.svg` | Símbolo completo colorido, a versão principal (32 pt para cima) |
| `cleanerxcode-simbolo-marinho.svg` | Uma cor só, para impressão e documentos sem cor |
| `cleanerxcode-simbolo-branco.svg` | Sobre fundos escuros, o Azul ou fotos |
| `cleanerxcode-simbolo-reduzido.svg` | De 16 a 31 pt, fora do ícone do app: listas, botões e materiais |
| `cleanerxcode-simbolo-template.svg` | Ícone da barra de menus (imagem template, preta) |
| `cleanerxcode-icone.svg` | Referência visual do ícone com a placa, grade de 1024 com placa de 824 (o app usa o `.icon`) |
| `cleanerxcode-icone-reduzido.svg` | Referência visual de um ícone pequeno com o Reduzido (não usado: ver a exceção abaixo) |

Os símbolos usam a caixa `56 56 400 400`, com raio externo de 196.

## Ícone do app (Icon Composer)

O ícone do app é `CleanerXcode/Resources/AppIcon.icon`, um documento do Icon
Composer. O macOS desenha a placa e o Liquid Glass; as camadas trazem só o
fundo claro, o anel e o brilho. O README e o site usam imagens exportadas dele.

O formato `.icon` não aceita arte por tamanho. Por isso o ícone usa o símbolo
Completo em todos os tamanhos. Em 16 pt (1× e 2×) e em 32 pt @1× os segmentos
se fundem num arco; a partir de 64 px os vãos aparecem.

**Exceção aceita pelo dono (2026-12-01):** o ícone do app usa o símbolo
Completo em todos os tamanhos, inclusive em 16 e 32 pt, onde os segmentos se
fundem. Isso vale para tudo o que sai do `.icon`: o Dock, o Finder, o ⌘Tab, o
README e os ícones do site (favicon e cabeçalho). Fora do ícone do app, a regra
do manual continua: abaixo de 32 pt, use o símbolo Reduzido.

## Regras rápidas

- **Cores:** Marinho `#0B2F7A`, Cobalto `#1253C4`, Azul `#1C74F2`,
  Céu médio `#3E9BFF`, Céu `#74C0FF`, Névoa `#A9DBFF` e Contorno `#CFE3FA`.
  Texto só em Marinho ou Cobalto.
- **Logotipo:** "CleanerXcode" em SF Pro Rounded Bold, espaçamento −1%, com o C
  e o X maiúsculos.
- **Área de proteção:** x, a altura do brilho central (um quarto da altura do
  símbolo), em volta de toda a marca.
- **Tamanho mínimo:** símbolo completo 32 pt, reduzido 16 pt, assinatura
  horizontal 140 pt e vertical 96 pt de largura.
- **Não:** distorcer, girar, trocar as cores, preencher o quarto vazio, aplicar
  efeitos, usar sem contraste, trocar a fonte nem mudar a grafia do nome.
