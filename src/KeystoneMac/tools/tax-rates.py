#!/usr/bin/env python3
"""Fetches a year's tax tariffs, deductions and commune multipliers from the federal tax administration (ESTV) and
writes Sources/KeystoneKit/TaxRatesData.swift. Run once a year: tools/tax-rates.py 2027
Keystone itself never goes online for tax. The requests here name only the year.
--cache DIR keeps the downloads (about 220 MB) so a second run doesn't fetch again."""
import collections, json, os, re, sys, urllib.request

BASE = "https://swisstaxcalculator.estv.admin.ch/delegate/ost-integration/v1/lg-proxy/operation/c3b67379_ESTV/"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../Sources/KeystoneKit/TaxRatesData.swift")


def fetch(op, name, year, cache):
    path = os.path.join(cache, name) if cache else None
    if path and os.path.exists(path):
        return json.load(open(path))["response"]
    body = json.dumps({"SimKey": None, "TaxYear": year, "TaxGroupID": 99}).encode()
    data = urllib.request.urlopen(urllib.request.Request(BASE + op, body, {"Content-Type": "application/json"}), timeout=300).read()
    if path:
        open(path, "wb").write(data)
    return json.loads(data)["response"]


def num(x):
    x = round(float(x), 6)
    return int(x) if x == int(x) else x


def scale(entry):
    """kind, splitting divisor, rows. Formulas become [from, a, b, c]: a*x + b*x*(ln x - 1) + c."""
    kind, rows = entry["TableType"], []
    for row in entry["Table"]:
        if kind == "FORMEL":
            f = row["Formula"].replace(" ", "").replace("$wert$", "x")
            if not f:
                rows.append([num(row["Amount"]), 0, 0, 0])
            elif m := re.fullmatch(r"(-?[\d.]+)\*x\+(-?[\d.]+)\*x\*\(logx-1\)\+\(?(-?[\d.]+)\)?", f):
                rows.append([num(row["Amount"]), *map(float, m.groups())])
            elif m := re.fullmatch(r"(-?[\d.]+)\+(-?[\d.]+)\*\(x-([\d.]+)\)", f):
                c, a, start = map(float, m.groups())
                rows.append([num(row["Amount"]), a, 0, round(c - a * start, 4)])
            elif m := re.fullmatch(r"([\d.]+)\*x/100", f):
                rows.append([num(row["Amount"]), float(m[1]) / 100, 0, 0])
            else:
                sys.exit(f"Unknown formula: {f}")
        else:
            rows.append([num(row["Amount"]), num(row["Percent"]), num(row["Taxes"])])
    if kind not in ("BUND", "ZUERICH", "FREIBURG", "FLATTAX", "FORMEL"):
        sys.exit(f"Unknown table type: {kind}")
    return {"kind": kind.lower(), "split": num(entry["Splitting"] or 1), "rows": rows}


def scales(entries):
    """The tables of one target: a single person's, a couple's and a single parent's."""
    def pick(status, kids):
        for e in entries:
            g = e["Group"].split(",")
            if g == ["ALLE"]:
                return scale(e)
            if status not in g:
                continue
            if status != "VERHEIRATET":
                if kids and "LEDIG_OHNE_KINDER" in g: continue
                if not kids and "LEDIG_MIT_KINDER" in g: continue
            return scale(e)
        return None
    single, couple = pick("LEDIG_ALLEINE", False), pick("VERHEIRATET", False)
    parent = pick("LEDIG_ALLEINE", True) or single
    # Vaud lists its one table under family kinds only; a single person's isn't split.
    return {"single": single or parent, "couple": couple, "parent": parent}


def rule(d):
    """flat, percent, min, max"""
    if d is None: return None
    if not d["Amount"] and not d["Percent"]: return [num(d["Minimum"] or d["Maximum"]), 0, 0, 0]
    return [num(d["Amount"]), num(d["Percent"]), num(d["Minimum"]), num(d["Maximum"])]


