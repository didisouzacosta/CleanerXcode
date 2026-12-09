//
//  AppContainer.swift
//  CleanerXcode
//
//  Created by Adriano Costa on 31/10/26.
//

import Foundation

struct AppServices {

    // MARK: - Public Properties

    let analytics: any Analytics
    let errorReporter: any ErrorReporting
    let userDefaults: UserDefaults
    let configuration: AppConfiguration

}

enum AppContainer {

    // MARK: - Public Properties

    static let testHostSuiteName = "didisouzacosta.CleanerXcode.test-host"
    /// The demo's own preferences (C36), emptied at every start so each recording looks the same.
    static let demoSuiteName = "com.didisouzacosta.CleanerXcode.demo"
    /// The app's bundle id, when the build does not say.
    static let defaultBundleIdentifier = "com.didisouzacosta.CleanerXcode"
    /// The user's choices copied from the 0.7 bundle id (C33, D3). "Launch at login" has its own
    /// rule inside `PreferencesDomainMigrator`; window state and the schema version stay behind.
    static let legacyDomainKeys: [String] = CleanupCategoryID.allCases.map(\.rawValue) + [
        PreferencesMigrator.showSizeInMenuBarKey,
        PreferencesMigrator.showMenuBarExtraKey,
        SettingsViewModel.minimumAgeKey,
        SettingsViewModel.usageStatisticsKey,
        HimetricaAnalytics.visitorIDKey,
    ]

    // MARK: - Public Methods

    static func makeServices(
        environment: AppEnvironment,
        configuration: AppConfiguration,
        userDefaults: UserDefaults = .standard,
        makeHimetrica: @MainActor (_ apiKey: String, _ isEnabled: @escaping () -> Bool)
            -> any Analytics = HimetricaAnalytics.live,
        makeErrorReporter: @MainActor (ErrorReportingConfiguration)
            -> any ErrorReporting = { SentinelErrorReporter(configuration: $0) },
        launchArguments: [String] = ProcessInfo.processInfo.arguments
    ) -> AppServices {
        // Tests, previews and the demo never touch the system nor start a third-party SDK.
        if environment.isInert {
            return AppServices(
                analytics: NullAnalytics(),
                errorReporter: NullErrorReporter(),
                userDefaults: inertUserDefaults(isDemo: environment.isDemo),
                configuration: configuration
            )
        }

        let errorReporter = errorReporter(
            environment: environment,
            configuration: configuration,
            factory: makeErrorReporter
        )
        errorReporter.start()

        #if DEBUG
            if
                configuration.sentinelDSN != nil,
                let crashTest = SentinelCrashTest(arguments: launchArguments)
            {
                crashTest.schedule()
            }
        #endif

        // Read on every event, so the Settings switch applies at once.
        let store = UserDefaultsPreferencesStore(defaults: userDefaults)
        let analytics: any Analytics = if !environment.isDebug, let apiKey = configuration.himetricaAPIKey {
            makeHimetrica(apiKey) { store.bool(for: SettingsViewModel.usageStatisticsKey) ?? true }
        } else {
            NullAnalytics()
        }

        return AppServices(
            analytics: analytics,
            errorReporter: errorReporter,
            userDefaults: userDefaults,
            configuration: configuration
        )
    }

