import Foundation

/// A price as quoted: 451.50 CHF at 17:30 (S-062).
public struct Quote: Sendable, Equatable {
    public var price: Decimal
    public var currency: String
    public var at: Date

    public init(price: Decimal, currency: String, at: Date) {
        self.price = price
        self.currency = currency
        self.at = at
    }
}

/// Where live prices come from: Yahoo Finance and CoinGecko in the app, a fake in tests and the self-test.
public protocol PriceFeed: Sendable {
    /// A share, fund or ETF by its Yahoo Finance symbol ("NESN.SW"); nil when unknown.
    func share(_ symbol: String) async throws -> Quote?
    /// Coins by their CoinGecko id ("bitcoin"), in francs; unknown ids are left out.
    func crypto(_ ids: [String]) async throws -> [String: Quote]
    /// Francs for one unit of a currency ("USD" → 0.84); nil when unknown.
    func toCHF(_ currency: String) async throws -> Decimal?
}

/// Prices from Yahoo Finance (shares, funds, exchange rates) and CoinGecko (crypto). Free and without an account;
/// only symbols are sent, never what the household holds. Yahoo's chart endpoint isn't an official API, so it
/// fails now and then: callers report that and keep the last values.
public struct OnlinePrices: PriceFeed {
    public init() {}

    public func share(_ symbol: String) async throws -> Quote? {
        let code = symbol.trimmingCharacters(in: .whitespaces)
        guard let escaped = code.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(escaped)?range=1d&interval=1d")
        else { return nil }
        let (data, response) = try await Self.get(url)
        guard (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? false else { return nil }
        return PriceParsing.yahooChart(data)
    }

    public func crypto(_ ids: [String]) async throws -> [String: Quote] {
        let wanted = Array(Set(ids.map { $0.trimmingCharacters(in: .whitespaces).lowercased() })).sorted()
        guard !wanted.isEmpty else { return [:] }
        var parts = URLComponents(string: "https://api.coingecko.com/api/v3/simple/price")!
        parts.queryItems = [.init(name: "vs_currencies", value: "chf"), .init(name: "include_last_updated_at", value: "true"),
                            .init(name: "ids", value: wanted.joined(separator: ","))]
        let (data, response) = try await Self.get(parts.url!)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return PriceParsing.coinGecko(data)
    }

    public func toCHF(_ currency: String) async throws -> Decimal? {
        let code = currency.trimmingCharacters(in: .whitespaces).uppercased()
        if code.isEmpty || code == "CHF" { return 1 }
        return try await share("\(code)CHF=X")?.price
    }

    private static func get(_ url: URL) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url, timeoutInterval: 15)
        // Yahoo answers requests without a browser-like agent with an error.
        request.setValue("Mozilla/5.0 (Macintosh) Keystone/1.0", forHTTPHeaderField: "User-Agent")
        return try await URLSession.shared.data(for: request)
    }
}

/// Reading the price services' answers; apart so tests can feed them saved answers.
public enum PriceParsing {
    /// The coins most people type by their ticker.
    static let coins: [String: String] = [
        "BTC": "bitcoin", "ETH": "ethereum", "SOL": "solana", "XRP": "ripple", "ADA": "cardano", "DOT": "polkadot",
        "DOGE": "dogecoin", "LTC": "litecoin", "USDT": "tether", "USDC": "usd-coin", "BNB": "binancecoin",
        "AVAX": "avalanche-2", "LINK": "chainlink", "XLM": "stellar", "TRX": "tron", "ATOM": "cosmos", "XMR": "monero",
        "BCH": "bitcoin-cash", "ALGO": "algorand", "XTZ": "tezos",
    ]

    /// CoinGecko's id for what someone typed: "BTC" → "bitcoin"; anything else is taken as the id itself.
    public static func coinID(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        return coins[trimmed.uppercased()] ?? trimmed.lowercased()
    }

