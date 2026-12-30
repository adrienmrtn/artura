#!/usr/bin/env python3
"""Creates (or updates) the Artura Pro subscriptions on Google Play, like asc_subscriptions.py for iOS.

- artura_yearly           base plan "yearly"  (P1Y), free trial offer "trial" of 3 days
- artura_monthly          base plan "monthly" (P1M), no free trial (an existing "trial" offer is deactivated)
- artura_yearly_gift      base plan "yearly"  (P1Y), free trial offer "trial" of 7 days
Test plans, the same as on the App Store (pricing.json > "create"):
- artura_yearly_discount  base plan "yearly"  (P1Y), price of artura_yearly_gift, no free trial
- artura_yearly_3999      base plan "yearly"  (P1Y), price of artura_yearly x 39.99/29.99, free trial of 3 days
- artura_yearly_7d        base plan "yearly"  (P1Y), price of artura_yearly, free trial of 7 days
- artura_yearly_3999_7d   base plan "yearly"  (P1Y), price of artura_yearly x 39.99/29.99, free trial of 7 days
- artura_yearly_4999      base plan "yearly"  (P1Y), price of artura_yearly x 49.99/29.99, free trial of 3 days
- artura_yearly_4999_7d   base plan "yearly"  (P1Y), price of artura_yearly x 49.99/29.99, free trial of 7 days
Discount tests (the offer shown once when the first one is declined), base plan "yearly" (P1Y):
- artura_yearly_2099_7d / _notrial  price of artura_yearly x 20.99/29.99 (-30 %), free trial of 7 days / none
- artura_yearly_1499_7d / _notrial  price of artura_yearly x 14.99/29.99 (-50 %), free trial of 7 days / none
- artura_yearly_999_7d / _notrial  price of artura_yearly x 9.99/29.99 (-67 %), free trial of 7 days / none

Prices, only when a subscription is created (an existing subscription keeps its prices):
- the 3 original plans: the tiers of fastlane/subscriptions/pricing.json: the tier price in US dollars
  is converted by Google into every currency; in the countries that pay in USD or EUR the tier price is used
  as is (29.99 stays 29.99). The monthly plan costs MONTHLY_USD everywhere (converted).
- the test plans (pricing.json > "derived"): the current Google Play prices of their source plan, region by
  region, multiplied by scale[1]/scale[0] and rounded to a price that ends like the source one (29.99 € -> 39.99 €,
  7 990 Ft -> 10 690 Ft). Their free trial is only for people who never had an Artura subscription, as on the
  App Store (one free trial per subscription group).
Names and descriptions: fastlane/subscriptions/localizations.json (the App Store texts), in every language.

Usage (GitHub Actions, "Google Play subscriptions" workflow):
    PLAY_SERVICE_ACCOUNT_JSON='{...}' python3 play_subscriptions.py [--dry-run]
    python3 play_subscriptions.py --check     # checks the files only, no network
"""
import json
import os
import sys
from decimal import Decimal
from pathlib import Path

PACKAGE = "com.vikstudios.artura"
ROOT = Path(__file__).resolve().parents[2]
PRICING = ROOT / "fastlane/subscriptions/pricing.json"
TEXTS = ROOT / "fastlane/subscriptions/localizations.json"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
REGIONS_VERSION = "2022/02"
MONTHLY_USD = "6.99"

