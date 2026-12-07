#!/usr/bin/env python3
"""Prepares an App Store version in App Store Connect and, if asked, submits it.

Usage: asc-release.py --version 1.2 [--submit]

Reads the App Store Connect API key from ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH,
and the listing for each language from docs/app-store/locales/<locale>.json.

1. Finds the app by bundle ID and the editable App Store version, creating it if needed.
2. Attaches the newest processed build of that version.
3. Writes name, subtitle and privacy URL (app info) and description, keywords,
   promotional text, What's New and URLs (version) for every locale file.
4. Copies the App Review details from the live version if the new one has none, and
   sets their notes from docs/app-store/review-notes.txt.
5. With --submit, adds the version to a review submission and submits it.

Without --submit it only prepares, so the result can be checked in App Store Connect.
Secrets are never printed.
"""
import argparse
import glob
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt  # PyJWT

API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "io.github.keasbeexd.cloudroll"
LOCALES_DIR = os.path.join(os.path.dirname(__file__), "..", "docs", "app-store", "locales")
REVIEW_NOTES = os.path.join(os.path.dirname(__file__), "..", "docs", "app-store", "review-notes.txt")
EDITABLE_STATES = {
    "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED",
    "INVALID_BINARY",
}
INFO_FIELDS = ("name", "subtitle", "privacyPolicyUrl")
VERSION_FIELDS = ("description", "keywords", "promotionalText", "whatsNew", "supportUrl", "marketingUrl")
REVIEW_FIELDS = (
    "contactFirstName", "contactLastName", "contactPhone", "contactEmail",
    "demoAccountName", "demoAccountPassword", "demoAccountRequired", "notes",
)


class ASC:
    def __init__(self):
        with open(os.environ["ASC_KEY_PATH"]) as f:
            self.key = f.read()
        self.key_id = os.environ["ASC_KEY_ID"]
        self.issuer = os.environ["ASC_ISSUER_ID"]

    def token(self):
        now = int(time.time())
        return jwt.encode(
            {"iss": self.issuer, "iat": now, "exp": now + 15 * 60, "aud": "appstoreconnect-v1"},
            self.key, algorithm="ES256", headers={"kid": self.key_id, "typ": "JWT"},
        )

    def call(self, method, path, body=None, query=None):
        url = API + path
        if query:
            url += "?" + urllib.parse.urlencode(query)
        data = json.dumps(body).encode() if body is not None else None
        request = urllib.request.Request(url, data=data, method=method)
        request.add_header("Authorization", "Bearer " + self.token())
        if data is not None:
            request.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                raw = response.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as error:
            detail = error.read().decode(errors="replace")
            sys.exit(f"{method} {path} failed with HTTP {error.code}: {detail}")

    def get(self, path, **query):
        return self.call("GET", path, query=query or None)


