#!/usr/bin/env python3
"""Prepares an uploaded build in App Store Connect: the App Store version's build and App Review
notes, and the TestFlight testers' build. Submit for Review stays the developer's, in App Store
Connect, and so does adding an In-App Purchase to an app's first version: Apple's API docs don't
confirm that the API can do it.

Usage: python3 -I scripts/asc-prepare-submission.py <step> <version> [--yes]
  attach      waits until the uploaded <version> build has processed, then attaches it to the
              App Store version <version>
  notes       puts docs/release-notes/<version>-review-notes.md's text block into the App Store
              version's App Review notes
  testflight  puts the review notes into Beta App Review's notes, the What to Test block of
              docs/release-notes/<version>-testflight.md into the build's What to Test, submits
              the build for Beta App Review and adds it to every external tester group. Apple
              then emails the testers, so it runs only on the developer's go.
  --yes       makes the change without asking; without it, the script shows what it will change
              and asks first.

Each step changes App Store Connect only where it differs from what the step would set, so
running one again does nothing more. The API key and client are in scripts/asc_api.py.
"""

import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_api import REPO, Client, attrs, die, read_config, the_app  # noqa: E402

NOTES_LIMIT = 4000
WAIT_SECONDS = 60 * 60
POLL_SECONDS = 60
LOCALE = "en-US"


def text_block(name):
    """The ```text block of a release-notes file, as App Store Connect takes it."""
    path = os.path.join(REPO, "docs", "release-notes", name)
    if not os.path.isfile(path):
        die(f"{os.path.relpath(path, REPO)} doesn't exist")
    match = re.search(r"^```text\n(.*?)\n```$", open(path).read(), re.S | re.M)
    if not match:
        die(f"{name} has no ```text block")
    text = match.group(1).strip()
    if len(text) > NOTES_LIMIT:
        die(f"{name}'s text block is {len(text)} characters; App Store Connect takes {NOTES_LIMIT}")
    return text


def confirm(change, yes):
    print(f"Will change: {change}")
    if yes:
        return
    if input("Go ahead? [y/N] ").strip().lower() != "y":
        die("nothing changed")


def find_version(client, app, wanted):
    versions, _ = client.get_all(f"/v1/apps/{app['id']}/appStoreVersions", {"filter[platform]": "IOS"})
    for version in versions:
        if attrs(version).get("versionString") == wanted:
            return version
    die(f"App Store Connect has no App Store version {wanted}")


def latest_build(client, app, wanted):
    builds = client.get("/v1/builds", {"filter[app]": app["id"], "filter[preReleaseVersion.version]": wanted,
                                       "sort": "-uploadedDate", "limit": "1"})
    builds = (builds or {}).get("data") or []
    return builds[0] if builds else None


def processed_build(client, app, wanted, wait):
    """The newest <wanted> build once it has processed; waits for it when `wait` is set."""
    deadline = time.time() + (WAIT_SECONDS if wait else 0)
    while True:
        build = latest_build(client, app, wanted)
        state = attrs(build).get("processingState") if build else None
        if state == "VALID":
            if attrs(build).get("expired"):
                die(f"build {attrs(build).get('version')} of {wanted} has expired")
            return build
        if state in ("FAILED", "INVALID"):
            die(f"build {attrs(build).get('version')} of {wanted} is {state}; App Store Connect's email says why")
        if time.time() >= deadline:
            die(f"no processed {wanted} build yet ({state or 'not in App Store Connect'})")
        print(f"Waiting for the {wanted} build to process ({state or 'not in App Store Connect yet'})...", flush=True)
        time.sleep(POLL_SECONDS)


def attach(client, app, wanted, yes):
    version = find_version(client, app, wanted)
    build = processed_build(client, app, wanted, wait=True)
    current = (client.get(f"/v1/appStoreVersions/{version['id']}/build") or {}).get("data")
    label = f"build {attrs(build).get('version')} of {wanted}"
    if current and current["id"] == build["id"]:
        print(f"Nothing to do: {label} is already attached to App Store version {wanted}.")
        return
    confirm(f"attach {label} to App Store version {wanted}"
            + (f", in place of build {attrs(current).get('version')}" if current else ""), yes)
    client.send("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build",
                {"data": {"type": "builds", "id": build["id"]}})
    print(f"Attached {label} to App Store version {wanted}.")


