# Analytics no Umami e crashes no Sentinel (nível 2)

Plano escrito pelo agente principal em 2026-11-27, na branch `v1.0.0` (commit `0e2f78c`), para o dono aprovar.
Revisão 2 (mesmo dia): a pedido do dono, a fase 1 virou um pacote SPM próprio do Umami (UmamiKit), feito no
mesmo padrão do SentinelKit. As fases 2, 3 e 4 seguem como na revisão 1.

Tarefa no Kaneo: **C43** (projeto "CleanerXcode 1.0", tarefa nº 44, id `k6v1ojlmfmqnsu6iriybu4gg`), no
Backlog. Fica só registrada até o dono pedir para começar.

Depois de aprovado, o plano vale como "plano aprovado pelo dono" (AGENTS.md): quem implementa segue TDD e um
Manager revisa no fim de cada fase.

Nível 2: integração externa nova, dois pacotes novos com contrato público, concorrência (fila de envio) e
mudança no pipeline de release.

PLAN_STATUS: READY (as decisões D1–D10 têm recomendação; nenhuma impede começar pela fase 1A)

## Objetivo

O dono quer só duas coisas: **registrar eventos** e **registrar crashes**. Sem funil, sem conversão, sem
replays.

- Eventos → **Umami** próprio (fork `umami-cloudflare`, Umami 3.5, rodando em Workers + Hyperdrive), por meio
  de um **pacote SPM nosso, o UmamiKit**, reaproveitável nos outros apps.
- Crashes e falhas → **Sentinel** próprio (Sentinel Lab + SentinelKit), que é onde a análise de crash acontece.
- Saem o **Himetrica** (eventos) e o **Sentry** (crashes), com os pacotes `himetrica-swift` e `sentry-cocoa`.

## Fases

| Fase | Onde | O quê | Depende de |
|---|---|---|---|
| 1A | Repositório novo `umami-ios` | Pacote **UmamiKit** 0.1.0 (iOS 15+, macOS 12+) | — |
| 1B | CleanerXcode | Eventos pelo UmamiKit; sai o Himetrica | 1A publicado |
| 2 | `sentinel-ios` | SentinelKit 0.2.0 com macOS | — (pode correr junto com a 1A) |
| 3 | CleanerXcode | Crashes pelo SentinelKit; sai o Sentry | 2 publicado |
| 4 | CleanerXcode | Release, dSYMs e documentação | 1B e 3 |

Cada fase tem card, commit e revisão do Manager próprios. A 1A e a 2 são em outros repositórios: cada uma roda
numa sessão própria, com o `AGENTS.md` daquele repositório.

## O que existe hoje

### No CleanerXcode

O app **já tem** analytics e crash report, atrás de duas interfaces próprias. A troca fica restrita às
implementações:

| Peça | Arquivo | Papel |
|---|---|---|
| `Analytics` + `AnalyticsEvent` | `Sources/Core/Integrations/Analytics.swift` | 8 eventos estáveis, nomes `[a-z0-9_]`, propriedades só com enums, contagens e faixas |
| `HimetricaAnalytics` | `Sources/Core/Integrations/HimetricaAnalytics.swift` | Envia ao Himetrica; respeita "Send anonymous usage statistics" a cada evento |
| `ErrorReporting` + `ReportableFailure` + `ReportingStage` | `Sources/Core/Integrations/ErrorReporting.swift` | `start()`, `capture(_:)` (falha agregada de limpeza) e `breadcrumb(_:)` |
| `SentryErrorReporter` | `Sources/Core/Integrations/SentryErrorReporter.swift` | Crashes (sinais, Mach, NSException) e falhas agregadas |
| `SentryEventSanitizer` | `Sources/Core/Integrations/SentryEventSanitizer.swift` | Troca a home por `~`, tira temporários, usuário, nome do Mac e o hash do aparelho. `ProcessRunner` usa a função de texto |
| Montagem | `Sources/App/AppContainer.swift`, `AppConfiguration.swift` | Himetrica só em Release com chave; Sentry em Debug e Release (ambientes separados) quando há DSN |
| Chaves | `Config.xcconfig`, `Secrets*.xcconfig`, `Info.plist` | `HIMETRICA_API_KEY`, `SENTRY_DSN`; vazias = desligado |
| Release | `.github/workflows/release.yml`, `scripts/release/*`, `scripts/upload-dsyms.sh`, `.sentryclirc` | Segredos no build e dSYMs para o Sentry pelo `sentry-cli` |
| Documentação | `docs/PRIVACY.md`, `README.md`, `docs/RELEASE.md`, `CONTRIBUTING.md` | Descrevem Himetrica e Sentry |
| Testes | `Tests/Core/Integrations/*`, `Tests/App/AppContainerTests.swift`, `Tests/Core/Persistence/*` | Spies das fábricas e do `track` |

