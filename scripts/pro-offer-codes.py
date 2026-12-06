#!/usr/bin/env python3
"""Free Pro codes for TestFlight testers (#543): makes a batch of one-time use codes for the
"TestFlight Testers" offer in App Store Connect, then hands them out one tester at a time and
keeps track of which have been used.

Usage: python3 -I scripts/pro-offer-codes.py <command>
  create [--count N] [--expires YYYY-MM-DD] [--yes]
          makes a batch of production codes (500 and 2027-03-31 unless given) for the offer and
          saves them to the ledger. It checks first that the offer is active and free in every
          country or region. If the offer already has an active production batch, it saves that
          batch's codes and makes no new one. Without --yes it asks before it makes the batch.
  give <tester>
          prints the next code nobody has, with its redeem link, and records who it went to and
          when. A tester who already has a code gets the same one again.
  used <tester or code>
          records that the tester redeemed their code. App Store Connect doesn't say which codes
          were redeemed, so this is marked when the tester says so.
  list    shows how many codes are given and used, and who has each.

The ledger is ~/.appstoreconnect/nudge-inator-pro-codes.csv, outside the repo, because every
code unlocks Pro (NUDGE_CODES_LEDGER overrides it, for tests). The API key and client are in
scripts/asc_api.py.
"""

import csv
import datetime
import os
import re
import sys
import time
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_api import API, PRO_PRODUCT_ID, Client, attrs, die, read_config, the_app  # noqa: E402

LEDGER = os.environ.get("NUDGE_CODES_LEDGER") or os.path.expanduser(
    "~/.appstoreconnect/nudge-inator-pro-codes.csv")
FIELDS = ["code", "expires", "tester", "given", "used", "link"]
OFFER_NAME = "TestFlight Testers"
DEFAULT_COUNT = 500
DEFAULT_EXPIRES = "2027-03-31"
USAGE = ("usage: python3 -I scripts/pro-offer-codes.py create [--count N] [--expires YYYY-MM-DD] [--yes]"
         " | give <tester> | used <tester or code> | list")


# --- Ledger --------------------------------------------------------------------------------

def read_ledger():
    if not os.path.isfile(LEDGER):
        return []
    with open(LEDGER, newline="") as f:
        return [{field: row.get(field) or "" for field in FIELDS} for row in csv.DictReader(f)]