BANDS = {"SozKind": (0, 99), "SozKinderAlterUnter15": (0, 14), "SozKinderAlterUeber14": (15, 99), "SozKinderAlterUnter5": (0, 4),
         "SozKinderAlterZwischen5und15": (5, 15), "SozKinderAlterUeber15": (16, 99), "SozKinderAlterUnter7": (0, 6),
         "SozKinderAlterUeber6": (7, 99), "SozKinderAlterUnter14": (0, 13), "SozKinderAlterZwischen14und17": (14, 17),
         "SozKinderAlterZwischen7und16": (7, 16), "SozKinderAltervon17Jahren": (17, 17), "SozKinderAlterUnter4": (0, 3),
         "SozKinderAlterZwischen4und13": (4, 13), "SozminderjKinder": (0, 17)}


def deductions(table):
    d = {x["Name"]["ID"].rsplit("_", 1)[0]: x for x in table}
    first = lambda *ids: next((rule(d[i]) for i in ids if i in d), None)
    one = lambda *ids: (first(*ids) or [0])[0]
    out = {
        "job": first("HauptErw"), "second": first("ZweitVerdiener"), "childcare": first("FremdBetr"),
        "insuranceSingle": one("KKSparLedigMitBVGS3a", "PrivVersSparLedigMitBVGS3a", "KKPrivVersLedig", "KKLedig"),
        "insuranceCouple": one("KKSparzVerhMitBVGS3a", "KKSparzVerhBeideMitBVGS3a", "PrivVersSparzVerhMitBVGS3a", "KKPrivVersVerheiratet", "KKVerheiratet"),
        "insuranceChild": one("KKSparProKind", "KKSparProKindMitBVGS3a", "KKPrivVersProKind", "KKProMinderjKind", "KKSparProminderjKind"),
        "ownCare": one("EigenBetr"),
        "single": first("SozLedig"), "couple": first("SozVerheiratet"), "parent": first("SozAlleinerzieher"),
        "children": [[*BANDS[i], rule(d[i])[0]] for i in BANDS if i in d],
        "rent": one("MaxAbzMiete"),
        "commuting": one("Fahrkosten"), "meals": one("VerpflOhneVerb"),
    }
    if "SozKinderAnzahl1Oder2" in d:
        out["children"] = [[0, 99, rule(d["SozKinderAnzahl1Oder2"])[0]]]
        out["laterChild"] = rule(d["SozKinderAnzahlUeber2"])[0] - out["children"][0][2]
    return out


# What the tables don't say, found by comparing with the ESTV's calculator. Check them again for a new year:
# the test "TaxTariffTests" compares with its results.
def quirks(canton, d, c):
    if canton == "BE":
        d["single"], d["couple"], d["parent"] = [7700, 0, 0, 0], [10600, 0, 0, 0], [7700, 0, 0, 0]
        d["parentChild"], d["secondOfAll"] = 1300, True
    if canton == "OW": d["everyone"] = 10000
    # Schwyz: 30% of what the income falls short of 35,000 (couples 70,000) plus 25,000 per child.
    if canton == "SZ": d["parent"], d["relief"] = [12000, 0, 0, 0], [30, 35000, 70000, 25000]
    if canton == "GE": d["insuranceSingle"] = d["insuranceCouple"] = 1_000_000
    if canton == "JU": d["insuranceCouple"], d["laterForAll"] = d["insuranceCouple"] + 790, True
    # Their flat job deduction already covers the way to work and meals.
    if canton in ("SZ", "JU"): d["jobCoversAll"] = True
    if canton == "VS":
        d["laterChild"] = 1240
        c["incomeIndex"], c["communeIndex"] = 2.011, 2.07
        c["familyRebate"], c["childCredit"] = [35, 680, 4890], 300
    if canton == "VD": c["quotientChild"], c["incomeRate"] = 0.5, 147.25
    if canton == "GE": c["incomeRate"], c["wealthRate"] = 130.8, 151.25
    if canton == "ZG": d["rentPercent"] = 30
    else: d["rent"] = 0
    c["childCredit"] = {"NE": 200, "SH": 320, "TG": 100, "VS": 300}.get(canton, 0)
    c["childCreditBeforeRate"] = 750 if canton == "BL" else 0
    c["personalTax"] = {"ZH": 24, "SO": 50, "TI": 40}.get(canton, 0)
    c["householdTax"] = {"LU": 50, "UR": 70, "NW": 50, "SH": 60, "VS": 24, "GE": 25}.get(canton, 0)
    c["churchOn"] = {"JU": "canton", "VS": "commune", "UR": "income"}.get(canton, "simple")
    if canton == "BL": c["churchOn"] = "mixed"


