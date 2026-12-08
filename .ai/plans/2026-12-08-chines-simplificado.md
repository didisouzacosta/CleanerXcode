# Suporte a chinês simplificado (zh-Hans) (nível 1)

Plano escrito pelo agente principal em 2026-12-08, na branch `main` (commit `4d25e0b`), para o dono aprovar.
Tarefa no Kaneo: **C49** (projeto "CleanerXcode 1.0", tarefa nº 50, id `oz6dccr9e0fsg5vn5rfl78do`), no
Backlog. Fica só registrada até o dono pedir para começar.

Depois de aprovado, o plano vale como "plano aprovado pelo dono" (AGENTS.md): quem implementa segue TDD e um
Manager revisa no fim.

Nível 1: o grosso é texto de interface, mas há efeito em runtime (idioma novo no bundle, regras de plural,
ordem dos argumentos) e testes novos. Não toca concorrência, persistência, segurança nem integração externa.
Se aparecer necessidade de mudar layout ou lógica de apresentação para caber o texto, continua no nível 1;
se for preciso mudar contrato público ou a forma como as strings são montadas em vários módulos, sobe para o
nível 2.

PLAN_STATUS: READY (as decisões D1–D5 têm recomendação; nenhuma impede começar pela fase 1)

## Objetivo

O app passa a abrir em chinês simplificado quando esse é o idioma preferido do macOS, com a mesma qualidade
do pt-BR: todas as strings traduzidas, plurais e zero corretos, sem truncamento e com testes que impedem
regressão.

## Estado inicial (levantado em 2026-12-08)

- Um único catálogo: `CleanerXcode/Resources/Localizable.xcstrings`, fonte `en`, **277 chaves**, todas com
  `pt-BR` (≈ 1.260 palavras na fonte).
- **40 chaves com variação de plural**; **7 têm forma `zero`** em en e pt-BR (testadas em
  `LocalizedPluralTests`).
- **64 chaves com especificadores** (`%@`, `%lld`); 12 com mais de um argumento, por exemplo
  `Downloading the %@ runtime… %@ (%lld of %lld)`, `%lld · %@ (%@)`, `%@ in %@`.
- `knownRegions` no `project.pbxproj` lista só `en` e `Base` — o `pt-BR` funciona porque o catálogo gera o
  `pt-BR.lproj`, mas a lista está desatualizada.
- `LOCALIZATION_PREFERS_STRING_CATALOGS = YES` e `STRING_CATALOG_GENERATE_SYMBOLS = YES`.
- Sem `InfoPlist.xcstrings` (o `Info.plist` não tem textos de permissão a traduzir).
- Sem fonte customizada: o texto usa a fonte do sistema, que cai para PingFang SC em chinês sem trabalho
  extra.
- Formatação sensível a locale já usa APIs do sistema (`Duration`/`formatted`, tamanhos de arquivo), por
  exemplo `RuntimeDownloadRemaining`.
- 18 usos de `lineLimit(1)` nas Views — pontos a conferir para truncamento.
- Testes de localização existentes: `Tests/Features/Cleaner/LocalizedPluralTests.swift` e
  `Tests/Features/Simulators/RuntimeVersionLocalizationTests.swift` (resolvem as strings do bundle por
  `.lproj`).
- Fora do app: `README.md`, `docs/USER_GUIDE.md`, `site/index.html` e `RELEASE_NOTES.md` (Sparkle) estão em
  inglês; o README e o CONTRIBUTING dizem "English and Brazilian Portuguese".

## Requisitos

- **R1** Todas as 277 chaves (e as que entrarem até a entrega) têm tradução `zh-Hans` com estado
  `translated`.
- **R2** Plurais: o chinês só tem a categoria `other`; cada chave com variação ganha `other` em zh-Hans e,
  onde en/pt-BR têm `zero`, também `zero` (ex.: "没有模拟器依赖它"), para o 0 não sair como "0 个…".
- **R3** Chaves com mais de um argumento usam especificadores posicionais (`%1$@`, `%2$lld`) na tradução
  sempre que a ordem do chinês for diferente; o número e o tipo de especificadores batem com a fonte.
- **R4** Terminologia coerente com a da Apple em chinês simplificado (Xcode, 模拟器, 运行时 etc.), definida
  num glossário curto antes da tradução; nomes de produto e caminhos (`DerivedData`, `CoreSimulator`,
  `CleanerXcode`) não são traduzidos.
- **R5** Tipografia zh-Hans: pontuação de largura total (，。：？！), reticências `…` simples como nos menus
  do macOS em chinês (`设置…`; revisado na implementação, antes era `……`), espaço entre caracteres chineses e números/latim (estilo da Apple, ex.: "12 GB 可释放"), sem
  espaço antes da pontuação.
- **R6** Nenhuma tela trunca ou quebra mal em zh-Hans (janela principal, Simuladores, folhas de confirmação,
  download de runtimes, Ajustes, painel da barra de menus), em claro e escuro.
