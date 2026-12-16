#!/usr/bin/env python3
"""Abonnements Artura dans App Store Connect : création, textes localisés, prix annuels, essai gratuit.

  python3 asc_subscriptions.py --check                      contrôle hors ligne des fichiers
  python3 asc_subscriptions.py --dry-run                    état actuel + ce qui serait fait (lecture seule)
  python3 asc_subscriptions.py                              applique, à tous les abonnements
  python3 asc_subscriptions.py --only discount,yearly_3999  seulement ces abonnements (clés de pricing.json)

Variables d'environnement : ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (contenu du .p8).
Ce script ne touche JAMAIS au prix de l'abonnement mensuel.

Les abonnements de pricing.json > "create" sont créés s'ils n'existent pas encore, dans le groupe de
leur modèle ("copy_from"), avec la même disponibilité par pays et la même capture d'écran pour la
review d'Apple ; l'essai gratuit du modèle est copié si "free_trial" vaut true, et si "free_trial" est une
durée (ex. "ONE_WEEK"), l'essai a cette durée, dans les mêmes pays que l'essai du modèle.
Ils ne sont jamais envoyés en review : ils restent « Prêt à soumettre » (testables en sandbox / TestFlight).
"""
import argparse
import base64
import collections
import datetime
import decimal
import hashlib
import json
import os
import pathlib
import sys
import time

HERE = pathlib.Path(__file__).parent
META = HERE.parent / "metadata"
API = "https://api.appstoreconnect.apple.com"
LIMITS = {"name": 30, "description": 55, "group": 64, "app": 30, "reference": 64}
PERIODS = {"ONE_WEEK", "ONE_MONTH", "TWO_MONTHS", "THREE_MONTHS", "SIX_MONTHS", "ONE_YEAR"}
# Durées possibles d'un essai gratuit (offre de lancement FREE_TRIAL).
TRIALS = {"THREE_DAYS", "ONE_WEEK", "TWO_WEEKS", "ONE_MONTH", "TWO_MONTHS", "THREE_MONTHS", "SIX_MONTHS", "ONE_YEAR"}
BASE = ("yearly", "monthly", "gift")
# Pays montrés en premier dans les résumés.
SHOW = ["USA", "FRA", "ITA", "DEU", "ESP", "GRC", "FIN", "NLD", "GBR", "HUN", "TUR", "BRA", "POL", "JPN"]


def load():
    loc = json.loads((HERE / "localizations.json").read_text(encoding="utf-8"))
    pricing = json.loads((HERE / "pricing.json").read_text(encoding="utf-8"))
    return loc, pricing


def to_create(pricing):
    """Abonnements à créer s'ils n'existent pas : {clé: réglages}."""
    return {k: v for k, v in pricing.get("create", {}).items() if not k.startswith("_")}


def price_kinds(pricing):
    """Abonnements dont le script gère le prix : prix par tranches ("default") ou recopiés ("derived").
    Jamais le mensuel."""
    return list(pricing["default"]) + [k for k in pricing.get("derived", {}) if k not in pricing["default"]]


def app_name(locale):
    f = META / locale / "name.txt"
    return f.read_text(encoding="utf-8") if f.exists() else None


