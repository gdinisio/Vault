//
//  WidgetStyles.swift
//  VaultWidgets
//
//  Shared layout helpers and colour resolution used across all widgets.
//  Keeps individual widget files focused on content rather than style.
//

import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Signal → tint

func signalColor(_ signal: Double) -> Color {
    signal >= 0 ? Theme.gain : Theme.loss
}

// MARK: - Container background

/// Family-aware background: a flat system surface on the Home Screen, and a
/// transparent / accessory backdrop on the Lock Screen so the system's vibrant
/// material shows through.
struct WidgetBackground: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            AccessoryWidgetBackground()
        case .accessoryRectangular, .accessoryInline:
            Color.clear
        default:
            Color(.systemBackground)
        }
    }
}

// MARK: - Clean header (no filled icon badge)

/// A minimal widget header: a quiet title with optional trailing text. The old
/// filled icon chips are gone — typography carries the hierarchy, matching the
/// Lock Screen's clean aesthetic.
struct WidgetHeader: View {
    let title: String
    var trailing: String? = nil
    var titleSize: CGFloat = 13

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .widgetAccentable()
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.inkDim)
            }
        }
    }
}

// MARK: - Change pill (mirrors the app's filled ChangePill)

struct WidgetChangePill: View {
    let text: String
    let up: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule(style: .continuous).fill(up ? Theme.gain : Theme.loss))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

// MARK: - Shared value + change row

struct ValueChangeRow: View {
    let valueText: String
    let plText: String
    let returnPctText: String
    let signal: Double
    var valueFontSize: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(valueText)
                .font(.system(size: valueFontSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .widgetAccentable()
            HStack(spacing: 7) {
                WidgetChangePill(text: returnPctText, up: signal >= 0)
                Text(plText)
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(signalColor(signal))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }
}

// MARK: - Interactive range switcher (1D / 1W / 1M / 3M / 1Y)

/// A segmented pill of `Button(intent:)`s. Each tap writes the chosen range to
/// the App Group via `SetWidgetRangeIntent`; WidgetKit reloads the widget and
/// the view re-reads `WidgetRangeStore`. Home-Screen only (Lock Screen widgets
/// can't be interactive).
///
/// A native Liquid Glass segmented control isn't available in widgets — there's
/// no interactive `Picker`, and glass has no live backdrop to refract when a
/// widget is composited statically. So selection is shown the same way the app
/// marks a chosen ticker in Search: a neutral `surfaceSelected` fill (semantic
/// `systemFill`) with `ink` text — never an accent colour.
struct RangeSwitcher: View {
    let selected: WidgetRange
    let scope: WidgetScope
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 3) {
            ForEach(WidgetRange.allCases) { range in
                Button(intent: SetWidgetRangeIntent(range, scope: scope)) {
                    Text(range.label)
                        .font(.system(size: compact ? 10 : 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(range == selected ? Theme.ink : Theme.inkDim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, compact ? 3.5 : 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(range == selected ? Theme.surfaceSelected : Color.clear)
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(Theme.line.opacity(0.08)))
    }
}

// MARK: - Sparkline strip

struct WidgetSparkline: View {
    let spark: [Double]
    let signal: Double

    var body: some View {
        SparklineView(
            points: spark.isEmpty
                ? Spark.series(seed: 7.3, count: 22, trendingUp: signal >= 0)
                : spark,
            color: signalColor(signal)
        )
    }
}

// MARK: - Freshness

/// "Updated just now / 4m ago / 2h ago" — makes snapshot staleness legible,
/// since the widget shows the last data the app wrote (see refresh policy).
func widgetFreshness(_ date: Date, now: Date = .now) -> String {
    let secs = max(0, Int(now.timeIntervalSince(date)))
    switch secs {
    case ..<60:     return "Updated just now"
    case ..<3600:   return "Updated \(secs / 60)m ago"
    case ..<86_400: return "Updated \(secs / 3600)h ago"
    default:        return "Updated \(secs / 86_400)d ago"
    }
}