def main():
    args = sys.argv[1:]
    cache = None
    if "--cache" in args:
        i = args.index("--cache"); cache = args[i + 1]; del args[i:i + 2]
    year = int(args[0])
    rates = fetch("API_exportManySimpleRates", "rates.json", year, cache)
    deds = fetch("API_exportManyDeductions", "ded.json", year, cache)
    tables = fetch("API_exportManyTaxScales", "scales.json", year, cache)

    by = collections.defaultdict(dict)
    for e in tables:
        key = (e["Location"]["Canton"], e["Target"], e["TaxType"])
        by[key].setdefault((e["Group"], json.dumps(e["Table"])), e)
    get = lambda *key: scales(list(by[key].values())) if key in by else None
    ded = {}
    for e in deds:
        ded.setdefault((e["Location"]["Canton"], e["Target"], e["TaxType"]), e["Table"])

    cantons = {}
    for code in sorted({r["Location"]["Canton"] for r in rates}):
        d = deductions(ded[code, "KANTON", "EINKOMMENSSTEUER"])
        w = {x["Name"]["ID"].rsplit("_", 1)[0]: x["Amount"] for x in ded.get((code, "KANTON", "VERMOEGENSSTEUER"), [])}
        single = w.get("SozLedigMitOhneKinder", w.get("SozLedigOhneKinder", 0))
        c = {"deductions": d, "income": get(code, "KANTON", "EINKOMMENSSTEUER"), "communeIncome": get(code, "GEMEINDE", "EINKOMMENSSTEUER"),
             "wealth": get(code, "KANTON", "VERMOEGENSSTEUER"),
             "wealthFree": {"single": num(single), "couple": num(w.get("SozVerheiratet", 0)), "parent": num(w.get("SozAlleinerzieher", single)), "child": num(w.get("SozKind", 0))}}
        quirks(code, d, c)
        communes = []
        for r in rates:
            if r["Location"]["Canton"] != code: continue
            income = [num(r["IncomeRate" + k]) for k in ("Canton", "City", "Protestant", "Roman", "Christ")]
            wealth = [num(r["FortuneRate" + k]) for k in ("Canton", "City", "Protestant", "Roman", "Christ")]
            communes.append({"id": r["Location"]["BfsID"], "name": r["Location"]["BfsName"], "income": income, **({"wealth": wealth} if wealth != income else {})})
        c["communes"] = communes
        cantons[code] = c
    federal = {"deductions": deductions(ded["ZH", "BUND", "EINKOMMENSSTEUER"]), "income": get("ZH", "BUND", "EINKOMMENSSTEUER"), "childCredit": 263}

    strip = lambda x: {k: strip(v) for k, v in x.items() if v not in (None, 0, False)} if isinstance(x, dict) else x
    text = json.dumps(strip({"year": year, "federal": federal, "cantons": cantons}), ensure_ascii=False, separators=(",", ":"), sort_keys=True)
    with open(OUT, "w") as f:
        f.write("// Made by tools/tax-rates.py from the federal tax administration's published rates. Don't edit by hand.\n"
                "// swiftlint:disable all\nenum TaxRatesData {\n    static let json = ##\"\"\"\n" + text.replace('},{"id"', '},\n{"id"') + "\n\"\"\"##\n}\n")
    print(year, len(rates), "communes,", os.path.getsize(OUT) // 1024, "KB")


main()
