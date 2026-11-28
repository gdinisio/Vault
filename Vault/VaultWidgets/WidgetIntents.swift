//
//  WidgetIntents.swift
//  VaultWidgets
//
//  App Intents powering the widgets:
//  • SetWidgetRangeIntent — interactive range switcher (Button(intent:)). Writes
//    the chosen range into the App Group; WidgetKit reloads the widget after it
//    runs, and the views re-read WidgetRangeStore.
//  • WatchlistSelectionIntent — configuration intent letting the user pick which
//    watchlist the Watchlist widget shows (long-press → Edit Widget).
//

import AppIntents
import WidgetKit

// MARK: - Interactive range switcher

struct SetWidgetRangeIntent: AppIntent {
    static var title: LocalizedStringResource = "Change Vault Widget Range"
    static var isDiscoverable: Bool = false   // internal — hide from Shortcuts

    @Parameter(title: "Range") var rangeRaw: String
    @Parameter(title: "Scope") var scopeRaw: String

    init() {}
    init(_ range: WidgetRange, scope: WidgetScope) {
        self.rangeRaw = range.rawValue
        self.scopeRaw = scope.rawValue
    }

    func perform() async throws -> some IntentResult {
        if let range = WidgetRange(rawValue: rangeRaw),
           let scope = WidgetScope(rawValue: scopeRaw) {
            WidgetRangeStore.set(range, scope: scope)
        }
        return .result()
    }
}

// MARK: - Watchlist picker (configuration)

struct WatchlistEntity: AppEntity {
    let id: String   // the watchlist's name

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Watchlist"
    static var defaultQuery = WatchlistEntityQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)")
    }
}

struct WatchlistEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WatchlistEntity] {
        let names = (SnapshotStore.read() ?? .placeholder).watchlists
        return identifiers.filter { names.contains($0) }.map { WatchlistEntity(id: $0) }
    }

    func suggestedEntities() async throws -> [WatchlistEntity] {
        (SnapshotStore.read() ?? .placeholder).watchlists.map { WatchlistEntity(id: $0) }
    }

    func defaultResult() async -> WatchlistEntity? {
        try? await suggestedEntities().first
    }
}

struct WatchlistSelectionIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Select Watchlist"
    static var description = IntentDescription("Choose which watchlist to display. Leave empty to show all tickers.")

    @Parameter(title: "Watchlist")
    var watchlist: WatchlistEntity?
}
