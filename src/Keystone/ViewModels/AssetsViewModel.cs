using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using Keystone.Localization;
using Keystone.Models;
using Keystone.Services;

namespace Keystone.ViewModels;

/// <summary>One asset on the Assets page: what it is, whose, what it is worth and how that changed.</summary>
public sealed record AssetRow(Asset Asset, string PersonName, DateOnly Today)
{
    public string Name => Asset.Name;

    public string DetailText => string.Join(" · ",
        new[] { Asset.KindName(Asset.Kind), Asset.Institution, Asset.HasLivePrice ? Asset.Symbol : "" }.Where(s => s != ""));

    /// <summary>"120 × CHF 451.50" for shares and coins with a price.</summary>
    public string UnitsText => !Asset.HasLivePrice ? ""
        : Asset.LastPrice is { } price
            ? $"{Format.Units(Asset.UnitsOn(Today))} × {Format.Price(price, Asset.PriceCurrency)}"
            : Loc.F("{0} held · no price yet", Format.Units(Asset.UnitsOn(Today)));

    public bool HasUnitsText => UnitsText != "";

    /// <summary>"40 more vest on 01 Mar 2027 · about CHF 18'060": RSUs or other units still to come.</summary>
    public string VestingText
    {
        get
        {
            if (IsSold || Asset.NextUnits(Today) is not { } next)
                return "";
            var later = Asset.UnitsLater(Today);
            var worth = Asset.LastPriceChf is { } price ? " · " + Loc.F("about {0}", Format.Money(later * price)) : "";
            return later == next.Units
                ? Loc.F("{0} more vest on {1}", Format.Units(later), Format.Date(next.Date)) + worth
                : Loc.F("{0} more to vest, the next {1} on {2}", Format.Units(later), Format.Units(next.Units), Format.Date(next.Date)) + worth;
        }
    }

    public bool HasVestingText => VestingText != "";

    public bool IsShared => Asset.PersonId is null;

    public bool IsSold => Asset.SoldOn is { } sold && sold <= Today;

    public decimal Value => Asset.ValueOn(Today);

    public string ValueText => IsSold ? Loc.F("Sold {0}", Format.Date(Asset.SoldOn!.Value)) : Format.Money(Value);

    /// <summary>"as of 31 Oct 2026", "price 17:30", or a nudge when the last value is over a year old.</summary>
    public string AsOfText => Asset.HasLivePrice && Asset.PriceUpdatedAt is { } at
        ? Loc.F("price {0}", DateOnly.FromDateTime(at) == Today ? at.ToString("t", System.Globalization.CultureInfo.CurrentCulture) : Format.Date(DateOnly.FromDateTime(at)))
        : Asset.Latest is not { } latest
        ? Loc.T("No value yet")
        : IsStale ? Loc.F("Value from {0}: time to update it", Format.Date(latest.Date)) : Loc.F("as of {0}", Format.Date(latest.Date));

    public bool IsStale => !IsSold && !Asset.HasLivePrice && (Asset.Latest is null || Asset.Latest.Date < Today.AddYears(-1));

    private (AssetValue Last, AssetValue Before)? LastTwo =>
        Asset.Values.OrderBy(v => v.Date).ThenBy(v => v.Id).TakeLast(2).ToList() is [var before, var last] ? (last, before) : null;

    /// <summary>"+CHF 1'200 since 30 Sep 2026" against the value before.</summary>
    public string ChangeText => LastTwo is { } two && !IsSold
        ? Loc.F("{0} since {1}", Format.SignedMoney(two.Last.Value - two.Before.Value), Format.Date(two.Before.Date))
        : "";

    public bool HasChange => ChangeText != "";

    public bool IsUp => LastTwo is { } two && two.Last.Value > two.Before.Value;

    public bool IsDown => LastTwo is { } two && two.Last.Value < two.Before.Value;
}

/// <summary>One value in an asset's history, in its form.</summary>
public sealed record AssetValueRow(AssetValue Entry, string ChangeText)
{
    public string DateText => Format.Date(Entry.Date);

    public string ValueText => Format.Money(Entry.Value);

    public string Note => Entry.Note;

    public bool HasNote => Entry.Note != "";
}

/// <summary>Shares or coins that came or went on a day, in an asset's form; later ones are still to vest.</summary>
public sealed record AssetUnitsRow(AssetUnits Entry, DateOnly Today)
{
    public string DateText => Format.Date(Entry.Date);

