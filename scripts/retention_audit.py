"""Read-only audit: retention messages (App Store Retention Messaging API),
subscriptions, offers and prices (App Store Connect API). Writes nothing.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY (contents of the .p8 or a path),
BUNDLE_ID. Optional IAP_KEY_ID / IAP_KEY (an In-App Purchase key), used for
the Retention Messaging API if present; otherwise the App Store Connect key is
tried.
"""
import json
import os
import sys
import time

import jwt
import requests

TERRITORIES = ["USA", "FRA", "GBR", "DEU", "ESP", "ITA", "JPN", "BRA", "TUR", "IND", "CAN", "AUS"]
ASC = "https://api.appstoreconnect.apple.com"
BASES = ["https://api.storekit.apple.com", "https://api.storekit.itunes.apple.com", "https://api.storekit-sandbox.apple.com"]


def key(raw):
    raw = raw.strip()
    if os.path.isfile(os.path.expanduser(raw)):
        return open(os.path.expanduser(raw)).read()
    return raw.replace("\\n", "\n")


ISSUER = os.environ["ASC_ISSUER_ID"]
KID = os.environ["ASC_KEY_ID"]
PEM = key(os.environ["ASC_KEY"])
BUNDLE = os.environ["BUNDLE_ID"]


def token(kid, pem, bid=None):
    now = int(time.time())
    claims = {"iss": ISSUER, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"}
    if bid:
        claims["bid"] = bid
    return jwt.encode(claims, pem, algorithm="ES256", headers={"kid": kid, "typ": "JWT"})


ASC_TOKEN = token(KID, PEM)


def asc(path, **params):
    out, url = [], ASC + path
    while url:
        r = requests.get(url, params=params, headers={"Authorization": f"Bearer {ASC_TOKEN}"}, timeout=60)
        params = None
        if r.status_code != 200:
            print(f"   ({path}: HTTP {r.status_code} {r.text[:300]})")
            return out, {}
        body = r.json()
        data = body.get("data")
        if isinstance(data, dict):
            return data, body
        out += data
        url = body.get("links", {}).get("next")
    return out, body


def section(title):
    print(f"\n== {title}")


# ---------------------------------------------------------------- app
apps, _ = asc("/v1/apps", **{"filter[bundleId]": BUNDLE})
if not apps:
    sys.exit(f"No app with bundle id {BUNDLE}")
app = apps[0]
section(f"App {app['attributes']['name']} ({BUNDLE}), id {app['id']}")

# ---------------------------------------------------------------- subscriptions
section("Subscription groups, subscriptions, offers and prices")
groups, _ = asc(f"/v1/apps/{app['id']}/subscriptionGroups", limit=50)
products = []
for g in groups:
    print(f"\n-- group {g['attributes']['referenceName']} ({g['id']})")
    subs, _ = asc(f"/v1/subscriptionGroups/{g['id']}/subscriptions", limit=200)
    for s in subs:
        a = s["attributes"]
        products.append(a["productId"])
        print(f"\n   {a['productId']} | {a.get('name')} | {a.get('subscriptionPeriod')} | {a.get('state')} | level {a.get('groupLevel')}")
        for t in TERRITORIES:
            # The current price is the latest startDate that is not in the future.
            _, body = asc(f"/v1/subscriptions/{s['id']}/prices", **{"filter[territory]": t, "include": "subscriptionPricePoint", "limit": 20})
            points = {p["id"]: p["attributes"] for p in body.get("included", [])}
            today = time.strftime("%Y-%m-%d")
            rows = []
            for p in body.get("data", []) if isinstance(body.get("data"), list) else []:
                start = p["attributes"].get("startDate") or "0000"
                pp = p["relationships"]["subscriptionPricePoint"]["data"]["id"]
                rows.append((start, points.get(pp, {}).get("customerPrice"), points.get(pp, {}).get("proceeds")))
            rows.sort()
            current = [r for r in rows if r[0] <= today]
            future = [r for r in rows if r[0] > today]
            cur = current[-1] if current else None
            line = f"      {t}: {cur[1] if cur else '-'} (proceeds {cur[2] if cur else '-'})"
            if future:
                line += f"; scheduled {future}"
            print(line)
        intro, _ = asc(f"/v1/subscriptions/{s['id']}/introductoryOffers", limit=200)
        kinds = {}
        for o in intro:
            oa = o["attributes"]
            kinds.setdefault((oa.get("offerMode"), oa.get("duration"), oa.get("numberOfPeriods")), 0)
            kinds[(oa.get("offerMode"), oa.get("duration"), oa.get("numberOfPeriods"))] += 1
        for k, n in kinds.items():
            print(f"      intro offer: mode {k[0]}, {k[1]} x{k[2]} in {n} territories")
        promos, _ = asc(f"/v1/subscriptions/{s['id']}/promotionalOffers", limit=50)
        for o in promos:
            oa = o["attributes"]
            print(f"      promo offer: code {oa.get('offerCode')} | {oa.get('name')} | {oa.get('offerMode')} {oa.get('duration')} x{oa.get('numberOfPeriods')}")
            pr, body = asc(f"/v1/subscriptionPromotionalOffers/{o['id']}/prices", include="territory,subscriptionPricePoint", limit=200)
            pts = {p["id"]: p["attributes"] for p in body.get("included", []) if p["type"] == "subscriptionPricePoints"}
            for p in pr if isinstance(pr, list) else []:
                terr = p["relationships"].get("territory", {}).get("data", {}).get("id")
                if terr in TERRITORIES:
                    ppid = (p["relationships"].get("subscriptionPricePoint", {}).get("data") or {}).get("id")
                    print(f"         {terr}: {pts.get(ppid, {}).get('customerPrice')}")
        winbacks, _ = asc(f"/v1/subscriptions/{s['id']}/winBackOffers", limit=50)
        for o in winbacks:
            oa = o["attributes"]
            print(f"      win-back offer: {oa.get('offerId')} | {oa.get('referenceName')} | {oa.get('offerMode')} {oa.get('duration')} x{oa.get('periodCount')} | priority {oa.get('priority')} | {oa.get('startDate')}..{oa.get('endDate')} | eligibility paid {oa.get('customerEligibilityPaidSubscriptionDurationInMonths')}m, since {oa.get('customerEligibilityTimeSinceLastSubscribedInMonths')}")
        codes, _ = asc(f"/v1/subscriptions/{s['id']}/offerCodes", limit=50)
        for o in codes:
            oa = o["attributes"]
            print(f"      offer code: {oa.get('name')} | {oa.get('offerMode')} {oa.get('duration')} x{oa.get('numberOfPeriods')} | active {oa.get('active')}")

# ---------------------------------------------------------------- retention messaging
section("Retention messages (App Store Retention Messaging API)")
candidates = []
if os.environ.get("IAP_KEY_ID") and os.environ.get("IAP_KEY"):
    candidates.append(("In-App Purchase key", os.environ["IAP_KEY_ID"], key(os.environ["IAP_KEY"])))
candidates.append(("App Store Connect key", KID, PEM))
worked = False
for label, kid, pem in candidates:
    t = token(kid, pem, BUNDLE)
    h = {"Authorization": f"Bearer {t}"}
    for STOREKIT in BASES:
     for path in ["/inApps/v1/messaging/message/list", "/inApps/v1/messaging/image/list", "/inApps/v1/messaging/realtime/url"]:
        r = requests.get(STOREKIT + path, headers=h, timeout=60)
        print(f"\n-- {label}: GET {STOREKIT}{path} -> HTTP {r.status_code}")
        try:
            print(json.dumps(r.json(), indent=1, ensure_ascii=False)[:20000])
        except ValueError:
            print(r.text[:2000])
        if r.status_code == 200:
            worked = True
     if worked:
        break
    for pid in products:
        for loc in ["en-US", "fr-FR"]:
            r = requests.get(f"{STOREKIT}/inApps/v1/messaging/default/{pid}/{loc}", headers=h, timeout=60)
            if r.status_code != 404:
                print(f"   default message {pid} {loc}: HTTP {r.status_code} {r.text[:500]}")
    if worked:
        break
if not worked:
    print("\nRetention Messaging API not readable with the available keys.")
