//
//  SentinelErrorReporter.swift
//  CleanerXcode
//
//  Created by Adriano Costa on 08/12/26.
//

import SentinelKit

/// Sends crashes and aggregated cleanup failures to Sentinel (C43). Only `AppContainer` creates it,
/// never for tests, previews or the demo, and only when a DSN is configured.
final class SentinelErrorReporter: ErrorReporting {

    // MARK: - Private Properties

    private let configuration: ErrorReportingConfiguration
    private let client: any SentinelSDKClient

    // MARK: - Initializers

    init(configuration: ErrorReportingConfiguration, client: any SentinelSDKClient = LiveSentinelSDKClient()) {
        self.configuration = configuration
        self.client = client
    }

    // MARK: - Public Static Methods

    static func makeOptions(for configuration: ErrorReportingConfiguration) -> Options {
        var options = Options()

        options.environment = configuration.environment
        options.release = configuration.releaseName
        options.dist = configuration.dist

        // D4: crashes go whenever there is a DSN; the usage statistics switch only covers events.
        options.consent = .notRequired

        // A static nonisolated function, not a closure formed here: SentinelKit calls it off the main thread.
        options.beforeSend = DiagnosticsSanitizer.sanitize(_:)

        return options
    }

    // MARK: - Private Static Methods

    private static func level(for level: ReportableFailure.Level) -> Level {
        switch level {
        case .warning: .warning
        }
    }

    // MARK: - Public Methods

    func start() {
        client.start(dsn: configuration.dsn, options: Self.makeOptions(for: configuration))
    }

    /// The counts travel as extras: Sentinel extras are texts.
    func capture(_ failure: ReportableFailure) {
        let counts = failure.counts.mapValues(String.init)
        let extras = failure.extras.merging(counts) { extra, _ in extra }

        client.capture(
            message: failure.message,
            level: Self.level(for: failure.level),
            tags: failure.tags,
            extras: extras
        )
    }

    func breadcrumb(_ stage: ReportingStage) {
        client.addBreadcrumb(category: "cleanup", message: stage.rawValue, level: .info)
    }

}

/// The part of SentinelKit's static API the app uses, so the tests can stand in for it.
protocol SentinelSDKClient {
    func start(dsn: String, options: Options)
    func capture(message: String, level: Level, tags: [String: String], extras: [String: String])
    func addBreadcrumb(category: String?, message: String, level: Level)
}

struct LiveSentinelSDKClient: SentinelSDKClient {

    // MARK: - Public Methods

    func start(dsn: String, options: Options) {
        Sentinel.start(dsn: dsn) { $0 = options }
    }

    func capture(message: String, level: Level, tags: [String: String], extras: [String: String]) {
        Sentinel.capture(message: message, level: level, tags: tags, extras: extras)
    }

    func addBreadcrumb(category: String?, message: String, level: Level) {
        Sentinel.addBreadcrumb(category: category, message: message, level: level)
    }

}
