using System;
using System.Collections.Generic;
using System.Linq;
using Keystone.Localization;

namespace Keystone.Models;

/// <remarks>Stored by name, so new values need no migration; new ones go at the end (the form lists them by number).</remarks>
public enum AssetKind { Securities, Crypto, Property, Vehicle, Valuables, LoanGiven, Other, Shares }

/// <summary>
/// Something the household owns that isn't cash in an account or retirement savings: a securities account, crypto,
/// a flat, a car. Its worth is kept as a list of values over time, entered when a statement or estimate comes.
/// </summary>
public class Asset
{
    public int Id { get; set; }

    /// <summary>Where the row was put by dragging; 0 for rows never moved by hand.</summary>
    public int SortOrder { get; set; }

    public string Name { get; set; } = "";

    public AssetKind Kind { get; set; }

    /// <summary>The bank, broker or exchange, e.g. "PostFinance", "Swissquote"; empty for a car or a painting.</summary>
    public string Institution { get; set; } = "";

    /// <summary>The household member it belongs to; null for the whole household.</summary>
    public int? PersonId { get; set; }

    public string Notes { get; set; } = "";

    /// <summary>Sold or given away on this day; it counts until then.</summary>
    public DateOnly? SoldOn { get; set; }

    public List<AssetValue> Values { get; set; } = [];

    /// <summary>
    /// For live prices: the share, fund or ETF as Yahoo Finance knows it ("BEKN.SW" for BEKB on SIX, "AAPL"), or the
    /// coin as CoinGecko knows it ("bitcoin"). Empty when the value is entered by hand.
    /// </summary>
    public string Symbol { get; set; } = "";

    /// <summary>Shares or coins bought, granted or vesting (positive) and sold (negative), each on its day.</summary>
    public List<AssetUnits> Units { get; set; } = [];

    /// <summary>The last price fetched, in the currency it is quoted in.</summary>
    public decimal? LastPrice { get; set; }

    /// <summary>"CHF", "USD", "EUR"…</summary>
    public string PriceCurrency { get; set; } = "";

    /// <summary>The last price in francs, which the value is counted with.</summary>
    public decimal? LastPriceChf { get; set; }

    public DateTime? PriceUpdatedAt { get; set; }

    /// <summary>Valued by its price and how many are held, rather than by hand.</summary>
    public bool HasLivePrice => Symbol != "" && IsPriced(Kind);

    /// <summary>Kinds that can follow a market price: one share, fund or ETF, and crypto.</summary>
    public static bool IsPriced(AssetKind kind) => kind is AssetKind.Shares or AssetKind.Crypto;

    /// <summary>
    /// How many are held on a day. Units dated later (RSUs not vested yet, a purchase still to settle) don't count yet.
    /// </summary>
    public decimal UnitsOn(DateOnly date) => Units.Where(u => u.Date <= date).Sum(u => u.Units);

    /// <summary>Units still to come after <paramref name="date"/>, e.g. RSUs vesting later.</summary>
    public decimal UnitsLater(DateOnly date) => Units.Where(u => u.Date > date && u.Units > 0).Sum(u => u.Units);

    /// <summary>The next units to come, e.g. the next RSU vesting.</summary>
    public AssetUnits? NextUnits(DateOnly date) => Units.Where(u => u.Date > date && u.Units > 0).OrderBy(u => u.Date).FirstOrDefault();

    /// <summary>The value on a day: the latest one entered on or before it, and nothing once sold.</summary>
    public decimal ValueOn(DateOnly date) =>
        SoldOn is { } sold && sold <= date ? 0 : Values.Where(v => v.Date <= date).OrderBy(v => v.Date).ThenBy(v => v.Id).LastOrDefault()?.Value ?? 0;

    public AssetValue? Latest => Values.OrderBy(v => v.Date).ThenBy(v => v.Id).LastOrDefault();

    public static string KindName(AssetKind kind) => Loc.T(kind switch
    {
        AssetKind.Securities => "Securities account",
        AssetKind.Crypto => "Crypto",
        AssetKind.Property => "Property",
        AssetKind.Vehicle => "Vehicle",
        AssetKind.Valuables => "Valuables",
        AssetKind.LoanGiven => "Money lent",
        AssetKind.Shares => "Shares or fund",
        _ => "Other",
    });
}

/// <summary>What an asset was worth on a day, e.g. from a depot statement or the car's resale value.</summary>
public class AssetValue
{
    public int Id { get; set; }

    public int AssetId { get; set; }

    public DateOnly Date { get; set; }

    public decimal Value { get; set; }

    public string Note { get; set; } = "";
}

/// <summary>
/// Shares or coins that came or went on a day: bought, granted or vesting (RSUs), or sold (negative).
/// A date in the future is a vesting still to come.
/// </summary>
public class AssetUnits
{
    public int Id { get; set; }

    public int AssetId { get; set; }

    public DateOnly Date { get; set; }

    public decimal Units { get; set; }

    /// <summary>"Vesting", "Bought", "Sold"…</summary>
    public string Note { get; set; } = "";
}
