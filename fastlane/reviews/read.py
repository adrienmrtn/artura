"""Lit les avis (App Store et Google Play) et la fiche chinoise. Ne change rien."""
import base64, collections, json, os, time, urllib.request
import jwt
from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account
e = lambda n: os.environ.get(n, "").strip()
raw = e("ASC_KEY_P8_BASE64") or e("ASC_KEY_P8")
key = (raw if "BEGIN" in raw else base64.b64decode(raw).decode()).replace("\\n", "\n")
now = int(time.time())
tok = jwt.encode({"iss": e("ASC_ISSUER_ID"), "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"}, key, algorithm="ES256", headers={"kid": e("ASC_KEY_ID")})
def get(p):
    u = p if p.startswith("http") else "https://api.appstoreconnect.apple.com/v1/" + p
    return json.load(urllib.request.urlopen(urllib.request.Request(u, headers={"Authorization": "Bearer " + tok}), timeout=60))
for bundle in ("com.vikstudios.artura", "com.vikstudios.bovary", "com.vikstudios.spinoza"):
    found = get(f"apps?filter[bundleId]={bundle}")["data"]
    if not found: print("NOAPP", bundle); continue
    app, page, n, months = found[0]["id"], None, 0, collections.defaultdict(collections.Counter)
    page = f"apps/{app}/customerReviews?limit=200&sort=-createdDate"
    while page:
        r = get(page); page = r["links"].get("next")
        for a in (x["attributes"] for x in r["data"]):
            n += 1; months[a["createdDate"][:7]][a["rating"]] += 1
            if a["rating"] <= 3: print("REVIEW", bundle[15:], json.dumps([a["createdDate"][:10], a["rating"], a["territory"], a["title"], a["body"][:420]], ensure_ascii=False))
    print("APPLE", bundle, n, {k: dict(sorted(v.items())) for k, v in sorted(months.items())})
    for info in get(f"apps/{app}/appStoreVersions?limit=3")["data"] if bundle.endswith("artura") else []:
        print("VERSION", info["attributes"]["versionString"], info["attributes"]["appStoreState"])
        for l in get(f"appStoreVersions/{info['id']}/appStoreVersionLocalizations?limit=50")["data"]:
            if l["attributes"]["locale"].startswith("zh"): print("ZH", json.dumps({k: l["attributes"].get(k) for k in ("locale", "description", "keywords", "whatsNew", "promotionalText")}, ensure_ascii=False))
    for info in get(f"apps/{app}/appInfos")["data"] if bundle.endswith("artura") else []:
        for l in get(f"appInfos/{info['id']}/appInfoLocalizations?limit=50")["data"]:
            if l["attributes"]["locale"].startswith("zh"): print("ZH", l["attributes"]["locale"], l["attributes"]["name"], "|", l["attributes"]["subtitle"])
web = AuthorizedSession(service_account.Credentials.from_service_account_info(json.loads(e("PLAY_SERVICE_ACCOUNT_JSON")), scopes=["https://www.googleapis.com/auth/androidpublisher"]))
for bundle in ("com.vikstudios.artura",):
    r = web.get(f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{bundle}/reviews?maxResults=100").json()
    print("PLAY", bundle, len(r.get("reviews", [])), r.get("error"))
    for x in r.get("reviews", []):
        c = x["comments"][0]["userComment"]; print("GPLAY", c["starRating"], c.get("reviewerLanguage"), c.get("appVersionName"), time.strftime("%F", time.gmtime(int(c["lastModified"]["seconds"]))), c["text"][:420].replace("\n", " "))
