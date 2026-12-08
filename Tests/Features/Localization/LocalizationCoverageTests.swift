//
//  LocalizationCoverageTests.swift
//  CleanerXcodeTests
//
//  Created by Adriano Costa on 08/12/26.
//

import Foundation
import Testing

/// Every text of the app exists in each translation, keeps the values the code fills in, and reaches
/// the app bundle (C49). A key added in English without its translations, or left in English, fails here.
struct LocalizationCoverageTests {

    // MARK: - Private Properties

    nonisolated private static let translations = ["pt-BR", "zh-Hans"]

    /// Texts that read the same in every language: names the app keeps in English and formats with no words.
    private static let keptInEnglish: Set<String> = [
        "%@", "%@ (Xcode)", "%@ · %@ · %@", "%lld · %@ (%@)", "—", "Archives", "CleanerXcode", "DerivedData",
        "Device Support", "Products", "Provisioning Profiles", "Xcode",
    ]

    /// English words a translation uses as they are.
    private static let borrowedWords: [String: Set<String>] = ["pt-BR": ["Links", "OK", "Runtimes"]]

    // MARK: - Public Methods

    @Test(arguments: translations)
    func everyKeyIsTranslated(language: String) throws {
        let catalog = try StringCatalog.load()

        #expect(catalog.sourceLanguage == "en")
        #expect(!catalog.strings.isEmpty)

        for (key, entry) in catalog.strings {
            let localization = entry.localizations?[language]

            #expect(localization != nil, "\(language) is missing \"\(key)\"")

            guard let localization else { continue }

            let states = stringUnits(of: localization).map(\.state)

            #expect(!states.isEmpty, "\(language) has no text for \"\(key)\"")
            #expect(states.allSatisfy { $0 == "translated" }, "\(language) \"\(key)\" is not translated")

            if localization.stringUnit?.value == key {
                #expect(isKeptInEnglish(key, in: language), "\(language) \"\(key)\" is still in English")
            }
        }
    }

    /// The translation fills in the same values as the English key: same count and types, in any
    /// order when written as `%2$lld`. A plural form other than `other` may leave the number out
    /// ("no simulators").
    @Test(arguments: translations)
    func everyTranslationKeepsTheFormatSpecifiers(language: String) throws {
        let catalog = try StringCatalog.load()

        for (key, entry) in catalog.strings {
            guard let localization = entry.localizations?[language] else { continue }

            let expected = sortedTypes(of: StringCatalog.specifiers(in: key))

            if let plural = localization.variations?.plural {
                for (form, variation) in plural {
                    let found = StringCatalog.specifiers(in: variation.stringUnit.value)

                    if form == "other" {
                        #expect(sortedTypes(of: found) == expected, "\(language) \"\(key)\" other")
                    } else {
                        #expect(isSubset(found, of: expected), "\(language) \"\(key)\" \(form)")
                    }

                    #expect(positionsAreConsistent(found), "\(language) \"\(key)\" \(form)")
                }
            } else if let value = localization.stringUnit?.value {
                let found = StringCatalog.specifiers(in: expandingSubstitutions(of: localization, in: value))

                #expect(sortedTypes(of: found) == expected, "\(language) \"\(key)\"")
                #expect(positionsAreConsistent(found), "\(language) \"\(key)\"")
            }
        }
    }

    /// A count that reads "no simulators" in English keeps its own wording for 0 in each translation,
    /// and every plural has the `other` form, the only one Chinese uses.
    @Test(arguments: translations)
    func pluralsKeepTheirZeroAndOtherForms(language: String) throws {
        let catalog = try StringCatalog.load()

        for (key, entry) in catalog.strings {
            let plural = entry.localizations?[language]?.variations?.plural

            if let plural {
                #expect(plural["other"] != nil, "\(language) \"\(key)\" has no other form")
            }

            if entry.localizations?["en"]?.variations?.plural?["zero"] != nil {
                #expect(plural?["zero"] != nil, "\(language) \"\(key)\" has no zero form")
            }
        }
    }

    /// The compiled bundle has the translation, and a plain text resolves to the catalog's value.
    @Test(arguments: translations)
    func theBundleCarriesTheTranslation(language: String) throws {
        let catalog = try StringCatalog.load()
        let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))

        for (key, entry) in catalog.strings {
            guard
                let localization = entry.localizations?[language],
                localization.variations == nil,
                localization.substitutions == nil,
                let value = localization.stringUnit?.value
            else { continue }

            #expect(bundle.localizedString(forKey: key, value: nil, table: nil) == value, "\(language) \"\(key)\"")
        }
    }

    // MARK: - Private Methods

    private func isKeptInEnglish(_ key: String, in language: String) -> Bool {
        Self.keptInEnglish.contains(key) || Self.borrowedWords[language, default: []].contains(key)
    }

    private func stringUnits(of localization: StringCatalog.Localization) -> [StringCatalog.StringUnit] {
        let plural = localization.variations?.plural?.values.map(\.stringUnit) ?? []
        let substitutions = localization.substitutions?.values
            .flatMap { $0.variations.plural?.values.map(\.stringUnit) ?? [] } ?? []

        return [localization.stringUnit].compactMap(\.self) + plural + substitutions
    }

    /// `%1$lld de %#@total@` counts as two numbers, because the substitution stands for an argument
    /// the text does not show yet. `%1$lld … %#@verb@` stays one: the verb only agrees with it.
    private func expandingSubstitutions(
        of localization: StringCatalog.Localization,
        in value: String
    ) -> String {
        let shown = Set(StringCatalog.specifiers(in: value).compactMap(\.position))

        var expanded = value

        for (name, substitution) in localization.substitutions ?? [:] {
            let specifier = shown.contains(substitution.argNum)
                ? ""
                : "%\(substitution.argNum)$\(substitution.formatSpecifier)"

            expanded = expanded.replacingOccurrences(of: "%#@\(name)@", with: specifier)
        }

        return expanded
    }

    private func sortedTypes(of specifiers: [StringCatalog.Specifier]) -> [String] {
        specifiers.map(\.type).sorted()
    }

    private func isSubset(_ found: [StringCatalog.Specifier], of expected: [String]) -> Bool {
        var remaining = expected

        for type in found.map(\.type) {
            guard let index = remaining.firstIndex(of: type) else { return false }

            remaining.remove(at: index)
        }

        return true
    }

    /// A format string either numbers all its values or none of them.
    private func positionsAreConsistent(_ specifiers: [StringCatalog.Specifier]) -> Bool {
        let positioned = specifiers.filter { $0.position != nil }.count

        return positioned == 0 || positioned == specifiers.count
    }

}
