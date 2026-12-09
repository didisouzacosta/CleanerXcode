//
//  ErrorReportingConfiguration.swift
//  CleanerXcode
//
//  Created by Adriano Costa on 31/10/26.
//

nonisolated struct ErrorReportingConfiguration: Equatable, Sendable {

    // MARK: - Public Properties

    let dsn: String
    let environment: String
    let releaseName: String
    let dist: String

    // MARK: - Initializers

    /// Debug and Release builds report to separate environments of the same Sentinel project. Since the
    /// 1.1.2 hotfix only Debug starts Sentinel, so `production` comes back when Release does.
    init(dsn: String, bundleIdentifier: String?, version: String?, build: String?, isDebug: Bool) {
        let build = build ?? "unknown"

        self.dsn = dsn
        self.environment = isDebug ? "debug" : "production"
        self.releaseName = "\(bundleIdentifier ?? "com.didisouzacosta.CleanerXcode")@\(version ?? "unknown")+\(build)"
        self.dist = build
    }

}
