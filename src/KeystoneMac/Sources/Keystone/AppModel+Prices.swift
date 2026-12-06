import Foundation
import KeystoneKit
import SwiftData

/// Live prices (S-062): shares, funds and crypto with a symbol are valued at today's price in francs. Each fetch
/// records today's value (units held today × price), so net worth, taxes and the list read it like any other value.
extension AppModel {
    /// Fetched every 30 minutes while Keystone is open, and when the Assets tab opens, at most every 10 minutes.
    static let priceInterval: Duration = .seconds(30 * 60)
    static let priceGap: TimeInterval = 10 * 60

    var priceFeed: any PriceFeed { priceFeedOverride ?? OnlinePrices() }

    var livePricesOn: Bool { settings.livePrices }

    func setLivePrices(_ on: Bool) {
        settings.livePrices = on
        save()
        if on {
            Task { await updatePrices(force: true) }
        } else {
            priceStatus = nil
            priceProblem = false
        }
    }

    /// The assets that follow a price: with a symbol, units held today, not sold. Without units the value entered
    /// by hand stays: a price alone would make it worth nothing.
    func pricedAssets(today: Day = .today) -> [Asset] {
        assets.filter { $0.hasLivePrice && $0.units(on: today) > 0 && ($0.soldOn.map { $0 > today } ?? true) }
    }

    /// Valued at a live price now: live prices on and the asset has a symbol.
    func followsPrice(_ asset: Asset) -> Bool { livePricesOn && asset.hasLivePrice && asset.units(on: .today) > 0 }

    func watchPrices() {
        guard priceTask == nil else { return }
        priceTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.updatePrices(force: false)
                try? await Task.sleep(for: Self.priceInterval)
            }
        }
    }

    /// Fetches the prices and records today's values. Symbols without a price are named; the rest still update.
    func updatePrices(force: Bool, today: Day = .today) async {
        guard livePricesOn, !fetchingPrices else { return }
        if !force, let last = lastPriceFetch, Date.now.timeIntervalSince(last) < Self.priceGap { return }
        let priced = pricedAssets(today: today)
        guard !priced.isEmpty else {
            priceStatus = String(localized: "Add shares or crypto with their symbol to follow their price.")
            priceProblem = false
            return
        }
        fetchingPrices = true
        defer { fetchingPrices = false }
        let wanted = priced.map { PricedAsset(key: $0.uuid.uuidString, symbol: $0.symbol, isCrypto: $0.kind == .crypto) }
        let update = await LivePrices.fetch(wanted, from: priceFeed)
        lastPriceFetch = .now
        if update.failed {
            // Most likely no connection: the values stay as they were.
            priceStatus = String(localized: "Couldn’t update prices: \(update.problem ?? "")")
            priceProblem = true
            return
        }
        for asset in priced {
            guard let found = update.prices[asset.uuid.uuidString] else { continue }
            asset.lastPrice = found.quote.price
            asset.priceCurrency = found.quote.currency
            asset.lastPriceCHF = found.chf
            asset.priceUpdatedAt = found.quote.at
            record(LivePrices.value(units: asset.units(on: today), chf: found.chf), on: today,
                   note: String(localized: "Live price"), for: asset)
        }
        save()
        if update.missing.isEmpty {
            priceStatus = String(localized: "Prices updated at \(Date.now.formatted(date: .omitted, time: .shortened)).")
            priceProblem = false
        } else {
            priceStatus = String(localized: "No price found for \(update.missing.formatted(.list(type: .and))). Check the symbol: Yahoo Finance’s for shares (NESN.SW), the ticker for crypto (BTC).")
            priceProblem = true
        }
    }
}

extension Asset {
    /// Held in units and with a symbol to look up.
    var hasLivePrice: Bool { kind.hasUnits && !symbol.isEmpty }
}