# Google Play product id → (iOS product id, pricing kind, base plan id, billing period, free trial)
PRODUCTS = {
    "artura_yearly": ("Artura_yearly", "yearly", "yearly", "P1Y", "P3D"),
    "artura_monthly": ("Artura_monthly", "monthly", "monthly", "P1M", None),
    "artura_yearly_gift": ("Artura_yearly_gift", "gift", "yearly", "P1Y", "P7D"),
    # Test plans: priced from another plan (pricing.json > "derived"), so they come after their source.
    "artura_yearly_discount": ("Artura_yearly_discount", "discount", "yearly", "P1Y", None),
    "artura_yearly_3999": ("Artura_yearly_3999", "yearly_3999", "yearly", "P1Y", "P3D"),
    "artura_yearly_7d": ("Artura_yearly_7d", "yearly_7d", "yearly", "P1Y", "P7D"),
    "artura_yearly_3999_7d": ("Artura_yearly_3999_7d", "yearly_3999_7d", "yearly", "P1Y", "P7D"),
    "artura_yearly_4999": ("Artura_yearly_4999", "yearly_4999", "yearly", "P1Y", "P3D"),
    "artura_yearly_4999_7d": ("Artura_yearly_4999_7d", "yearly_4999_7d", "yearly", "P1Y", "P7D"),
    "artura_yearly_2099_7d": ("Artura_yearly_2099_7d", "yearly_2099_7d", "yearly", "P1Y", "P7D"),
    "artura_yearly_2099_notrial": ("Artura_yearly_2099_notrial", "yearly_2099_notrial", "yearly", "P1Y", None),
    "artura_yearly_1499_7d": ("Artura_yearly_1499_7d", "yearly_1499_7d", "yearly", "P1Y", "P7D"),
    "artura_yearly_1499_notrial": ("Artura_yearly_1499_notrial", "yearly_1499_notrial", "yearly", "P1Y", None),
    "artura_yearly_999_7d": ("Artura_yearly_999_7d", "yearly_999_7d", "yearly", "P1Y", "P7D"),
    "artura_yearly_999_notrial": ("Artura_yearly_999_notrial", "yearly_999_notrial", "yearly", "P1Y", None),
}
PLAY_ID = {kind: play_id for play_id, (_ios, kind, *_rest) in PRODUCTS.items()}

# App Store language folders (localizations.json) → Google Play language codes.
LANGUAGES = {
    "en-US": "en-US", "en-AU": "en-AU", "en-GB": "en-GB", "es-MX": "es-419", "ko": "ko-KR", "sl-SI": "sl",
    "ar-SA": "ar", "bg": "bg", "cs": "cs-CZ", "da": "da-DK", "de-DE": "de-DE", "el": "el-GR",
    "es-ES": "es-ES", "et": "et", "fi": "fi-FI", "fr-FR": "fr-FR", "he": "iw-IL", "hr": "hr", "hu": "hu-HU",
    "it": "it-IT", "ja": "ja-JP", "lt": "lt", "lv": "lv", "nl-NL": "nl-NL", "no": "no-NO", "pl": "pl-PL",
    "pt-BR": "pt-BR", "pt-PT": "pt-PT", "ro": "ro", "ru": "ru-RU", "sk": "sk", "sl": "sl", "sr-Latn": "sr",
    "sv": "sv-SE", "tr": "tr-TR", "zh-Hans": "zh-CN", "zh-Hant": "zh-TW",
}

# ISO alpha-3 (pricing.json) → alpha-2 (Google Play regions).
ALPHA3 = {
    "USA": "US", "CAN": "CA", "AUS": "AU", "NZL": "NZ", "GBR": "GB", "CHE": "CH", "NOR": "NO", "SWE": "SE",
    "DNK": "DK", "FIN": "FI", "ISL": "IS", "IRL": "IE", "NLD": "NL", "LUX": "LU", "AUT": "AT", "DEU": "DE",
    "BEL": "BE", "SGP": "SG", "ARE": "AE", "ISR": "IL", "JPN": "JP", "FRA": "FR", "ESP": "ES", "ITA": "IT",
    "PRT": "PT", "GRC": "GR", "KOR": "KR", "TWN": "TW", "HKG": "HK", "SAU": "SA", "QAT": "QA", "EST": "EE",
    "LVA": "LV", "LTU": "LT", "SVN": "SI", "SVK": "SK", "MLT": "MT", "CYP": "CY", "HRV": "HR", "POL": "PL",
    "CZE": "CZ", "HUN": "HU", "ROU": "RO", "BGR": "BG", "CHL": "CL", "MEX": "MX", "BRA": "BR", "CHN": "CN",
    "MYS": "MY", "THA": "TH", "TUR": "TR", "CRI": "CR", "URY": "UY",
}


