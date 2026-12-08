//
//  StringCatalog.swift
//  CleanerXcodeTests
//
//  Created by Adriano Costa on 08/12/26.
//

import Foundation

/// The app's `Localizable.xcstrings`, read from the repository (C49). The compiled bundle only keeps
/// the English entries that differ from their key, so the catalog is the one place that lists every
/// key the app shows.
struct StringCatalog: Decodable {

    // MARK: - Public Properties

    let sourceLanguage: String
    let strings: [String: Entry]

    // MARK: - Public Methods

    /// `#filePath` is this file (`Tests/Support`), not the caller's: a default argument would
    /// resolve at the call site.
    static func load() throws -> StringCatalog {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .appending(path: "../../CleanerXcode/Resources/Localizable.xcstrings")
            .standardized
        let data = try Data(contentsOf: url)

        return try JSONDecoder().decode(StringCatalog.self, from: data)
    }

    /// The format specifiers of `text`, in order. `%#@name@` (a plural substitution) and `%%` are
    /// not counted.
    static func specifiers(in text: String) -> [Specifier] {
        text.matches(of: /%(?:(\d+)\$)?(lld|ld|d|@|f)/).map { match in
            Specifier(position: match.output.1.flatMap { Int($0) }, type: String(match.output.2))
        }
    }

    // MARK: - Nested Types

    struct Entry: Decodable {
        let localizations: [String: Localization]?
    }

    struct Localization: Decodable {
        let stringUnit: StringUnit?
        let variations: Variations?
        let substitutions: [String: Substitution]?
    }

    struct StringUnit: Decodable {
        let state: String
        let value: String
    }

    struct Variations: Decodable {
        let plural: [String: PluralForm]?
    }

    struct PluralForm: Decodable {
        let stringUnit: StringUnit
    }

    struct Substitution: Decodable {
        let argNum: Int
        let formatSpecifier: String
        let variations: Variations
    }

    /// One `%…` in a format string: its type (`@`, `lld`…) and, when written as `%2$lld`, its
    /// position.
    struct Specifier: Equatable {
        let position: Int?
        let type: String
    }

}
