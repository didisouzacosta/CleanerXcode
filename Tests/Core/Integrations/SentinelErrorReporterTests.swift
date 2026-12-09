//
//  SentinelErrorReporterTests.swift
//  CleanerXcodeTests
//
//  Created by Adriano Costa on 31/10/26.
//

import SentinelKit
import Testing
@testable import CleanerXcode

/// The real SDK is never started from the tests: a spy stands in for `Sentinel`.
struct SentinelErrorReporterTests {

    // MARK: - Private Properties

    private let configuration = ErrorReportingConfiguration(
        dsn: "https://key@sentinel.example.com/7",
        bundleIdentifier: "com.didisouzacosta.CleanerXcode",
        version: "1.1.0",
        build: "267",
        isDebug: false
    )

    // MARK: - Public Methods

    @Test
    func optionsCarryTheConfiguration() {
        let options = SentinelErrorReporter.makeOptions(for: configuration)

        #expect(options.environment == "production")
        #expect(options.release == "com.didisouzacosta.CleanerXcode@1.1.0+267")
        #expect(options.dist == "267")
    }

    /// D4: crashes are always sent when there is a DSN; the usage statistics switch only covers events.
    @Test
    func optionsDoNotWaitForConsent() {
        let options = SentinelErrorReporter.makeOptions(for: configuration)

        #expect(options.consent == .notRequired)
    }

    @Test
    func optionsRouteEventsThroughTheSanitizer() throws {
        let options = SentinelErrorReporter.makeOptions(for: configuration)
        let beforeSend = try #require(options.beforeSend)

        let event = Event(level: .error, message: "Cannot read /Users/adriano/Library/x")

        #expect(beforeSend(event)?.message == "Cannot read ~/Library/x")
    }

    @Test
    func startHandsTheDSNAndTheOptionsToTheSDK() throws {
        let client = SentinelSDKClientSpy()
        let reporter = SentinelErrorReporter(configuration: configuration, client: client)

        reporter.start()

        let start = try #require(client.starts.first)

        #expect(client.starts.count == 1)
        #expect(start.dsn == "https://key@sentinel.example.com/7")
        #expect(start.options.environment == "production")
        #expect(start.options.release == "com.didisouzacosta.CleanerXcode@1.1.0+267")
        #expect(start.options.consent == .notRequired)
        #expect(start.options.beforeSend != nil)
    }

    @Test
    func failureIsSentAsAWarningWithItsTagsAndExtras() throws {
        let client = SentinelSDKClientSpy()
        let reporter = SentinelErrorReporter(configuration: configuration, client: client)
        let failure = ReportableFailure.cleanupFailed(
            failedCategories: ["derivedData", "archives"],
            errorKinds: [.permission, .permission],
            totalCategories: 15
        )

        reporter.capture(failure)

        let message = try #require(client.messages.first)

        #expect(client.messages.count == 1)
        #expect(message.message == "cleanup_partial_failure")
        #expect(message.level == .warning)
        #expect(message.tags == ["result": "partial_failure", "error_kinds": "permission"])
        #expect(message.extras == [
            "failed_categories": "derivedData, archives",
            "failed_count": "2",
            "total_count": "15",
        ])
    }

    @Test
    func stageBecomesACleanupBreadcrumb() throws {
        let client = SentinelSDKClientSpy()
        let reporter = SentinelErrorReporter(configuration: configuration, client: client)

        reporter.breadcrumb(.cleanupStarted)
        reporter.breadcrumb(.updateCheckFailed)

        #expect(client.breadcrumbs == [
            SentinelSDKClientSpy.BreadcrumbCall(category: "cleanup", message: "cleanup_started", level: .info),
            SentinelSDKClientSpy.BreadcrumbCall(category: "cleanup", message: "update_check_failed", level: .info),
        ])
    }

}

private final class SentinelSDKClientSpy: SentinelSDKClient {

    // MARK: - Public Properties

    private(set) var starts: [StartCall] = []
    private(set) var messages: [MessageCall] = []
    private(set) var breadcrumbs: [BreadcrumbCall] = []

    // MARK: - Public Methods

    func start(dsn: String, options: Options) {
        starts.append(StartCall(dsn: dsn, options: options))
    }

    func capture(message: String, level: Level, tags: [String: String], extras: [String: String]) {
        messages.append(MessageCall(message: message, level: level, tags: tags, extras: extras))
    }

    func addBreadcrumb(category: String?, message: String, level: Level) {
        breadcrumbs.append(BreadcrumbCall(category: category, message: message, level: level))
    }

    // MARK: - Nested Types

    struct StartCall {
        let dsn: String
        let options: Options
    }

    struct MessageCall: Equatable {
        let message: String
        let level: Level
        let tags: [String: String]
        let extras: [String: String]
    }

    struct BreadcrumbCall: Equatable {
        let category: String?
        let message: String
        let level: Level
    }

}
