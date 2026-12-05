using Keystone.Data;
using Keystone.Localization;
using Keystone.Models;
using Keystone.Services;
using Keystone.ViewModels;

namespace Keystone.Tests;

/// <summary>A price service with fixed prices, counting how often it is asked.</summary>
internal sealed class FakePriceFeed : IPriceFeed
{
    public Dictionary<string, Quote> Shares { get; } = new(StringComparer.OrdinalIgnoreCase);

    public Dictionary<string, Quote> Coins { get; } = new(StringComparer.OrdinalIgnoreCase);

    public Dictionary<string, decimal> Rates { get; } = new(StringComparer.OrdinalIgnoreCase) { ["CHF"] = 1m };

    public bool Fails { get; set; }

    /// <summary>Only the crypto service fails, e.g. too many requests.</summary>
    public bool CryptoFails { get; set; }

    public int Calls { get; private set; }

    private void Ask()
    {
        Calls++;
        if (Fails)
            throw new HttpRequestException("No connection");
    }

    public Task<Quote?> ShareAsync(string symbol, CancellationToken cancellation = default)
    {
        Ask();
        return Task.FromResult(Shares.TryGetValue(symbol, out var quote) ? quote : null);
    }

    public Task<IReadOnlyDictionary<string, Quote>> CryptoAsync(IReadOnlyCollection<string> ids, CancellationToken cancellation = default)
    {
        Ask();
        if (CryptoFails)
            throw new HttpRequestException("429 (Too Many Requests)");
        return Task.FromResult<IReadOnlyDictionary<string, Quote>>(Coins.Where(c => ids.Contains(c.Key)).ToDictionary(c => c.Key, c => c.Value));
    }

    public Task<decimal?> ToChfAsync(string currency, CancellationToken cancellation = default)
    {
        Ask();
        return Task.FromResult<decimal?>(Rates.TryGetValue(currency, out var rate) ? rate : null);
    }

    public Task<string?> FindCoinAsync(string text, CancellationToken cancellation = default)
    {
        Ask();
        return Task.FromResult(PriceParsing.KnownCoin(text) ?? (Coins.ContainsKey(text) ? text.ToLowerInvariant() : null));
    }
}

/// <summary>Shares, RSUs and crypto valued by live prices; and pillar 3a from money left at the end of a month.</summary>
[Collection(nameof(LanguageCollection))]
public sealed class LivePricesAndPillar3aTests : IDisposable
{
    private static readonly DateOnly Today = DateOnly.FromDateTime(DateTime.Today);

    private readonly string _folder = Path.Combine(Path.GetTempPath(), $"keystone-prices-{Guid.NewGuid():N}");
    private readonly KeystoneRepository _repository;
    private readonly FakePriceFeed _prices = new();

    public LivePricesAndPillar3aTests()
    {
        Loc.Instance.SetLanguage("en");
        Directory.CreateDirectory(_folder);
        _repository = new KeystoneRepository(Path.Combine(_folder, "test.db"));
        _repository.Migrate();
        _prices.Shares["BEKN.SW"] = new Quote(450m, "CHF", DateTime.Now);
        _prices.Shares["AAPL"] = new Quote(200m, "USD", DateTime.Now);
        _prices.Rates["USD"] = 0.8m;
        _prices.Coins["bitcoin"] = new Quote(50_000m, "CHF", DateTime.Now);
    }

    public void Dispose() => TestFolder.Delete(_folder);

    private async Task<MainViewModel> LoadAsync()
    {
        var vm = new MainViewModel(_repository);
        vm.Assets.Prices = _prices;
        await vm.LoadAsync();
        await vm.ChangeDocumentsFolderAsync(Path.Combine(_folder, "Documents"));
        return vm;
    }

    private static async Task AddPricedAsync(MainViewModel vm, string name, AssetKind kind, string symbol, params (decimal Units, DateOnly Date, string Note)[] units)
    {
        vm.Assets.NewAssetCommand.Execute(null);
        vm.Assets.AssetName = name;
        vm.Assets.AssetKindIndex = (int)kind;
        vm.Assets.AssetSymbol = symbol;
        foreach (var (count, date, note) in units)
        {
            vm.Assets.NewUnits = count;
            vm.Assets.NewUnitsDate = date.ToDateTime(TimeOnly.MinValue);
            vm.Assets.NewUnitsNote = note;
            vm.Assets.AddUnitsCommand.Execute(null);
        }
        await vm.Assets.SaveAssetCommand.ExecuteAsync(null);
    }

