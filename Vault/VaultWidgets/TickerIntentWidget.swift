//
//  TickerIntentWidget.swift
//  VaultWidgets
//
//  A single configurable ticker — user picks a symbol from their holdings or
//  watchlist via an AppIntent. Shows price + sparkline + % change over a
//  switchable range, on Home Screen Small/Medium and Lock Screen accessories.
//  Tapping opens the Portfolio tab.
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - AppEntity

struct TickerEntity: AppEntity {
    let id: String       // ticker symbol
    let name: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Ticker"
    static var defaultQuery = TickerEntityQuery()

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id) · \(name)")
    }
}

struct TickerEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [TickerEntity] {
        let snap = SnapshotStore.read() ?? .placeholder
        return snap.tickers
            .filter { identifiers.contains($0.symbol) }
            .map { TickerEntity(id: $0.symbol, name: $0.name) }
    }

    func suggestedEntities() async throws -> [TickerEntity] {
        let snap = SnapshotStore.read() ?? .placeholder
        return snap.tickers.map { TickerEntity(id: $0.symbol, name: $0.name) }
    }

    func defaultResult() async -> TickerEntity? {
        try? await suggestedEntities().first
    }
}

struct TickerSelectionIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Select Ticker"
    static var description = IntentDescription("Choose a holding or watchlist stock to display.")

    @Parameter(title: "Ticker")
    var ticker: TickerEntity?
}

// MARK: - Provider

struct TickerEntry: TimelineEntry {
    let date: Date
    let card: WidgetSnapshot.TickerCard
}

struct TickerIntentProvider: AppIntentTimelineProvider {
    typealias Entry = TickerEntry
    typealias Intent = TickerSelectionIntent

    func placeholder(in context: Context) -> TickerEntry {
        TickerEntry(date: .now, card: .placeholder)
    }

    func snapshot(for intent: TickerSelectionIntent, in context: Context) async -> TickerEntry {
        TickerEntry(date: .now, card: resolveCard(intent: intent))
    }

    func timeline(for intent: TickerSelectionIntent, in context: Context) async -> Timeline<TickerEntry> {
        let entry = TickerEntry(date: .now, card: resolveCard(intent: intent))
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: .now)!
        return Timeline(entries: [entry], policy: .after(next))
    }

    private func resolveCard(intent: TickerSelectionIntent) -> WidgetSnapshot.TickerCard {
        let snap = SnapshotStore.read() ?? .placeholder
        if let symbol = intent.ticker?.id,
           let card = snap.tickers.first(where: { $0.symbol == symbol }) {
            return card
        }
        return snap.tickers.first ?? .placeholder
    }
}

// MARK: - Widget

struct SingleTickerWidget: Widget {
    let kind = "SingleTickerWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: TickerSelectionIntent.self, provider: TickerIntentProvider()) { entry in
            TickerWidgetView(entry: entry)
                .widgetURL(URL(string: "vault://portfolio"))
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("Single Ticker")
        .description("Track a holding or watchlist stock over a range you choose.")
        .supportedFamilies([
            .systemSmall, .systemMedium,
            .accessoryRectangular, .accessoryInline, .accessoryCircular
        ])
    }
}

// MARK: - View

private struct TickerWidgetView: View {
    let entry: TickerEntry
    @Environment(\.widgetFamily) private var family

    private var card: WidgetSnapshot.TickerCard { entry.card }
    private var range: WidgetRange { WidgetRangeStore.selected(.ticker) }
    private var m: WidgetSnapshot.TickerRangeMetrics { card.metrics(for: range) }
    private var tint: Color { m.up ? Theme.gain : Theme.loss }
    private var arrow: String { m.up ? "arrow.up.right" : "arrow.down.right" }
    private var spark: [Double] {
        m.spark.isEmpty
            ? Spark.series(seed: Double(abs(card.symbol.hashValue % 997)), count: 22, trendingUp: m.up)
            : m.spark
    }

