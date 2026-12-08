//
//  SentinelCrashTest.swift
//  CleanerXcode
//
//  Created by Adriano Costa on 08/12/26.
//

#if DEBUG
    import Foundation

    /// `-SentinelCrashTest exception|fatal` crashes a Debug build a few seconds after it opens, so the crash
    /// can be checked in Sentinel after the next launch (C43). It is not in the interface, and Release builds
    /// do not have it.
    enum SentinelCrashTest: String {

        // MARK: - Cases

        /// An uncaught `NSException` on the main thread, which SentinelKit writes down as it happens.
        case exception
        /// A Swift trap, a native crash that only MetricKit reports, on the next launch.
        case fatal

        // MARK: - Public Properties

        static let argument = "-SentinelCrashTest"
        static let delay: Duration = .seconds(3)

        // MARK: - Initializers

        init?(arguments: [String]) {
            guard
                let index = arguments.firstIndex(of: Self.argument),
                arguments.indices.contains(index + 1)
            else { return nil }

            self.init(rawValue: arguments[index + 1])
        }

        // MARK: - Public Methods

        /// Stays on the main actor: a real crash in this app happens there, inside AppKit's event loop.
        func schedule() {
            Task {
                try? await Task.sleep(for: Self.delay)
                crash()
            }
        }

        // MARK: - Private Methods

        private func crash() {
            switch self {
            case .exception:
                NSException(name: .genericException, reason: "SentinelCrashTest: exception", userInfo: nil).raise()
            case .fatal:
                fatalError("SentinelCrashTest: fatal")
            }
        }

    }
#endif