def money(currency, amount):
    amount = Decimal(amount)
    units = int(amount)
    nanos = int((amount - units) * 1_000_000_000)
    return {"currencyCode": currency, "units": str(units), "nanos": nanos}


def load_files():
    pricing = json.loads(PRICING.read_text())
    texts = json.loads(TEXTS.read_text())
    problems = []
    for folder in texts:
        if folder not in LANGUAGES:
            problems.append(f"langue sans code Google Play : {folder}")
    for tier in pricing["tiers"]:
        for t in tier["territories"]:
            if t not in ALPHA3:
                problems.append(f"pays inconnu : {t}")
    for play_id, (ios_id, kind, *_rest) in PRODUCTS.items():
        if pricing["products"].get(kind) != ios_id:
            problems.append(f"{play_id}: {ios_id} n'est pas products.{kind} de pricing.json")
        spec = pricing.get("derived", {}).get(kind)
        if spec and spec.get("from") not in PLAY_ID:
            problems.append(f"{play_id}: abonnement source « {spec.get('from')} » sans équivalent Google Play")
        elif spec and list(PRODUCTS).index(PLAY_ID[spec["from"]]) > list(PRODUCTS).index(play_id):
            problems.append(f"{play_id}: doit venir après {PLAY_ID[spec['from']]} dans PRODUCTS")
        for folder, value in texts.items():
            sub = value.get("subscriptions", {}).get(ios_id)
            if not sub:
                problems.append(f"{folder}: pas de texte pour {ios_id}")
            elif len(sub["name"]) > 55 or len(sub["description"]) > 80:
                problems.append(f"{folder}/{ios_id}: nom > 55 ou description > 80 caractères")
    return pricing, texts, problems


def listings(texts, ios_id):
    out = []
    for folder, value in texts.items():
        sub = value["subscriptions"][ios_id]
        out.append({"languageCode": LANGUAGES[folder], "title": sub["name"], "description": sub["description"]})
    if not any(l["languageCode"] == "en-US" for l in out):
        en = {"Artura_monthly": ("Artura Pro monthly", "Unlocks every feature of Artura Pro"),
              "Artura_yearly_gift": ("Artura Pro yearly gift", "Yearly plan with a welcome discount")}.get(
            ios_id, ("Artura Pro yearly", "Unlocks every feature of Artura Pro"))
        out.append({"languageCode": "en-US", "title": en[0], "description": en[1]})
    return out


def as_decimal(m):
    return Decimal(str(m.get("units", "0"))) + Decimal(int(m.get("nanos", 0))) / Decimal(1_000_000_000)


def scaled(m, a, b):
    """Money m multiplied by b/a, rounded to a price that ends like m: 29.99 -> 39.99, 99.90 -> 132.90,
    7990 -> 10690, 4800 -> 6400. Same price when a == b."""
    from decimal import ROUND_HALF_UP
    price = as_decimal(m)
    if a == b:
        return money(m["currencyCode"], price)
    target = price * b / a
    frac = price - int(price)
    if frac:
        new = (target - frac).quantize(Decimal(1), ROUND_HALF_UP) + frac
    elif price >= 100:
        end = int(price) % 100
        new = ((target - end) / 100).quantize(Decimal(1), ROUND_HALF_UP) * 100 + end
    else:
        new = target.quantize(Decimal(1), ROUND_HALF_UP)
    return money(m["currencyCode"], new)


def tier_price(region, kind, pricing):
    if kind == "monthly":
        return MONTHLY_USD
    for tier in pricing["tiers"]:
        if region in {ALPHA3[t] for t in tier["territories"]}:
            return tier[kind]
    return pricing["default"][kind]


def request_with_retry(session, method, url, **kwargs):
    """Google Play's API often answers 500/503 for a moment: try again, waiting a little longer each time."""
    import time
    for attempt in range(6):
        r = session.request(method, url, **kwargs)
        if r.status_code < 500 and r.status_code != 429:
            return r
        print(f"  (Google a répondu {r.status_code}, nouvel essai dans {5 * 2 ** attempt} s)")
        time.sleep(5 * 2 ** attempt)
    return r


