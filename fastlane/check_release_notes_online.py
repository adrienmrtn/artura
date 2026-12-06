#!/usr/bin/env python3
"""Relit dans App Store Connect les « Nouveautés » d'une version et les compare à
fastlane/metadata/<langue>/release_notes.txt. Échoue si une langue manque ou diffère.

  APP_VERSION=2.3 python3 fastlane/check_release_notes_online.py
Variables d'environnement : ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8.
"""
import os
import pathlib
import sys

HERE = pathlib.Path(__file__).parent
sys.path.insert(0, str(HERE / "subscriptions"))
from asc_subscriptions import Api  # noqa: E402

BUNDLE = "com.vikstudios.artura"


def main():
    version = os.environ.get("APP_VERSION") or (sys.argv[1] if len(sys.argv) > 1 else None)
    if not version:
        sys.exit("APP_VERSION manquante")
    api = Api()
    apps, _ = api.pages("/v1/apps", {"filter[bundleId]": BUNDLE})
    vers, _ = api.pages(f"/v1/apps/{apps[0]['id']}/appStoreVersions",
                        {"filter[platform]": "IOS", "filter[versionString]": version})
    if not vers:
        sys.exit(f"Version {version} introuvable dans App Store Connect")
    v = vers[0]["attributes"]
    print(f"Version iOS {version} : {v.get('appStoreState')}, sortie {v.get('releaseType')}")
    locs, _ = api.pages(f"/v1/appStoreVersions/{vers[0]['id']}/appStoreVersionLocalizations")
    online = {l["attributes"]["locale"]: (l["attributes"].get("whatsNew") or "").strip() for l in locs}
    bad = []
    for d in sorted(p for p in (HERE / "metadata").iterdir() if p.is_dir()):
        want = (d / "release_notes.txt").read_text(encoding="utf-8").strip()
        got = online.get(d.name)
        if got != want:
            bad.append(f"  {d.name} : {'langue absente' if got is None else 'différent : ' + repr(got[:120])}")
    for l in ("fr-FR", "en-US"):
        print(f"{l} :\n{online.get(l)}")
    if bad:
        print(f"{len(bad)} langue(s) pas à jour :")
        print("\n".join(bad))
        sys.exit(1)
    print(f"OK : nouveautés à jour dans les {len(online)} langues de la version {version}")


if __name__ == "__main__":
    main()
