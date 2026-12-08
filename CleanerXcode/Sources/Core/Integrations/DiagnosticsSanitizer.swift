//
//  DiagnosticsSanitizer.swift
//  CleanerXcode
//
//  Created by Adriano Costa on 31/10/26.
//

import SentinelKit

/// Scrubs texts before they leave the Mac: Sentinel events and the error output `ProcessRunner` keeps.
/// SentinelKit calls `sanitize(_:)` on its own threads, and synchronously on the crashing thread for an
/// uncaught `NSException`, so everything here is `nonisolated`, keeps no state and never locks.
nonisolated enum DiagnosticsSanitizer {

    // MARK: - Public Properties

    static let maxTextLength = 1024

    // MARK: - Public Methods

    /// SentinelKit collects no user, host name or hardware hash, and keeps the binary images to itself,
    /// so only the texts an event carries need cleaning.
    static func sanitize(_ event: Event) -> Event? {
        var event = event

        event.message = event.message.map { sanitize(text: $0) }
        event.tags = event.tags?.mapValues { sanitize(text: $0) }
        event.extra = event.extra?.mapValues { sanitize(text: $0) }
        event.fingerprint = event.fingerprint?.map { sanitize(text: $0) }
        event.breadcrumbs = event.breadcrumbs?.map(sanitize(breadcrumb:))
        event.exceptions = event.exceptions?.map(sanitize(exception:))

        return event
    }

    /// Temporary paths (where tools like AI agents write) are dropped entirely; the home folder
    /// becomes `~` so the rest of the path still helps to debug.
    static func sanitize(text: String) -> String {
        let withoutTemporaryPaths = text.replacing(#/(?:/private)?/var/folders/[^\s"']*/#, with: "<tmp>")
        let withoutHome = withoutTemporaryPaths.replacing(
            #/(?i)(?:/System/Volumes/Data)?/Users/(?!Shared(?:[/\s"']|$))[^/\s"']+/#,
            with: "~"
        )

        return String(withoutHome.prefix(maxTextLength))
    }

    // MARK: - Private Methods

    private static func sanitize(breadcrumb: Breadcrumb) -> Breadcrumb {
        var breadcrumb = breadcrumb
        breadcrumb.message = breadcrumb.message.map { sanitize(text: $0) }

        return breadcrumb
    }

    private static func sanitize(exception: ExceptionValue) -> ExceptionValue {
        var exception = exception
        exception.value = exception.value.map { sanitize(text: $0) }
        exception.frames = exception.frames?.map(sanitize(frame:))

        return exception
    }

    /// `package` is the path of the binary, which sits under the home folder when the app runs from there.
    private static func sanitize(frame: StackFrame) -> StackFrame {
        var frame = frame
        frame.function = frame.function.map { sanitize(text: $0) }
        frame.filename = frame.filename.map { sanitize(text: $0) }
        frame.package = frame.package.map { sanitize(text: $0) }

        return frame
    }

}