def write_ledger(rows):
    temporary = LEDGER + ".tmp"
    with open(temporary, "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=FIELDS, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    os.chmod(temporary, 0o600)
    os.replace(temporary, LEDGER)


def codes_or_die():
    rows = read_ledger()
    if not rows:
        die("no codes yet: run 'python3 -I scripts/pro-offer-codes.py create' first")
    return rows


def print_code(line, row):
    print(line)
    if row["link"]:
        print(f"  {row['link']}")


def today():
    return datetime.date.today().isoformat()


def give(tester):
    tester = " ".join(tester.split())
    if not tester:
        die("give needs the tester's name")
    rows = codes_or_die()
    mine = next((r for r in rows if r["tester"].casefold() == tester.casefold()), None)
    if mine:
        print_code(f"{mine['tester']} already has {mine['code']} (redeem by {mine['expires']})", mine)
        return
    free = next((r for r in rows if not r["tester"]), None)
    if not free:
        die("every code has been given out; make more with 'create'")
    free["tester"], free["given"] = tester, today()
    write_ledger(rows)
    print_code(f"{tester}: {free['code']} (redeem by {free['expires']})", free)


def used(who):
    rows = codes_or_die()
    wanted = " ".join(who.split()).casefold()
    row = next((r for r in rows if r["tester"] and wanted in (r["tester"].casefold(), r["code"].casefold())), None)
    if not row:
        die(f"no code given to or matching '{who}'")
    row["used"] = row["used"] or today()
    write_ledger(rows)
    print(f"{row['tester']}: {row['code']} marked used")


def show():
    rows = codes_or_die()
    given = [r for r in rows if r["tester"]]
    print(f"{len(rows)} codes: {len(given)} given, {sum(1 for r in rows if r['used'])} used, "
          f"{len(rows) - len(given)} free")
    for r in given:
        print(f"{r['tester']:<20}{r['code']}  given {r['given']}" + (f"  used {r['used']}" if r["used"] else ""))


# --- App Store Connect ---------------------------------------------------------------------

def the_offer(client, app):
    purchases, _ = client.get_all(f"/v1/apps/{app['id']}/inAppPurchasesV2")
    pro = next((p for p in purchases if attrs(p).get("productId") == PRO_PRODUCT_ID), None)
    if not pro:
        die(f"the app has no In-App Purchase {PRO_PRODUCT_ID}")
    offers, _ = client.get_all(f"/v2/inAppPurchases/{pro['id']}/offerCodes")
    offer = next((o for o in offers if attrs(o).get("name") == OFFER_NAME), None)
    if not offer:
        die(f"Pro has no offer named '{OFFER_NAME}'; create it in App Store Connect, free for every customer")
    if not attrs(offer).get("active"):
        die(f"the offer '{OFFER_NAME}' isn't active")
    # A free offer has no price point in any country or region.
    prices, _ = client.get_all(f"/v1/inAppPurchaseOfferCodes/{offer['id']}/prices", {"limit": "200"})
    priced = [p for p in prices if (p.get("relationships", {}).get("pricePoint") or {}).get("data")]
    if not prices or priced:
        die(f"the offer '{OFFER_NAME}' isn't free in {len(priced)} of {len(prices)} countries or regions")
    return offer


def parse_values(text):
    """The codes in a batch's download, each with its redeem link: production rows are
    "CODE,https://apps.apple.com/redeem?...", sandbox rows the code alone."""
    values = []
    for row in csv.reader(text.splitlines()):
        if row and re.fullmatch(r"[A-Z0-9]+", row[0].strip()):
            link = row[1].strip() if len(row) > 1 and row[1].strip().startswith("https://") else ""
            values.append((row[0].strip(), link))
    return values


def code_values(client, batch_id, expected):
    """The batch's codes. Apple may still be generating them, so this waits a few minutes."""
    request = urllib.request.Request(f"{API}/v1/inAppPurchaseOfferCodeOneTimeUseCodes/{batch_id}/values",
                                     headers={"Authorization": client._authorization(), "Accept": "text/csv"})
    for _ in range(10):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                text = response.read().decode()
        except urllib.error.HTTPError as error:
            die(f"downloading the codes returned {error.code}")
        values = parse_values(text)
        if len(values) >= expected:
            return values
        print(f"Waiting for Apple to generate the codes ({len(values)} of {expected})...", flush=True)
        time.sleep(30)
    die(f"Apple has generated {len(values)} of {expected} codes so far; run create again later")


def create(count, expires, yes):
    existing = read_ledger()
    if existing:
        die(f"{LEDGER} already holds {len(existing)} codes; give those out first")
    client = Client(read_config())
    offer = the_offer(client, the_app(client))
    batches, _ = client.get_all(f"/v1/inAppPurchaseOfferCodes/{offer['id']}/oneTimeUseCodes")
    batch = next((b for b in batches if attrs(b).get("environment") == "PRODUCTION" and attrs(b).get("active")), None)
    if batch:
        print(f"The offer already has an active production batch of {attrs(batch).get('numberOfCodes')} codes, "
              f"expiring {attrs(batch).get('expirationDate')}: saving those, making none.")
    else:
        print(f"Will make: {count} one-time use production codes for '{OFFER_NAME}' (free Pro), "
              f"expiring {expires}")
        if not yes and input("Go ahead? [y/N] ").strip().lower() != "y":
            die("nothing changed")
        batch = client.send("POST", "/v1/inAppPurchaseOfferCodeOneTimeUseCodes", {"data": {
            "type": "inAppPurchaseOfferCodeOneTimeUseCodes",
            "attributes": {"numberOfCodes": count, "expirationDate": expires, "environment": "PRODUCTION"},
            "relationships": {"offerCode": {"data": {"type": "inAppPurchaseOfferCodes", "id": offer["id"]}}}}})["data"]
    values = code_values(client, batch["id"], attrs(batch).get("numberOfCodes") or count)
    expiry = attrs(batch).get("expirationDate") or expires
    os.makedirs(os.path.dirname(LEDGER), exist_ok=True)
    write_ledger([{"code": code, "expires": expiry, "tester": "", "given": "", "used": "", "link": link}
                  for code, link in values])
    print(f"Saved {len(values)} codes, expiring {expiry}, to {LEDGER}.")


def main():
    args = sys.argv[1:]
    command = args[0] if args else ""
    rest = args[1:]
    if command == "give" and len(rest) == 1:
        give(rest[0])
    elif command == "used" and len(rest) == 1:
        used(rest[0])
    elif command == "list" and not rest:
        show()
    elif command == "create":
        count, expires, yes = DEFAULT_COUNT, DEFAULT_EXPIRES, False
        while rest:
            flag = rest.pop(0)
            if flag == "--yes":
                yes = True
            elif flag == "--count" and rest and rest[0].isdigit() and int(rest[0]) > 0:
                count = int(rest.pop(0))
            elif flag == "--expires" and rest and re.fullmatch(r"\d{4}-\d{2}-\d{2}", rest[0]):
                expires = rest.pop(0)
            else:
                die(USAGE)
        create(count, expires, yes)
    else:
        die(USAGE)


if __name__ == "__main__":
    main()