    // ── The price services' answers ─────────────────────────────────────────

    [Fact]
    public void ReadsYahooCoinGeckoAndSearchAnswers()
    {
        var yahoo = PriceParsing.YahooChart("""
            {"chart":{"result":[{"meta":{"currency":"CHF","symbol":"BEKN.SW","regularMarketPrice":451.5,"regularMarketTime":1795797101}}],"error":null}}
            """);
        Assert.Equal(451.5m, yahoo!.Price);
        Assert.Equal("CHF", yahoo.Currency);

        var pence = PriceParsing.YahooChart("""{"chart":{"result":[{"meta":{"currency":"GBp","regularMarketPrice":1250}}]}}""");
        Assert.Equal((12.5m, "GBP"), (pence!.Price, pence.Currency));

        Assert.Null(PriceParsing.YahooChart("""{"chart":{"result":null,"error":{"code":"Not Found"}}}"""));
        Assert.Null(PriceParsing.YahooChart("<html>error</html>"));

        var coins = PriceParsing.CoinGeckoPrices("""{"bitcoin":{"chf":50030,"last_updated_at":1795804793},"ethereum":{"chf":1394.51}}""");
        Assert.Equal(50030m, coins["bitcoin"].Price);
        Assert.Equal(1394.51m, coins["ethereum"].Price);

        const string search = """
            {"coins":[{"id":"solana","symbol":"SOL","name":"Solana"},{"id":"solstice","symbol":"SLX","name":"Solstice"}]}
            """;
        Assert.Equal("solana", PriceParsing.CoinGeckoSearch(search, "sol"));
        Assert.Equal("solstice", PriceParsing.CoinGeckoSearch(search, "Solstice"));
        Assert.Null(PriceParsing.CoinGeckoSearch(search, "doesnotexist"));
        Assert.Equal("bitcoin", PriceParsing.KnownCoin("btc"));
    }

    [Fact]
    public void UnitsCountFromTheirDay()
    {
        var asset = new Asset
        {
            Units =
            [
                new AssetUnits { Date = Today.AddYears(-1), Units = 100 },
                new AssetUnits { Date = Today.AddMonths(-1), Units = -10 },
                new AssetUnits { Date = Today.AddMonths(3), Units = 40 },
                new AssetUnits { Date = Today.AddMonths(15), Units = 40 },
            ],
        };
        Assert.Equal(90m, asset.UnitsOn(Today));
        Assert.Equal(80m, asset.UnitsLater(Today));
        Assert.Equal(Today.AddMonths(3), asset.NextUnits(Today)!.Date);
        Assert.Equal(130m, asset.UnitsOn(Today.AddMonths(4)));
    }

    // ── Live prices ─────────────────────────────────────────────────────────

    [Fact]
    public async Task LivePricesAreOffUntilTurnedOnAndNothingIsAsked()
    {
        var vm = await LoadAsync();
        Assert.False(vm.Assets.LivePricesOn);

        await AddPricedAsync(vm, "BEKB shares", AssetKind.Shares, "bekn.sw", (100, Today, "Bought"));
        await vm.Assets.RefreshPricesAsync(force: true);

        Assert.Null(vm.Assets.AssetError);
        Assert.Equal(0, _prices.Calls);
        var asset = vm.Assets.All.Single();
        Assert.Equal("BEKN.SW", asset.Symbol);
        Assert.Null(asset.LastPrice);
        Assert.Equal(0m, asset.ValueOn(Today)); // no price yet
    }