- **R7** `knownRegions` inclui `pt-BR` e `zh-Hans`; o app empacotado tem `zh-Hans.lproj`.
- **R8** Documentação do projeto atualizada para três idiomas (regras de strings novas, checklist de entrega,
  README/CONTRIBUTING, release notes).
- **R9 (não funcional)** Nenhuma dependência nova; nenhuma mudança de comportamento em en e pt-BR.

## Escopo e não escopo

Escopo: o app (catálogo, projeto, testes, verificação visual) e a documentação que lista os idiomas.

Não escopo (salvo decisão D3): traduzir site, README completo, guia do usuário e notas do Sparkle; chinês
tradicional (`zh-Hant`), que continua caindo para o próximo idioma preferido e depois para en; seletor de
idioma dentro do app (o macOS já oferece por app em Ajustes › Geral › Idioma e Região); textos vindos de
ferramentas externas (`xcodebuild`, `simctl`, nomes de runtimes), que seguem como a Apple os entrega.

## Decisões para o dono

| ID | Pergunta | Recomendação |
| --- | --- | --- |
| D1 | Quem traduz? | Primeira versão feita pelo agente com glossário e regras R4/R5, **revisada por um falante nativo** antes do release. Sem revisor, publicar marcado como beta nas notas. |
| D2 | Código do idioma | `zh-Hans` (script), não `zh-CN`: cobre China continental, Singapura e Malásia. |
| D3 | Superfícies fora do app | Só o app nesta tarefa. Site e README em chinês ficam como tarefa separada, se houver demanda. |
| D4 | Release | Entra na próxima versão de manutenção (1.0.5 ou 1.1), com linha nas notas: "Simplified Chinese". |
| D5 | Glossário da Apple | Usar os glossários oficiais de localização da Apple (Apple Developer › Localization, exige login do dono) para os termos do Xcode; se o dono não puder baixar, seguir a terminologia visível no próprio Xcode em chinês. |

## Fases

| Fase | O quê | Depende de |
| --- | --- | --- |
| 1 | Testes que falham + `knownRegions` | — |
| 2 | Glossário e tradução do catálogo | 1, D1, D5 |
| 3 | Verificação visual e ajustes de layout | 2 |
| 4 | Documentação, lint, suíte completa, revisão do Manager | 3 |

### Fase 1 — Testes primeiro (TDD) e projeto

1. Adicionar `zh-Hans` (e `pt-BR`, que falta) em `knownRegions` no `project.pbxproj`.
2. Novo `Tests/Features/Localization/LocalizationCoverageTests.swift` (Swift Testing, sem UI):
   - **cobertura**: toda chave do `en.lproj` existe no `zh-Hans.lproj` e no `pt-BR.lproj` do bundle do app
     (`Localizable.strings` + `Localizable.stringsdict`), e a tradução não é igual à chave inglesa, exceto
     uma lista explícita de chaves que são iguais por natureza (`%@ · %@ · %@`, `%@ (Xcode)` etc.);
   - **especificadores**: para cada chave, o multiconjunto de tipos (`@`, `lld`…) da tradução zh-Hans é igual
     ao da fonte, aceitando forma posicional;
   - garante, de quebra, que o pt-BR continua completo (hoje isso só é conferido à mão).
3. Estender `LocalizedPluralTests` com os casos zh-Hans: as 7 chaves com `zero` e um caso de `other` com 1 e
   com vários (em chinês "1 个模拟器" e "3 个模拟器" usam a mesma forma).
4. Estender `RuntimeVersionLocalizationTests` com zh-Hans para as chaves já cobertas em pt-BR.
5. Rodar e **confirmar que falham** (sem zh-Hans no catálogo ainda).

Se a forma de ler o bundle por `.lproj` do helper atual (`localized(_:count:locale:)`) não servir para
listar as chaves, ler o `Localizable.xcstrings` do repositório no teste é a alternativa — mas o teste no
bundle é preferível, porque confere o que realmente vai no app.

### Fase 2 — Glossário e tradução

1. Criar `docs/localization/zh-Hans-glossary.md` (curto, en → zh-Hans, com nota de uso) para os termos
   recorrentes: simulator 模拟器, runtime 运行时, derived data, archive 归档, cache 缓存, device support,
   clean/cleanup 清理, measure 计算/测量, Trash 废纸篓, menu bar 菜单栏, Settings 设置, Launch at login
   登录时打开, safe/caution etc. Conferir cada termo contra o glossário da Apple (D5).
2. Traduzir as 277 chaves no catálogo editando o JSON com script (preservando a ordem e a formatação que o
   Xcode grava, para o diff ficar legível) ou pelo editor de catálogo do Xcode. Para cada chave:
   - `stringUnit` com `state: translated`;
   - plurais com `other` (+ `zero` onde a fonte tem);
   - posicionais onde a ordem muda (as 12 chaves de vários argumentos são revisadas uma a uma);
   - regras de R5.