def set_notes(client, kind, resource_id, current, notes, label, yes):
    if current == notes:
        print(f"Nothing to do: {label} already match.")
        return
    confirm(f"{label}, {len(current or '')} characters now, to the release notes' {len(notes)}", yes)
    client.send("PATCH", f"/v1/{kind}/{resource_id}",
                {"data": {"type": kind, "id": resource_id, "attributes": {"notes": notes}}})
    print(f"Updated {label}.")


def notes(client, app, wanted, yes):
    version = find_version(client, app, wanted)
    text = text_block(f"{wanted}-review-notes.md")
    detail = (client.get(f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail") or {}).get("data")
    if not detail:
        die(f"App Store version {wanted} has no App Review details; add the contact in App Store Connect first")
    set_notes(client, "appStoreReviewDetails", detail["id"], attrs(detail).get("notes"), text,
              f"App Store version {wanted}'s App Review notes", yes)


def testflight(client, app, wanted, yes):
    build = processed_build(client, app, wanted, wait=False)
    label = f"build {attrs(build).get('version')} of {wanted}"
    review_notes = text_block(f"{wanted}-review-notes.md")
    what_to_test = text_block(f"{wanted}-testflight.md")

    detail = (client.get(f"/v1/apps/{app['id']}/betaAppReviewDetail") or {}).get("data")
    if not detail:
        die("the app has no Beta App Review details; add the contact in App Store Connect first")
    set_notes(client, "betaAppReviewDetails", detail["id"], attrs(detail).get("notes"), review_notes,
              "Beta App Review's notes", yes)

    localizations, _ = client.get_all(f"/v1/builds/{build['id']}/betaBuildLocalizations")
    localization = next((l for l in localizations if attrs(l).get("locale") == LOCALE), None)
    if localization and attrs(localization).get("whatsNew") == what_to_test:
        print(f"Nothing to do: {label}'s What to Test already matches.")
    else:
        confirm(f"{label}'s What to Test ({LOCALE}) to the release notes' {len(what_to_test)} characters", yes)
        if localization:
            client.send("PATCH", f"/v1/betaBuildLocalizations/{localization['id']}",
                        {"data": {"type": "betaBuildLocalizations", "id": localization["id"],
                                  "attributes": {"whatsNew": what_to_test}}})
        else:
            client.send("POST", "/v1/betaBuildLocalizations",
                        {"data": {"type": "betaBuildLocalizations",
                                  "attributes": {"locale": LOCALE, "whatsNew": what_to_test},
                                  "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}}}})
        print(f"Updated {label}'s What to Test.")

    submission = (client.get(f"/v1/builds/{build['id']}/betaAppReviewSubmission") or {}).get("data")
    if submission:
        print(f"Nothing to do: {label} is already in Beta App Review ({attrs(submission).get('betaReviewState')}).")
    else:
        confirm(f"submit {label} for Beta App Review", yes)
        client.send("POST", "/v1/betaAppReviewSubmissions",
                    {"data": {"type": "betaAppReviewSubmissions",
                              "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}}}})
        print(f"Submitted {label} for Beta App Review.")

    groups, _ = client.get_all(f"/v1/apps/{app['id']}/betaGroups")
    external = [g for g in groups if not attrs(g).get("isInternalGroup")]
    if not external:
        die("the app has no external tester group")
    for group in external:
        name = attrs(group).get("name")
        builds, _ = client.get_all(f"/v1/betaGroups/{group['id']}/relationships/builds")
        if any(b["id"] == build["id"] for b in builds):
            print(f"Nothing to do: {label} is already in the group {name}.")
            continue
        confirm(f"add {label} to the external group {name}; its testers get it once Beta App Review approves", yes)
        client.send("POST", f"/v1/betaGroups/{group['id']}/relationships/builds",
                    {"data": [{"type": "builds", "id": build["id"]}]})
        print(f"Added {label} to the group {name}.")


STEPS = {"attach": attach, "notes": notes, "testflight": testflight}


def main():
    args = [a for a in sys.argv[1:] if a != "--yes"]
    if len(args) != 2 or args[0] not in STEPS or not re.fullmatch(r"\d+\.\d+\.\d+", args[1]):
        die("usage: python3 -I scripts/asc-prepare-submission.py attach|notes|testflight <version> [--yes]")
    step, wanted = args
    client = Client(read_config())
    STEPS[step](client, the_app(client), wanted, "--yes" in sys.argv[1:])


if __name__ == "__main__":
    main()
