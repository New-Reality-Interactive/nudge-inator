#!/usr/bin/env python3
"""Replaces one screenshot of an App Store version's iPhone set in App Store Connect.

Usage: python3 -I scripts/asc-replace-screenshot.py <version> <position> <image.png> [--yes]
  version   the App Store version, such as 1.7.3 (it must still be editable)
  position  the slide to replace, counted from 1, as App Store Connect shows them
  image     the new screenshot (scripts/app-store-shots.sh writes the set)

It reserves the new screenshot in the set, uploads it, commits it with its checksum, waits for
App Store Connect to process it, deletes the old one and puts the new one in the old one's place.
Asks before it writes, unless given --yes. Nothing is submitted or released.

Apple lists the app screenshot resources as deprecated in favour of the App Asset Library; they
still answer, and asc-launch-check.py reads them. The API key and client are in scripts/asc_api.py.
"""

import hashlib
import os
import sys
import time
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_api import Client, attrs, die, read_config, the_app  # noqa: E402

DISPLAY_TYPE = "APP_IPHONE_61"


def upload_parts(operations, data):
    for operation in operations:
        chunk = data[operation["offset"]:operation["offset"] + operation["length"]]
        request = urllib.request.Request(operation["url"], data=chunk, method=operation["method"])
        for header in operation.get("requestHeaders", []):
            request.add_header(header["name"], header["value"])
        try:
            urllib.request.urlopen(request, timeout=120).read()
        except Exception as error:  # the URLs are unauthenticated and time-limited
            die(f"uploading part at offset {operation['offset']} failed: {error}")


def main(argv):
    args = [a for a in argv[1:] if a != "--yes"]
    yes = "--yes" in argv
    if len(args) != 3 or not args[1].isdigit():
        die(__doc__.split("\n\n")[0])
    version, position, path = args[0], int(args[1]), args[2]
    if not os.path.isfile(path):
        die(f"no file {path}")
    with open(path, "rb") as f:
        data = f.read()

    client = Client(read_config())
    app = the_app(client)
    versions, _ = client.get_all(f"/v1/apps/{app['id']}/appStoreVersions", {"filter[versionString]": version})
    if not versions:
        die(f"no App Store version {version}")
    locs, _ = client.get_all(f"/v1/appStoreVersions/{versions[0]['id']}/appStoreVersionLocalizations")
    loc = [l for l in locs if attrs(l).get("locale") == "en-US"]
    if not loc:
        die("no en-US localization")
    sets, _ = client.get_all(f"/v1/appStoreVersionLocalizations/{loc[0]['id']}/appScreenshotSets")
    sets = [s for s in sets if attrs(s).get("screenshotDisplayType") == DISPLAY_TYPE]
    if not sets:
        die(f"no {DISPLAY_TYPE} screenshot set")
    set_id = sets[0]["id"]
    shots, _ = client.get_all(f"/v1/appScreenshotSets/{set_id}/appScreenshots")
    if not 1 <= position <= len(shots):
        die(f"position {position} is out of range: the set holds {len(shots)}")
    old = shots[position - 1]
    print(f"Version {version}, {DISPLAY_TYPE}: replace slide {position} ({attrs(old).get('fileName')}, "
          f"{attrs(old).get('fileSize')} bytes) with {os.path.basename(path)} ({len(data)} bytes).")
    if not yes:
        if not sys.stdin.isatty() or input("Go? [y/N] ").strip().lower() != "y":
            die("it needs an answer: run it in a terminal or give --yes")

    reservation = client.send("POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots",
        "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}},
    }})["data"]
    new_id = reservation["id"]
    upload_parts(attrs(reservation)["uploadOperations"], data)
    client.send("PATCH", f"/v1/appScreenshots/{new_id}", {"data": {
        "type": "appScreenshots", "id": new_id,
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()},
    }})
    state = None
    for _ in range(60):
        state = (attrs(client.get(f"/v1/appScreenshots/{new_id}")["data"]).get("assetDeliveryState") or {})
        if state.get("state") in ("COMPLETE", "FAILED"):
            break
        time.sleep(5)
    if state.get("state") != "COMPLETE":
        die(f"the new screenshot didn't process: {state}. The old one is untouched; delete {new_id} "
            f"in App Store Connect if it shows.")
    print("Uploaded and processed.")

    client.send("DELETE", f"/v1/appScreenshots/{old['id']}", None)
    shots, _ = client.get_all(f"/v1/appScreenshotSets/{set_id}/appScreenshots")
    order = [s["id"] for s in shots if s["id"] != new_id]
    order.insert(position - 1, new_id)
    client.send("PATCH", f"/v1/appScreenshotSets/{set_id}/relationships/appScreenshots",
                {"data": [{"type": "appScreenshots", "id": i} for i in order]})
    shots, _ = client.get_all(f"/v1/appScreenshotSets/{set_id}/appScreenshots")
    for i, s in enumerate(shots, 1):
        print(f"  {i} {attrs(s).get('fileName')} {attrs(s).get('fileSize')} "
              f"{(attrs(s).get('assetDeliveryState') or {}).get('state')}")


if __name__ == "__main__":
    main(sys.argv)