3. Abrir o projeto no Xcode e compilar para o catálogo ser reprocessado; conferir que nenhuma chave ficou
   `needs_review`/`new` e que o Xcode não reescreveu nada fora do zh-Hans.
4. Rodar os testes da fase 1 — devem passar.

### Fase 3 — Verificação visual

1. Rodar o app com `-AppleLanguages (zh-Hans) -AppleLocale zh_CN` (argumentos do scheme ou da linha de
   comando; os modelos de apresentação usam `String(localized:)`, que segue o idioma do bundle, então
   `.environment(\.locale, …)` nos previews **não** basta).
2. Capturar (offscreen, como nas tarefas anteriores) os estados principais: visão geral ociosa, medindo,
   confirmação de limpeza, limpeza concluída com falhas, Simuladores com runtimes e download em andamento,
   Ajustes (Geral e Sobre) e painel da barra de menus — em claro e escuro.
3. Conferir os 18 `lineLimit(1)`, botões da barra de ações, cabeçalhos de seção e a barra de espaço. Chinês
   costuma ser mais curto que en/pt-BR, mas tem altura de linha maior: o risco é corte vertical, não
   horizontal.
4. Ajustes de layout, se necessários, sem mudar en/pt-BR (preferir `fixedSize`/`minimumScaleFactor`
   pontuais a mudar medidas do design).
5. Enviar as capturas ao dono.

### Fase 4 — Documentação, validação e revisão

1. `AGENTS.md` não muda. Atualizar:
   - `.ai/PROJECT_GUIDE.md` (regra de textos: "fonte `en`, traduções `pt-BR` e `zh-Hans`"; checklist de
     entrega: "strings novas localizadas em `pt-BR` e `zh-Hans`");
   - `.ai/PROJECT_BRIEF.md` (linha de localização e tabela de recursos);
   - `README.md` ("English, Brazilian Portuguese and Simplified Chinese") e `CONTRIBUTING.md`;
   - `RELEASE_NOTES.md` na próxima versão (D4).
2. `scripts/lint-swift.sh --fix` e `scripts/lint-swift.sh` nos arquivos alterados.
3. Testes focados de localização, suíte completa (`CleanerXcode.xctestplan`) e build Release; conferir que o
   `.app` tem `zh-Hans.lproj` em `Contents/Resources`.
4. Subagente Manager revisa contra este plano e o diff.
5. Limpar os temporários próprios (capturas descartáveis, DerivedData exclusivo da tarefa).

## Critérios de aceite

| AC | Requisito | Resultado esperado | Validação |
| --- | --- | --- | --- |
| AC1 | R1 | Toda chave do en tem zh-Hans traduzido | `LocalizationCoverageTests` (cobertura) |
| AC2 | R2 | 0 usa a forma `zero`; 1 e N usam `other` | `LocalizedPluralTests` (casos zh-Hans) |
| AC3 | R3 | Especificadores iguais em tipo e quantidade; posicionais onde a ordem muda | `LocalizationCoverageTests` (especificadores) + revisão das 12 chaves |
| AC4 | R4, R5 | Glossário aplicado; pontuação e espaçamento no padrão | Revisão do Manager por amostragem + revisor nativo (D1) |
| AC5 | R6 | Nenhuma tela truncada em zh-Hans, claro e escuro | Capturas da fase 3 |
| AC6 | R7 | `knownRegions` com pt-BR e zh-Hans; `zh-Hans.lproj` no app | Diff do pbxproj + inspeção do bundle Release |
| AC7 | R8 | Docs citam os três idiomas | Diff |
| AC8 | R9 | en e pt-BR inalterados; sem dependências | Testes existentes passando + diff do catálogo só com entradas zh-Hans |

## Riscos

- **Qualidade da tradução**: tradução sem revisor nativo pode soar mecânica ou errar termos do Xcode. Mitiga:
  glossário + D1.
- **Ordem de argumentos**: frases compostas (`%@ in %@`, `Downloading the %@ runtime… %@ (%lld of %lld)`)
  podem ficar estranhas sem posicionais. Mitiga: R3 e revisão uma a uma.
- **Manutenção**: cada string nova passa a exigir três idiomas. Mitiga: o teste de cobertura falha quando
  falta tradução, e o checklist do guia muda.
- **Reescrita do catálogo pelo Xcode**: o Xcode pode reordenar ou marcar estados ao abrir o projeto. Mitiga:
  conferir o diff e reverter o que não for zh-Hans.

## SKILLS_STATUS

```text
APPLIED:
  - swiftui-expert-skill: testes e eventuais ajustes de layout em Views
  - swift-concurrency: obrigatória; sem impacto esperado (nenhuma mudança de isolamento)
  - swiftui-ui-patterns: conferência das telas na fase 3
  - swiftui-patterns: painel da barra de menus e Ajustes (macOS)
SKIPPED:
  - swiftui-liquid-glass: não muda materiais nem efeitos
  - swiftui-view-refactor: não há refatoração de Views planejada
  - ios-debugger-agent: app macOS, sem simulador iOS
CONFLICTS: none
```
