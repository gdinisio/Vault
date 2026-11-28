//
//  WatchlistWidget.swift
//  VaultWidgets
//
//  A compact list of tickers with price and % change over a switchable range.
//  Configurable: long-press → Edit Widget to pick which watchlist to show
//  (or leave empty for everything). Medium (3 rows) and Large (6 rows).
//  Tapping opens the Watchlist tab.
//

import WidgetKit
import SwiftUI

struct WatchlistWidget: Widget {
    let kind = "WatchlistWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WatchlistSelectionIntent.self, provider: WatchlistProvider()) { entry in
            WatchlistWidgetView(entry: entry)
                .widgetURL(URL(string: "vault://watchlist"))
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("Watchlist")
        .description("A chosen watchlist at a glance, with a range you can switch.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: - Provider

struct WatchlistEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let listName: String?      // chosen watchlist, nil = all tickers
}

struct WatchlistProvider: AppIntentTimelineProvider {
    typealias Entry = WatchlistEntry
    typealias Intent = WatchlistSelectionIntent

    func placeholder(in context: Context) -> WatchlistEntry {
        WatchlistEntry(date: .now, snapshot: .placeholder, listName: nil)
    }

    func snapshot(for intent: WatchlistSelectionIntent, in context: Context) async -> WatchlistEntry {
        WatchlistEntry(date: .now, snapshot: SnapshotStore.read() ?? .placeholder, listName: intent.watchlist?.id)
    }

    func timeline(for intent: WatchlistSelectionIntent, in context: Context) async -> Timeline<WatchlistEntry> {
        let entry = WatchlistEntry(date: .now, snapshot: SnapshotStore.read() ?? .placeholder, listName: intent.watchlist?.id)
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: .now)!
        return Timeline(entries: [entry], policy: .after(next))
    }
}

// MARK: - View

private struct WatchlistWidgetView: View {
    let entry: WatchlistEntry
    @Environment(\.widgetFamily) private var family

    private var range: WidgetRange { WidgetRangeStore.selected(.watchlist) }
    private var title: String { entry.listName ?? "Watchlist" }

    /// One header + switcher take vertical space, so fewer data rows than before.
    private var maxRows: Int { family == .systemMedium ? 3 : 5 }

    private var tickers: [WidgetSnapshot.TickerCard] {
        let all = entry.snapshot.tickers
        let filtered: [WidgetSnapshot.TickerCard]
        if let listName = entry.listName {
            filtered = all.filter { $0.kind == .watch && $0.listName == listName }
        } else {
            filtered = all
        }
        return Array(filtered.prefix(maxRows))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WidgetHeader(title: title, trailing: entry.snapshot.currencyCode)

            if tickers.isEmpty {
                Spacer()
                Text("No tickers in this list yet")
                    .font(.system(size: 12)).foregroundStyle(Theme.inkDim)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                VStack(spacing: 0) {
                    ForEach(tickers, id: \.symbol) { card in
                        TickerRow(card: card, range: range)
                        if card.symbol != tickers.last?.symbol {
                            Divider().overlay(Theme.line.opacity(0.08))
                        }
                    }
                }
                Spacer(minLength: 0)
            }

            RangeSwitcher(selected: range, scope: .watchlist)
        }
        .padding(14)
    }
}

private struct TickerRow: View {
    let card: WidgetSnapshot.TickerCard
    let range: WidgetRange

    private var m: WidgetSnapshot.TickerRangeMetrics { card.metrics(for: range) }
    private var tint: Color { m.up ? Theme.gain : Theme.loss }
    private var spark: [Double] {
        m.spark.isEmpty
            ? Spark.series(seed: Double(abs(card.symbol.hashValue % 997)), count: 18, trendingUp: m.up)
            : m.spark
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(card.symbol)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.ink)
                    if card.kind == .watch {
                        Image(systemName: "star.fill")
                            .font(.system(size: 7))
                            .foregroundStyle(Theme.warn.opacity(0.8))
                    }
                }
                Text(card.name)
                    .font(.system(size: 9)).foregroundStyle(Theme.inkDim)
                    .lineLimit(1)
            }
            .frame(width: 70, alignment: .leading)

            SparklineView(points: spark, color: tint)
                .frame(maxWidth: .infinity, maxHeight: 24)

            VStack(alignment: .trailing, spacing: 3) {
                Text(card.priceText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                WidgetChangePill(text: m.changeText, up: m.up)
            }
            .frame(width: 84, alignment: .trailing)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Previews

#Preview("Medium", as: .systemMedium) {
    WatchlistWidget()
} timeline: {
    WatchlistEntry(date: .now, snapshot: .placeholder, listName: nil)
}

#Preview("Large", as: .systemLarge) {
    WatchlistWidget()
} timeline: {
    WatchlistEntry(date: .now, snapshot: .placeholder, listName: nil)
}
