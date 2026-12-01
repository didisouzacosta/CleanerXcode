//
//  AppBundleResourcesTests.swift
//  CleanerXcodeTests
//
//  Created by Adriano Costa on 01/12/26.
//

import Foundation
import Testing

/// The app bundle carries only what the code uses (C46). The repository's README, release notes,
/// marketing images and `version.json` stay in the repository: the README and the site point at
/// them by path, and the app reads `version.json` from GitHub, never from its own bundle.
struct AppBundleResourcesTests {

    // MARK: - Public Methods

    /// The test host is the app, so `Bundle.main` holds the icon built from the asset catalog.
    @Test
    func theMainBundleIsTheApp() {
        #expect(Bundle.main.bundleURL.pathExtension == "app")
        #expect(Bundle.main.url(forResource: "AppIcon", withExtension: "icns") != nil)
    }

    @Test(arguments: [
        "app-icon.png",
        "preview.gif",
        "download-button.png",
        "version.json",
        "README.md",
        "RELEASE_NOTES.md",
    ])
    func leavesTheRepositoryFileOut(fileName: String) {
        #expect(Bundle.main.url(forResource: fileName, withExtension: nil) == nil)
    }

}
