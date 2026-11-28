//
//  WidgetSnapshot.swift
//  Vault / VaultWidgets (shared — add to both target memberships)
//
//  Codable value types that the app serialises into the App Group container
//  and the widget deserialises to render its views. All monetary display strings
//  are pre-formatted by the app so the widget needs no Money/FX logic.
//
//  v2: cards now carry per-range metrics (1D/1W/1M/3M/1Y) so the widgets' range
//  switcher can change the displayed %, P&L and sparkline without re-fetching.
//

import Foundation

// MARK: - Range

/// The performance ranges the widgets can show. Shared by app + extension so
/// the widget target needs no dependency on the networking layer (ChartRange).
enum WidgetRange: String, Codable, CaseIterable, Identifiable, Sendable {
    case day = "1D"
    case week = "1W"
    case month = "1M"
    case threeMonth = "3M"
    case year = "1Y"

    var id: String { rawValue }
    var label: String { rawValue }
}

/// Which widget a stored range selection belongs to, kept independent so each
/// widget can remember its own range.
enum WidgetScope: String, Sendable { case portfolio, watchlist, ticker }

/// Persisted interactive range selection, in the shared App Group so the app,
/// the intent and the widget all agree. Default is 1W.
enum WidgetRangeStore {
    private static func key(_ scope: WidgetScope) -> String { "widget.range.\(scope.rawValue)" }

    static func selected(_ scope: WidgetScope) -> WidgetRange {
        guard let defaults = UserDefaults(suiteName: AppGroup.id),
              let raw = defaults.string(forKey: key(scope)),
              let range = WidgetRange(rawValue: raw) else { return .week }
        return range
    }

    static func set(_ range: WidgetRange, scope: WidgetScope) {
        UserDefaults(suiteName: AppGroup.id)?.set(range.rawValue, forKey: key(scope))
    }
}

// MARK: - Snapshot

struct WidgetSnapshot: Codable {
    var generatedAt: Date
    var currencyCode: String          // e.g. "GBP" or "USD"
    var portfolio: PortfolioCard
    var paper: PaperCard
    var tickers: [TickerCard]         // holdings first, then watch items
    var watchlists: [String]          // available watchlist names (for the picker)

    // MARK: - Per-range metrics

    struct RangeMetrics: Codable {
        var plText: String            // change over the range, e.g. "+£1,230"
        var returnPctText: String     // e.g. "+12.4%"
        var signal: Double            // sign of the move (+ green / − red)
        var spark: [Double]           // raw closes (widget normalises)
        static let zero = RangeMetrics(plText: "—", returnPctText: "—", signal: 0, spark: [])
    }

    struct TickerRangeMetrics: Codable {
        var changeText: String        // e.g. "+2.4%"
        var up: Bool
        var spark: [Double]
        static let zero = TickerRangeMetrics(changeText: "—", up: true, spark: [])
    }

    // MARK: - Cards

    struct PortfolioCard: Codable {
        var valueText: String         // current value, range-independent
        var holdingCount: Int
        var rangeMetrics: [String: RangeMetrics]   // keyed by WidgetRange.rawValue
        func metrics(for range: WidgetRange) -> RangeMetrics { rangeMetrics[range.rawValue] ?? .zero }
    }

    /// Paper trading has no stored historical equity series, so it keeps a single
    /// (range-independent) set of figures and a cosmetic sparkline.
    struct PaperCard: Codable {
        var equityText: String
        var plText: String
        var returnPctText: String
        var signal: Double
        var spark: [Double]
        var positionCount: Int
    }

    struct TickerCard: Codable {
        enum Kind: String, Codable { case holding, watch }
        var symbol: String
        var name: String
        var priceText: String         // last known price, range-independent
        var kind: Kind
        var listName: String?         // watch list membership (nil for holdings)
        var rangeMetrics: [String: TickerRangeMetrics]
        func metrics(for range: WidgetRange) -> TickerRangeMetrics { rangeMetrics[range.rawValue] ?? .zero }
    }

    // MARK: - Placeholder (used in widget gallery + before first app launch)

    static let placeholder = WidgetSnapshot(
        generatedAt: .now,
        currencyCode: "GBP",
        portfolio: PortfolioCard(
            valueText: "£12,480",
            holdingCount: 5,
            rangeMetrics: demoPortfolioMetrics()
        ),
        paper: PaperCard(
            equityText: "£10,340", plText: "+£340", returnPctText: "+3.4%",
            signal: 0.2,
            spark: Spark.series(seed: 3.1, count: 30, trendingUp: true),
            positionCount: 3
        ),
        tickers: [
            demoTicker("AAPL", "Apple Inc.",  "£172.40", .holding, nil,         up: true,  seed: 1.2),
            demoTicker("MSFT", "Microsoft",   "£334.10", .holding, nil,         up: true,  seed: 2.5),
            demoTicker("TSLA", "Tesla",       "£198.60", .watch,   "Watchlist", up: false, seed: 4.7),
            demoTicker("NVDA", "NVIDIA",      "£820.50", .holding, nil,         up: true,  seed: 5.9),
            demoTicker("GOOGL", "Alphabet",   "£154.20", .watch,   "Tech",      up: true,  seed: 3.3),
        ],
        watchlists: ["Watchlist", "Tech"]
    )

    // MARK: Demo builders

    private static func demoPortfolioMetrics() -> [String: RangeMetrics] {
        let rows: [(WidgetRange, String, String, Double)] = [
            (.day,        "+£86",   "+0.7%",  0.3),
            (.week,       "+£210",  "+1.7%",  0.4),
            (.month,      "+£540",  "+4.5%",  0.5),
            (.threeMonth, "+£980",  "+8.5%",  0.6),
            (.year,       "+£1,230","+10.9%", 0.7),
        ]
        var dict: [String: RangeMetrics] = [:]
        for (range, pl, pct, signal) in rows {
            dict[range.rawValue] = RangeMetrics(
                plText: pl, returnPctText: pct, signal: signal,
                spark: Spark.series(seed: 7.3 + signal, count: 26, trendingUp: true)
            )
        }
        return dict
    }

    private static func demoTicker(_ symbol: String, _ name: String, _ price: String,
                                   _ kind: TickerCard.Kind, _ list: String?,
                                   up: Bool, seed: Double) -> TickerCard {
        let pcts = ["0.6", "1.4", "8.2", "12.1", "23.4"]
        var dict: [String: TickerRangeMetrics] = [:]
        for (index, range) in WidgetRange.allCases.enumerated() {
            let sign = up ? "+" : "-"
            dict[range.rawValue] = TickerRangeMetrics(
                changeText: "\(sign)\(pcts[index])%", up: up,
                spark: Spark.series(seed: seed + Double(index), count: 22, trendingUp: up)
            )
        }
        return TickerCard(symbol: symbol, name: name, priceText: price,
                          kind: kind, listName: list, rangeMetrics: dict)
    }
}