    var body: some View {
        switch family {
        case .systemSmall:          smallBody
        case .accessoryInline:      inlineBody
        case .accessoryCircular:    circularBody
        case .accessoryRectangular: rectangularBody
        default:                    mediumBody
        }
    }

    private var smallBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(card.symbol)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(range.label)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.inkDim)
            }
            Text(card.name)
                .font(.system(size: 10)).foregroundStyle(Theme.inkDim).lineLimit(1)

            Spacer()

            SparklineView(points: spark, color: tint)
                .frame(maxWidth: .infinity, maxHeight: 36)

            Spacer(minLength: 6)

            Text(card.priceText)
                .font(.system(size: 20, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
            WidgetChangePill(text: m.changeText, up: m.up)
        }
        .padding(14)
    }

    private var mediumBody: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(card.symbol)
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.ink)
                    Text(card.name)
                        .font(.system(size: 12)).foregroundStyle(Theme.inkDim).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(card.priceText)
                        .font(.system(size: 26, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    WidgetChangePill(text: m.changeText, up: m.up)
                }
                SparklineView(points: spark, color: tint)
                    .frame(width: 116, height: 64)
            }
            RangeSwitcher(selected: range, scope: .ticker, compact: true)
        }
        .padding(16)
    }

    // MARK: Lock Screen accessories

    private var inlineBody: some View {
        Label("\(card.symbol)  \(card.priceText)  \(m.changeText)", systemImage: arrow)
    }

    private var circularBody: some View {
        VStack(spacing: 1) {
            Text(card.symbol)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .minimumScaleFactor(0.6).lineLimit(1)
            Image(systemName: arrow).font(.system(size: 10, weight: .bold))
            Text(m.changeText)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.6).lineLimit(1)
        }
        .widgetAccentable()
    }

    private var rectangularBody: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(card.symbol) · \(card.name)")
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .widgetAccentable()
            Text(card.priceText)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
            HStack(spacing: 4) {
                Image(systemName: arrow).font(.system(size: 10, weight: .bold))
                Text("\(m.changeText) · \(range.label)").font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Placeholders

private func demoTickerMetrics(up: Bool, seed: Double) -> [String: WidgetSnapshot.TickerRangeMetrics] {
    let pcts = ["0.6", "1.4", "8.2", "12.1", "23.4"]
    var dict: [String: WidgetSnapshot.TickerRangeMetrics] = [:]
    for (index, range) in WidgetRange.allCases.enumerated() {
        dict[range.rawValue] = WidgetSnapshot.TickerRangeMetrics(
            changeText: "\(up ? "+" : "-")\(pcts[index])%", up: up,
            spark: Spark.series(seed: seed + Double(index), count: 22, trendingUp: up)
        )
    }
    return dict
}

extension WidgetSnapshot.TickerCard {
    static let placeholder = WidgetSnapshot.TickerCard(
        symbol: "AAPL", name: "Apple Inc.", priceText: "£172.40",
        kind: .holding, listName: nil, rangeMetrics: demoTickerMetrics(up: true, seed: 1.2)
    )
    fileprivate static let previewDown = WidgetSnapshot.TickerCard(
        symbol: "TSLA", name: "Tesla Inc.", priceText: "£198.60",
        kind: .watch, listName: "Watchlist", rangeMetrics: demoTickerMetrics(up: false, seed: 4.7)
    )
}

// MARK: - Previews

#Preview("Small", as: .systemSmall) {
    SingleTickerWidget()
} timeline: {
    TickerEntry(date: .now, card: .placeholder)
    TickerEntry(date: .now, card: .previewDown)
}

#Preview("Medium", as: .systemMedium) {
    SingleTickerWidget()
} timeline: {
    TickerEntry(date: .now, card: .placeholder)
    TickerEntry(date: .now, card: .previewDown)
}

#Preview("Rectangular", as: .accessoryRectangular) {
    SingleTickerWidget()
} timeline: {
    TickerEntry(date: .now, card: .placeholder)
}