class Play:
    def __init__(self, dry):
        from google.oauth2 import service_account
        from google.auth.transport.requests import AuthorizedSession
        info = json.loads(os.environ["PLAY_SERVICE_ACCOUNT_JSON"])
        creds = service_account.Credentials.from_service_account_info(
            info, scopes=["https://www.googleapis.com/auth/androidpublisher"])
        self.session = AuthorizedSession(creds)
        self.dry = dry
        self._converted = {}
        self.regions_version = REGIONS_VERSION

    def call(self, method, path, body=None, params=None, write=True):
        if write and self.dry:
            print(f"  [simulation] {method} {path}")
            return {}
        r = request_with_retry(self.session, method, API + path, json=body, params=params)
        if r.status_code == 404 and method == "GET":
            return None
        if not r.ok:
            raise RuntimeError(f"{method} {path} → {r.status_code}: {r.text[:800]}")
        return r.json() if r.text else {}

    def converted(self, usd):
        """Price of `usd` US dollars in every Google Play region: {region: Money}."""
        if usd not in self._converted:
            data = self.call("POST", "/pricing:convertRegionPrices", {"price": money("USD", usd)}, write=False)
            # The regions (and their currencies) change over time: use the version Google answered with.
            self.regions_version = data.get("regionVersion", {}).get("version", REGIONS_VERSION)
            self._converted[usd] = {code: v["price"] for code, v in data["convertedRegionPrices"].items()}
        return self._converted[usd]

    def regional_prices(self, kind, pricing):
        regions = self.converted("1.00").keys()
        configs = []
        for region in sorted(regions):
            usd = tier_price(region, kind, pricing)
            price = self.converted(usd)[region]
            if price["currencyCode"] in pricing.get("exact_price_currencies", []):
                price = money(price["currencyCode"], usd)  # 29.99 € stays 29.99 €
            configs.append({"regionCode": region, "newSubscriberAvailability": True, "price": price})
        return configs


def derived_prices(play, kind, pricing, plan_id):
    """Prices of a test plan: those of its source plan on Google Play, scaled (pricing.json > "derived")."""
    spec = pricing["derived"][kind]
    source_id = PLAY_ID[spec["from"]]
    a, b = (Decimal(x) for x in spec.get("scale", ["1", "1"]))
    source = play.call("GET", f"/subscriptions/{source_id}", write=False)
    plan = next((p for p in (source or {}).get("basePlans", []) if p["basePlanId"] == plan_id), None)
    if plan is None:
        sys.exit(f"{source_id} (offre de base « {plan_id} ») introuvable sur Google Play : prix impossibles à recopier")
    print(f"  prix recopiés de {source_id}" + (f" x {b}/{a}" if a != b else ""))
    regional, other = [], None
    for cfg in plan["regionalConfigs"]:
        if cfg.get("price"):
            regional.append({"regionCode": cfg["regionCode"],
                             "newSubscriberAvailability": cfg.get("newSubscriberAvailability", True),
                             "price": scaled(cfg["price"], a, b)})
    if plan.get("otherRegionsConfig"):
        o = plan["otherRegionsConfig"]
        other = {"newSubscriberAvailability": o.get("newSubscriberAvailability", True),
                 **{k: scaled(o[k], a, b) for k in ("usdPrice", "eurPrice") if o.get(k)}}
    before = {c["regionCode"]: c["price"] for c in plan["regionalConfigs"] if c.get("price")}
    return regional, other, before


def show_price(m):
    return f"{as_decimal(m).normalize():f} {m['currencyCode']}"


