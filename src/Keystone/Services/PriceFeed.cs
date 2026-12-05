using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.Http;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

namespace Keystone.Services;

/// <summary>A price as quoted: "451.50 CHF at 17:30".</summary>
public sealed record Quote(decimal Price, string Currency, DateTime At);

/// <summary>Where live prices come from; replaced in tests.</summary>
public interface IPriceFeed
{
    /// <summary>A share, fund or ETF by its Yahoo Finance symbol, e.g. "BEKN.SW"; null when unknown.</summary>
    Task<Quote?> ShareAsync(string symbol, CancellationToken cancellation = default);

    /// <summary>Coins by their CoinGecko id ("bitcoin"), priced in francs; unknown ids are left out.</summary>
    Task<IReadOnlyDictionary<string, Quote>> CryptoAsync(IReadOnlyCollection<string> ids, CancellationToken cancellation = default);

    /// <summary>Francs for one unit of <paramref name="currency"/> ("USD" → 0.84); null when unknown.</summary>
    Task<decimal?> ToChfAsync(string currency, CancellationToken cancellation = default);

    /// <summary>The CoinGecko id for what someone typed: "BTC", "btc", "Bitcoin" → "bitcoin"; null when not found.</summary>
    Task<string?> FindCoinAsync(string text, CancellationToken cancellation = default);
}

/// <summary>
/// Prices from Yahoo Finance (shares, funds, exchange rates) and CoinGecko (crypto). Free and without an account;
/// only symbols are sent, never what the household holds. Yahoo's chart endpoint isn't an official API, so
/// failures are expected now and then and reported, not thrown.
/// </summary>
public sealed class OnlinePriceFeed : IPriceFeed
{
    private static readonly HttpClient Http = CreateClient();

    private static HttpClient CreateClient()
    {
        var client = new HttpClient { Timeout = TimeSpan.FromSeconds(15) };
        // Yahoo answers requests without a browser-like agent with an error.
        client.DefaultRequestHeaders.UserAgent.ParseAdd("Mozilla/5.0 (Macintosh) Keystone/1.0");
        return client;
    }

    public async Task<Quote?> ShareAsync(string symbol, CancellationToken cancellation = default)
    {
        var url = $"https://query1.finance.yahoo.com/v8/finance/chart/{Uri.EscapeDataString(symbol.Trim())}?range=1d&interval=1d";
        using var response = await Http.GetAsync(url, cancellation);
        if (!response.IsSuccessStatusCode)
            return null;
        return PriceParsing.YahooChart(await response.Content.ReadAsStringAsync(cancellation));
    }

    public async Task<IReadOnlyDictionary<string, Quote>> CryptoAsync(IReadOnlyCollection<string> ids, CancellationToken cancellation = default)
    {
        if (ids.Count == 0)
            return new Dictionary<string, Quote>();
        var url = "https://api.coingecko.com/api/v3/simple/price?vs_currencies=chf&include_last_updated_at=true&ids=" +
                  Uri.EscapeDataString(string.Join(",", ids.Select(i => i.Trim().ToLowerInvariant()).Distinct()));
        var json = await Http.GetStringAsync(url, cancellation);
        return PriceParsing.CoinGeckoPrices(json);
    }

    public async Task<decimal?> ToChfAsync(string currency, CancellationToken cancellation = default)
    {
        var code = currency.Trim().ToUpperInvariant();
        if (code is "CHF" or "")
            return 1m;
        return (await ShareAsync($"{code}CHF=X", cancellation))?.Price;
    }

    public async Task<string?> FindCoinAsync(string text, CancellationToken cancellation = default)
    {
        if (PriceParsing.KnownCoin(text) is { } known)
            return known;
        var json = await Http.GetStringAsync("https://api.coingecko.com/api/v3/search?query=" + Uri.EscapeDataString(text.Trim()), cancellation);
        return PriceParsing.CoinGeckoSearch(json, text);
    }
}