def attributes(source, fields):
    return {field: source[field] for field in fields if field in source}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", required=True)
    parser.add_argument("--submit", action="store_true")
    args = parser.parse_args()
    asc = ASC()

    apps = asc.get("/v1/apps", **{"filter[bundleId]": BUNDLE_ID})["data"]
    if not apps:
        sys.exit(f"No app with bundle ID {BUNDLE_ID}")
    app_id = apps[0]["id"]
    print(f"App {app_id}")

    # The version to release, created if App Store Connect doesn't have it yet.
    versions = asc.get(f"/v1/apps/{app_id}/appStoreVersions",
                       **{"filter[platform]": "IOS", "limit": "20"})["data"]
    version = next((v for v in versions if v["attributes"]["versionString"] == args.version), None)
    live = next((v for v in versions if v["attributes"]["appStoreState"] == "READY_FOR_SALE"), None)
    if version is None:
        version = asc.call("POST", "/v1/appStoreVersions", {"data": {
            "type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": args.version},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
        }})["data"]
        print(f"Created version {args.version}")
    state = version["attributes"]["appStoreState"]
    print(f"Version {args.version} ({version['id']}): {state}")
    if state not in EDITABLE_STATES:
        sys.exit(f"Version {args.version} is {state}, so it can't be edited or submitted.")

    # The newest processed build of this version.
    builds = asc.get("/v1/builds", **{
        "filter[app]": app_id, "filter[preReleaseVersion.version]": args.version,
        "filter[processingState]": "VALID", "sort": "-uploadedDate", "limit": "1",
    })["data"]
    if not builds:
        sys.exit(f"No processed build of {args.version} yet; wait for App Store Connect to finish processing.")
    build = builds[0]
    asc.call("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build",
             {"data": {"type": "builds", "id": build["id"]}})
    print(f"Build {build['attributes']['version']} attached")

    # App info (name, subtitle): the one that isn't live is the editable one.
    infos = asc.get(f"/v1/apps/{app_id}/appInfos")["data"]
    live_states = {"READY_FOR_SALE", "READY_FOR_DISTRIBUTION"}
    info = next((i for i in infos if i["attributes"].get("appStoreState", i["attributes"].get("state")) not in live_states), infos[0])

    listings = {}
    for path in sorted(glob.glob(os.path.join(LOCALES_DIR, "*.json"))):
        with open(path) as f:
            listings[os.path.basename(path)[:-5]] = json.load(f)

    # App info first: adding a language there also creates that language on the version.
    info_locs = {l["attributes"]["locale"]: l["id"]
                 for l in asc.get(f"/v1/appInfos/{info['id']}/appInfoLocalizations", limit="50")["data"]}
    for locale, listing in listings.items():
        info_attrs = attributes(listing, INFO_FIELDS)
        if locale in info_locs:
            asc.call("PATCH", f"/v1/appInfoLocalizations/{info_locs[locale]}", {"data": {
                "type": "appInfoLocalizations", "id": info_locs[locale], "attributes": info_attrs}})
        else:
            asc.call("POST", "/v1/appInfoLocalizations", {"data": {
                "type": "appInfoLocalizations", "attributes": {"locale": locale, **info_attrs},
                "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}}}})
        print(f"App info {locale}: {'updated' if locale in info_locs else 'added'}")

    # Read the version's languages only now, after the app info step may have added some.
    version_locs = {l["attributes"]["locale"]: l["id"]
                    for l in asc.get(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations", limit="50")["data"]}
    for locale, listing in listings.items():
        version_attrs = attributes(listing, VERSION_FIELDS)
        if locale in version_locs:
            asc.call("PATCH", f"/v1/appStoreVersionLocalizations/{version_locs[locale]}", {"data": {
                "type": "appStoreVersionLocalizations", "id": version_locs[locale], "attributes": version_attrs}})
        else:
            asc.call("POST", "/v1/appStoreVersionLocalizations", {"data": {
                "type": "appStoreVersionLocalizations", "attributes": {"locale": locale, **version_attrs},
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
        print(f"Version listing {locale}: {'updated' if locale in version_locs else 'added'}")

    # App Review details (contact, demo account) carry over from the live version.
    detail = asc.get(f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail").get("data")
    if detail is None and live is not None:
        previous = asc.get(f"/v1/appStoreVersions/{live['id']}/appStoreReviewDetail").get("data")
        if previous is not None:
            detail = asc.call("POST", "/v1/appStoreReviewDetails", {"data": {
                "type": "appStoreReviewDetails",
                "attributes": attributes(previous["attributes"], REVIEW_FIELDS),
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})["data"]
            print("App Review details copied from the live version")
    if detail is None:
        sys.exit("The version has no App Review details (contact, demo account); add them in App Store Connect.")
    # The notes for the reviewer live in the repo, so changes to them ship with the code.
    with open(REVIEW_NOTES) as f:
        notes = f.read().strip()
    if detail["attributes"].get("notes") != notes:
        asc.call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}", {"data": {
            "type": "appStoreReviewDetails", "id": detail["id"], "attributes": {"notes": notes}}})
        detail["attributes"]["notes"] = notes
        print("App Review notes set from docs/app-store/review-notes.txt")
    if detail["attributes"].get("demoAccountRequired") and not detail["attributes"].get("demoAccountName"):
        sys.exit("App Review details say a demo account is required but name none; fix them in App Store Connect.")

    if not args.submit:
        print("Prepared. Check it in App Store Connect, then run again with submit to send it to App Review.")
        return

    # Reuse a submission that hasn't been sent yet, else start one.
    open_submissions = asc.get("/v1/reviewSubmissions", **{
        "filter[app]": app_id, "filter[platform]": "IOS", "filter[state]": "READY_FOR_REVIEW"})["data"]
    if open_submissions:
        submission = open_submissions[0]
    else:
        submission = asc.call("POST", "/v1/reviewSubmissions", {"data": {
            "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
    items = asc.get(f"/v1/reviewSubmissions/{submission['id']}/items", include="appStoreVersion")["data"]
    has_version = any(
        (item.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}).get("id") == version["id"]
        for item in items)
    if not has_version:
        asc.call("POST", "/v1/reviewSubmissionItems", {"data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": submission["id"]}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
    asc.call("PATCH", f"/v1/reviewSubmissions/{submission['id']}", {"data": {
        "type": "reviewSubmissions", "id": submission["id"], "attributes": {"submitted": True}}})
    print(f"Submitted {args.version} (build {build['attributes']['version']}) for App Review")


if __name__ == "__main__":
    main()