    [Fact]
    public async Task RsusCountOnceVestedAndFollowTheSharePrice()
    {
        var vm = await LoadAsync();
        vm.Assets.LivePricesOn = true;

        await AddPricedAsync(vm, "BEKB RSUs", AssetKind.Shares, "BEKN.SW",
            (60, Today.AddYears(-1), "RSU vesting"), (40, Today.AddMonths(-2), "RSU vesting"), (40, Today.AddMonths(4), "RSU vesting"));
        Assert.Null(vm.Assets.AssetError);

        var asset = vm.Assets.All.Single();
        Assert.Equal(450m, asset.LastPriceChf);
        Assert.Equal(100m * 450m, asset.ValueOn(Today)); // the 40 vesting later don't count yet
        var row = vm.Assets.AssetRows.Single();
        Assert.Equal($"100 × {Format.Price(450m, "CHF")}", row.UnitsText);
        Assert.Equal($"40 more vest on {Format.Date(Today.AddMonths(4))} · about {Format.Money(40 * 450m)}", row.VestingText);

        // The price moves: today's value is replaced, not added.
        _prices.Shares["BEKN.SW"] = new Quote(460m, "CHF", DateTime.Now);
        await vm.Assets.RefreshPricesAsync(force: true);
        Assert.Equal(100m * 460m, asset.ValueOn(Today));
        Assert.Single(asset.Values, v => v.Date == Today);
        Assert.True(vm.Planning.NetWorthOn(Today) >= 46_000m);

        // Saved: a fresh load has the units, price and value.
        var reloaded = await LoadAsync();
        var again = reloaded.Assets.All.Single();
        Assert.Equal(3, again.Units.Count);
        Assert.Equal(460m, again.LastPriceChf);
        Assert.Equal(46_000m, again.ValueOn(Today));
    }

    [Fact]
    public async Task ForeignSharesAreConvertedAndCryptoFoundByTicker()
    {
        var vm = await LoadAsync();
        vm.Assets.LivePricesOn = true;

        await AddPricedAsync(vm, "Apple", AssetKind.Shares, "AAPL", (10, Today, ""));
        await AddPricedAsync(vm, "Bitcoin", AssetKind.Crypto, "BTC", (0.5m, Today, "Bought"));
        Assert.Null(vm.Assets.AssetError);

        var apple = vm.Assets.All.Single(a => a.Name == "Apple");
        Assert.Equal((200m, "USD", 160m), (apple.LastPrice, apple.PriceCurrency, apple.LastPriceChf));
        Assert.Equal(1_600m, apple.ValueOn(Today));

        var bitcoin = vm.Assets.All.Single(a => a.Name == "Bitcoin");
        Assert.Equal("bitcoin", bitcoin.Symbol);
        Assert.Equal(25_000m, bitcoin.ValueOn(Today));
        Assert.Equal(26_600m, vm.Assets.AssetsOn(Today));
    }

    [Fact]
    public async Task AnUnknownSymbolIsRefusedAndAFailedFetchIsReported()
    {
        var vm = await LoadAsync();
        vm.Assets.LivePricesOn = true;

        await AddPricedAsync(vm, "Typo", AssetKind.Shares, "BEKB", (10, Today, ""));
        Assert.Contains("Couldn’t find a price for “BEKB”", vm.Assets.AssetError);
        Assert.Empty(vm.Assets.All);

        await AddPricedAsync(vm, "BEKB", AssetKind.Shares, "BEKN.SW", (10, Today, ""));
        _prices.Fails = true;
        await vm.Assets.RefreshPricesAsync(force: true);
        Assert.True(vm.Assets.HasPriceProblem);
        Assert.Contains("No connection", vm.Assets.PriceStatusText);
        Assert.Equal(4_500m, vm.Assets.All.Single().ValueOn(Today)); // the last value stays
    }

    [Fact]
    public async Task ABusyCryptoServiceDoesNotStopSharePrices()
    {
        var vm = await LoadAsync();
        vm.Assets.LivePricesOn = true;
        await AddPricedAsync(vm, "BEKB", AssetKind.Shares, "BEKN.SW", (10, Today, ""));
        await AddPricedAsync(vm, "Bitcoin", AssetKind.Crypto, "BTC", (1, Today, ""));

        _prices.CryptoFails = true;
        _prices.Shares["BEKN.SW"] = new Quote(500m, "CHF", DateTime.Now);
        await vm.Assets.RefreshPricesAsync(force: true);

        Assert.Equal(5_000m, vm.Assets.All.Single(a => a.Name == "BEKB").ValueOn(Today));
        Assert.Equal(50_000m, vm.Assets.All.Single(a => a.Name == "Bitcoin").ValueOn(Today)); // last price kept
        Assert.True(vm.Assets.HasPriceProblem);
        Assert.Contains("not for bitcoin: 429", vm.Assets.PriceStatusText);
    }

    [Fact]
    public async Task SharesWithoutUnitsAreRefused()
    {
        var vm = await LoadAsync();
        vm.Assets.NewAssetCommand.Execute(null);
        vm.Assets.AssetName = "BEKB";
        vm.Assets.AssetKindIndex = (int)AssetKind.Shares;
        vm.Assets.AssetSymbol = "BEKN.SW";
        await vm.Assets.SaveAssetCommand.ExecuteAsync(null);

        Assert.Contains("how many you hold", vm.Assets.AssetError);
        Assert.Empty(vm.Assets.All);
    }