Eventos atuais (continuam iguais): `cleaner`, `cleaner_partial_failure`, `simulator_deleted`,
`simulator_unavailable_deleted`, `runtime_deleted`, `social`, `donate`, `update_opened`.

### Umami (`~/Documents/Projects/umami-cloudflare`)

- **Não há SDK Swift oficial.** O app manda `POST /api/send` com `{"type":"event","payload":{…}}`, ou até 500
  de uma vez em `POST /api/batch` (a resposta traz `processed`, `errors` e `details` por índice).
- Payload: `website` (UUID), `hostname` (só rótulo), `url`, `title`, `language`, `screen`, `name` (com nome =
  evento, sem nome = visita), `data` (objeto, números < 1e15, até 32 níveis), `id` (id estável da instalação),
  `timestamp` (Unix, opcional) e **`os`, `browser`, `device`, que substituem o que viria do User-Agent**
  (`src/lib/detect.ts`, `getClientInfo`).
- Limites (`FIELD_LENGTH` em `src/lib/constants.ts`): `name` 50, `os`/`browser`/`device` 20, `screen` 11,
  `language` 35, `id` 50, `url` e `title` 500, `hostname` 100, valor de texto em `data` 500, chave 500.
- `name` não pode começar com `= + - @`, tab ou retorno (proteção contra fórmula em CSV).
- A resposta de `/api/send` traz um token `cache`; mandado de volta no cabeçalho `x-umami-cache`, ele evita a
  busca do website e mantém a sessão (é o que o `script.js` oficial faz).
- Sem cookies; a sessão vem de hash (site, IP, UA, data) ou do `id`. O IP não é guardado; a localização vem do
  `request.cf`.
- Bot check pelo User-Agent (`isbot`): UA vazio ou de biblioteca HTTP pode ser descartado com `{"beep":"boop"}`
  e status 200.
- Na Cloudflare: Access deixa `/api/send` e `/api/batch` abertos; limite de 300 eventos/min por IP no Worker
  (429 com `Retry-After: 60`) e regra de WAF na zona.
- O Umami 3.5 também recebe erros (`type: "error"`, tela **Errors**), mas não captura crash nativo e não
  simboliza. Ver D1.
- Existe um pacote de terceiros, `hjerpbakk/umami-swift` (criado em 2026-11-26). Ver D2.

### Referências para o UmamiKit

- **SentinelKit** (`~/Documents/Projects/SentinelIOS`): o molde. Swift 6 estrito, sem dependências, fachada
  estática (`Sentinel`), pastas por responsabilidade (`Public`, `Model`, `Transport`, `Storage`, `Delivery`,
  `Platform`), `HTTPClient` próprio sobre `URLSession` efêmera, `Transport` que devolve `TransportResult` em vez
  de lançar erro de rede, `RetryAfter`, `ConnectivityMonitor`, `LifecycleObserver`, `Log`, `PrivacyInfo.xcprivacy`,
  testes espelhando as pastas com `Support/` (fakes, `StubURLProtocol`, diretório temporário) e um teste contra o
  servidor que é pulado sem variáveis de ambiente. Base de IA via `ai-bootstrap` (submódulo `.ai/shared`,
  `PROJECT_BRIEF.md`, `PROJECT_GUIDE.md`, lint obrigatório).
- **Himetrica** (`himetrica-swift` 1.0.0, no DerivedData): a referência de API para quem integra.
  `configure(apiKey:)`, `track(_:properties:)`, `trackScreen`, `flush()`, `reset()`, id do visitante em
  `UserDefaults`, fila com tamanho máximo, intervalo de flush, reachability e observadores de ciclo de vida. Os
  pontos fracos que **não** vamos copiar: `[String: Any]` (não é `Sendable`), `ObservableObject` no MainActor
  para tudo, `NetworkManager` com callbacks e fila em `UserDefaults`.

### Sentinel (`~/Documents/Projects/SentinelIOS` e `SentinelLab`)

- **SentinelKit 0.1.0**: Swift 6, sem dependências. API: `start(dsn:configure:)`, `capture(_ error:)`,
  `capture(message:level:)`, `addBreadcrumb`, `setCustom`, `grantConsent/revokeConsent`, `flush`. Fila offline
  de 10, backoff e `Retry-After`. Envia envelopes no formato do Sentry para `/api/<id>/envelope/`.
- Crashes no SDK: NSException (gravada no momento e enviada na abertura seguinte) e **MetricKit** (crash nativo
  na abertura seguinte, com endereços e `debug_meta`).
