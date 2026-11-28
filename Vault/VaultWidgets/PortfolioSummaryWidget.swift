//
//  PortfolioSummaryWidget.swift
//  VaultWidgets
//
//  Total portfolio value, P&L and a sparkline over a switchable range
//  (1D/1W/1M/3M/1Y) on Home Screen Small/Medium/Large, plus Lock Screen
//  accessory families. Tapping opens the Portfolio tab.
//

import WidgetKit
import SwiftUI

struct PortfolioSummaryWidget: Widget {
    let kind = "PortfolioSummaryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SnapshotProvider()) { entry in
            PortfolioSummaryView(entry: entry)
                .widgetURL(URL(string: "vault://portfolio"))
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("Portfolio")
        .description("Your live portfolio value and return over a range you choose.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryRectangular, .accessoryInline, .accessoryCircular
        ])
    }
}

// MARK: - Views

private struct PortfolioSummaryView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family

    private var card: WidgetSnapshot.PortfolioCard { entry.snapshot.portfolio }
    private var range: WidgetRange { WidgetRangeStore.selected(.portfolio) }
    private var m: WidgetSnapshot.RangeMetrics { card.metrics(for: range) }
    private var arrow: String { m.signal >= 0 ? "arrow.up.right" : "arrow.down.right" }

    var body: some View {
        switch family {
        case .systemSmall:          smallBody
        case .systemMedium:         mediumBody
        case .accessoryInline:      inlineBody
        case .accessoryCircular:    circularBody
        case .accessoryRectangular: rectangularBody
        default:                    largeBody
        }
    }

    // Small: value + change for the selected range (non-interactive range tag)
    private var smallBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "Portfolio", trailing: "\(card.holdingCount)")
            Spacer()
            ValueChangeRow(valueText: card.valueText, plText: m.plText,
                           returnPctText: m.returnPctText, signal: m.signal, valueFontSize: 22)
            Text(range.label)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.inkDim)
                .padding(.top, 3)
        }
        .padding(14)
    }

    // Medium: value + sparkline, interactive switcher below
    private var mediumBody: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    WidgetHeader(title: "Portfolio")
                    ValueChangeRow(valueText: card.valueText, plText: m.plText,
                                   returnPctText: m.returnPctText, signal: m.signal, valueFontSize: 26)
                    Spacer(minLength: 0)
                }
                WidgetSparkline(spark: m.spark, signal: m.signal)
                    .frame(width: 108, height: 52)
            }
            RangeSwitcher(selected: range, scope: .portfolio)
        }
        .padding(14)
    }

    // Large: header + big value + sparkline + switcher + freshness
    private var largeBody: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "Portfolio", trailing: "\(card.holdingCount) positions", titleSize: 14)
                .padding(.bottom, 14)

            ValueChangeRow(valueText: card.valueText, plText: m.plText,
                           returnPctText: m.returnPctText, signal: m.signal, valueFontSize: 38)

            Spacer()

            WidgetSparkline(spark: m.spark, signal: m.signal)
                .frame(maxWidth: .infinity)
                .frame(height: 92)

            RangeSwitcher(selected: range, scope: .portfolio)
                .padding(.top, 12)

            Text(widgetFreshness(entry.snapshot.generatedAt))
                .font(.system(size: 9)).foregroundStyle(Theme.inkDim)
                .padding(.top, 8)
        }
        .padding(18)
    }

    // MARK: Lock Screen accessories

    private var inlineBody: some View {
        Label("\(card.valueText)  \(m.returnPctText) \(range.label)", systemImage: arrow)
    }

    private var circularBody: some View {
        VStack(spacing: 1) {
            Image(systemName: arrow).font(.system(size: 11, weight: .bold))
            Text(m.returnPctText)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(range.label).font(.system(size: 9, weight: .medium))
        }
        .widgetAccentable()
    }

    private var rectangularBody: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Portfolio")
                .font(.system(size: 12, weight: .semibold))
                .widgetAccentable()
            Text(card.valueText)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
            HStack(spacing: 4) {
                Image(systemName: arrow).font(.system(size: 10, weight: .bold))
                Text("\(m.returnPctText) · \(range.label)").font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Previews

#Preview("Small", as: .systemSmall) {
    PortfolioSummaryWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: .placeholder, isPlaceholder: false)
}

#Preview("Medium", as: .systemMedium) {
    PortfolioSummaryWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: .placeholder, isPlaceholder: false)
}

#Preview("Large", as: .systemLarge) {
    PortfolioSummaryWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: .placeholder, isPlaceholder: false)
}

#Preview("Rectangular", as: .accessoryRectangular) {
    PortfolioSummaryWidget()
} timeline: {
    SnapshotEntry(date: .now, snapshot: .placeholder, isPlaceholder: false)
}