    public string UnitsText => (Entry.Units > 0 ? "+" : "−") + Format.Units(Math.Abs(Entry.Units));

    public string Note => Entry.Date > Today ? string.Join(" · ", new[] { Loc.T("still to vest"), Entry.Note }.Where(s => s != "")) : Entry.Note;

    public bool HasNote => Note != "";

    public bool IsLater => Entry.Date > Today;
}

/// <summary>
/// The Assets page: investments, crypto, property, vehicles and other things of value, each with its value over
/// time. They count in net worth (Planning) and in the Taxes page's assets on 31 December.
/// </summary>
/// <remarks>Its own view model; shared things (people, notices, net worth) come from the main one.</remarks>
public sealed partial class AssetsViewModel(MainViewModel main) : ViewModelBase
{
    /// <summary>Every asset, sold ones too.</summary>
    internal List<Asset> All { get; } = [];

    public IReadOnlyList<string> AssetKindNames => Enum.GetValues<AssetKind>().Select(Asset.KindName).ToList();

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasAssetRows))]
    public partial IReadOnlyList<AssetRow> AssetRows { get; set; } = [];

    public bool HasAssetRows => AssetRows.Count > 0;

    [ObservableProperty]
    public partial string AssetsTotalText { get; set; } = "";

    [ObservableProperty]
    public partial string AssetsChangeText { get; set; } = "";

    [ObservableProperty]
    public partial bool AssetsAreDown { get; set; }

    /// <summary>"Securities CHF 48'000 · Crypto CHF 3'200 · Vehicle CHF 14'000".</summary>
    [ObservableProperty]
    public partial string AssetsByKindText { get; set; } = "";

    [ObservableProperty]
    public partial string NetWorthWithAssetsText { get; set; } = "";

    internal async Task LoadAssetsAsync()
    {
        All.Clear();
        All.AddRange(await main.repository.GetAssetsAsync());
        RefreshAssets();
    }

    /// <summary>What all assets were worth on a day (sold ones no longer count).</summary>
    internal decimal AssetsOn(DateOnly date) => All.Sum(a => a.ValueOn(date));

    internal void RefreshAssets()
    {
        AssetRows = main.Sorted("assets", All
                .Where(a => main.InView(a.PersonId))
                .OrderBy(a => a.SoldOn is { } sold && sold <= MainViewModel.Today)
                .ThenByDescending(a => a.ValueOn(MainViewModel.Today))
                .Select(a => new AssetRow(a, a.PersonId is null ? Loc.T(PersonOption.SharedName) : main.PersonName(a.PersonId), MainViewModel.Today)),
            r => r.Asset.SortOrder,
            new SortKey<AssetRow>("name", r => r.Name),
            new SortKey<AssetRow>("kind", r => r.DetailText),
            new SortKey<AssetRow>("person", r => r.PersonName),
            new SortKey<AssetRow>("value", r => r.Value, DescendingFirst: true));

        var now = AssetsOn(MainViewModel.Today);
        var yearAgo = AssetsOn(MainViewModel.Today.AddYears(-1));
        AssetsTotalText = Format.Money(now);
        AssetsChangeText = All.Count == 0 ? Loc.T("Add a securities account, crypto, property or a car")
            : Loc.F("{0} in the last 12 months", Format.SignedMoney(now - yearAgo));
        AssetsAreDown = now < yearAgo;
        AssetsByKindText = string.Join(" · ", All.Where(a => a.ValueOn(MainViewModel.Today) != 0)
            .GroupBy(a => a.Kind).OrderByDescending(g => g.Sum(a => a.ValueOn(MainViewModel.Today)))
            .Select(g => $"{Asset.KindName(g.Key)} {Format.Money(g.Sum(a => a.ValueOn(MainViewModel.Today)))}"));
        NetWorthWithAssetsText = Format.Money(main.Planning.NetWorthOn(MainViewModel.Today));
    }

    /// <summary>After an asset changed: the page, net worth and the tax year's assets.</summary>
    private void AssetsChanged()
    {
        RefreshAssets();
        main.Planning.RefreshNetWorth();
        main.RefreshTaxes();
    }

    // ── Live prices ─────────────────────────────────────────────────────────

    /// <summary>Where prices come from; tests put in a fake.</summary>
    internal IPriceFeed Prices { get; set; } = new OnlinePriceFeed();

    /// <summary>How often prices are fetched while Keystone is open, and the least time between two fetches.</summary>
    private static readonly TimeSpan PriceInterval = TimeSpan.FromMinutes(30);

    private static readonly TimeSpan PriceGap = TimeSpan.FromMinutes(10);

    /// <summary>Fetch share and crypto prices; off until the owner turns it on, as it reaches the internet.</summary>
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(PricedValueHint))]
    public partial bool LivePricesOn { get; set; }

    [ObservableProperty]
    public partial string PriceStatusText { get; set; } = "";

    [ObservableProperty]
    public partial bool HasPriceProblem { get; set; }

    [ObservableProperty]
    public partial bool IsFetchingPrices { get; set; }

    private bool _applyingPriceSetting;
    private bool _priceLoopStarted;
    private DateTime? _lastPriceFetch;

    internal void ApplyLivePrices(bool on)
    {
        _applyingPriceSetting = true;
        LivePricesOn = on;
        _applyingPriceSetting = false;
    }

    partial void OnLivePricesOnChanged(bool value)
    {
        if (!value)
        {
            PriceStatusText = "";
            HasPriceProblem = false;
        }
        if (_applyingPriceSetting)
            return;
        _ = SaveLivePricesAsync(value);
    }

    private async Task SaveLivePricesAsync(bool on)
    {
        try
        {
            await main.repository.SetLivePricesAsync(on);
        }
        catch (Exception ex)
        {
            main.ErrorMessage = Loc.F("Could not save: {0}", ex.Message);
        }
        if (on)
            await RefreshPricesAsync(force: true);
    }

    /// <summary>Fetches prices now and then every 30 minutes while Keystone is open (when live prices are on).</summary>
    internal void StartPriceUpdates()
    {
        if (_priceLoopStarted)
            return;
        _priceLoopStarted = true;
        _ = PriceLoopAsync();
    }

    private async Task PriceLoopAsync()
    {
        using var timer = new PeriodicTimer(PriceInterval);
        do
        {
            await RefreshPricesAsync(force: false);
        } while (await timer.WaitForNextTickAsync());
    }

    [RelayCommand]
    private Task RefreshPricesNowAsync() => RefreshPricesAsync(force: true);

    /// <summary>
    /// Fetches the price of every share and coin held, converts it to francs and records today's value
    /// (number held today × price). Prices that can't be found are named; the rest still update.
    /// </summary>
    internal async Task RefreshPricesAsync(bool force)
    {
        if (!LivePricesOn || IsFetchingPrices)
            return;
        if (!force && _lastPriceFetch is { } last && DateTime.Now - last < PriceGap)
            return;
        var today = MainViewModel.Today;
        var priced = All.Where(a => a.HasLivePrice && !(a.SoldOn is { } sold && sold <= today)).ToList();
        if (priced.Count == 0)
        {
            PriceStatusText = Loc.T("Add shares or crypto with their symbol to follow their price.");
            HasPriceProblem = false;
            return;
        }

        IsFetchingPrices = true;
        var missing = new List<string>();
        string? problem = null;
        // Each source on its own: a busy crypto service doesn't stop share prices, and one bad symbol not the rest.
        async Task<T?> Ask<T>(Func<Task<T>> fetch)
        {
            try
            {
                return await fetch();
            }
            catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or IOException)
            {
                problem ??= ex.Message;
                return default;
            }
        }
        try
        {
            var coins = priced.Where(a => a.Kind == AssetKind.Crypto).Select(a => a.Symbol).Distinct().ToList();
            var coinPrices = coins.Count > 0 ? await Ask(() => Prices.CryptoAsync(coins)) : null;
            var rates = new Dictionary<string, decimal?>(StringComparer.OrdinalIgnoreCase);
            foreach (var asset in priced)
            {
                Quote? quote;
                decimal? chf = null;
                if (asset.Kind == AssetKind.Crypto)
                {
                    quote = coinPrices is not null && coinPrices.TryGetValue(asset.Symbol, out var coin) ? coin : null;
                    chf = quote?.Price;
                }
                else
                {
                    quote = await Ask(() => Prices.ShareAsync(asset.Symbol));
                    if (quote is not null)
                    {
                        if (!rates.TryGetValue(quote.Currency, out var rate))
                        {
                            var currency = quote.Currency;
                            rates[currency] = rate = await Ask(() => Prices.ToChfAsync(currency));
                        }
                        chf = rate is { } r ? quote.Price * r : null;
                    }
                }
                if (quote is null || chf is null)
                {
                    missing.Add(asset.Symbol);
                    continue;
                }
                asset.LastPrice = quote.Price;
                asset.PriceCurrency = quote.Currency;
                asset.LastPriceChf = chf;
                asset.PriceUpdatedAt = quote.At;
                await SaveAssetFieldsAsync(asset);
                await SetTodaysValueAsync(asset);
            }
        }
        catch (Exception ex)
        {
            PriceStatusText = Loc.F("Couldn’t save the prices: {0}", ex.Message);
            HasPriceProblem = true;
            return;
        }
        finally
        {
            IsFetchingPrices = false;
        }

        if (missing.Count == priced.Count && problem is not null)
        {
            // Nothing came through: most likely no connection. Values stay as they were.
            PriceStatusText = Loc.F("Couldn’t update prices: {0}", problem);
            HasPriceProblem = true;
            AssetsChanged();
            return;
        }

        _lastPriceFetch = DateTime.Now;
        var time = DateTime.Now.ToString("t", System.Globalization.CultureInfo.CurrentCulture);
        PriceStatusText = missing.Count == 0
            ? Loc.F("Prices updated at {0} · from Yahoo Finance and CoinGecko", time)
            : problem is null
                ? Loc.F("Prices updated at {0}; no price found for {1}", time, string.Join(", ", missing))
                : Loc.F("Prices updated at {0}; not for {1}: {2}", time, string.Join(", ", missing), problem);
        HasPriceProblem = missing.Count > 0;
        AssetsChanged();
    }

    /// <summary>Saves an asset's own fields (price, symbol…) without touching its values and units.</summary>
    private async Task SaveAssetFieldsAsync(Asset asset)
    {
        var (values, units) = (asset.Values, asset.Units);
        asset.Values = [];
        asset.Units = [];
        try
        {
            await main.repository.SaveAsync(asset, isNew: false);
        }
        finally
        {
            (asset.Values, asset.Units) = (values, units);
        }
    }

    /// <summary>Today's value from how many are held and the last price: one value a day, replaced as the price moves.</summary>
    private async Task SetTodaysValueAsync(Asset asset)
    {
        if (asset.LastPriceChf is not { } price || asset.LastPrice is not { } quoted)
            return;
        var today = MainViewModel.Today;
        var units = asset.UnitsOn(today);
        var sameDay = asset.Values.FirstOrDefault(v => v.Date == today);
        var entry = sameDay ?? new AssetValue { AssetId = asset.Id, Date = today };
        entry.Value = Math.Round(units * price, 2);
        entry.Note = $"{Format.Units(units)} × {Format.Price(quoted, asset.PriceCurrency)}";
        await main.repository.SaveAsync(entry, isNew: sameDay is null);
        if (sameDay is null)
            asset.Values.Add(entry);
    }

    // ── The form ────────────────────────────────────────────────────────────

    [ObservableProperty]
    public partial bool IsAssetPanelOpen { get; set; }

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(AssetFormTitle), nameof(IsEditingAsset))]
    public partial Asset? EditingAsset { get; set; }

    public string AssetFormTitle => Loc.T(EditingAsset is null ? "Add asset" : "Edit asset");

    public bool IsEditingAsset => EditingAsset is not null;

    [ObservableProperty]
    public partial string AssetName { get; set; } = "";

    [ObservableProperty]
    public partial int AssetKindIndex { get; set; }

    [ObservableProperty]
    public partial string AssetInstitution { get; set; } = "";

    [ObservableProperty]
    public partial PersonOption AssetPerson { get; set; } = PersonOption.Shared;

    [ObservableProperty]
    public partial string AssetNotes { get; set; } = "";

    [ObservableProperty]
    public partial DateTime? AssetSoldOn { get; set; }

    /// <summary>A new value to record, e.g. from today's depot statement.</summary>
    [ObservableProperty]
    public partial decimal? AssetValueAmount { get; set; }

    [ObservableProperty]
    public partial DateTime? AssetValueDate { get; set; } = DateTime.Today;

    [ObservableProperty]
    public partial string AssetValueNote { get; set; } = "";

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasAssetValueRows))]
    public partial IReadOnlyList<AssetValueRow> AssetValueRows { get; set; } = [];

    public bool HasAssetValueRows => AssetValueRows.Count > 0;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasAssetError))]
    public partial string? AssetError { get; set; }

    public bool HasAssetError => !string.IsNullOrEmpty(AssetError);

    /// <summary>Property counts in the tax return at its tax value, not what it would sell for.</summary>
    public bool AssetIsProperty => AssetKindIndex == (int)AssetKind.Property;

    /// <summary>Shares and crypto can follow a market price.</summary>
    public bool AssetIsPriced => Enum.IsDefined((AssetKind)AssetKindIndex) && Asset.IsPriced((AssetKind)AssetKindIndex);

    /// <summary>The value comes from the price and the units, so the box for a value by hand is hidden.</summary>
    public bool AssetFollowsPrice => AssetIsPriced && !string.IsNullOrWhiteSpace(AssetSymbol);

    public bool ShowsAssetValueBox => !AssetFollowsPrice;

    partial void OnAssetKindIndexChanged(int value)
    {
        OnPropertyChanged(nameof(AssetIsProperty));
        OnPropertyChanged(nameof(AssetIsPriced));
        OnPropertyChanged(nameof(AssetFollowsPrice));
        OnPropertyChanged(nameof(ShowsAssetValueBox));
        OnPropertyChanged(nameof(AssetSymbolHint));
    }

    /// <summary>The share's symbol on Yahoo Finance, or the coin's ticker or name.</summary>
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(AssetFollowsPrice), nameof(ShowsAssetValueBox))]
    public partial string AssetSymbol { get; set; } = "";

    public string AssetSymbolHint => AssetKindIndex == (int)AssetKind.Crypto
        ? Loc.T("e.g. BTC, ETH or Solana")
        : Loc.T("As on Yahoo Finance: Swiss shares end in .SW, e.g. BEKN.SW for BEKB, NESN.SW; or AAPL, VWRL.SW");

    public string PricedValueHint => LivePricesOn
        ? Loc.T("Its value is the number held today × the price, updated every 30 minutes. Units dated later (RSUs still to vest) count from their day.")
        : Loc.T("Live prices are off: turn them on on this page to value it by its price. Until then the last price fetched is used.");

    /// <summary>Units in the form, saved with the asset.</summary>
    private List<AssetUnits> _formUnits = [];

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasAssetUnitsRows), nameof(AssetUnitsTotalText))]
    public partial IReadOnlyList<AssetUnitsRow> AssetUnitsRows { get; set; } = [];

    public bool HasAssetUnitsRows => AssetUnitsRows.Count > 0;

    /// <summary>"120 held today · 80 more to vest".</summary>
    public string AssetUnitsTotalText
    {
        get
        {
            var today = MainViewModel.Today;
            var now = _formUnits.Where(u => u.Date <= today).Sum(u => u.Units);
            var later = _formUnits.Where(u => u.Date > today && u.Units > 0).Sum(u => u.Units);
            return later > 0 ? Loc.F("{0} held today · {1} more to vest", Format.Units(now), Format.Units(later))
                : Loc.F("{0} held today", Format.Units(now));
        }
    }

    /// <summary>Shares or coins to add: bought or vesting (positive), sold (negative).</summary>
    [ObservableProperty]
    public partial decimal? NewUnits { get; set; }

    [ObservableProperty]
    public partial DateTime? NewUnitsDate { get; set; } = DateTime.Today;

    [ObservableProperty]
    public partial string NewUnitsNote { get; set; } = "";

    private void RefreshAssetUnitsRows() =>
        AssetUnitsRows = _formUnits.OrderByDescending(u => u.Date).ThenByDescending(u => u.Id)
            .Select(u => new AssetUnitsRow(u, MainViewModel.Today)).ToList();

    /// <summary>Adds the units typed in to the list (saved with the asset).</summary>
    [RelayCommand]
    private void AddUnits()
    {
        AssetError = null;
        if (NewUnits is not { } units || units == 0)
        {
            AssetError = Loc.T("Enter how many: e.g. 40 for a vesting or purchase, −10 for a sale.");
            return;
        }
        _formUnits.Add(new AssetUnits
        {
            Date = DateOnly.FromDateTime(NewUnitsDate ?? DateTime.Today), Units = units, Note = NewUnitsNote.Trim(),
        });
        NewUnits = null;
        NewUnitsNote = "";
        RefreshAssetUnitsRows();
    }

    [RelayCommand]
    private void RemoveUnits(AssetUnitsRow row)
    {
        _formUnits.Remove(row.Entry);
        RefreshAssetUnitsRows();
    }

    [RelayCommand]
    internal void NewAsset()
    {
        main.CloseOtherPanels();
        EditingAsset = null;
        AssetName = "";
        AssetKindIndex = 0;
        AssetInstitution = "";
        AssetPerson = PersonOption.Shared;
        AssetNotes = "";
        AssetSoldOn = null;
        AssetValueAmount = null;
        AssetValueDate = DateTime.Today;
        AssetValueNote = "";
        AssetValueRows = [];
        AssetSymbol = "";
        _formUnits = [];
        RefreshAssetUnitsRows();
        NewUnits = null;
        NewUnitsDate = DateTime.Today;
        NewUnitsNote = "";
        AssetError = null;
        IsAssetPanelOpen = true;
    }

    /// <summary>Opens an asset to change it or record its new value (the value field is ready for today's).</summary>
    [RelayCommand]
    private void EditAsset(Asset asset)
    {
        NewAsset();
        EditingAsset = asset;
        AssetName = asset.Name;
        AssetKindIndex = (int)asset.Kind;
        AssetInstitution = asset.Institution;
        AssetPerson = main.PersonOptions.FirstOrDefault(o => o.Id == asset.PersonId) ?? PersonOption.Shared;
        AssetNotes = asset.Notes;
        AssetSoldOn = asset.SoldOn?.ToDateTime(TimeOnly.MinValue);
        AssetSymbol = asset.Symbol;
        _formUnits = asset.Units.ToList();
        RefreshAssetUnitsRows();
        RefreshAssetValueRows(asset);
    }

    private void RefreshAssetValueRows(Asset asset)
    {
        var values = asset.Values.OrderByDescending(v => v.Date).ThenByDescending(v => v.Id).ToList();
        AssetValueRows = values.Select((v, i) => new AssetValueRow(v,
            i + 1 < values.Count ? Format.SignedMoney(v.Value - values[i + 1].Value) : "")).ToList();
    }

    [RelayCommand]
    private async Task SaveAssetAsync()
    {
        AssetError = null;
        if (string.IsNullOrWhiteSpace(AssetName))
        {
            AssetError = Loc.T("Enter a name, e.g. “ETF depot” or “Car”.");
            return;
        }
        // Units typed but not yet added count too, so "120" and Save is enough.
        if (AssetFollowsPrice && NewUnits is { } pending && pending != 0)
            AddUnits();
        if (AssetFollowsPrice && _formUnits.Count == 0)
        {
            AssetError = Loc.T("Enter how many you hold, e.g. 120 shares; RSUs still to vest with their vesting date.");
            return;
        }
        if (EditingAsset is null && !AssetFollowsPrice && AssetValueAmount is null)
        {
            AssetError = Loc.T("Enter what it is worth today.");
            return;
        }

        var kind = Enum.IsDefined((AssetKind)AssetKindIndex) ? (AssetKind)AssetKindIndex : AssetKind.Other;
        var symbol = AssetFollowsPrice ? AssetSymbol.Trim() : "";
        if (symbol != "" && symbol != EditingAsset?.Symbol)
        {
            if (await CheckSymbolAsync(kind, symbol) is not { } checkedSymbol)
                return;
            symbol = checkedSymbol;
        }

        var isNew = EditingAsset is null;
        var asset = EditingAsset ?? new Asset();
        if (asset.Symbol != symbol)
        {
            // Another share or coin: the old price no longer applies.
            asset.LastPrice = asset.LastPriceChf = null;
            asset.PriceCurrency = "";
            asset.PriceUpdatedAt = null;
        }
        asset.Symbol = symbol;
        asset.Name = AssetName.Trim();
        asset.Kind = kind;
        asset.Institution = AssetInstitution.Trim();
        asset.PersonId = AssetPerson.Id;
        asset.Notes = AssetNotes.Trim();
        asset.SoldOn = AssetSoldOn is { } sold ? DateOnly.FromDateTime(sold) : null;

        try
        {
            if (isNew)
            {
                asset.Values = [];
                asset.Units = [];
                await main.repository.SaveAsync(asset, isNew: true);
                All.Add(asset);
            }
            else
            {
                // Save the asset's own fields; its values and units are saved one by one below.
                await SaveAssetFieldsAsync(asset);
            }

            // Units: removed ones deleted, new ones added. Only shares and coins with a symbol keep them.
            var keep = asset.HasLivePrice ? _formUnits : [];
            var removed = asset.Units.Where(u => !keep.Contains(u)).Select(u => u.Id).ToList();
            if (removed.Count > 0)
                await main.repository.DeleteAsync<AssetUnits>(u => removed.Contains(u.Id));
            foreach (var added in keep.Where(u => u.Id == 0))
            {
                added.AssetId = asset.Id;
                await main.repository.SaveAsync(added, isNew: true);
            }
            asset.Units = keep.ToList();

            if (AssetValueAmount is { } amount)
            {
                var date = DateOnly.FromDateTime(AssetValueDate ?? DateTime.Today);
                // One value per day: a second one on the same day replaces it.
                var sameDay = asset.Values.FirstOrDefault(v => v.Date == date);
                var entry = sameDay ?? new AssetValue { AssetId = asset.Id, Date = date };
                entry.Value = amount;
                entry.Note = AssetValueNote.Trim();
                await main.repository.SaveAsync(entry, isNew: sameDay is null);
                if (sameDay is null)
                    asset.Values.Add(entry);
            }
        }
        catch (Exception ex)
        {
            AssetError = Loc.F("Could not save: {0}", ex.Message);
            return;
        }

        IsAssetPanelOpen = false;
        EditingAsset = null;
        if (asset.HasLivePrice)
        {
            // Valued by its price: fetch it now, or use the last one when live prices are off.
            if (LivePricesOn && asset.LastPriceChf is null)
                await RefreshPricesAsync(force: true);
            else
            {
                try
                {
                    await SetTodaysValueAsync(asset);
                }
                catch (Exception ex)
                {
                    main.ErrorMessage = Loc.F("Could not save: {0}", ex.Message);
                }
            }
        }
        AssetsChanged();
    }

    /// <summary>
    /// The symbol to keep, checked with the price services when live prices are on: a coin's ticker or name becomes
    /// its CoinGecko id. Null (with the reason shown) when no price can be found.
    /// </summary>
    private async Task<string?> CheckSymbolAsync(AssetKind kind, string symbol)
    {
        if (!LivePricesOn)
            return kind == AssetKind.Crypto ? PriceParsing.KnownCoin(symbol) ?? symbol.ToLowerInvariant() : symbol.ToUpperInvariant();
        try
        {
            if (kind == AssetKind.Crypto)
            {
                if (await Prices.FindCoinAsync(symbol) is { } coin)
                    return coin;
                AssetError = Loc.F("Couldn’t find the coin “{0}” on CoinGecko. Try its ticker (BTC) or full name.", symbol);
                return null;
            }
            if (await Prices.ShareAsync(symbol.ToUpperInvariant()) is not null)
                return symbol.ToUpperInvariant();
            AssetError = Loc.F("Couldn’t find a price for “{0}” on Yahoo Finance. Swiss shares end in .SW, e.g. BEKN.SW.", symbol);
            return null;
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or IOException)
        {
            AssetError = Loc.F("Couldn’t check the symbol: {0}", ex.Message);
            return null;
        }
    }

    [RelayCommand]
    private async Task DeleteAssetValueAsync(AssetValueRow row)
    {
        if (EditingAsset is not { } asset)
            return;
        try
        {
            await main.repository.DeleteAsync<AssetValue>(v => v.Id == row.Entry.Id);
        }
        catch (Exception ex)
        {
            AssetError = Loc.F("Could not delete: {0}", ex.Message);
            return;
        }
        asset.Values.Remove(row.Entry);
        RefreshAssetValueRows(asset);
        AssetsChanged();
    }

    [RelayCommand]
    private async Task DeleteAssetAsync(Asset asset)
    {
        try
        {
            await main.repository.DeleteAsync<Asset>(a => a.Id == asset.Id);
        }
        catch (Exception ex)
        {
            main.ErrorMessage = Loc.F("Could not delete: {0}", ex.Message);
            return;
        }
        All.Remove(asset);
        if (EditingAsset == asset)
            IsAssetPanelOpen = false;
        AssetsChanged();
        main.ShowNotice(Loc.F("Deleted “{0}”", asset.Name), async () =>
        {
            // Back with its values, under the same ids.
            await main.repository.SaveAsync(asset, isNew: true);
            All.Add(asset);
            AssetsChanged();
        });
    }

    internal void CloseAssetPanel()
    {
        IsAssetPanelOpen = false;
        EditingAsset = null;
    }
}
