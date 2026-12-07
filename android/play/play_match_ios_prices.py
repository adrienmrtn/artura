#!/usr/bin/env python3
"""Puts the Google Play yearly plan (artura_yearly) at the same price as the iPhone (Artura_yearly), country by country.

Why: the Play subscriptions were created with the price tiers of pricing.json (49.99 / 39.99 / 29.99 / 19.99 USD,
converted by Google), while on the App Store those tiers were never applied: the iPhone is still at 29.99 EUR and
Apple's equivalents (7 990 Ft, 699.99 TRY...). Android was up to 2.6 times more expensive.

For every Google Play region:
  - the App Store price of the same country, in the same currency: used as is (7 990 Ft stays 7 990 Ft);
  - the App Store charges another currency there (often USD): Google converts that price into the region's currency;
  - the App Store does not sell there: the Play price is left unchanged;
  - the App Store is dearer there: the Play price is left unchanged too (only decreases, never a price rise).
Then the subscribers already paying an older, higher price are moved to the new price (a price decrease needs no
consent). Only artura_yearly is touched: never the monthly plan, the gift plan or the free trial.

Usage (GitHub Actions, "Google Play: iPhone prices" workflow):
    PLAY_SERVICE_ACCOUNT_JSON=... ASC_KEY_ID=... ASC_ISSUER_ID=... ASC_KEY_P8=... \
        python3 play_match_ios_prices.py [--dry-run]
"""
import datetime
import os
import sys
from decimal import Decimal
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parents[1] / "fastlane/subscriptions"))

import pycountry  # noqa: E402

import asc_subscriptions as asc  # noqa: E402
from play_subscriptions import PACKAGE, Play, money  # noqa: E402

PLAY_ID, PLAN_ID, IOS_KEY = "artura_yearly", "yearly", "yearly"
SHOW = ["HU", "TR", "FR", "DE", "ES", "IT", "US", "GB", "RO", "RS", "AZ", "BR", "PL", "CZ"]


def as_decimal(m):
    return Decimal(str(m.get("units", "0"))) + Decimal(int(m.get("nanos", 0))) / Decimal(1_000_000_000)


def show(m):
    return f"{as_decimal(m).quantize(Decimal('0.01'))} {m['currencyCode']}"


def alpha2(alpha3):
    c = pycountry.countries.get(alpha_3=alpha3)
    return c.alpha_2 if c else None


def ios_prices():
    """{region alpha-2: (price, currency)} of Artura_yearly on the App Store, as sold today."""
    api = asc.Api()
    _, pricing = asc.load()
    _, subs = asc.list_subscriptions(api, pricing)
    found = asc.match(subs, pricing)
    sid = found[IOS_KEY][1]["id"]
    terrs, _ = api.pages("/v1/territories")
    currency = {t["id"]: t["attributes"].get("currency") for t in terrs}
    out = {}
    for terr, price in asc.current_prices(api, sid).items():
        code = alpha2(terr)
        if code and currency.get(terr):
            out[code] = (Decimal(str(price)), currency[terr])
    print(f"App Store : {len(out)} pays. " + "  ".join(
        f"{r} {out[r][0]} {out[r][1]}" for r in SHOW if r in out))
    return out


def convert(play, price, cur, cache):
    """Google's conversion of an App Store price into every region: {region: Money}."""
    key = (str(price), cur)
    if key not in cache:
        data = play.call("POST", "/pricing:convertRegionPrices", {"price": money(cur, price)}, write=False)
        cache[key] = {code: v["price"] for code, v in data["convertedRegionPrices"].items()}
    return cache[key]


def run(dry):
    ios = ios_prices()
    play = Play(dry)
    play.converted("1.00")  # learns the current regions version
    sub = play.call("GET", f"/subscriptions/{PLAY_ID}", write=False)
    if sub is None:
        sys.exit(f"{PLAY_ID} introuvable sur Google Play")
    plan = next((p for p in sub.get("basePlans", []) if p["basePlanId"] == PLAN_ID), None)
    if plan is None:
        sys.exit(f"{PLAY_ID} : pas d'offre de base « {PLAN_ID} »")

    cache, rows, lower, unchanged, higher = {}, [], [], [], []
    for cfg in plan["regionalConfigs"]:
        region, old = cfg["regionCode"], cfg.get("price")
        if old is None:
            continue
        if region not in ios:
            unchanged.append(region)
            continue
        price, cur = ios[region]
        if cur == old["currencyCode"]:
            new, how = money(cur, price), "identique"
        else:
            try:
                new, how = convert(play, price, cur, cache).get(region), f"converti depuis {price} {cur}"
            except RuntimeError as e:
                print(f"  ! {region} : conversion de {price} {cur} impossible ({e}), prix inchangé")
                new = None
            if new is None or new["currencyCode"] != old["currencyCode"]:
                unchanged.append(region)
                continue
        if as_decimal(new) == as_decimal(old):
            continue
        if as_decimal(new) > as_decimal(old):
            higher.append(f"{region} ({show(old)}, iPhone {show(new)})")
            continue
        cfg["price"] = new
        rows.append((region, old, new, how))
        lower.append(region)

    order = [r for r in rows if r[0] in SHOW] + sorted((r for r in rows if r[0] not in SHOW), key=lambda r: r[0])
    print(f"\n{len(rows)} pays baissent au prix de l'iPhone :")
    for region, old, new, how in order:
        pct = (as_decimal(new) / as_decimal(old) - 1) * 100
        print(f"  {region}  {show(old):>16} -> {show(new):>16}  ({pct:+.0f} %, {how})")
    if unchanged:
        print(f"\nInchangés (pas de prix App Store comparable) : {', '.join(sorted(unchanged))}")
    if higher:
        print(f"\nInchangés, l'iPhone y est plus cher (pas de hausse) : {', '.join(sorted(higher))}")
    if not rows:
        print("\nRien à changer : les prix sont déjà ceux de l'iPhone.")
        return

    params = {"regionsVersion.version": play.regions_version, "updateMask": "basePlans"}
    print("\nEnvoi des nouveaux prix de artura_yearly")
    play.call("PATCH", f"/subscriptions/{PLAY_ID}", {**sub, "packageName": PACKAGE}, params)

    if lower:
        # Subscribers on a price older than now (the former, higher one) move to the new price.
        cutoff = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        print(f"Abonnés existants passés au nouveau prix, dans les {len(lower)} pays où il baisse")
        try:
            play.call("POST", f"/subscriptions/{PLAY_ID}/basePlans/{PLAN_ID}:migratePrices", {
                "packageName": PACKAGE, "productId": PLAY_ID, "basePlanId": PLAN_ID,
                "regionalPriceMigrations": [{"regionCode": r, "oldestAllowedPriceVersionTime": cutoff} for r in lower],
                "regionsVersion": {"version": play.regions_version},
            })
        except RuntimeError as e:
            # The new price already applies to new subscribers; only the existing ones keep the old one.
            print(f"::warning::Abonnés existants non migrés : {e}")
    print("\nTerminé." + (" (simulation : rien n'a été écrit)" if dry else ""))


if __name__ == "__main__":
    missing = [k for k in ("PLAY_SERVICE_ACCOUNT_JSON", "ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8") if not os.environ.get(k)]
    if missing:
        sys.exit("Secrets manquants : " + ", ".join(missing))
    run("--dry-run" in sys.argv)
