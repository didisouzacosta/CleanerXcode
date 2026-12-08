//
//  SentinelCrashTestTests.swift
//  CleanerXcodeTests
//
//  Created by Adriano Costa on 08/12/26.
//

#if DEBUG
    import Testing
    @testable import CleanerXcode

    /// The launch argument that crashes a Debug build on purpose, to check that Sentinel receives it (C43).
    struct SentinelCrashTestTests {

        // MARK: - Public Methods

        @Test(arguments: [
            (["CleanerXcode", "-SentinelCrashTest", "exception"], SentinelCrashTest.exception),
            (["CleanerXcode", "-SentinelCrashTest", "fatal"], SentinelCrashTest.fatal),
            (["CleanerXcode", "-NSDocumentRevisionsDebugMode", "YES", "-SentinelCrashTest", "fatal"], .fatal),
        ])
        func readsTheCrashKind(arguments: [String], expected: SentinelCrashTest) {
            #expect(SentinelCrashTest(arguments: arguments) == expected)
        }

        @Test(arguments: [
            ["CleanerXcode"],
            ["CleanerXcode", "-SentinelCrashTest"],
            ["CleanerXcode", "-SentinelCrashTest", "segfault"],
            ["CleanerXcode", "SentinelCrashTest", "fatal"],
            ["CleanerXcode", "-SentinelCrashTest", "Fatal"],
        ])
        func anythingElseCrashesNothing(arguments: [String]) {
            #expect(SentinelCrashTest(arguments: arguments) == nil)
        }

    }
#endif
