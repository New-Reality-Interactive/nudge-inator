#!/usr/bin/env python3
"""Reads App Store Connect and reports what is and isn't ready for the App Store launch.

Read-only: it sends only GET requests, so it changes nothing in App Store Connect.

Usage: python3 -I scripts/asc-launch-check.py [version]
  version  the App Store version to check, such as 1.7.0; defaults to the one being prepared.

The API key lives outside the repo, in ~/.appstoreconnect/config.env:
  ASC_ISSUER_ID, ASC_KEY_ID and ASC_KEY_PATH (the .p8 file). The token is signed with openssl,
so the script needs no Python packages. The API doesn't cover agreements, banking, tax or the
Small Business Program; those are checked by hand in App Store Connect.

Exit status: 0 when nothing failed, 1 when a check failed, 2 when the script couldn't run.
"""

import base64
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONFIG = os.path.expanduser("~/.appstoreconnect/config.env")
API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "com.newrealityinteractive.nudgeinator"
PRO_PRODUCT_ID = "com.newrealityinteractive.nudgeinator.pro"
PRO_PRICE_USD = "4.99"

failures = 0
warnings = 0


def die(message):
    print(f"ERROR: {message}", file=sys.stderr)
    sys.exit(2)


def ok(message):
    print(f"  PASS  {message}")


def fail(message):
    global failures
    failures += 1
    print(f"  FAIL  {message}")


def warn(message):
    global warnings
    warnings += 1
    print(f"  WARN  {message}")


def info(message):
    print(f"  ----  {message}")


def section(title):
    print(f"\n== {title}")


# --- Configuration and token ---------------------------------------------------------------

def read_config():
    if not os.path.isfile(CONFIG):
        die(f"{CONFIG} not found")
    values = {}
    with open(CONFIG) as f:
        for line in f:
            match = re.match(r'^\s*(\w+)\s*=\s*"?([^"#]*?)"?\s*$', line)
            if match:
                values[match.group(1)] = os.path.expandvars(match.group(2))
    for key in ("ASC_ISSUER_ID", "ASC_KEY_ID", "ASC_KEY_PATH"):
        if not values.get(key) or "REPLACE" in values[key]:
            die(f"{key} is missing from {CONFIG}")
    if not os.path.isfile(values["ASC_KEY_PATH"]):
        die(f"the key file named by ASC_KEY_PATH doesn't exist")
    return values


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der):
    """openssl writes an ECDSA signature as DER; a JWT wants r and s, 32 bytes each."""
    if der[0] != 0x30:
        die("unexpected signature format from openssl")
    index = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        if der[index] != 0x02:
            die("unexpected signature format from openssl")
        length = der[index + 1]
        value = der[index + 2:index + 2 + length].lstrip(b"\x00")
        parts.append(value.rjust(32, b"\x00"))
        index += 2 + length
    return parts[0] + parts[1]


def make_token(config):
    now = int(time.time())
    header = {"alg": "ES256", "kid": config["ASC_KEY_ID"], "typ": "JWT"}
    payload = {"iss": config["ASC_ISSUER_ID"], "iat": now, "exp": now + 15 * 60,
               "aud": "appstoreconnect-v1"}
    signing_input = (b64url(json.dumps(header, separators=(",", ":")).encode()) + "." +
                     b64url(json.dumps(payload, separators=(",", ":")).encode()))
    result = subprocess.run(["openssl", "dgst", "-sha256", "-sign", config["ASC_KEY_PATH"]],
                            input=signing_input.encode(), capture_output=True)
    if result.returncode != 0:
        die("openssl couldn't sign the token: " + result.stderr.decode().strip())
    return signing_input + "." + b64url(der_to_raw(result.stdout))


# --- API -----------------------------------------------------------------------------------

class Client:
    def __init__(self, token):
        self.token = token

    def get(self, path, params=None):
        """One GET. Returns the decoded JSON, or None for a 404."""
        url = path if path.startswith("http") else API + path
        if params:
            url += "?" + urllib.parse.urlencode(params)
        request = urllib.request.Request(url, headers={"Authorization": f"Bearer {self.token}"})
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return json.load(response)
        except urllib.error.HTTPError as error:
            if error.code == 404:
                return None
            body = error.read().decode(errors="replace")
            try:
                detail = "; ".join(e.get("detail", e.get("title", "")) for e in json.loads(body)["errors"])
            except (ValueError, KeyError):
                detail = body[:300]
            die(f"GET {path} returned {error.code}: {detail}")
        except urllib.error.URLError as error:
            die(f"GET {path} failed: {error.reason}")

    def get_all(self, path, params=None):
        """Every page of a list. Returns (data, included)."""
        data, included = [], []
        page = self.get(path, params)
        while page:
            items = page.get("data")
            data += items if isinstance(items, list) else [items] if items else []
            included += page.get("included", [])
            next_url = page.get("links", {}).get("next")
            page = self.get(next_url) if next_url else None
        return data, included


