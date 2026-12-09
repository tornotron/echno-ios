import Foundation
import Testing
#if canImport(AppKit)
import AppKit
#endif
@testable import EchnoKit

/// Labels are title case: lowercase articles and short prepositions are allowed
/// after the first word, and tokens that are not words ("&", "/") are skipped.
private func isTitleCase(_ title: String) -> Bool {
    let lowercaseAllowed: Set<String> = ["a", "an", "the", "and", "or", "of", "in", "to", "for"]
    for (index, word) in title.split(separator: " ").enumerated() {
        guard let first = word.first, first.isLetter else { continue }
        if index > 0, lowercaseAllowed.contains(word.lowercased()) { continue }
        if !first.isUppercase { return false }
    }
    return true
}

#if canImport(AppKit)
/// A misspelled symbol name does not throw or warn — it renders as blank
/// space. AppKit resolves the same symbol set, so `swift test` on macOS
/// catches the typo.
private func isSymbol(_ name: String) -> Bool {
    NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
}
#endif

@Suite("Main tabs")
struct MainTabTests {

    @Test("The tab bar is Android's five sections, in the same order")
    func matchesAndroid() {
        // Someone who uses both apps should find each section in the same
        // place. Source: echno-android's TopLevelDestination.
        #expect(MainTab.allCases == [.home, .projects, .scan, .notifications, .menu])
        #expect(MainTab.allCases.map(\.title) == ["Home", "Projects", "Scan", "Notifications", "Menu"])
    }

    @Test("Five tabs at most, so iOS never folds one into a More tab")
    func fitsTheTabBar() {
        #expect(MainTab.allCases.count <= 5)
    }

    @Test("The app opens on Home")
    func opensOnHome() {
        #expect(MainTab.initial == .home)
    }

    #if canImport(AppKit)
    @Test("Every tab's icon is a real SF Symbol", arguments: MainTab.allCases)
    func symbolsExist(tab: MainTab) {
        #expect(isSymbol(tab.symbol), "\(tab.title) uses \"\(tab.symbol)\", which is not an SF Symbol")
    }
    #endif
}

@Suite("Menu")
struct MenuTests {

    @Test("Groups show in Android's order, under Android's labels")
    func groupsMatchAndroid() {
        #expect(MenuGroup.allCases.map(\.title) == ["Workspace", "Reporting", "My Echno", "Settings"])
    }

    @Test("A group lists its places in the order they are declared")
    func groupOrder() {
        #expect(MenuFeature.features(in: .workspace) == [
            .people, .assets, .materials, .procurement, .inspections, .documents, .compliance, .finance
        ])
        #expect(MenuFeature.features(in: .reporting) == [.reports, .approvals])
        #expect(MenuFeature.features(in: .myEchno) == [.tasks, .saved, .offline])
        #expect(MenuFeature.features(in: .settings) == [
            .notificationSettings, .security, .companySettings, .help, .about
        ])
    }

    @Test("Every place but Settings is in exactly one group")
    func everyFeatureIsReachable() {
        // A place in no group is unreachable from the Menu; Settings is the
        // exception because it is the gear at the top, not a row.
        let grouped = MenuGroup.allCases.flatMap(MenuFeature.features(in:))
        #expect(Set(grouped) == Set(MenuFeature.allCases).subtracting([.settings]))
        #expect(grouped.count == MenuFeature.allCases.count - 1)
        #expect(MenuFeature.settings.group == nil)
    }

    @Test("Every place has a title-case name and a description", arguments: MenuFeature.allCases)
    func featuresAreComplete(feature: MenuFeature) {
        #expect(isTitleCase(feature.title), "\"\(feature.title)\" is not title case")
        #expect(!feature.description.isEmpty)
    }

    @Test("A place's Coming Soon page says which place it is", arguments: MenuFeature.allCases)
    func comingSoonNamesTheFeature(feature: MenuFeature) {
        #expect(feature.comingSoonMessage.hasPrefix(feature.title))
    }

    #if canImport(AppKit)
    @Test("Every place's icon is a real SF Symbol", arguments: MenuFeature.allCases)
    func symbolsExist(feature: MenuFeature) {
        #expect(isSymbol(feature.symbol), "\(feature.title) uses \"\(feature.symbol)\", which is not an SF Symbol")
    }
    #endif
}
