//
//  WidgetSnapshotWriter.swift
//  Vault
//
//  Builds a WidgetSnapshot from the current app state and writes it to the
//  shared App Group container, then tells WidgetKit to reload all timelines.
//
//  Called from ContentView whenever holdings, positions, watch items or FX
//  rates change — so widgets always reflect fresh data. Computes per-range
//  metrics (1D/1W/1M/3M/1Y) so the widgets' range switcher is instant.
//
//  P/L respects ownership: a holding's change is measured from your purchase
//  price and only over the period you actually held it. Watch items (which you
//  don't own) show the stock's raw price move over the range.
//

import SwiftUI
import WidgetKit

private extension WidgetRange {
    /// Map the widget's range to the app's networking range.
    var chartRange: ChartRange {
        switch self {
        case .day:        .day
        case .week:       .week
        case .month:      .month
        case .threeMonth: .threeMonth
        case .year:       .year
        }
    }
}

@MainActor
final class WidgetSnapshotWriter {
    static let shared = WidgetSnapshotWriter()
    private init() {}

    /// Rebuild and persist the snapshot, then reload all widget timelines.
    /// Fetches each range's history for every symbol concurrently (cached by the
    /// service); non-blocking from the caller's perspective.
    func rebuild(
        holdings: [Holding],
        positions: [PaperPosition],
        watch: [WatchItem],
        currency: DisplayCurrency
    ) async {
        // ── 1. Per-symbol, per-range history (concurrent, cached) ──────────────
        // Fetch first so the portfolio aggregation below reuses the same cache.
        let allSymbols = holdings.map(\.ticker) + watch.map(\.ticker)
        let histories = await fetchHistories(symbols: allSymbols)

        // ── 2. Portfolio card (per-range performance, ownership-aware) ─────────
        let portfolioVM = PortfolioViewModel()
        let ps = portfolioVM.summary(for: holdings)

        var portfolioMetrics: [String: WidgetSnapshot.RangeMetrics] = [:]
        if !holdings.isEmpty {
            for range in WidgetRange.allCases {
                // performanceSeries already clamps to purchase and anchors to cost.
                let closes = await portfolioVM.performanceSeries(for: holdings, range: range.chartRange).map(\.close)
                portfolioMetrics[range.rawValue] = rangeMetrics(closes: closes, currency: currency)
            }
        }

        let portfolioCard = WidgetSnapshot.PortfolioCard(
            valueText:    Money.currency(ps.currentValue, currency: currency),
            holdingCount: holdings.count,
            rangeMetrics: portfolioMetrics
        )

        // ── 3. Paper trading card (no historical series → single figures) ──────
        let paperVM = PaperTradingViewModel()
        let pps = paperVM.summary(positions: positions)

        let paperCard = WidgetSnapshot.PaperCard(
            equityText:    Money.currency(pps.equity, currency: currency),
            plText:        Money.signed(pps.openProfitLoss, currency: currency),
            returnPctText: Money.percent(pps.openReturnPercent),
            signal:        pps.performanceSignal,
            spark:         [],   // widget renders a deterministic cosmetic curve
            positionCount: positions.count
        )

        // ── 4. Ticker cards (holdings + watch) ─────────────────────────────────
        var tickerCards: [WidgetSnapshot.TickerCard] = []

        for h in holdings {
            tickerCards.append(WidgetSnapshot.TickerCard(
                symbol:    h.ticker,
                name:      h.companyName,
                priceText: Money.currency(h.currentPrice, currency: currency),
                kind:      .holding,
                listName:  nil,
                rangeMetrics: holdingMetrics(for: h, in: histories)
            ))
        }
        for w in watch {
            let price = latestClose(for: w.ticker, in: histories)
            tickerCards.append(WidgetSnapshot.TickerCard(
                symbol:    w.ticker,
                name:      w.companyName,
                priceText: price > 0 ? Money.currency(price, currency: currency) : "—",
                kind:      .watch,
                listName:  w.listName,
                rangeMetrics: watchMetrics(for: w.ticker, in: histories)
            ))
        }

        // ── 5. Write + reload ──────────────────────────────────────────────────
        let snapshot = WidgetSnapshot(
            generatedAt:  .now,
            currencyCode: currency.rawValue,
            portfolio:    portfolioCard,
            paper:        paperCard,
            tickers:      tickerCards,
            watchlists:   Array(Set(watch.map(\.listName))).sorted()
        )
        SnapshotStore.write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Fetch

    /// `[symbol: [rangeRaw: points]]` for every symbol × range, fetched concurrently.
    private func fetchHistories(symbols: [String]) async -> [String: [String: [PricePoint]]] {
        guard !symbols.isEmpty else { return [:] }
        return await withTaskGroup(of: (String, String, [PricePoint]).self) { group in
            for symbol in symbols {
                for range in WidgetRange.allCases {
                    group.addTask {
                        let pts = (try? await PriceHistoryService.shared.history(for: symbol, range: range.chartRange)) ?? []
                        return (symbol, range.rawValue, pts)
                    }
                }
            }
            var map: [String: [String: [PricePoint]]] = [:]
            for await (symbol, rangeRaw, points) in group {
                map[symbol, default: [:]][rangeRaw] = points
            }
            return map
        }
    }

    // MARK: - Metric builders

    /// Portfolio metrics from a (already ownership-clamped) close series: change
    /// first→last over the range.
    private func rangeMetrics(closes: [Double], currency: DisplayCurrency) -> WidgetSnapshot.RangeMetrics {
        guard let first = closes.first, let last = closes.last, first > 0 else { return .zero }
        let change = last - first
        let pct = change / first * 100
        return WidgetSnapshot.RangeMetrics(
            plText:        Money.signed(change, currency: currency),
            returnPctText: Money.percent(pct),
            signal:        change >= 0 ? 1 : -1,
            spark:         closes
        )
    }

    /// A holding's per-range change. If the range reaches back before the purchase
    /// date, the move is measured from your purchase price and the sparkline only
    /// covers the period you held — so long ranges show your real return, not the
    /// stock's pre-ownership gains.
    private func holdingMetrics(for holding: Holding,
                                in histories: [String: [String: [PricePoint]]]) -> [String: WidgetSnapshot.TickerRangeMetrics] {
        var dict: [String: WidgetSnapshot.TickerRangeMetrics] = [:]
        for range in WidgetRange.allCases {
            let pts = histories[holding.ticker]?[range.rawValue] ?? []
            guard pts.count > 1, let firstDate = pts.first?.date, let lastClose = pts.last?.close else {
                dict[range.rawValue] = .zero
                continue
            }
            if holding.purchaseDate <= firstDate {
                // Held for the whole window → the stock's move over the window.
                let ref = pts.first!.close
                let pct = ref > 0 ? (lastClose - ref) / ref * 100 : 0
                dict[range.rawValue] = .init(changeText: Money.percent(pct), up: pct >= 0, spark: pts.map(\.close))
            } else {
                // Bought during this window → measure from your purchase price and
                // plot only from when you owned it (prepend the entry price).
                let owned = pts.filter { $0.date >= holding.purchaseDate }
                let ref = holding.purchasePricePerShare
                let endClose = owned.last?.close ?? lastClose
                let pct = ref > 0 ? (endClose - ref) / ref * 100 : 0
                dict[range.rawValue] = .init(changeText: Money.percent(pct), up: pct >= 0,
                                             spark: [ref] + owned.map(\.close))
            }
        }
        return dict
    }

    /// A watch item's per-range change — the stock's raw price move (you don't
    /// own it, so there's no purchase to measure from).
    private func watchMetrics(for symbol: String,
                              in histories: [String: [String: [PricePoint]]]) -> [String: WidgetSnapshot.TickerRangeMetrics] {
        var dict: [String: WidgetSnapshot.TickerRangeMetrics] = [:]
        for range in WidgetRange.allCases {
            let pts = histories[symbol]?[range.rawValue] ?? []
            if let first = pts.first?.close, let last = pts.last?.close, first > 0 {
                let pct = (last - first) / first * 100
                dict[range.rawValue] = .init(changeText: Money.percent(pct), up: pct >= 0, spark: pts.map(\.close))
            } else {
                dict[range.rawValue] = .zero
            }
        }
        return dict
    }

    /// Most recent close available across ranges (shortest first) — used as the
    /// displayed price for watch items, which have no stored price.
    private func latestClose(for symbol: String,
                             in histories: [String: [String: [PricePoint]]]) -> Double {
        for range in WidgetRange.allCases {   // .day, .week, .month, ...
            if let last = histories[symbol]?[range.rawValue]?.last?.close { return last }
        }
        return 0
    }
}