    /// Yahoo's chart answer: the latest price, its currency and time. Pence (GBp) become pounds.
    public static func yahooChart(_ data: Data) -> Quote? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chart = root["chart"] as? [String: Any], let results = chart["result"] as? [[String: Any]],
              let meta = results.first?["meta"] as? [String: Any],
              let number = meta["regularMarketPrice"] as? NSNumber else { return nil }
        var price = decimal(number)
        var currency = (meta["currency"] as? String) ?? ""
        if currency == "GBp" { (price, currency) = (price / 100, "GBP") }
        let at = (meta["regularMarketTime"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? .now
        return price > 0 ? Quote(price: price, currency: currency.uppercased(), at: at) : nil
    }

    /// CoinGecko's simple price answer: {"bitcoin":{"chf":50030,"last_updated_at":…}}.
    public static func coinGecko(_ data: Data) -> [String: Quote] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        var prices: [String: Quote] = [:]
        for (id, value) in root {
            guard let coin = value as? [String: Any], let chf = coin["chf"] as? NSNumber else { continue }
            let at = (coin["last_updated_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? .now
            prices[id.lowercased()] = Quote(price: decimal(chf), currency: "CHF", at: at)
        }
        return prices
    }

    /// NSNumber → Decimal through its text, so 451.5 stays 451.5 and doesn't pick up binary noise.
    private static func decimal(_ number: NSNumber) -> Decimal {
        Decimal(string: number.stringValue, locale: Locale(identifier: "en_US_POSIX")) ?? number.decimalValue
    }
}

/// One asset to price: its key, kind and symbol.
public struct PricedAsset: Sendable, Equatable {
    public var key: String
    public var symbol: String
    public var isCrypto: Bool

    public init(key: String, symbol: String, isCrypto: Bool) {
        self.key = key
        self.symbol = symbol
        self.isCrypto = isCrypto
    }
}

/// What one round of fetching found.
public struct PriceUpdate: Sendable, Equatable {
    /// Per asset key: the quote and its price in francs.
    public var prices: [String: (quote: Quote, chf: Decimal)]
    /// Symbols no price was found for.
    public var missing: [String]
    /// Why a source couldn't be reached, when one couldn't.
    public var problem: String?

    public init(prices: [String: (quote: Quote, chf: Decimal)] = [:], missing: [String] = [], problem: String? = nil) {
        self.prices = prices
        self.missing = missing
        self.problem = problem
    }

    /// Nothing came through and a source failed: most likely no connection.
    public var failed: Bool { prices.isEmpty && problem != nil }

    public static func == (a: PriceUpdate, b: PriceUpdate) -> Bool {
        a.missing == b.missing && a.problem == b.problem && a.prices.keys.sorted() == b.prices.keys.sorted()
            && a.prices.allSatisfy { b.prices[$0.key]?.quote == $0.value.quote && b.prices[$0.key]?.chf == $0.value.chf }
    }
}

public enum LivePrices {
    /// Fetches every asset's price and converts it to francs. Each source fails on its own: a busy crypto service
    /// doesn't stop share prices, and one unknown symbol not the rest.
    public static func fetch(_ assets: [PricedAsset], from feed: any PriceFeed) async -> PriceUpdate {
        var problem: String?
        func ask<T>(_ fetch: () async throws -> T) async -> T? {
            do { return try await fetch() } catch {
                problem = problem ?? error.localizedDescription
                return nil
            }
        }
        let coinIDs = assets.filter(\.isCrypto).map { PriceParsing.coinID($0.symbol) }
        let coins = coinIDs.isEmpty ? [:] : (await ask { try await feed.crypto(coinIDs) } ?? [:])
        var rates: [String: Decimal?] = [:]
        var prices: [String: (quote: Quote, chf: Decimal)] = [:]
        var missing: [String] = []
        for asset in assets {
            if asset.isCrypto {
                if let quote = coins[PriceParsing.coinID(asset.symbol)] {
                    prices[asset.key] = (quote, quote.price)
                } else {
                    missing.append(asset.symbol)
                }
                continue
            }
            guard let quote = await ask({ try await feed.share(asset.symbol) }) ?? nil else {
                missing.append(asset.symbol)
                continue
            }
            if rates[quote.currency] == nil {
                let rate = await ask { try await feed.toCHF(quote.currency) } ?? nil
                rates[quote.currency] = .some(rate)
            }
            if let rate = rates[quote.currency] ?? nil {
                prices[asset.key] = (quote, quote.price * rate)
            } else {
                missing.append(asset.symbol)
            }
        }
        return PriceUpdate(prices: prices, missing: missing, problem: problem)
    }

    /// Today's value of a holding: units held today × the price in francs, to the centime.
    public static func value(units: Decimal, chf: Decimal) -> Decimal {
        var product = units * chf, rounded = Decimal()
        NSDecimalRound(&rounded, &product, 2, .plain)
        return rounded
    }
}