def check():
    loc, pricing = load()
    errors = []
    for l, v in loc.items():
        for pid, s in v["subscriptions"].items():
            if len(s["name"]) > LIMITS["name"]:
                errors.append(f"{l}/{pid}: nom trop long ({len(s['name'])})")
            if len(s["description"]) > LIMITS["description"]:
                errors.append(f"{l}/{pid}: description trop longue ({len(s['description'])})")
        for pid in pricing["products"].values():
            if pid not in v["subscriptions"]:
                errors.append(f"{l}: pas de texte pour {pid}")
        if len(v["group"]["name"]) > LIMITS["group"]:
            errors.append(f"{l}: nom du groupe trop long")
        if app_name(l) is None:
            errors.append(f"{l}: pas de fastlane/metadata/{l}/name.txt")
    kinds = price_kinds(pricing)
    for k in kinds:
        if k not in pricing["products"] or k == "monthly":
            errors.append(f"prix « {k} » : pas un abonnement annuel de products")
    for k, spec in pricing.get("derived", {}).items():
        if spec.get("from") not in pricing["products"] or spec.get("from") == k:
            errors.append(f"derived.{k} : abonnement source « {spec.get('from')} » invalide")
        try:
            a, b = (decimal.Decimal(x) for x in spec.get("scale", ["1", "1"]))
            assert a > 0 and b > 0
        except Exception:
            errors.append(f"derived.{k} : scale doit être deux prix, ex. [\"29.99\", \"39.99\"]")
    seen = {}
    for t in pricing["tiers"]:
        for k in pricing["default"]:
            if k not in t:
                errors.append(f"tranche {t['territories'][0]}… : pas de prix « {k} »")
        for c in t["territories"]:
            if c in seen:
                errors.append(f"{c} est dans deux tranches")
            seen[c] = t["yearly"]
    new = to_create(pricing)
    for k, spec in new.items():
        if k not in pricing["products"]:
            errors.append(f"create.{k} : absent de products")
        if spec.get("copy_from") not in pricing["products"] or spec.get("copy_from") in new:
            errors.append(f"create.{k} : modèle « {spec.get('copy_from')} » invalide")
        if not spec.get("reference_name") or len(spec["reference_name"]) > LIMITS["reference"]:
            errors.append(f"create.{k} : nom de référence manquant ou trop long")
        if spec.get("period") not in PERIODS:
            errors.append(f"create.{k} : durée « {spec.get('period')} » invalide")
        trial = spec.get("free_trial", False)
        if not isinstance(trial, bool) and trial not in TRIALS:
            errors.append(f"create.{k} : free_trial « {trial} » invalide (true, false ou {', '.join(sorted(TRIALS))})")
    refs = [spec.get("reference_name") for spec in new.values()]
    if len(set(refs)) != len(refs):
        errors.append("create : deux abonnements ont le même nom de référence")
    print(f"{len(loc)} langues, {len(seen)} pays en tranches, abonnements : {', '.join(pricing['products'].values())}")
    if errors:
        print("\n".join(errors))
        sys.exit(1)
    print("OK")