def attrs(resource):
    return (resource or {}).get("attributes", {}) or {}


# --- Checks --------------------------------------------------------------------------------

REQUIRED_SCREENSHOTS = "APP_IPHONE_61"  # iPhone with Dynamic Island (medium display)
REQUIRED_SCREENSHOT_SIZES = {(1179, 2556), (2556, 1179), (1206, 2622), (2622, 1206)}
DESCRIPTION_LIMIT = 4000
KEYWORDS_LIMIT = 100
PROMOTIONAL_TEXT_LIMIT = 170
EDITABLE_STATES = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"}


def find_app(client):
    section("App")
    apps, _ = client.get_all("/v1/apps", {"filter[bundleId]": BUNDLE_ID})
    apps = [a for a in apps if attrs(a).get("bundleId") == BUNDLE_ID]
    if not apps:
        die(f"no app with bundle ID {BUNDLE_ID}")
    app = apps[0]
    a = attrs(app)
    info(f"{a.get('name')} ({a.get('bundleId')}), SKU {a.get('sku')}, primary locale {a.get('primaryLocale')}")
    return app


def find_version(client, app, wanted):
    section("App Store version")
    versions, _ = client.get_all(f"/v1/apps/{app['id']}/appStoreVersions", {"filter[platform]": "IOS"})
    if wanted:
        matches = [v for v in versions if attrs(v).get("versionString") == wanted]
    else:
        matches = [v for v in versions if attrs(v).get("appVersionState") in EDITABLE_STATES]
    if not matches:
        known = ", ".join(f"{attrs(v).get('versionString')} ({attrs(v).get('appVersionState')})" for v in versions)
        fail(f"no App Store version {wanted or 'being prepared'}; App Store Connect has: {known or 'none'}")
        return None
    version = matches[0]
    a = attrs(version)
    ok(f"version {a.get('versionString')} exists, state {a.get('appVersionState')}")
    info(f"release: {a.get('releaseType')}, copyright: {a.get('copyright') or '(none)'}")
    if not a.get("copyright"):
        fail("the version has no copyright")
    return version


def check_build(client, version, wanted):
    section("Build")
    build = client.get(f"/v1/appStoreVersions/{version['id']}/build")
    build = (build or {}).get("data")
    if not build:
        fail(f"no build is attached to the version; the {wanted} build is uploaded at release "
             "(docs/agents/release.md), then chosen on the version page")
        return
    a = attrs(build)
    detail = f"build {a.get('version')}, processing {a.get('processingState')}, uploaded {a.get('uploadedDate')}"
    if a.get("processingState") == "VALID" and not a.get("expired"):
        ok(detail)
    else:
        fail(detail)
    if a.get("usesNonExemptEncryption") is None:
        fail("the build's export compliance (encryption) answer is missing")


