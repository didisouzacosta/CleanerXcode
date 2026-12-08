//
//  AppConfigurationTests.swift
//  CleanerXcodeTests
//
//  Created by Adriano Costa on 31/10/26.
//

import Foundation
import Testing
@testable import CleanerXcode

struct AppConfigurationTests {

    // MARK: - Public Methods

    @Test
    func readsVersionFileURLFromInfoDictionary() {
        let configuration = AppConfiguration(
            infoDictionary: ["VERSION_FILE_URL": "https://example.com/version.json"]
        )

        #expect(configuration.versionFileURL == URL(string: "https://example.com/version.json"))
    }

    @Test
    func treatsEmptyVersionFileURLAsNotConfigured() {
        let configuration = AppConfiguration(infoDictionary: ["VERSION_FILE_URL": ""])

        #expect(configuration.versionFileURL == nil)
    }

    @Test
    func treatsMissingVersionFileURLAsNotConfigured() {
        let configuration = AppConfiguration(infoDictionary: [:])

        #expect(configuration.versionFileURL == nil)
    }

    @Test
    func readsTheSparkleFeedAndKey() {
        let configuration = AppConfiguration(
            infoDictionary: [
                "SUFeedURL": "https://downloads.example.com/appcast.xml",
                "SUPublicEDKey": "pfIShU4dEXqPd5ObYNfDBiQWcXozk7estwzTnF9BamQ=",
            ]
        )

        #expect(configuration.sparkleFeedURL == URL(string: "https://downloads.example.com/appcast.xml"))
        #expect(configuration.sparklePublicKey == "pfIShU4dEXqPd5ObYNfDBiQWcXozk7estwzTnF9BamQ=")
        #expect(configuration.isSparkleConfigured)
    }

    @Test(arguments: [
        ["SUFeedURL": "$(SPARKLE_FEED_URL)", "SUPublicEDKey": "key"],
        ["SUFeedURL": "https://downloads.example.com/appcast.xml", "SUPublicEDKey": ""],
        ["SUFeedURL": "https:", "SUPublicEDKey": "key"],
        ["SUFeedURL": "http://downloads.example.com/appcast.xml", "SUPublicEDKey": "key"],
        [:],
    ])
    func sparkleNeedsAnHTTPSFeedAndAKey(infoDictionary: [String: String]) {
        let configuration = AppConfiguration(infoDictionary: infoDictionary)

        #expect(configuration.isSparkleConfigured == false)
    }

    @Test
    func readsObservabilityKeysFromInfoDictionary() {
        let configuration = AppConfiguration(
            infoDictionary: [
                "HIMETRICA_API_KEY": "hm_pk_123",
                "SENTINEL_DSN": "https://key@sentinel.example.com/7",
            ]
        )

        #expect(configuration.himetricaAPIKey == "hm_pk_123")
        #expect(configuration.sentinelDSN == "https://key@sentinel.example.com/7")
    }

    @Test
    func treatsEmptyObservabilityKeysAsNotConfigured() {
        let configuration = AppConfiguration(
            infoDictionary: ["HIMETRICA_API_KEY": "", "SENTINEL_DSN": "  "]
        )

        #expect(configuration.himetricaAPIKey == nil)
        #expect(configuration.sentinelDSN == nil)
    }

    @Test
    func treatsMalformedSentinelDSNAsNotConfigured() {
        let malformed = [
            "https:",
            "https://",
            "not a dsn",
            "ftp://key@sentinel.example.com/7",
            // SentinelKit stays off without the public key or the project id, so the app must not start it.
            "https://sentinel.example.com/7",
            "https://key@sentinel.example.com",
            "https://key@sentinel.example.com/",
        ]

        for dsn in malformed {
            let configuration = AppConfiguration(infoDictionary: ["SENTINEL_DSN": dsn])

            #expect(configuration.sentinelDSN == nil, "\(dsn) should not be accepted")
        }
    }

    @Test(arguments: [
        "https://key@sentinel.example.com/7",
        "https://key@sentinel.example.com/prefix/7",
        "http://key@localhost:8787/1",
    ])
    func acceptsSentinelDSNWithAKeyAndAProjectID(dsn: String) {
        let configuration = AppConfiguration(infoDictionary: ["SENTINEL_DSN": dsn])

        #expect(configuration.sentinelDSN == dsn)
    }

    @Test
    func readsTheBundleReleaseInformation() {
        let configuration = AppConfiguration(
            infoDictionary: [
                "CFBundleIdentifier": "didisouzacosta.CleanerXcode",
                "CFBundleShortVersionString": "1.0.0",
                "CFBundleVersion": "120",
            ]
        )

        #expect(configuration.bundleIdentifier == "didisouzacosta.CleanerXcode")
        #expect(configuration.version == "1.0.0")
        #expect(configuration.build == "120")
    }

    @Test
    func treatsUnexpandedBuildSettingsAsNotConfigured() {
        let configuration = AppConfiguration(
            infoDictionary: [
                "HIMETRICA_API_KEY": "$(HIMETRICA_API_KEY)",
                "SENTINEL_DSN": "$(SENTINEL_DSN)",
                "VERSION_FILE_URL": "$(VERSION_FILE_URL)",
            ]
        )

        #expect(configuration.himetricaAPIKey == nil)
        #expect(configuration.sentinelDSN == nil)
        #expect(configuration.versionFileURL == nil)
    }

    @Test
    func infoPlistOnlyAddsTheExpectedCustomKeys() {
        let applePrefixes = ["CF", "DT", "LS", "NS", "BuildMachine"]
        let infoDictionary = Bundle.main.infoDictionary ?? [:]
        let customKeys = Set(infoDictionary.keys.filter { key in
            !applePrefixes.contains { key.hasPrefix($0) }
        })

        #expect(customKeys == [
            "HIMETRICA_API_KEY",
            "SENTINEL_DSN",
            "VERSION_FILE_URL",
            "SUAllowsAutomaticUpdates",
            "SUEnableAutomaticChecks",
            "SUEnableSystemProfiling",
            "SUFeedURL",
            "SUPublicEDKey",
        ])
    }

    /// The Updates footer promises that nothing installs without asking (C42): Sparkle must not
    /// offer silent installs.
    @Test
    func sparkleNeverInstallsWithoutAsking() {
        let infoDictionary = Bundle.main.infoDictionary ?? [:]

        #expect(infoDictionary["SUAllowsAutomaticUpdates"] as? Bool == false)
        #expect(infoDictionary["SUEnableSystemProfiling"] as? Bool == false)
    }

    /// GitHub raw paths are case-sensitive, and the published 0.7.0 reads this same lowercase
    /// path: renaming the folder would break its update check (C33).
    @Test
    func theVersionFileURLKeepsTheLowercasePublishedPath() {
        let configuration = AppConfiguration(infoDictionary: Bundle.main.infoDictionary ?? [:])

        #expect(
            configuration.versionFileURL?.absoluteString
                == "https://github.com/didisouzacosta/CleanerXcode/raw/refs/heads/main/resources/version.json"
        )
    }

}