- **O SDK só funciona de verdade no iOS.** O `Package.swift` declara macOS 12 só para o `swift test`; o MetricKit
  e o ciclo de vida estão atrás de `os(iOS)` (`SentinelHub.swift`, `UIKitBackgroundTasks.swift`). Faltam:
  - MetricKit no macOS (o `MXMetricManager` e o `MXCrashDiagnostic` existem no macOS 12+);
  - ciclo de vida pelo `NSApplication` (ativar, desativar, encerrar);
  - **`NSApplicationCrashOnExceptions`**: no macOS o AppKit engole a NSException da main thread e o app segue
    rodando. Sem essa chave, o handler nunca vê a exceção (o Sentry faz o mesmo por baixo, com
    `enableUncaughtNSExceptionReporting`);
  - um gancho `beforeSend` (ou limpeza embutida), para o app tirar caminhos e nomes do evento antes de sair do
    Mac. Hoje não existe;
  - tags e extras por evento. Hoje só existe `setCustom`, que é global.
- **Sentinel Lab, debug files** (`docs/plano-debug-files.md`): o envio de dSYM pelo `sentry-cli` com token `wst_`,
  pela API e pelo MCP já está pronto (fases 1–3, PR #6). **A simbolização (fase 4) está pendente**: precisa de
  Containers, Docker no deploy e token R2 S3. Até lá, o crash nativo aparece com binário + endereço.

### Projeto do CleanerXcode no Sentinel (criado em 2026-12-08)

Criado pelo MCP do Sentinel, a pedido do dono, antes da fase 3:

- **Slug** `cleanerxcode-macos` (igual ao nome; o `create_project` tira o slug do nome e não aceita outro),
  plataforma gravada como `cocoa` (guia de configuração `ios`), id 7.
- **DSN** `https://492561050f3233ebc711f05d7068fd71@sentinel.adrianosouzacosta.com.br/7`. O DSN é público
  (só envia eventos) e pode ir no app; é o `SENTINEL_DSN` da fase 3.
- **Retenção** `retentionDays: 0`, que no Sentinel Lab quer dizer guardar para sempre (`types.ts`).
- **Painel**: https://sentinel.adrianosouzacosta.com.br/projects/cleanerxcode-macos/issues
- **Segredo do CI**: `SENTINEL_AUTH_TOKEN` (token `wst_` com escopo `write`, criado pelo dono no painel) já
  está nos segredos do repositório desde 2026-12-08. Ainda não foi usado por nenhum workflow.
- Dois projetos intermediários (`clean-xcode` e `cleanerxcode`, vazios) foram apagados; os DSNs deles não
  valem mais.

### Andamento (2026-12-08)

- **Fase 2 concluída:** `sentinel-ios#2` mergeado pelo dono e tag `0.2.0` (commit `9b5268b`).
- **Fases 3 e 4 (parte Sentinel)** na branch `feature/sentinel-crashes`: SentinelKit 0.2.0 no lugar do
  `sentry-cocoa`, `DiagnosticsSanitizer`, `SENTINEL_DSN`, dSYMs para o Sentinel com `debug-files/check`, segredos
  e documentação. A parte do Umami (fases 1A e 1B e os segredos `UMAMI_*` da fase 4) continua pendente; o
  Himetrica segue no app.
- **Validação manual da fase 3** num Mac de verdade (macOS 27, build Debug com o DSN, `-SentinelCrashTest`):
  - `exception`: a issue "NSGenericException: SentinelCrashTest: exception" chegou na abertura seguinte, com
    nomes de função nos 9 frames e sem `/Users/` nem o nome do usuário;
  - `fatal`: o MetricKit entregou o crash nativo (`EXC_BREAKPOINT`/`SIGTRAP`) uns 13 s depois da abertura
    seguinte, com endereços e imagens, sem nomes de função (o Sentinel ainda não simboliza);
  - é build Debug assinada com o certificado de desenvolvimento, não Developer ID notarizada: a entrega do
    MetricKit na build distribuída fica para conferir no primeiro crash real depois do release.
- **Achados para o `sentinel-ios`** (não bloqueiam o app): os frames do MetricKit chegam com `in_app: false`,
  inclusive os do app; a issue do MetricKit agrupa só por tipo e mensagem; houve um evento `SIGTRAP` a mais,
  provavelmente o mesmo crash relatado duas vezes.

## Decisões do dono (com recomendação)

| ID | Decisão | Recomendação |
|---|---|---|
| D1 | Onde ficam os erros | **Umami só para eventos; Sentinel para crashes e falhas de limpeza.** O Umami Errors não pega crash nativo nem simboliza, e mandar para os dois duplicaria a análise |
| D2 | Cliente Swift do Umami | ✅ Decidido pelo dono: **pacote SPM próprio (UmamiKit)**, sem o `umami-swift` de terceiros |
| D3 | Suporte a macOS no SentinelKit | **Fazer no `sentinel-ios` uma 0.2.0 com macOS 13+** (MetricKit, ciclo de vida AppKit, `NSApplicationCrashOnExceptions`, `beforeSend`, tags por evento). Sessão e PR próprios, antes da fase 3 |
| D4 | Consentimento dos crashes | **Manter o comportamento de hoje**: crashes sempre vão quando há DSN (`consent = .notRequired`); o toggle "Send anonymous usage statistics" controla só os eventos. A alternativa é o toggle cobrir os dois |
| D5 | Simbolização | **Enviar os dSYMs ao Sentinel já** (`sentry-cli` com `--url` do Sentinel e token `wst_`). Os nomes de função chegam quando a fase 4 do Sentinel Lab entrar, e os crashes antigos poderão ser reprocessados (fase 6) |
| D6 | Ambientes | Eventos **só em Release** (como hoje). Crashes em Debug e Release, com `environment` `debug`/`production` (como hoje) |
| D7 | Id da instalação | **UUID aleatório criado pelo UmamiKit** na primeira vez e guardado em `UserDefaults`. Não aproveitar o `hm_visitor_id`: são bases diferentes e não há histórico a ligar |
| D8 | Visitas | **Uma visita (`url: "/"`, sem `name`) quando a janela principal abre**, para o Umami mostrar visitantes e sessões de quem abre o app sem limpar nada. Sem rastrear telas no CleanerXcode (o pacote oferece `trackScreen` para outros apps) |
| D9 | Nome e plataformas do pacote | **Repositório `didisouzacosta/umami-ios`, produto `UmamiKit`, pasta local `~/Documents/Projects/UmamiIOS`**, no padrão do `sentinel-ios`. **iOS 15+ e macOS 12+** (o CleanerXcode é macOS; o macOS 12 é o par do iOS 15). Swift tools 6.0, modo de linguagem Swift 6 |
| D10 | Fila em disco | **Sim, em arquivo** (Application Support do app, pasta do pacote), com no máximo 100 eventos, validade de 7 dias e opção para desligar. No iOS o app é encerrado a qualquer hora e a fila só em memória perderia eventos. Os eventos não têm dado pessoal |

## Requisitos

### UmamiKit (fase 1A)

- **R1** API mínima e estável: iniciar com host, Website ID e opções; `track` de evento com dados tipados;
  `trackScreen` (visita); ligar/desligar a coleta (desligar apaga a fila); `flush`; `reset` (novo id).
- **R2** Dados `Sendable` e tipados (texto, inteiro, decimal, booleano), validados nos limites do Umami antes de
  enfileirar; um evento inválido é descartado com log, sem derrubar o app.
- **R3** Envio em segundo plano e nunca na main thread: fila em disco (D10), lote por `/api/batch`, nova
  tentativa com espera crescente (30 s até 1 h), `Retry-After`, envio quando a rede volta e no ciclo de vida do
  app (ir para segundo plano, voltar, encerrar).
- **R4** Rede própria e segura: só `https` (o `http` só para `localhost`/`127.0.0.1`, para o servidor local),
  `URLSession` efêmera sem cookies, cache nem credenciais, timeouts curtos, ATS padrão, sem desligar validação
  de TLS, corpo limitado, User-Agent real e `x-umami-cache` mantido só em memória.
- **R5** Privacidade: id aleatório da instalação (D7), nada de IDFA/IDFV, nome do aparelho, IP ou dado pessoal
  automático; logs com `os.Logger` e valores `.private`; `PrivacyInfo.xcprivacy` declarando o uso de
  `UserDefaults` e os dados de uso, não ligados à pessoa e sem rastreamento.
- **R6** Contexto automático: `os` ("iOS 26.1"/"macOS 26.1"), `browser` (nome do app), `device`
  (`mobile`/`tablet`/`desktop`), `screen` em pontos, `language`, `hostname` configurável.
- **R7** Código no padrão da base de IA (`ai-bootstrap`, `SWIFT_REFERENCE.md`, MARKs, lint), Swift 6 estrito,
  sem dependências, testes unitários (sem testes de UI), README em português com integração, privacidade, prompt
  para IA e CHANGELOG.

### CleanerXcode (fases 1B, 3 e 4)

- **R8** Os 8 eventos atuais chegam ao Umami com os mesmos nomes e propriedades, e a visita da abertura (D8).
- **R9** O toggle "Send anonymous usage statistics" continua valendo a cada evento; desligado, nada sai e a
  fila é apagada.
- **R10** Crashes (NSException e nativos) chegam ao Sentinel com release, ambiente e `debug_meta`.
- **R11** A falha agregada de limpeza (`ReportableFailure`) e os breadcrumbs (`ReportingStage`) chegam ao
  Sentinel com tags/extras equivalentes aos de hoje.
- **R12** Antes de sair do Mac, todo evento do Sentinel passa pela limpeza atual (home → `~`, temporários,
  usuário, nome do Mac).
- **R13** Sem chave configurada, o app funciona inteiro e não manda nada (builds do código-fonte, testes,
  previews, modo demo).
- **R14** Release: segredos novos no CI, dSYMs para o Sentinel, pacotes e segredos antigos removidos.
- **R15** Documentação de privacidade, README, release e contribuição atualizadas.

## Fase 1A — Pacote UmamiKit (repositório `umami-ios`) · R1–R7

### Preparação

1. Criar `~/Documents/Projects/UmamiIOS`, `git init`, rodar `ai-bootstrap` (submódulo `.ai/shared` da base
   `didisouzacosta/AI`), preencher `.ai/PROJECT_BRIEF.md` e `.ai/PROJECT_GUIDE.md` a partir deste plano (o guia do
   SentinelIOS é o modelo: baseline, arquitetura, concorrência, testes, entrega).
2. Criar o repositório `didisouzacosta/umami-ios` no GitHub só com o OK do dono (D9), como público, igual ao
   `sentinel-ios`.

### API pública (`Sources/UmamiKit/Public`)

```swift
Umami.start(
    host: URL(string: "https://analytics.adrianosouzacosta.com.br")!,
    websiteID: "00000000-0000-0000-0000-000000000000"
) { options in
    options.hostname = "cleanerxcode.app"   // rótulo do app no Umami
    options.isEnabled = true                // ou a preferência salva do usuário
}

Umami.track("cleaner", data: ["result": "success", "count": 3, "freed_bucket": "1-10GB"])
Umami.trackScreen("/")                      // visita
Umami.setEnabled(false)                     // apaga a fila e para de coletar
await Umami.flush()
Umami.reset()                               // novo id da instalação
```

| Arquivo | Conteúdo |
|---|---|
| `Umami.swift` | Fachada estática, como `Sentinel`: toda chamada volta na hora e vira um comando para o hub, na ordem das chamadas |
| `Options.swift` | `hostname`, `isEnabled`, `maxQueueSize` (100), `persistsQueue` (true), `flushInterval` (30 s), `appName` (padrão: `CFBundleName`), `logLevel` |
| `EventData.swift` | `struct EventData: Sendable, ExpressibleByDictionaryLiteral` com `enum EventValue: Sendable, Encodable` (`string`, `int`, `double`, `bool`) e literais (`ExpressibleByStringLiteral` etc.) |
| `UmamiTracking.swift` | Protocolo com `track`, `trackScreen`, `setEnabled`, `flush`, para o app injetar e testar sem tocar no pacote (o exemplo do SentinelKit usa um `SentinelService` com o mesmo fim) |

### Arquitetura interna (uma responsabilidade por pasta)

| Pasta | Tipos | Responsabilidade |
|---|---|---|
| `Model` | `CollectionPayload`, `CollectionRequest` (`type` + `payload`), `CollectedEvent` (evento + hora + id local), `BatchResponse`, `SendResponse` | Formato exato do Umami, `Encodable`/`Decodable`, sem lógica |
| `Validation` | `EventValidator`, `ValidationError` | Limites do `FIELD_LENGTH`, nome sem gatilho de fórmula, números < 1e15, corta textos longos e recusa o que não cabe |
| `Network` | `HTTPClient` (protocolo), `URLSessionHTTPClient`, `URLSessionDataLoading`, `HTTPResponse`, `HTTPClientError`, `Endpoint` (`send`, `batch`), `RequestBuilder`, `URLSessionConfiguration.umami` | Única camada que fala HTTP. Monta a requisição (método, JSON, User-Agent, `x-umami-cache`), aplica R4 e devolve a resposta crua |
| `Transport` | `Transport`, `TransportResult` (`sent`, `discard`, `retryLater(after:)`), `RetryAfter`, `HostPolicy` | Traduz status em decisão: 2xx enviado (`beep/boop` = descartado, com log de aviso), 400/403/413 descartado, 429/5xx/rede depois; cancelamento propaga |
| `Storage` | `EventQueueStore` (protocolo), `FileEventQueueStore` (JSON em arquivo, escrita atômica, `isExcludedFromBackup`), `MemoryEventQueueStore`, `InstallationIDStore` | Fila com teto e validade, id da instalação (D7) |
| `Delivery` | `DeliveryState` (espera crescente), `DeliveryAction` | Regras puras de quando tentar de novo, testáveis sem tempo real |
| `Platform` | `UmamiHub` (actor, dono do estado), `UmamiCommand`, `DeviceContextProvider` (`UIScreen`/`NSScreen` e `UIDevice`/`ProcessInfo` lidos no MainActor uma vez), `UserAgent`, `ConnectivityMonitor` (`NWPathMonitor`), `LifecycleObserver` (`UIApplication`/`NSApplication`), `BackgroundTaskRunning` (tempo extra no iOS), `Log` | Integração com o sistema, atrás de protocolos para os testes |
| `Resources` | `PrivacyInfo.xcprivacy` | Manifesto (R5) |

Concorrência (skill `swift-concurrency`): a fachada é `nonisolated` e só manda comandos `Sendable` para um
`AsyncStream` consumido pelo `UmamiHub` (actor). Um único dono para fila, id, token de cache e estado de
entrega; o envio roda numa `Task` do hub, cancelada em `setEnabled(false)`. O contexto do aparelho é lido no
MainActor na partida e passado como valor. Sem `@unchecked Sendable`, sem `DispatchQueue`, sem locks.

### TDD e testes (`Tests/UmamiKitTests`, espelhando as pastas)

- `Model/CollectionPayloadTests`: JSON exato de evento e de visita, com fixture
  `Fixtures/event.json` como contrato (mesma ideia do envelope do SentinelKit).
- `Validation/EventValidatorTests`: cada limite, gatilho de fórmula, número fora da faixa, corte de texto.
- `Network/RequestBuilderTests` e `URLSessionHTTPClientTests` com `StubURLProtocol`: método, cabeçalhos, corpo,
  User-Agent, `x-umami-cache`; `http` recusado fora de localhost.
- `Transport/TransportTests` e `RetryAfterTests`: cada status, `beep/boop`, cancelamento.
- `Storage/FileEventQueueStoreTests`: teto (descarta o mais antigo), validade, arquivo corrompido vira fila
  vazia, escrita atômica; `InstallationIDStoreTests`.
- `Delivery/DeliveryStateTests`: 30 s, 60 s… até 1 h; `Retry-After` vence.
- `Platform/UmamiHubTests`: um evento vai por `/api/send` e guarda o `cache`; vários vão por `/api/batch`;
  desligar apaga a fila e não envia; `flush` espera; `reset` troca o id; lifecycle e rede disparam envio.
- `Integration/LiveServerTests` (pulado sem `UMAMI_HOST` e `UMAMI_WEBSITE_ID`): manda `umamikit_test` e confere
  200 sem `beep/boop`.
- Validação: `swift test`, `xcodebuild test` em iOS Simulator e macOS, `scripts/lint-swift.sh --fix` e
  `scripts/lint-swift.sh`.

### Entrega da 1A

README em português (requisitos, instalação SPM, uso, privacidade e o que declarar na App Store, offline,
segurança, prompt para IA, desenvolvimento), CHANGELOG `0.1.0`, tag `0.1.0`. App de exemplo fica fora da 0.1.0:
o teste contra o servidor e o CleanerXcode cumprem esse papel.

## Fase 1B — Eventos no CleanerXcode pelo UmamiKit · R8, R9, R13

- Pacote `umami-ios` com versão exata `0.1.0`; sai `himetrica-swift`.
- Novo `Sources/Core/Integrations/UmamiAnalytics.swift`: implementa `Analytics` sobre o protocolo
  `UmamiTracking` (injetável); converte `AnalyticsEvent.properties` em `EventData`. O ideal é `AnalyticsEvent`
  passar a expor `EventData` direto e largar o `[String: Any]`.
- `AnalyticsEvent`: novo caso `appOpened`, enviado como `trackScreen("/")` (D8) quando a janela principal abre.
- O toggle: `SettingsViewModel.setSendsUsageStatistics` chama `Umami.setEnabled(_:)` pelo `Analytics`, e a
  partida usa a preferência salva em `options.isEnabled`.
- `AppConfiguration`: `umamiHost` (URL `https`) e `umamiWebsiteID` (UUID) no lugar de `himetricaAPIKey`.
- `AppContainer`: `makeUmami` no lugar de `makeHimetrica`, com as mesmas regras (Release + chaves + não teste).
- `Config.xcconfig`, `Secrets.example.xcconfig`, `Info.plist`: `UMAMI_HOST`, `UMAMI_WEBSITE_ID`.
- Remover `HimetricaAnalytics.swift` e o `hm_visitor_id` da migração de preferências (`AppContainer`, linha ~37),
  mantendo o teste que garante que a chave antiga não quebra nada.
- Servidor: criar o website "CleanerXcode" no Umami (Settings → Websites) e guardar o Website ID. Nada muda no
  Worker.

TDD: `UmamiAnalyticsTests` (evento certo, toggle), `AppContainerTests` (Release com chaves usa Umami; Debug,
testes e sem chave usam `NullAnalytics`), teste do ponto que manda a visita.

## Fase 2 — SentinelKit com macOS (repositório `sentinel-ios`, sessão própria) · pré-requisito de R10–R12

- `Package.swift`: `.macOS(.v13)` como plataforma de verdade; README e CHANGELOG 0.2.0.
- MetricKit no macOS (`#if canImport(MetricKit)`, sem o `os(iOS)`), com o parser atual.
- Ciclo de vida AppKit (`NSApplication.didBecomeActive`, `willResignActive`, `willTerminate`) para mandar a fila.
- Na partida, no macOS: `UserDefaults.standard.register(defaults: ["NSApplicationCrashOnExceptions": true])`,
  documentado.
- `Options.beforeSend: (@Sendable (Event) -> Event?)?`, aplicado a todo evento, inclusive ao crash gravado antes
  do envio. O tipo `Event` (ou uma visão dele com mensagem, exceção, frames e breadcrumbs) passa a ser público.
- `capture(message:level:tags:extras:)` com tags e extras só daquele evento.
- Testes do SDK no macOS (`swift test`) e um app de exemplo macOS mínimo, ou o mesmo exemplo com destino Mac.
- Contrato: o envelope de exemplo continua aceito pelo Sentinel (`sentinelkit-contract.test.ts`).

## Fase 3 — Crashes no Sentinel (CleanerXcode) · R10–R13

- Novo `Sources/Core/Integrations/SentinelErrorReporter.swift`, que implementa `ErrorReporting`:
  - `start()` → `Sentinel.start(dsn:)` com `environment`, `release`, `dist`, `consent = .notRequired` (D4) e
    `beforeSend` com a limpeza;
  - `capture(_:)` → `capture(message: failure.message, level: .warning, tags: failure.tags, extras: extras + counts)`;
  - `breadcrumb(_:)` → `addBreadcrumb(category: "cleanup", message: stage.rawValue)`.
- `SentryEventSanitizer` vira `DiagnosticsSanitizer`: a limpeza de texto (usada também pelo `ProcessRunner`) fica
  igual, e a parte que conhece tipos do Sentry passa a trabalhar sobre o evento do SentinelKit.
- `ErrorReportingConfiguration`: `dsn` do Sentinel (validação no formato
  `https://<chave>@sentinel.adrianosouzacosta.com.br/<id>`); saem `sampleRate` e `tracesSampleRate`.
- `AppConfiguration` e xcconfig: `SENTINEL_DSN` no lugar de `SENTRY_DSN`.
- Remover `SentryErrorReporter.swift` e o pacote `sentry-cocoa`.
- Pacote `sentinel-ios` com versão exata 0.2.0 (é nosso, sem aprovação de terceiro).
- Teste de crash, só em Debug: argumento de abertura `-SentinelCrashTest exception|fatal`, lido no `AppContainer`,
  que derruba o app depois de abrir. Não aparece na interface e não existe em Release.

TDD:

- `DiagnosticsSanitizerTests`: os casos atuais do sanitizer, agora sobre o evento do SentinelKit.
- `SentinelErrorReporterTests` com um cliente falso (protocolo fino sobre a API estática): mensagem, nível, tags,
  extras e breadcrumbs.
- `ErrorReportingConfigurationTests` e `AppContainerTests`: DSN válido liga o Sentinel, inválido ou vazio usa
  `NullErrorReporter`, Debug fica em `debug`.

Validação manual num Mac de verdade:

1. Build Debug local com `SENTINEL_DSN` (o `-SentinelCrashTest` só existe em Debug); abrir com `-SentinelCrashTest exception`; abrir de novo; a issue
   aparece no Sentinel com o motivo da exceção e os caminhos trocados por `~`.
2. O mesmo com `fatal` (crash nativo pelo MetricKit). Registrar em quanto tempo chegou. Se o macOS não entregar
   o diagnóstico na abertura seguinte, registrar o achado e voltar ao dono antes de remover o Sentry (ver Riscos).

## Fase 4 — Release, dSYMs e documentação · R14–R15

- `scripts/release/write-secrets-xcconfig.sh` e `setup-github-secrets.sh`: `UMAMI_HOST`, `UMAMI_WEBSITE_ID`,
  `SENTINEL_DSN` e `SENTINEL_AUTH_TOKEN` (token `wst_`) no lugar de `HIMETRICA_API_KEY`, `SENTRY_DSN` e
  `SENTRY_AUTH_TOKEN`.
- `scripts/upload-dsyms.sh` e o passo do `release.yml`: `sentry-cli --url https://sentinel.adrianosouzacosta.com.br
  debug-files upload`, com org `sentinel` e projeto `cleanerxcode-macos` no `.sentryclirc`; depois, `POST /api/projects/:slug/debug-files/check`
  para confirmar que os UUIDs do build chegaram. Sem token: aviso, como hoje.
- `docs/PRIVACY.md`: seções "Usage statistics (Umami, self-hosted)" e "Crash and error reports (Sentinel,
  self-hosted)", com o que vai, o que não vai, onde roda (Cloudflare) e como desligar.