    /// The main window's state. The test host and previews get inert services over folders that
    /// do not exist, so the window opens and measures without reading this Mac or running `simctl`;
    /// the demo gets mocked sizes over the same folders (C36). `legacyPreferences` reads the 0.7
    /// domain; tests pass their own reader.
    static func makeCleanerViewModel(
        environment: AppEnvironment,
        services: AppServices,
        loginItem: any LoginItemManaging = MainAppLoginItem(),
        legacyPreferences: () -> [String: Any]? = {
            PreferencesDomainMigrator.persistentDomain(named: PreferencesDomainMigrator.legacyDomain)
        }
    ) -> CleanerViewModel {
        let store = UserDefaultsPreferencesStore(defaults: services.userDefaults)
        let appBundleIdentifier = services.configuration.bundleIdentifier ?? ""

        #if DEBUG
            if environment.isDemo {
                return makeDemoCleanerViewModel(services: services)
            }
        #endif

        if environment.isInert {
            return CleanerViewModel(
                catalog: CleanupCatalog(locations: .inert),
                measurer: CategorySizeMeasurer(scanner: InertDiskUsageScanner()),
                simulators: InertSimulatorManager(),
                executor: InertCleanupExecutor(),
                preferences: store,
                runningApplications: InertRunningApplications(),
                analytics: services.analytics,
                errorReporter: services.errorReporter,
                appBundleIdentifier: appBundleIdentifier,
                minimumTemporaryAgeInDays: SettingsViewModel.storedMinimumAge(in: store)
            )
        }

        let locations = CleanupLocations.current()
        let catalog = CleanupCatalog(locations: locations)

        migratePreferences(
            services: services,
            categories: catalog.categories,
            loginItem: loginItem,
            legacyPreferences: legacyPreferences
        )

        let scanner = FileSystemSizeScanner()
        let simulators = SimctlSimulatorService(scanner: scanner)
        let runningApplications = WorkspaceRunningApplications()
        let executor = CleanupExecutor(
            locations: locations,
            remover: FileSystemRemover(policy: catalog.makeSafePathPolicy(), locations: locations),
            simulators: simulators,
            scanner: scanner,
            runningApplications: runningApplications,
            appBundleIdentifier: appBundleIdentifier
        )

        return CleanerViewModel(
            catalog: catalog,
            measurer: CategorySizeMeasurer(scanner: scanner),
            simulators: simulators,
            executor: executor,
            preferences: store,
            runningApplications: runningApplications,
            analytics: services.analytics,
            errorReporter: services.errorReporter,
            appBundleIdentifier: appBundleIdentifier,
            minimumTemporaryAgeInDays: SettingsViewModel.storedMinimumAge(in: store)
        )
    }

    /// Settings. The test host, previews and the demo never register a login item.
    static func makeSettingsViewModel(
        environment: AppEnvironment,
        services: AppServices,
        onMinimumAgeChanged: @escaping (Int) -> Void = { _ in }
    ) -> SettingsViewModel {
        let loginItem: any LoginItemManaging = environment.isInert
            ? InertLoginItem()
            : MainAppLoginItem()

        return SettingsViewModel(
            store: UserDefaultsPreferencesStore(defaults: services.userDefaults),
            loginItem: loginItem,
            analytics: services.analytics,
            onMinimumAgeChanged: onMinimumAgeChanged
        )
    }

    /// The updates (C42). The test host, previews and the demo never reach the network. Sparkle
    /// only runs in a Release build with its feed and key: a Debug build shares the bundle id and
    /// would be replaced by the published Release. Every other build keeps `version.json`.
    static func makeUpdateViewModel(environment: AppEnvironment, services: AppServices) -> UpdateViewModel {
        let configuration = services.configuration
        let updater: any SoftwareUpdating = if environment.isInert {
            InertSoftwareUpdater()
        } else if !environment.isDebug, configuration.isSparkleConfigured {
            SparkleSoftwareUpdater(errorReporter: services.errorReporter)
        } else {
            VersionFileUpdater(
                currentVersion: configuration.version ?? "",
                currentBuild: configuration.build ?? "",
                checker: RemoteVersionChecker(url: configuration.versionFileURL)
            )
        }

        return UpdateViewModel(updater: updater, analytics: services.analytics, errorReporter: services.errorReporter)
    }

    /// The Simulators section. The test host, previews and the demo never run `simctl` nor
    /// `xcodebuild`, nor read Apple's catalog of runtimes (C35); the demo lists fixtures (C36).
    static func makeSimulatorsViewModel(
        environment: AppEnvironment,
        services: AppServices,
        onDeleted: @escaping () async -> Void = {}
    ) -> SimulatorsViewModel {
        #if DEBUG
            if environment.isDemo {
                return makeDemoSimulatorsViewModel()
            }
        #endif

        let isInert = environment.isInert
        let simulators: any SimulatorManaging = isInert ? InertSimulatorManager() : SimctlSimulatorService()
        let downloader: any RuntimeDownloading = isInert ? InertRuntimeDownloader() : XcodebuildRuntimeDownloader()
        let versionSource: any RuntimeVersionProviding = if isInert {
            InertRuntimeVersionSource()
        } else {
            RuntimeVersionSource(
                sdks: XcodebuildSimulatorSDKReader(),
                fetcher: AppleRuntimeCatalogClient(),
                cache: FileRuntimeCatalogCache(
                    directory: runtimeCatalogCacheDirectory(bundleIdentifier: services.configuration.bundleIdentifier)
                ),
                now: { .now }
            )
        }

        return SimulatorsViewModel(
            simulators: simulators,
            downloader: downloader,
            versionSource: versionSource,
            analytics: services.analytics,
            onDeleted: onDeleted
        )
    }