def run(dry):
    pricing, texts, problems = load_files()
    if problems:
        sys.exit("\n".join(problems))
    play = Play(dry)
    for play_id, (ios_id, kind, plan_id, period, trial) in PRODUCTS.items():
        print(f"\n== {play_id} ({period}, essai {trial or 'aucun'})")
        other, before = None, {}
        if kind in pricing.get("derived", {}):
            play.converted("1.00")  # learns the current regions version
            regional, other, before = derived_prices(play, kind, pricing, plan_id)
        else:
            regional = play.regional_prices(kind, pricing)
        sample = {c["regionCode"]: c["price"] for c in regional}
        for r in ("US", "FR", "DE", "IT", "ES", "HU", "TR", "BR", "GB", "PL", "IN"):
            if r in sample:
                was = f" (source {show_price(before[r])})" if r in before else ""
                print(f"  {r}: {show_price(sample[r])}{was}")
        base_plan = {
            "basePlanId": plan_id,
            "regionalConfigs": regional,
            "autoRenewingBasePlanType": {
                "billingPeriodDuration": period,
                "gracePeriodDuration": "P3D",
                "resubscribeState": "RESUBSCRIBE_STATE_ACTIVE",
                "prorationMode": "SUBSCRIPTION_PRORATION_MODE_CHARGE_ON_NEXT_BILLING_DATE",
                "legacyCompatible": True,
            },
        }
        if other:
            base_plan["otherRegionsConfig"] = other
        body = {"packageName": PACKAGE, "productId": play_id, "listings": listings(texts, ios_id), "basePlans": [base_plan]}
        params = {"regionsVersion.version": play.regions_version}
        existing = play.call("GET", f"/subscriptions/{play_id}", write=False)
        if existing is None:
            print(f"  création de l'abonnement ({len(regional)} pays)")
            play.call("POST", "/subscriptions", body, {**params, "productId": play_id})
        else:
            print("  mise à jour des noms et descriptions (les prix ne changent pas)")
            plans = existing.get("basePlans", [])
            for p in plans:
                if p["basePlanId"] == plan_id:
                    p["regionalConfigs"] = regional
            body["basePlans"] = plans or [base_plan]
            play.call("PATCH", f"/subscriptions/{play_id}", body,
                      {**params, "updateMask": "listings"})
        plan_path = f"/subscriptions/{play_id}/basePlans/{plan_id}"
        play.call("POST", f"{plan_path}:activate", {"packageName": PACKAGE, "productId": play_id, "basePlanId": plan_id})

        offers = play.call("GET", f"{plan_path}/offers", write=False) if existing else None
        has_trial = any(o.get("offerId") == "trial" for o in (offers or {}).get("subscriptionOffers", []))
        offer_path = f"{plan_path}/offers/trial"
        offer_ids = {"packageName": PACKAGE, "productId": play_id, "basePlanId": plan_id, "offerId": "trial"}
        if trial is None:
            if has_trial:
                print("  pas d'essai gratuit : désactivation de l'offre d'essai")
                play.call("POST", f"{offer_path}:deactivate", offer_ids)
            continue
        if not has_trial:
            print(f"  offre d'essai gratuit de {trial}")
            offer = {
                **offer_ids,
                "phases": [{"recurrenceCount": 1, "duration": trial,
                            "regionalConfigs": [{"regionCode": c["regionCode"], "free": {}} for c in regional]}],
                # Test plans: no second free trial for someone who already had an Artura subscription.
                "targeting": {"acquisitionRule": {"scope": (
                    {"anySubscriptionInApp": {}} if kind in pricing.get("derived", {}) else {"thisSubscription": {}})}},
                "regionalConfigs": [{"regionCode": c["regionCode"], "newSubscriberAvailability": True} for c in regional],
            }
            play.call("POST", f"{plan_path}/offers", offer, {**params, "offerId": "trial"})
        play.call("POST", f"{offer_path}:activate", offer_ids)
    print("\nTerminé." + (" (simulation : rien n'a été écrit)" if dry else ""))


if __name__ == "__main__":
    if "--check" in sys.argv:
        _, _, problems = load_files()
        print("\n".join(problems) or "Fichiers OK")
        sys.exit(1 if problems else 0)
    run("--dry-run" in sys.argv)