def check_version_text(client, version):
    section("Product page text")
    locs, _ = client.get_all(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")
    if not locs:
        fail("the version has no localization")
    for loc in locs:
        a = attrs(loc)
        locale = a.get("locale")
        for field, limit in (("description", DESCRIPTION_LIMIT), ("keywords", KEYWORDS_LIMIT)):
            value = a.get(field) or ""
            if not value:
                fail(f"{locale}: {field} is empty")
            elif len(value) > limit:
                fail(f"{locale}: {field} is {len(value)} characters, over the {limit} limit")
            else:
                ok(f"{locale}: {field}, {len(value)} characters")
        promo = a.get("promotionalText") or ""
        if len(promo) > PROMOTIONAL_TEXT_LIMIT:
            fail(f"{locale}: promotional text is {len(promo)} characters, over {PROMOTIONAL_TEXT_LIMIT}")
        elif promo:
            ok(f"{locale}: promotional text, {len(promo)} characters")
        else:
            info(f"{locale}: no promotional text (optional)")
        if a.get("supportUrl"):
            ok(f"{locale}: support URL {a['supportUrl']}")
        else:
            fail(f"{locale}: support URL is empty")
        info(f"{locale}: marketing URL {a.get('marketingUrl') or '(none, optional)'}")
        check_screenshots(client, loc, locale)


def check_screenshots(client, loc, locale):
    sets, _ = client.get_all(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")
    by_type = {attrs(s).get("screenshotDisplayType"): s for s in sets}
    required_count = 0
    for display_type, screenshot_set in sorted(by_type.items()):
        shots, _ = client.get_all(f"/v1/appScreenshotSets/{screenshot_set['id']}/appScreenshots")
        if display_type == REQUIRED_SCREENSHOTS:
            required_count = len(shots)
        broken = [attrs(s).get("fileName") for s in shots
                  if (attrs(s).get("assetDeliveryState") or {}).get("state") != "COMPLETE"]
        sizes = {((attrs(s).get("imageAsset") or {}).get("width"), (attrs(s).get("imageAsset") or {}).get("height"))
                 for s in shots}
        detail = f"{locale}: {len(shots)} screenshots for {display_type}, sizes {sorted(sizes)}"
        if broken:
            fail(f"{detail}; not finished processing: {', '.join(broken)}")
        elif display_type == REQUIRED_SCREENSHOTS and not sizes <= REQUIRED_SCREENSHOT_SIZES:
            fail(f"{detail}; not a size App Store Connect accepts for this display")
        elif shots:
            ok(detail)
    if not required_count:
        fail(f"{locale}: no screenshots for {REQUIRED_SCREENSHOTS}, the size App Store Connect requires")
    warn("iPhone Duo screenshots: Apple requires them from April 2027 for apps built with the iOS 27.1 "
         "SDK or later (planned for 1.12)")


def check_review_details(client, version):
    section("App Review details")
    detail = client.get(f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail")
    detail = (detail or {}).get("data")
    if not detail:
        fail("the version has no App Review contact details")
        return
    a = attrs(detail)
    missing = [f for f in ("contactFirstName", "contactLastName", "contactEmail", "contactPhone") if not a.get(f)]
    if missing:
        fail(f"App Review contact is missing: {', '.join(missing)}")
    else:
        ok("App Review contact name, email and phone are filled in")
    if a.get("demoAccountRequired"):
        if a.get("demoAccountName") and a.get("demoAccountPassword"):
            ok("a demo account is given")
        else:
            fail("a demo account is marked required but isn't filled in")
    else:
        ok("no demo account needed")
    notes = a.get("notes") or ""
    if notes:
        ok(f"App Review notes, {len(notes)} characters")
    else:
        warn("no App Review notes; docs/release-notes/<version>-review-notes.md holds the text")


def check_app_info(client, app):
    section("App information")
    infos, _ = client.get_all(f"/v1/apps/{app['id']}/appInfos")
    current = [i for i in infos if attrs(i).get("state") in EDITABLE_STATES | {"WAITING_FOR_REVIEW", "IN_REVIEW"}]
    app_info = (current or infos or [None])[0]
    if not app_info:
        fail("the app has no app information")
        return
    a = attrs(app_info)
    if a.get("appStoreAgeRating"):
        ok(f"age rating {a['appStoreAgeRating']}")
    else:
        fail("the age rating questions aren't answered")
    category = (client.get(f"/v1/appInfos/{app_info['id']}/primaryCategory") or {}).get("data")
    if category:
        ok(f"primary category {category['id']}")
    else:
        fail("no primary category")
    locs, _ = client.get_all(f"/v1/appInfos/{app_info['id']}/appInfoLocalizations")
    for loc in locs:
        la = attrs(loc)
        locale = la.get("locale")
        ok(f"{locale}: name \"{la.get('name')}\", subtitle \"{la.get('subtitle') or ''}\"")
        if la.get("privacyPolicyUrl"):
            ok(f"{locale}: privacy policy URL {la['privacyPolicyUrl']}")
        else:
            fail(f"{locale}: privacy policy URL is empty")
    info("the App Privacy answers aren't in the API: check App Privacy in App Store Connect")


def check_pricing(client, app):
    section("Price and availability")
    prices, included = client.get_all(f"/v1/appPriceSchedules/{app['id']}/manualPrices",
                                      {"include": "appPricePoint,territory"})
    points = [attrs(r).get("customerPrice") for r in included if r["type"] == "appPricePoints"]
    if points and all(float(p) == 0 for p in points):
        ok("the app is free")
    else:
        fail(f"the app's price isn't free: {points or 'no price set'}")
    availability = (client.get(f"/v2/appAvailabilities/{app['id']}") or {}).get("data")
    territories, _ = client.get_all(f"/v2/appAvailabilities/{app['id']}/territoryAvailabilities",
                                    {"include": "territory", "limit": 200})
    available = {r["relationships"]["territory"]["data"]["id"] for r in territories
                 if attrs(r).get("available")}
    info(f"the app is available in {len(available)} of {len(territories)} countries or regions"
         f"{': ' + ', '.join(sorted(available)) if 0 < len(available) <= 10 else ''}")
    if not available:
        fail("the app is available in no country or region")
    return available, bool(attrs(availability).get("availableInNewTerritories"))


def check_same_availability(app_availability, pro_availability):
    """The app and Pro are sold in the same places (the developer's decision, 2026-12-04)."""
    (app_territories, app_new), (pro_territories, pro_new) = app_availability, pro_availability
    only_pro = sorted(pro_territories - app_territories)
    only_app = sorted(app_territories - pro_territories)
    if only_pro or only_app:
        fail("the app and Pro aren't available in the same countries or regions: "
             f"{len(only_pro)} have only Pro, {len(only_app)} have only the app "
             "(App Store Connect › Pricing and Availability)")
    else:
        ok(f"the app and Pro are available in the same {len(app_territories)} countries or regions")
    if app_new == pro_new:
        ok(f"the app and Pro both {'join' if app_new else 'stay out of'} new countries or regions as Apple adds them")
    else:
        fail(f"new countries or regions: the app {'joins' if app_new else 'stays out'}, "
             f"Pro {'joins' if pro_new else 'stays out'}")


def check_pro(client, app):
    section("Pro purchase")
    purchases, _ = client.get_all(f"/v1/apps/{app['id']}/inAppPurchasesV2")
    pro = [p for p in purchases if attrs(p).get("productId") == PRO_PRODUCT_ID]
    if not pro:
        fail(f"no In-App Purchase with product ID {PRO_PRODUCT_ID}")
        return
    pro = pro[0]
    a = attrs(pro)
    state = a.get("state")
    detail = f"{a.get('name')} ({a.get('inAppPurchaseType')}), state {state}"
    if state in ("READY_TO_SUBMIT", "WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED"):
        ok(detail)
    else:
        fail(detail)
    if a.get("inAppPurchaseType") != "NON_CONSUMABLE":
        fail("Pro isn't a non-consumable")
    if a.get("familySharable"):
        ok("Family Sharing is on")
    else:
        fail("Family Sharing is off")

    prices, included = client.get_all(f"/v1/inAppPurchasePriceSchedules/{pro['id']}/manualPrices",
                                      {"include": "inAppPurchasePricePoint,territory"})
    usd = [attrs(r).get("customerPrice") for r in included if r["type"] == "inAppPurchasePricePoints"]
    if PRO_PRICE_USD in usd:
        ok(f"price {PRO_PRICE_USD} USD")
    else:
        fail(f"price isn't {PRO_PRICE_USD} USD: {usd or 'no price set'}")

    locs, _ = client.get_all(f"/v2/inAppPurchases/{pro['id']}/inAppPurchaseLocalizations")
    if not locs:
        fail("Pro has no display name or description")
    for loc in locs:
        la = attrs(loc)
        ok(f"{la.get('locale')}: \"{la.get('name')}\": \"{la.get('description')}\"")

    shot = (client.get(f"/v2/inAppPurchases/{pro['id']}/appStoreReviewScreenshot") or {}).get("data")
    if shot:
        ok("App Review screenshot is uploaded")
    else:
        fail("no App Review screenshot for Pro (a screenshot of the Pro screen; App Review needs one)")

    availability = (client.get(f"/v2/inAppPurchases/{pro['id']}/inAppPurchaseAvailability") or {}).get("data")
    territories, _ = client.get_all(f"/v1/inAppPurchaseAvailabilities/{pro['id']}/availableTerritories",
                                    {"limit": 200})
    info(f"Pro is available in {len(territories)} countries or regions")
    return {t["id"] for t in territories}, bool(attrs(availability).get("availableInNewTerritories"))


def check_submission(client, app):
    section("Review submission")
    submissions, _ = client.get_all(f"/v1/apps/{app['id']}/reviewSubmissions")
    if not submissions:
        info("nothing has been submitted for review yet")
    for submission in submissions:
        a = attrs(submission)
        info(f"submission {a.get('state')}, submitted {a.get('submittedDate') or 'not yet'}")


def main():
    wanted = sys.argv[1] if len(sys.argv) > 1 else None
    client = Client(make_token(read_config()))
    print(f"App Store launch check for {BUNDLE_ID} (read-only)")
    app = find_app(client)
    version = find_version(client, app, wanted)
    if version:
        check_build(client, version, attrs(version).get("versionString"))
        check_version_text(client, version)
        check_review_details(client, version)
    check_app_info(client, app)
    app_availability = check_pricing(client, app)
    pro_availability = check_pro(client, app)
    if pro_availability:
        check_same_availability(app_availability, pro_availability)
    check_submission(client, app)

    section("Not in the API: check by hand in App Store Connect")
    info("Business: Paid Apps Agreement, bank account and tax forms are Active")
    info("Small Business Program enrollment (#571)")
    info("App Privacy answers match the privacy policy")

    print(f"\n{failures} failed, {warnings} to look at")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