# ---------------------------------------------------------------- API
class Api:
    def __init__(self):
        import jwt  # PyJWT
        import requests
        self.jwt, self.requests = jwt, requests
        self.token, self.exp = None, 0
        # Avec --only : ids des seuls abonnements qu'on a le droit de modifier (garde-fou). None : tous.
        self.writable = None

    def _token(self):
        if time.time() > self.exp - 60:
            now = int(time.time())
            self.exp = now + 1200
            self.token = self.jwt.encode(
                {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": self.exp,
                 "aud": "appstoreconnect-v1"},
                os.environ["ASC_KEY_P8"], algorithm="ES256",
                headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
        return self.token

    def call(self, method, path, body=None, params=None):
        if method != "GET" and self.writable is not None:
            rel = (((body or {}).get("data") or {}).get("relationships", {}).get("subscription") or {}).get("data") or {}
            if rel.get("id") and rel["id"] not in self.writable:
                raise RuntimeError(f"REFUSÉ : {method} {path} modifierait un abonnement hors de --only ({rel['id']})")
        url = path if path.startswith("http") else API + path
        for attempt in range(6):
            r = self.requests.request(
                method, url, params=params, json=body, timeout=60,
                headers={"Authorization": f"Bearer {self._token()}"})
            if r.status_code in (429, 500, 502, 503, 504):
                time.sleep(2 ** attempt)
                continue
            if r.status_code >= 400:
                raise RuntimeError(f"{method} {path} -> {r.status_code}: {r.text[:600]}")
            return r.json() if r.text else {}
        raise RuntimeError(f"{method} {path}: trop d'échecs")

    def pages(self, path, params=None):
        """Toutes les pages d'une liste : (data, included)."""
        data, inc = [], []
        params = dict(params or {})
        params.setdefault("limit", 200)
        url = path
        while url:
            j = self.call("GET", url, params=params)
            data += j.get("data", [])
            inc += j.get("included", [])
            url = j.get("links", {}).get("next")
            params = None
        return data, inc


def rel_id(obj, name):
    d = (obj.get("relationships", {}).get(name, {}) or {}).get("data")
    return d["id"] if d else None


def pp_territory(pp):
    t = rel_id(pp, "territory")
    if t:
        return t
    raw = pp["id"] + "=" * (-len(pp["id"]) % 4)
    return json.loads(base64.urlsafe_b64decode(raw))["t"]


def list_subscriptions(api, pricing):
    """(id de l'app, [(id du groupe, abonnement)])"""
    apps, _ = api.pages("/v1/apps", {"filter[bundleId]": pricing["bundle_id"]})
    if not apps:
        sys.exit("App introuvable : " + pricing["bundle_id"])
    app_id = apps[0]["id"]
    groups, _ = api.pages(f"/v1/apps/{app_id}/subscriptionGroups")
    if not groups:
        sys.exit("Aucun groupe d'abonnements")
    subs = []
    for g in groups:
        s, _ = api.pages(f"/v1/subscriptionGroups/{g['id']}/subscriptions")
        subs += [(g["id"], x) for x in s]
    return app_id, subs


def match(subs, pricing):
    """{clé de pricing.json: (id du groupe, abonnement)} pour les abonnements qui existent."""
    found = {}
    for key, pid in pricing["products"].items():
        for g, s in subs:
            if s["attributes"].get("productId") == pid:
                found[key] = (g, s)
    known = set(pricing["products"].values())
    if any(k not in found for k in BASE):  # repli : par nom et durée, pour les 3 abonnements d'origine
        for g, s in subs:
            a = s["attributes"]
            if a.get("productId") in known:
                continue
            name = (a.get("name") or "").lower()
            per = a.get("subscriptionPeriod")
            key = "gift" if "gift" in name or "cadeau" in name else (
                "monthly" if per == "ONE_MONTH" else "yearly" if per == "ONE_YEAR" else None)
            if key and key not in found:
                found[key] = (g, s)
                print(f"  (repli par nom) {a.get('productId')} -> {key}")
    missing = [k for k in pricing["products"] if k not in found and k not in to_create(pricing)]
    if missing:
        sys.exit("Abonnements introuvables : " + ", ".join(missing))
    return found


# ---------------------------------------------------------------- état actuel
def one(api, path):
    """Relation unique (capture, disponibilité…) : None si elle n'existe pas."""
    try:
        return api.call("GET", path).get("data")
    except RuntimeError as e:
        if "-> 404" in str(e):
            return None
        raise


def availability(api, sid):
    av = one(api, f"/v1/subscriptions/{sid}/subscriptionAvailability")
    if not av:
        return None, []
    terr, _ = api.pages(f"/v1/subscriptionAvailabilities/{av['id']}/availableTerritories")
    return av, [t["id"] for t in terr]


def intro_offers(api, sid):
    data, _ = api.pages(f"/v1/subscriptions/{sid}/introductoryOffers", {"include": "territory"})
    return data


def review_shot(api, sid):
    return one(api, f"/v1/subscriptions/{sid}/appStoreReviewScreenshot")


def price_line(prices, territories=None):
    """« USA 29.99  FRA 29.99 … » : pays de SHOW d'abord, puis tous les autres."""
    order = [t for t in SHOW if t in prices] + sorted(t for t in prices if t not in SHOW)
    def one_price(t):
        v = prices[t]
        v = v[1] if isinstance(v, tuple) else v
        return f"{t} {v}" + (f" {territories.get(t)}" if territories and t in SHOW else "")
    return "  ".join(one_price(t) for t in order)


def show_versions(api, app_id):
    j = api.call("GET", f"/v1/apps/{app_id}/appStoreVersions",
                 params={"filter[platform]": "IOS", "limit": 3, "include": "build"})
    builds = {i["id"]: i["attributes"].get("version") for i in j.get("included", []) if i["type"] == "builds"}
    for v in j.get("data", []):
        a = v["attributes"]
        print(f"Version iOS {a.get('versionString')} : {a.get('appStoreState')} / {a.get('appVersionState')}, "
              f"sortie {a.get('releaseType')}, build {builds.get(rel_id(v, 'build'))}")
        if a.get("appStoreState") in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED",
                                      "METADATA_REJECTED", "WAITING_FOR_REVIEW", "IN_REVIEW"):
            locs, _ = api.pages(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")
            for l in locs:
                if l["attributes"]["locale"] in ("en-US", "fr-FR"):
                    print(f"   nouveautés {l['attributes']['locale']} : {(l['attributes'].get('whatsNew') or '').strip()[:300]!r}")
            print(f"   {len(locs)} langues")


def show_state(api, s, full_prices=False):
    a = s["attributes"]
    sid = s["id"]
    print(f"\n{a.get('productId')}  «{a.get('name')}»  {a.get('subscriptionPeriod')}  état {a.get('state')}  "
          f"niveau {a.get('groupLevel')}  partage familial {a.get('familySharable')}")
    kinds = collections.Counter(
        (o["attributes"].get("offerMode"), o["attributes"].get("duration"), o["attributes"].get("numberOfPeriods"))
        for o in intro_offers(api, sid))
    print("   offre de lancement : " + (", ".join(f"{m} {d} x{n} dans {k} pays" for (m, d, n), k in kinds.items()) or "aucune"))
    shot = review_shot(api, sid)
    if shot:
        sa = shot["attributes"]
        ia = sa.get("imageAsset") or {}
        print(f"   capture pour la review : {sa.get('fileName')} {ia.get('width')}x{ia.get('height')} "
              f"({(sa.get('assetDeliveryState') or {}).get('state')})")
    else:
        print("   capture pour la review : aucune")
    av, terrs = availability(api, sid)
    print(f"   disponible dans {len(terrs)} pays" + (
        f" (nouveaux pays automatiquement : {av['attributes'].get('availableInNewTerritories')})" if av else " (disponibilité non réglée)"))
    cur, later = current_prices(api, sid, with_future=True)
    shown = cur if full_prices else {t: v for t, v in cur.items() if t in SHOW}
    print(f"   prix actuels ({len(cur)} pays) : {price_line(shown)}")
    if later:
        print(f"   prix programmés ({len(later)} pays) : " + "  ".join(f"{t} {later[t][1]} le {later[t][0]}" for t in sorted(later)[:40]))
    if a.get("reviewNote"):
        print(f"   note pour la review : {a['reviewNote'][:300]!r}")


# ---------------------------------------------------------------- création
def create_missing(api, found, pricing, dry, keys):
    for key, spec in to_create(pricing).items():
        if key in found or key not in keys:
            continue
        gid, model = found[spec["copy_from"]]
        ma = model["attributes"]
        attrs = {"name": spec["reference_name"], "productId": pricing["products"][key],
                 "subscriptionPeriod": spec["period"], "familySharable": bool(ma.get("familySharable"))}
        if spec.get("review_note"):  # jamais celle du modèle : elle décrit un autre abonnement
            attrs["reviewNote"] = spec["review_note"]
        print(f"\n+ CRÉATION {attrs['productId']} «{attrs['name']}» {attrs['subscriptionPeriod']}, "
              f"groupe {gid}, modèle {ma.get('productId')}")
        if dry:
            continue
        j = api.call("POST", "/v1/subscriptions", {"data": {
            "type": "subscriptions", "attributes": attrs,
            "relationships": {"group": {"data": {"type": "subscriptionGroups", "id": gid}}}}})
        found[key] = (gid, j["data"])
        if api.writable is not None:
            api.writable.add(j["data"]["id"])
        print(f"  créé : id {j['data']['id']}, état {j['data']['attributes'].get('state')}")


def for_new(api, found, pricing, dry, keys, step):
    """Applique une étape (disponibilité, essai, capture) à chaque abonnement de "create"."""
    errors = []
    for key, spec in to_create(pricing).items():
        if key not in keys:
            continue
        _, model = found[spec["copy_from"]]
        sid = found[key][1]["id"] if key in found else None  # None : simulation, pas encore créé
        try:
            errors += step(api, key, model, sid, spec, dry)
        except Exception as e:
            errors.append(f"{key} ({step.__name__}) : {e}")
    return errors


def ensure_availability(api, key, model, sid, spec, dry):
    mav, model_terrs = availability(api, model["id"])
    if not model_terrs:
        return [f"{key} : disponibilité du modèle illisible"]
    have = availability(api, sid)[1] if sid else []
    want = sorted(set(model_terrs) | set(have))
    if set(want) == set(have):
        print(f"  {key} : déjà disponible dans {len(have)} pays")
        return []
    print(f"  {key} : disponibilité copiée du modèle, {len(want)} pays")
    if dry or not sid:
        return []
    api.call("POST", "/v1/subscriptionAvailabilities", {"data": {
        "type": "subscriptionAvailabilities",
        "attributes": {"availableInNewTerritories": bool(mav["attributes"].get("availableInNewTerritories"))},
        "relationships": {
            "subscription": {"data": {"type": "subscriptions", "id": sid}},
            "availableTerritories": {"data": [{"type": "territories", "id": t} for t in want]}}}})
    return []


def ensure_intro_offers(api, key, model, sid, spec, dry):
    have = intro_offers(api, sid) if sid else []
    trial = spec.get("free_trial")
    if not trial:
        if have:
            return [f"{key} : {len(have)} offres de lancement présentes alors qu'il doit être SANS essai gratuit (à retirer dans App Store Connect)"]
        print(f"  {key} : sans essai gratuit (voulu)")
        return []
    # true : la durée du modèle ; une durée (ex. ONE_WEEK) : celle-là, une fois.
    fixed = None if trial is True else trial
    wrong = [o for o in have if fixed and (o["attributes"].get("offerMode"), o["attributes"].get("duration")) != ("FREE_TRIAL", fixed)]
    if wrong:
        return [f"{key} : {len(wrong)} offres de lancement qui ne sont pas un essai gratuit {fixed} (à corriger dans App Store Connect)"]
    done = {rel_id(o, "territory") for o in have}
    todo = [o for o in intro_offers(api, model["id"])
            if o["attributes"].get("offerMode") == "FREE_TRIAL" and rel_id(o, "territory") not in done]

    def length(oa):
        return (fixed, 1) if fixed else (oa["duration"], oa.get("numberOfPeriods") or 1)

    kinds = collections.Counter(length(o["attributes"]) for o in todo)
    print(f"  {key} : essai gratuit {'de ' + fixed if fixed else 'copié du modèle'} dans {len(todo)} pays "
          f"({', '.join(f'{d} x{n}' for d, n in kinds) or 'rien'}), déjà fait dans {len(done)} pays")
    if dry or not sid:
        return []
    errors = []
    for o in todo:
        duration, periods = length(o["attributes"])
        terr = rel_id(o, "territory")
        try:
            api.call("POST", "/v1/subscriptionIntroductoryOffers", {"data": {
                "type": "subscriptionIntroductoryOffers",
                "attributes": {"offerMode": "FREE_TRIAL", "duration": duration, "numberOfPeriods": periods},
                "relationships": {
                    "subscription": {"data": {"type": "subscriptions", "id": sid}},
                    "territory": {"data": {"type": "territories", "id": terr}}}}})
        except Exception as e:
            errors.append(f"{key} essai {terr} : {e}")
    return errors[:15] + ([f"... et {len(errors) - 15} autres erreurs d'essai"] if len(errors) > 15 else [])


def ensure_screenshot(api, key, model, sid, spec, dry):
    cur = review_shot(api, sid) if sid else None
    state = ((cur or {}).get("attributes", {}).get("assetDeliveryState") or {}).get("state")
    if state in ("COMPLETE", "UPLOAD_COMPLETE"):
        print(f"  {key} : capture pour la review déjà présente")
        return []
    shot = review_shot(api, model["id"])
    ia = ((shot or {}).get("attributes", {}).get("imageAsset") or {})
    if not ia.get("templateUrl"):
        return [f"{key} : le modèle n'a pas de capture pour la review téléchargeable"]
    url = ia["templateUrl"].replace("{w}", str(ia["width"])).replace("{h}", str(ia["height"])).replace("{f}", "png")
    name = pathlib.Path(shot["attributes"].get("fileName") or "paywall").stem + ".png"
    print(f"  {key} : capture pour la review copiée du modèle ({shot['attributes'].get('fileName')}, {ia['width']}x{ia['height']})")
    if dry or not sid:
        return []
    img = api.requests.get(url, timeout=120)
    if img.status_code >= 400:
        return [f"{key} : capture du modèle introuvable ({img.status_code})"]
    data = img.content
    if cur:  # envoi précédent inachevé
        api.call("DELETE", f"/v1/subscriptionAppStoreReviewScreenshots/{cur['id']}")
    new = api.call("POST", "/v1/subscriptionAppStoreReviewScreenshots", {"data": {
        "type": "subscriptionAppStoreReviewScreenshots",
        "attributes": {"fileName": name, "fileSize": len(data)},
        "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})["data"]
    for op in new["attributes"].get("uploadOperations") or []:
        part = data[op["offset"]: op["offset"] + op["length"]]
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders") or []}
        up = api.requests.request(op["method"], op["url"], data=part, headers=headers, timeout=120)
        if up.status_code >= 400:
            return [f"{key} : envoi de la capture refusé ({up.status_code}) {up.text[:200]}"]
    api.call("PATCH", f"/v1/subscriptionAppStoreReviewScreenshots/{new['id']}", {"data": {
        "type": "subscriptionAppStoreReviewScreenshots", "id": new["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    for _ in range(30):
        time.sleep(4)
        st = api.call("GET", f"/v1/subscriptionAppStoreReviewScreenshots/{new['id']}")["data"]["attributes"]
        st = st.get("assetDeliveryState") or {}
        if st.get("state") == "COMPLETE":
            print(f"  {key} : capture envoyée et acceptée par Apple ({len(data)} octets)")
            return []
        if st.get("state") == "FAILED":
            return [f"{key} : capture refusée par Apple : {st.get('errors')}"]
    print(f"  {key} : capture envoyée, encore en traitement chez Apple")
    return []


# ---------------------------------------------------------------- textes
LOCKED = "ENTITY_ERROR.ATTRIBUTE.INVALID.UNMODIFIABLE"


def sync_localizations(api, found, loc, pricing, dry, keys, group=True):
    errors = []
    warnings = []

    def fail(msg, exc):
        # Texte déjà approuvé/actif : Apple interdit la modification par l'API -> avertissement, pas un échec.
        (warnings if LOCKED in str(exc) else errors).append(f"{msg}: {str(exc)[:200]}")

    for key in keys:
        pid = pricing["products"][key]
        if key not in found:  # simulation : abonnement pas encore créé
            for locale, v in loc.items():
                want = v["subscriptions"][pid]
                print(f"+ {key} {locale}: {want['name']} | {want['description']}")
            continue
        sid = found[key][1]["id"]
        existing, _ = api.pages(f"/v1/subscriptions/{sid}/subscriptionLocalizations")
        by_loc = {e["attributes"]["locale"]: e for e in existing}
        for locale, v in loc.items():
            want = v["subscriptions"][pid]
            cur = by_loc.get(locale)
            try:
                if cur is None:
                    print(f"+ {key} {locale}: {want['name']} | {want['description']}")
                    if not dry:
                        api.call("POST", "/v1/subscriptionLocalizations", {"data": {
                            "type": "subscriptionLocalizations",
                            "attributes": {"locale": locale, **want},
                            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})
                elif (cur["attributes"].get("name"), cur["attributes"].get("description")) != (want["name"], want["description"]):
                    print(f"~ {key} {locale}: {cur['attributes'].get('name')} -> {want['name']}")
                    if not dry:
                        api.call("PATCH", f"/v1/subscriptionLocalizations/{cur['id']}", {"data": {
                            "type": "subscriptionLocalizations", "id": cur["id"], "attributes": want}})
            except Exception as e:  # ex. texte déjà approuvé et verrouillé
                fail(f"texte {key} {locale}", e)
    # groupe : nom affiché + nom d'app (seulement quand tous les abonnements sont traités)
    if group:
        gid = next(iter(found.values()))[0]
        existing, _ = api.pages(f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations")
        by_loc = {e["attributes"]["locale"]: e for e in existing}
        for locale, v in loc.items():
            want = {"name": v["group"]["name"], "customAppName": app_name(locale)}
            cur = by_loc.get(locale)
            try:
                if cur is None:
                    print(f"+ groupe {locale}: {want['name']}")
                    if not dry:
                        api.call("POST", "/v1/subscriptionGroupLocalizations", {"data": {
                            "type": "subscriptionGroupLocalizations",
                            "attributes": {"locale": locale, **want},
                            "relationships": {"subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": gid}}}}})
                elif (cur["attributes"].get("name"), cur["attributes"].get("customAppName")) != (want["name"], want["customAppName"]):
                    print(f"~ groupe {locale}: {cur['attributes'].get('name')} / {cur['attributes'].get('customAppName')} -> {want['name']} / {want['customAppName']}")
                    if not dry:
                        api.call("PATCH", f"/v1/subscriptionGroupLocalizations/{cur['id']}", {"data": {
                            "type": "subscriptionGroupLocalizations", "id": cur["id"], "attributes": want}})
            except Exception as e:
                fail(f"groupe {locale}", e)
    if warnings:
        print("\nÀ MODIFIER À LA MAIN dans App Store Connect (texte verrouillé par Apple) :")
        print("\n".join("  - " + w for w in warnings))
    return errors


# ---------------------------------------------------------------- prix
def tier_of(territory, pricing):
    for t in pricing["tiers"]:
        if territory in t["territories"]:
            return t
    return pricing["default"]


def plan_prices(api, sub, kind, pricing, territories):
    """Pour un abonnement : {territoire: (pricePointId, prix)} selon les tranches."""
    sid = sub["id"]
    exact = set(pricing["exact_price_currencies"])
    base = {}
    result = {}
    # points de prix américains par valeur de tranche
    us, _ = api.pages(f"/v1/subscriptions/{sid}/pricePoints", {"filter[territory]": "USA"})
    us_by_price = {p["attributes"]["customerPrice"]: p for p in us}
    equal = {}
    for tier_price in sorted({tier_of(t, pricing)[kind] for t in territories}):
        p = us_by_price.get(tier_price)
        if p is None:
            raise RuntimeError(f"Pas de price point US à {tier_price} pour {sub['attributes'].get('productId')}")
        base[tier_price] = p
        data, _ = api.pages(f"/v1/subscriptionPricePoints/{p['id']}/equalizations", {"include": "territory"})
        equal[tier_price] = {pp_territory(x): x for x in data}
    for terr, currency in territories.items():
        price = tier_of(terr, pricing)[kind]
        if currency in exact:
            pts, _ = api.pages(f"/v1/subscriptions/{sid}/pricePoints", {"filter[territory]": terr})
            hit = next((x for x in pts if x["attributes"]["customerPrice"] == price), None)
            if hit is None:
                print(f"  ! {terr}: pas de point à {price} {currency}, ignoré")
                continue
        elif terr == "USA":
            hit = base[price]
        else:
            hit = equal[price].get(terr)
            if hit is None:
                print(f"  ! {terr}: pas d'équivalent à {price} $, ignoré")
                continue
        result[terr] = (hit["id"], hit["attributes"]["customerPrice"])
    return result


def points_by_territory(api, sid, terrs):
    """{pays: [points de prix]} de l'abonnement sid, 10 pays par appel."""
    out = collections.defaultdict(list)
    terrs = sorted(terrs)
    for i in range(0, len(terrs), 10):
        params = {"filter[territory]": ",".join(terrs[i:i + 10]), "limit": 8000}
        try:
            data, _ = api.pages(f"/v1/subscriptions/{sid}/pricePoints", params)
        except RuntimeError as e:
            if "-> 400" not in str(e):
                raise
            params["limit"] = 200  # au cas où Apple refuserait la grande page
            data, _ = api.pages(f"/v1/subscriptions/{sid}/pricePoints", params)
        for x in data:
            out[pp_territory(x)].append(x)
    return out


def ending(value):
    """Fin d'un prix : « 99 » pour 29.99 ou 1299, « 90 » pour 7990 ou 99.9, « 00 » pour 4800."""
    d = decimal.Decimal(str(value))
    return str(int(d))[-2:] if d == d.to_integral_value() else f"{d:.2f}"[-2:]


def plan_derived(api, sub, kind, pricing, found):
    """{pays: (pricePointId, prix)} : prix actuels de l'abonnement source, multipliés par
    scale[1]/scale[0], arrondis au point de prix Apple le plus proche dans chaque pays, en préférant
    (à 10 % près) un prix qui finit comme celui de la source : 24.99 £ -> 32.99 £ plutôt que 33.49 £."""
    spec = pricing["derived"][kind]
    _, source = found[spec["from"]]
    a, b = (decimal.Decimal(x) for x in spec.get("scale", ["1", "1"]))
    src = current_prices(api, source["id"])
    pts = points_by_territory(api, sub["id"], src)
    plan = {}
    for terr, price in sorted(src.items()):
        target = decimal.Decimal(str(price)) * b / a
        cands = [(decimal.Decimal(str(x["attributes"]["customerPrice"])), x) for x in pts.get(terr, [])]
        if not cands:
            print(f"  ! {terr}: aucun point de prix, ignoré")
            continue
        same = [c for c in cands if ending(c[0]) == ending(price) and abs(c[0] - target) <= target / 10]
        value, best = min(same or cands, key=lambda c: (abs(c[0] - target), c[0]))
        plan[terr] = (best["id"], best["attributes"]["customerPrice"])
    shown = [t for t in SHOW if t in plan]
    print(f"  {source['attributes'].get('productId')} -> {pricing['products'][kind]} : "
          + "  ".join(f"{t} {src[t]}→{plan[t][1]}" for t in shown))
    return plan


def current_prices(api, sid, with_future=False):
    """{pays: prix en vigueur} ; avec with_future, aussi {pays: (date, prix)} des changements programmés."""
    data, inc = api.pages(f"/v1/subscriptions/{sid}/prices",
                          {"include": "subscriptionPricePoint,territory"})
    pts = {i["id"]: i["attributes"]["customerPrice"] for i in inc if i["type"] == "subscriptionPricePoints"}
    today = time.strftime("%Y-%m-%d")
    cur, later = {}, {}
    for d in data:
        start = d["attributes"].get("startDate")
        pp = rel_id(d, "subscriptionPricePoint")
        t = rel_id(d, "territory") or (pp_territory({"id": pp}) if pp else None)
        if t is None:
            continue
        if start and start > today:
            if t not in later or start < later[t][0]:
                later[t] = (start, pts.get(pp))
            continue
        key = start or ""
        if t not in cur or key >= cur[t][0]:
            cur[t] = (key, pts.get(pp))
    now = {t: v[1] for t, v in cur.items() if v[1] is not None}
    return (now, later) if with_future else now


def sync_prices(api, found, pricing, dry, keys):
    errors = []
    terrs, _ = api.pages("/v1/territories")
    territories = {t["id"]: t["attributes"].get("currency") for t in terrs}
    for kind in [k for k in price_kinds(pricing) if k in keys]:
        print(f"\n== Prix {kind} ({pricing['products'][kind]}) ==")
        derived = kind in pricing.get("derived", {}) and kind not in pricing["default"]
        if kind not in found:  # simulation : pas encore créé, plan calculé avec les points de prix du modèle
            _, model = found[to_create(pricing)[kind]["copy_from"]]
            plan = (plan_derived(api, model, kind, pricing, found) if derived
                    else plan_prices(api, model, kind, pricing, territories))
            print(f"  {len(plan)} pays sur {len(territories)} : {price_line(plan, territories)}")
            continue
        _, sub = found[kind]
        sid = sub["id"]
        # tout est calculé avant d'écrire
        plan = (plan_derived(api, sub, kind, pricing, found) if derived
                else plan_prices(api, sub, kind, pricing, territories))
        cur = current_prices(api, sid)
        if not cur:
            print(f"  abonnement sans prix : {len(plan)} pays sur {len(territories)} : {price_line(plan, territories)}")
        state = sub["attributes"].get("state")
        if not cur and state == "APPROVED":
            # Sans les prix actuels on ne pourrait pas protéger les abonnés existants : on s'arrête.
            raise RuntimeError(f"Prix actuels illisibles pour {kind} (état {state}), arrêt par sécurité")
        start_date = (datetime.date.today() + datetime.timedelta(days=1)).isoformat()
        n = 0
        for terr, (ppid, price) in sorted(plan.items()):
            old = cur.get(terr)
            if old is not None and float(old) == float(price):
                continue
            attrs = {}
            if old is not None and float(price) > float(old):
                attrs["preserveCurrentPrice"] = True  # les abonnés actuels gardent leur prix
            keep = "  [abonnés actuels: ancien prix gardé]" if attrs else ""
            if state == "APPROVED":
                # Abonnement déjà approuvé : Apple exige une date d'effet (sinon « Initial price cannot be created again »).
                attrs["startDate"] = start_date
            if cur:
                print(f"  {terr} ({territories[terr]}): {old} -> {price}{keep}")
            n += 1
            if dry:
                continue
            try:
                api.call("POST", "/v1/subscriptionPrices", {"data": {
                    "type": "subscriptionPrices", "attributes": attrs,
                    "relationships": {
                        "subscription": {"data": {"type": "subscriptions", "id": sid}},
                        "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": ppid}},
                        "territory": {"data": {"type": "territories", "id": terr}}}}})
            except Exception as e:
                errors.append(f"prix {kind} {terr}: {e}")
        print(f"  {n} pays à modifier, {len(plan) - n} déjà bons")
    return errors


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--skip-prices", action="store_true")
    ap.add_argument("--skip-texts", action="store_true")
    ap.add_argument("--only", default="",
                    help="clés de pricing.json > products, séparées par des virgules (vide : toutes)")
    a = ap.parse_args()
    if a.check:
        return check()
    check()
    loc, pricing = load()
    keys = [k.strip() for k in a.only.split(",") if k.strip()] or list(pricing["products"])
    bad = [k for k in keys if k not in pricing["products"]]
    if bad:
        sys.exit("Inconnu dans --only : " + ", ".join(bad) + " (possibles : " + ", ".join(pricing["products"]) + ")")
    print("Abonnements traités : " + ", ".join(f"{k} ({pricing['products'][k]})" for k in keys)
          + ("" if a.only.strip() else " + groupe d'abonnements"))
    api = Api()
    app_id, subs = list_subscriptions(api, pricing)
    found = match(subs, pricing)
    if a.only.strip():
        api.writable = {found[k][1]["id"] for k in keys if k in found}
        untouched = [s["attributes"].get("productId") for _, s in subs if s["id"] not in api.writable]
        print("Jamais modifiés pendant cette exécution : " + ", ".join(untouched))

    print("\n== État actuel dans App Store Connect ==")
    show_versions(api, app_id)
    models = {spec["copy_from"] for spec in to_create(pricing).values()}
    by_id = {s["id"]: k for k, (_, s) in found.items()}
    for _, s in subs:
        key = by_id.get(s["id"])
        show_state(api, s, full_prices=key in models or key in keys and key in to_create(pricing))

    print("\n== " + ("Ce qui serait fait (simulation, rien n'est écrit)" if a.dry_run else "Modifications") + " ==")
    errors = []
    create_missing(api, found, pricing, a.dry_run, keys)
    errors += for_new(api, found, pricing, a.dry_run, keys, ensure_availability)
    if not a.skip_texts:
        errors += sync_localizations(api, found, loc, pricing, a.dry_run, keys, group=not a.only.strip())
    if not a.skip_prices:
        errors += sync_prices(api, found, pricing, a.dry_run, keys)
    errors += for_new(api, found, pricing, a.dry_run, keys, ensure_intro_offers)
    errors += for_new(api, found, pricing, a.dry_run, keys, ensure_screenshot)

    new_ids = {found[k][1]["id"] for k in to_create(pricing) if k in keys and k in found}
    if new_ids and not a.dry_run:
        print("\n== Résultat ==")
        _, subs = list_subscriptions(api, pricing)
        for _, s in subs:
            if s["id"] in new_ids:
                show_state(api, s, full_prices=True)
    if errors:
        print("\nÉCHECS :")
        print("\n".join(errors))
        sys.exit(1)
    print("\nTerminé" + (" (simulation, rien n'a été écrit)" if a.dry_run else ""))


if __name__ == "__main__":
    main()