    // ── Pillar 3a at the end of the month ───────────────────────────────────

    [Fact]
    public void MonthEndSuggestionIsRoundedAndCapped()
    {
        Assert.Equal(600m, SwissPension.MonthEndPillar3a(640m, 7_000m));
        Assert.Equal(250m, SwissPension.MonthEndPillar3a(900m, 250m));
        Assert.Equal(0m, SwissPension.MonthEndPillar3a(40m, 7_000m));
        Assert.Equal(0m, SwissPension.MonthEndPillar3a(-300m, 7_000m));
        Assert.Equal(0m, SwissPension.MonthEndPillar3a(900m, 0m));
    }

    [Fact]
    public async Task WhatIsLeftAtTheMonthsEndIsSuggestedForPillar3a()
    {
        var anna = await _repository.AddPersonAsync(new Person { Name = "Anna" });
        await _repository.SavePensionAccountAsync(new PensionAccount { Name = "VIAC", Pillar = PensionPillar.Pillar3a, PersonId = anna.Id });
        var start = new DateOnly(Today.Year, 1, 25);
        await _repository.AddTransactionAsync(new Transaction
        {
            Date = start, Description = "Salary", Amount = 6_000, Type = TransactionType.Income, Recurrence = Recurrence.Monthly,
            Category = "Salary", PersonId = anna.Id,
        });
        await _repository.AddTransactionAsync(new Transaction
        {
            Date = new DateOnly(Today.Year, 1, 1), Description = "Rent", Amount = 5_160, Type = TransactionType.Expense,
            Recurrence = Recurrence.Monthly, Category = "Rent",
        });
        var vm = await LoadAsync();
        var lastWeek = new DateOnly(Today.Year, 6, 27);

        // 6'000 in, 5'160 out: 840 left, so 800 is suggested in the month's last week, not before.
        var tip = vm.Pillar3aMonthEnd(lastWeek);
        Assert.NotNull(tip);
        Assert.Equal(800m, tip.Value.Amount);
        Assert.Equal(840m, tip.Value.Left);
        Assert.Equal("Anna", tip.Value.Row.PersonName);
        Assert.Null(vm.Pillar3aMonthEnd(new DateOnly(Today.Year, 6, 10)));

        // Paying it in leaves less over, so nothing more is suggested that month.
        vm.Retirement.StartPillar3aPayment(tip.Value.Row, tip.Value.Amount);
        Assert.True(vm.IsEntryPanelOpen);
        Assert.Equal(800m, vm.NewAmount);
        Assert.Equal(Categories.Display(Categories.Pillar3a), vm.NewCategory);
        await _repository.AddTransactionAsync(new Transaction
        {
            Date = new DateOnly(Today.Year, 6, 27), Description = "3a", Amount = 800, Type = TransactionType.Expense,
            Category = Categories.Pillar3a, PersonId = anna.Id,
        });
        var after = await LoadAsync();
        Assert.Null(after.Pillar3aMonthEnd(lastWeek)); // 40 left: under 50
    }

    [Fact]
    public void AMonthEndReminderComesBeforeEachMonthsEndOfTheYear()
    {
        var now = new DateTime(2026, 10, 3, 7, 0, 0);
        var reminders = ReminderPlanner.Plan([], [], [], [new Pillar3aReminder("Anna", 3_000m, 2026)], now, 8);

        var months = reminders.Where(r => r.Id.StartsWith("pillar3a-month-", StringComparison.Ordinal)).ToList();
        Assert.Equal(["pillar3a-month-2026-10", "pillar3a-month-2026-11"], months.Select(r => r.Id));
        Assert.Equal(new DateTime(2026, 10, 29, 8, 0, 0), months[0].At);
        Assert.Contains("Anna", months[0].Body);

        // In December only the December reminders come; none for a full 3a.
        Assert.DoesNotContain(ReminderPlanner.Plan([], [], [], [new Pillar3aReminder("Anna", 3_000m, 2026)], new DateTime(2026, 12, 2), 8),
            r => r.Id.StartsWith("pillar3a-month-", StringComparison.Ordinal));
        Assert.Empty(ReminderPlanner.Plan([], [], [], [new Pillar3aReminder("Anna", 0m, 2026)], now, 8));
    }
}
