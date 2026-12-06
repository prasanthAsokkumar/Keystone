import Foundation
import Testing
@testable import KeystoneKit

/// A price feed with set answers; throws for the sources marked down.
private struct FakeFeed: PriceFeed {
    var shares: [String: Quote] = [:]
    var coins: [String: Quote] = [:]
    var rates: [String: Decimal] = ["CHF": 1]
    var cryptoDown = false
    var sharesDown = false

    func share(_ symbol: String) async throws -> Quote? {
        if sharesDown { throw URLError(.notConnectedToInternet) }
        return shares[symbol]
    }

    func crypto(_ ids: [String]) async throws -> [String: Quote] {
        if cryptoDown { throw URLError(.badServerResponse) }
        return coins.filter { ids.contains($0.key) }
    }

    func toCHF(_ currency: String) async throws -> Decimal? { rates[currency] }
}

struct PriceTests {
    let at = Date(timeIntervalSince1970: 1_796_000_000)

    @Test func yahooAnswersAreRead() {
        let json = #"{"chart":{"result":[{"meta":{"currency":"CHF","regularMarketPrice":101.5,"regularMarketTime":1796000000}}],"error":null}}"#
        #expect(PriceParsing.yahooChart(Data(json.utf8)) == Quote(price: Decimal(string: "101.5")!, currency: "CHF", at: at))
    }

    @Test func pencePricesBecomePounds() {
        let json = #"{"chart":{"result":[{"meta":{"currency":"GBp","regularMarketPrice":250,"regularMarketTime":1796000000}}]}}"#
        #expect(PriceParsing.yahooChart(Data(json.utf8))?.price == Decimal(string: "2.5"))
        #expect(PriceParsing.yahooChart(Data(json.utf8))?.currency == "GBP")
    }

    @Test func anUnknownSymbolOrAnErrorPageHasNoPrice() {
        #expect(PriceParsing.yahooChart(Data(#"{"chart":{"result":null,"error":{"code":"Not Found"}}}"#.utf8)) == nil)
        #expect(PriceParsing.yahooChart(Data("<html>busy</html>".utf8)) == nil)
    }

    @Test func coinGeckoAnswersAreRead() {
        let json = #"{"bitcoin":{"chf":50030.25,"last_updated_at":1796000000},"nothing":{}}"#
        let prices = PriceParsing.coinGecko(Data(json.utf8))
        #expect(prices == ["bitcoin": Quote(price: Decimal(string: "50030.25")!, currency: "CHF", at: at)])
        #expect(PriceParsing.coinGecko(Data("error".utf8)).isEmpty)
    }

    @Test func tickersFindTheirCoin() {
        #expect(PriceParsing.coinID("btc") == "bitcoin")
        #expect(PriceParsing.coinID(" ETH ") == "ethereum")
        #expect(PriceParsing.coinID("Polygon-Ecosystem-Token") == "polygon-ecosystem-token")
    }

    @Test func foreignPricesBecomeFrancs() async {
        let feed = FakeFeed(shares: ["AAPL": Quote(price: 200, currency: "USD", at: at)], rates: ["USD": Decimal(string: "0.8")!])
        let update = await LivePrices.fetch([PricedAsset(key: "a", symbol: "AAPL", isCrypto: false)], from: feed)
        #expect(update.prices["a"]?.chf == 160)
        #expect(update.missing.isEmpty)
    }

    @Test func aBusyCryptoServiceDoesntStopSharePrices() async {
        let feed = FakeFeed(shares: ["NESN.SW": Quote(price: 90, currency: "CHF", at: at)], cryptoDown: true)
        let update = await LivePrices.fetch([PricedAsset(key: "s", symbol: "NESN.SW", isCrypto: false),
                                             PricedAsset(key: "c", symbol: "BTC", isCrypto: true)], from: feed)
        #expect(update.prices["s"]?.chf == 90)
        #expect(update.missing == ["BTC"])
        #expect(update.problem != nil)
        #expect(!update.failed)
    }

    @Test func noConnectionFailsTheWholeRound() async {
        let feed = FakeFeed(cryptoDown: true, sharesDown: true)
        let update = await LivePrices.fetch([PricedAsset(key: "s", symbol: "NESN.SW", isCrypto: false),
                                             PricedAsset(key: "c", symbol: "ETH", isCrypto: true)], from: feed)
        #expect(update.failed)
        #expect(update.missing == ["NESN.SW", "ETH"])
    }

    @Test func aHoldingIsWorthUnitsTimesPrice() {
        #expect(LivePrices.value(units: Decimal(string: "12.5")!, chf: Decimal(string: "101.333")!) == Decimal(string: "1266.66"))
    }
}