/// <summary>Reading the price services' answers; kept apart so tests can feed them saved answers.</summary>
public static class PriceParsing
{
    /// <summary>The coins most people type by their ticker.</summary>
    private static readonly Dictionary<string, string> Coins = new(StringComparer.OrdinalIgnoreCase)
    {
        ["BTC"] = "bitcoin", ["ETH"] = "ethereum", ["SOL"] = "solana", ["XRP"] = "ripple", ["ADA"] = "cardano",
        ["DOT"] = "polkadot", ["DOGE"] = "dogecoin", ["LTC"] = "litecoin", ["USDT"] = "tether", ["USDC"] = "usd-coin",
        ["BNB"] = "binancecoin", ["AVAX"] = "avalanche-2", ["LINK"] = "chainlink", ["XLM"] = "stellar", ["TRX"] = "tron",
        ["ATOM"] = "cosmos", ["XMR"] = "monero", ["BCH"] = "bitcoin-cash", ["ALGO"] = "algorand", ["XTZ"] = "tezos",
    };

    public static string? KnownCoin(string text) => Coins.TryGetValue(text.Trim(), out var id) ? id : null;

    /// <summary>Yahoo's chart answer: the latest price, its currency and time. Pence (GBp) become pounds.</summary>
    public static Quote? YahooChart(string json)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var results = doc.RootElement.GetProperty("chart").GetProperty("result");
            if (results.ValueKind != JsonValueKind.Array || results.GetArrayLength() == 0)
                return null;
            var meta = results[0].GetProperty("meta");
            if (!meta.TryGetProperty("regularMarketPrice", out var priceElement) || priceElement.ValueKind != JsonValueKind.Number)
                return null;
            var price = priceElement.GetDecimal();
            var currency = meta.TryGetProperty("currency", out var c) && c.ValueKind == JsonValueKind.String ? c.GetString() ?? "" : "";
            if (currency == "GBp")
                (price, currency) = (price / 100, "GBP");
            var at = meta.TryGetProperty("regularMarketTime", out var t) && t.ValueKind == JsonValueKind.Number
                ? DateTimeOffset.FromUnixTimeSeconds(t.GetInt64()).LocalDateTime
                : DateTime.Now;
            return price > 0 ? new Quote(price, currency.ToUpperInvariant(), at) : null;
        }
        catch (Exception ex) when (ex is JsonException or KeyNotFoundException or InvalidOperationException or FormatException)
        {
            return null;
        }
    }

    /// <summary>CoinGecko's simple price answer: {"bitcoin":{"chf":50030,"last_updated_at":…}}.</summary>
    public static IReadOnlyDictionary<string, Quote> CoinGeckoPrices(string json)
    {
        var prices = new Dictionary<string, Quote>(StringComparer.OrdinalIgnoreCase);
        try
        {
            using var doc = JsonDocument.Parse(json);
            foreach (var coin in doc.RootElement.EnumerateObject())
            {
                if (coin.Value.ValueKind != JsonValueKind.Object || !coin.Value.TryGetProperty("chf", out var chf) || chf.ValueKind != JsonValueKind.Number)
                    continue;
                var at = coin.Value.TryGetProperty("last_updated_at", out var t) && t.ValueKind == JsonValueKind.Number
                    ? DateTimeOffset.FromUnixTimeSeconds(t.GetInt64()).LocalDateTime
                    : DateTime.Now;
                prices[coin.Name] = new Quote(chf.GetDecimal(), "CHF", at);
            }
        }
        catch (JsonException)
        {
            // An error page instead of prices: none.
        }
        return prices;
    }

    /// <summary>
    /// The coin someone meant from CoinGecko's search: the best-ranked coin whose ticker matches, else one whose id
    /// or name does. Results come ordered by market size, so "SOL" finds Solana, not a smaller namesake.
    /// </summary>
    public static string? CoinGeckoSearch(string json, string text)
    {
        var wanted = text.Trim();
        try
        {
            using var doc = JsonDocument.Parse(json);
            var coins = doc.RootElement.GetProperty("coins").EnumerateArray()
                .Select(c => (Id: Str(c, "id"), Symbol: Str(c, "symbol"), Name: Str(c, "name")))
                .Where(c => c.Id != "")
                .ToList();
            bool Same(string a) => string.Equals(a, wanted, StringComparison.OrdinalIgnoreCase);
            return coins.FirstOrDefault(c => Same(c.Symbol)).Id is { Length: > 0 } bySymbol ? bySymbol
                : coins.FirstOrDefault(c => Same(c.Id) || Same(c.Name)).Id is { Length: > 0 } byName ? byName
                : null;
        }
        catch (Exception ex) when (ex is JsonException or KeyNotFoundException or InvalidOperationException)
        {
            return null;
        }

        static string Str(JsonElement e, string name) =>
            e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString() ?? "" : "";
    }
}
