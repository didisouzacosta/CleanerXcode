//
//  DiagnosticsSanitizerTests.swift
//  CleanerXcodeTests
//
//  Created by Adriano Costa on 31/10/26.
//

import SentinelKit
import Testing
@testable import CleanerXcode

struct DiagnosticsSanitizerTests {

    // MARK: - Public Methods

    @Test
    func homeFolderBecomesTilde() {
        let text = "Failed at /Users/adriano/Library/Developer/Xcode/DerivedData/App-abc"

        #expect(DiagnosticsSanitizer.sanitize(text: text) == "Failed at ~/Library/Developer/Xcode/DerivedData/App-abc")
    }

    @Test
    func homeFolderOnTheDataVolumeAndBareHomeBecomeTilde() {
        #expect(DiagnosticsSanitizer.sanitize(text: "/System/Volumes/Data/Users/adriano/x") == "~/x")
        #expect(DiagnosticsSanitizer.sanitize(text: "home is /Users/adriano") == "home is ~")
        #expect(DiagnosticsSanitizer.sanitize(text: "file:///Users/adriano/a.txt") == "file://~/a.txt")
    }

    @Test
    func sharedUsersFolderIsKept() {
        #expect(DiagnosticsSanitizer.sanitize(text: "/Users/Shared/cache") == "/Users/Shared/cache")
    }

    @Test
    func temporaryPathsBecomeAPlaceholder() {
        let privateTemp = "rm /private/var/folders/ab/cd123/T/claude-501/chat.json failed"
        let temp = "open '/var/folders/ab/cd123/C/com.app/x' denied"

        #expect(DiagnosticsSanitizer.sanitize(text: privateTemp) == "rm <tmp> failed")
        #expect(DiagnosticsSanitizer.sanitize(text: temp) == "open '<tmp>' denied")
    }

    @Test
    func longTextIsTruncated() {
        let text = String(repeating: "a", count: DiagnosticsSanitizer.maxTextLength + 50)

        #expect(DiagnosticsSanitizer.sanitize(text: text).count == DiagnosticsSanitizer.maxTextLength)
    }

    @Test
    func homeFolderMatchIgnoresCase() {
        #expect(DiagnosticsSanitizer.sanitize(text: "/users/adriano/x") == "~/x")
    }

    @Test
    func eventLosesPathsInEveryText() throws {
        var event = Event(level: .error, message: "Cannot remove /Users/adriano/Library/Caches/x")
        event.extra = ["path": "/private/var/folders/ab/cd/T/file", "failed_count": "3"]
        event.tags = ["folder": "/Users/adriano/Developer", "result": "failure"]
        event.breadcrumbs = [Breadcrumb(category: "cleanup", message: "Opened /Users/adriano/Desktop", level: .info)]
        event.fingerprint = ["{{ default }}", "/Users/adriano/Projects"]

        let frame = StackFrame(
            function: "closure in /Users/adriano/Projects/CleanerXcode/CleanerStore.swift",
            filename: "/Users/adriano/Projects/CleanerXcode/CleanerStore.swift",
            lineNumber: 42,
            package: "/Users/adriano/Applications/CleanerXcode.app/Contents/MacOS/CleanerXcode",
            instructionAddress: "0x0000000100001234"
        )
        event.exceptions = [
            ExceptionValue(
                type: "CleanupError",
                value: "No permission: /Users/adriano/Library/x",
                mechanism: Mechanism(type: "nsexception", handled: false),
                frames: [frame]
            ),
        ]

        let sanitized = try #require(DiagnosticsSanitizer.sanitize(event))
        let exception = try #require(sanitized.exceptions?.first)
        let sanitizedFrame = try #require(exception.frames?.first)

        #expect(sanitized.message == "Cannot remove ~/Library/Caches/x")
        #expect(sanitized.extra == ["path": "<tmp>", "failed_count": "3"])
        #expect(sanitized.tags == ["folder": "~/Developer", "result": "failure"])
        #expect(sanitized.breadcrumbs?.first?.message == "Opened ~/Desktop")
        #expect(sanitized.breadcrumbs?.first?.category == "cleanup")
        #expect(sanitized.fingerprint == ["{{ default }}", "~/Projects"])
        #expect(exception.type == "CleanupError")
        #expect(exception.value == "No permission: ~/Library/x")
        #expect(exception.mechanism == Mechanism(type: "nsexception", handled: false))
        #expect(sanitizedFrame.function == "closure in ~/Projects/CleanerXcode/CleanerStore.swift")
        #expect(sanitizedFrame.filename == "~/Projects/CleanerXcode/CleanerStore.swift")
        #expect(sanitizedFrame.package == "~/Applications/CleanerXcode.app/Contents/MacOS/CleanerXcode")
        #expect(sanitizedFrame.lineNumber == 42)
        #expect(sanitizedFrame.instructionAddress == "0x0000000100001234")
    }

    /// Release, environment and level are never paths: they reach the server as they are.
    @Test
    func eventKeepsItsReleaseDetails() throws {
        var event = Event(level: .warning, message: "cleanup_partial_failure")
        event.release = "com.didisouzacosta.CleanerXcode@1.1.0+267"
        event.environment = "production"
        event.dist = "267"

        let sanitized = try #require(DiagnosticsSanitizer.sanitize(event))

        #expect(sanitized.level == .warning)
        #expect(sanitized.release == "com.didisouzacosta.CleanerXcode@1.1.0+267")
        #expect(sanitized.environment == "production")
        #expect(sanitized.dist == "267")
    }

    @Test
    func eventWithoutTextsStaysEmpty() throws {
        let sanitized = try #require(DiagnosticsSanitizer.sanitize(Event(level: .fatal)))

        #expect(sanitized.message == nil)
        #expect(sanitized.tags == nil)
        #expect(sanitized.extra == nil)
        #expect(sanitized.breadcrumbs == nil)
        #expect(sanitized.exceptions == nil)
    }

}