- `README.md`, `docs/RELEASE.md`, `CONTRIBUTING.md`, `Secrets.example.xcconfig`, `RELEASE_NOTES.md`.
- Apagar os segredos antigos do GitHub fica com o dono, depois do primeiro release bom.

## Critérios de aceite

| AC | Requisito | Resultado | Validação |
|---|---|---|---|
| AC1 | R1 | A API pública da seção 1A funciona como no exemplo | `UmamiHubTests` + README conferido contra o código |
| AC2 | R2 | Evento fora dos limites é descartado com log; o app segue | `EventValidatorTests` |
| AC3 | R3 | Sem rede, os eventos ficam na fila em disco (até 100, 7 dias) e saem em lote quando a rede volta ou o app muda de estado; a main thread nunca espera | `FileEventQueueStoreTests`, `UmamiHubTests`, `DeliveryStateTests` |
| AC4 | R4 | `http` recusado fora de localhost; sessão efêmera; UA e `x-umami-cache` corretos; 429 respeita `Retry-After` | `RequestBuilderTests`, `TransportTests` |
| AC5 | R5, R6 | Payload só com contexto não pessoal; manifesto de privacidade no pacote | `CollectionPayloadTests` + revisão do `PrivacyInfo.xcprivacy` |
| AC6 | R7 | Base de IA instalada, lint limpo, Swift 6 estrito sem avisos, testes passando em iOS e macOS | Comandos da 1A |
| AC7 | R4, R6 | O servidor aceita o evento como não-robô | `LiveServerTests` |
| AC8 | R8 | Os 8 eventos e a visita chegam ao Umami com nomes e dados de hoje | `UmamiAnalyticsTests` + Realtime num build Release local |
| AC9 | R9 | Toggle desligado: nenhum request e fila apagada | `UmamiAnalyticsTests` |
| AC10 | R10 | NSException e crash nativo aparecem no Sentinel com release, ambiente e `debug_meta` | Validação manual da fase 3 |
| AC11 | R11 | Falha agregada de limpeza com tags e extras; breadcrumbs na issue | `SentinelErrorReporterTests` + modo demo com falha forçada |
| AC12 | R12 | Nenhum caminho com o nome do usuário no evento enviado | `DiagnosticsSanitizerTests` + inspeção da issue de teste |
| AC13 | R13 | Sem chaves: nada sai, app inteiro funciona | `AppContainerTests` + build sem `Secrets.xcconfig` |
| AC14 | R14 | Release no CI com os segredos novos; dSYMs com `found` no `check`; `himetrica-swift` e `sentry-cocoa` fora do `Package.resolved` | Execução do `release.yml` + `grep` |
| AC15 | R15 | Documentos sem Himetrica/Sentry e com o texto novo | Revisão do diff |