    /// `~/Library/Caches/<bundle id>`, where the catalog of runtimes is kept (C35, R7).
    static func runtimeCatalogCacheDirectory(bundleIdentifier: String?) -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL.homeDirectory.appending(path: "Library/Caches", directoryHint: .isDirectory)

        return caches.appending(path: bundleIdentifier ?? defaultBundleIdentifier, directoryHint: .isDirectory)
    }

    /// The menu bar icon's background measurement (C40) and its live measurement over FSEvents
    /// (C40 · tempo real). Nothing measures nor watches in the test host, in previews or in the
    /// demo; the app starts the scheduler it gets, and nothing is watched before that.
    static func makeBackgroundMeasurementScheduler(
        environment: AppEnvironment,
        measuring: any BackgroundMeasuring & LiveMeasuring,
        isEnabled: @escaping () -> Bool,
        isBusy: @escaping () -> Bool
    ) -> BackgroundMeasurementScheduler? {
        guard !environment.isInert else { return nil }

        let live = LiveMeasurementScheduler(measuring: measuring, watcher: FSEventsChangeWatcher(), isBusy: isBusy)

        return BackgroundMeasurementScheduler(measuring: measuring, isEnabled: isEnabled, isBusy: isBusy, live: live)
    }

    // MARK: - Private Methods

    /// The test host and previews share one suite; the demo empties its own at every start.
    private static func inertUserDefaults(isDemo: Bool) -> UserDefaults {
        let suiteName = isDemo ? demoSuiteName : testHostSuiteName

        guard let defaults = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Could not create the \(suiteName) UserDefaults suite.")
        }

        if isDemo {
            defaults.removePersistentDomain(forName: suiteName)
        }

        return defaults
    }

    /// Before the view model, Settings, analytics or the app delegate read the domain: first the
    /// 0.7 domain is copied (C33), then v1 → v2. The outcome goes to Sentinel without the keys.
    private static func migratePreferences(
        services: AppServices,
        categories: [CleanupCategory],
        loginItem: any LoginItemManaging,
        legacyPreferences: () -> [String: Any]?
    ) {
        // Built with the old id, the app would read and mark its own domain.
        if services.configuration.bundleIdentifier != PreferencesDomainMigrator.legacyDomain {
            PreferencesDomainMigrator(keys: legacyDomainKeys).migrate(
                into: services.userDefaults,
                legacy: legacyPreferences
            )
        }

        let store = UserDefaultsPreferencesStore(defaults: services.userDefaults)
        let outcome = PreferencesMigrator(categories: categories).migrate(store, loginItem: loginItem)

        if outcome.restoredCorruptedValueCount > 0 {
            services.errorReporter.breadcrumb(.preferencesRestored)
        }

        if outcome.loginItemFailure != nil {
            services.errorReporter.breadcrumb(.loginItemMigrationFailed)
        }
    }

    /// Sentinel runs only in Debug, whenever a DSN is configured. 1.1.2 hotfix: 1.1.1 froze on
    /// "Clean" with SentinelKit 0.2.0 started (suspected cause), so Release keeps `NullErrorReporter`
    /// even with a DSN until the SDK is fixed in `sentinel-ios`.
    private static func errorReporter(
        environment: AppEnvironment,
        configuration: AppConfiguration,
        factory: @MainActor (ErrorReportingConfiguration) -> any ErrorReporting
    ) -> any ErrorReporting {
        guard environment.isDebug, let dsn = configuration.sentinelDSN else { return NullErrorReporter() }

        return factory(
            ErrorReportingConfiguration(
                dsn: dsn,
                bundleIdentifier: configuration.bundleIdentifier,
                version: configuration.version,
                build: configuration.build,
                isDebug: environment.isDebug
            )
        )
    }

}