Comandos de validação no CleanerXcode, por fase: testes focados, `xcodebuild test` com o test plan completo,
build Release, `scripts/lint-swift.sh --fix` e `scripts/lint-swift.sh`.

## SKILLS_STATUS

- APPLIED (implementação e revisão): `swift-concurrency` (actor do hub, `AsyncStream` de comandos, `Sendable`,
  cancelamento ao desligar, leitura do contexto no MainActor), `swiftui-expert-skill` (montagem no
  `AppContainer`, visita na abertura da janela, API do pacote chamada a partir de apps SwiftUI).
- SKIPPED: `swiftui-ui-patterns` e `swiftui-patterns` (nenhuma tela muda; o toggle já existe),
  `swiftui-liquid-glass` (sem UI), `swiftui-view-refactor` (sem refatoração de view), `ios-debugger-agent` (os
  testes do pacote rodam no `swift test`/`xcodebuild test`; não há app de exemplo para depurar no simulador).
- CONFLICTS: nenhum.

## Riscos e cuidados

- **MetricKit no macOS fora da App Store**: a API existe no macOS 12+, mas a entrega de diagnóstico para um app
  Developer ID ainda não foi verificada aqui. A fase 3 só remove o Sentry depois da validação manual. Se o crash
  nativo não chegar, as opções (para o dono decidir): manter o `sentry-cocoa` apontando para o Sentinel (o
  servidor já entende o envelope do Sentry, a confirmar com um teste), ou aceitar só NSException por enquanto.
- **Perda em relação ao Sentry**: o crash nativo chega na abertura seguinte e sem breadcrumbs da sessão que caiu;
  sem simbolização até a fase 4 do Sentinel Lab.
- **Bot check do Umami**: o UA do UmamiKit precisa passar no `isbot`; o `LiveServerTests` cobre isso.
- **Limite de coleta**: 300 eventos/min por IP; o lote do UmamiKit é pequeno e o app manda poucos eventos.
- **Sessões do Umami**: com `id` fixo por instalação, o Umami junta as visitas da mesma instalação; sem `id`, cada
  troca de rede viraria uma pessoa nova.
- **API 0.x**: o UmamiKit e o SentinelKit podem quebrar a API até a 1.0; o CleanerXcode fixa a versão exata.
- **Dados antigos**: o histórico do Himetrica e do Sentry não migra.

## Fora do escopo

Funis, metas, retenção, replays, `identify` com dados da pessoa, modificadores SwiftUI de rastreamento
automático, rastrear telas no CleanerXcode além da visita da abertura, o Umami Errors, simbolização no Sentinel
(fase 4 do Sentinel Lab, no repositório dele) e migração de dados históricos.
