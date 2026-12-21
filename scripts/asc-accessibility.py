#!/usr/bin/env python3
"""Shows and sets the iPhone's Accessibility Nutrition Label answers in App Store Connect.

Usage: python3 -I scripts/asc-accessibility.py show
       python3 -I scripts/asc-accessibility.py set [--yes] [--url <accessibility page URL>]

show  Reads the app's accessibility declarations and URL. Only GET requests.
set   Creates the iPhone declaration, or updates it, to the answers in
      docs/accessibility-claim.md (section 2): seven features claimed, Captions and Audio
      Descriptions not. Asks before it writes, unless given --yes, and changes only what
      differs. With --url it also sets the app's accessibility URL.

It never publishes: it doesn't send the update request's `publish` attribute, so the answers
stay a draft until the developer publishes them in App Store Connect (Apple's web form allows
publishing only for a device with a live App Store version). Apple says the accessibility URL
goes live at once for an app that is already live, so --url is a separate, explicit choice.

The API key and client are in scripts/asc_api.py. Exit status: 0 when it worked, 2 when it
couldn't run.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_api import Client, attrs, die, read_config, the_app  # noqa: E402

DEVICE_FAMILY = "IPHONE"
TYPE = "accessibilityDeclarations"

# The answers of docs/accessibility-claim.md, section 2, in the form's order.
ANSWERS = {
    "supportsVoiceover": True,
    "supportsVoiceControl": True,
    "supportsLargerText": True,
    "supportsDarkInterface": True,
    "supportsDifferentiateWithoutColorAlone": True,
    "supportsSufficientContrast": True,
    "supportsReducedMotion": True,
    "supportsCaptions": False,
    "supportsAudioDescriptions": False,
}


def declarations(client, app):
    data, _ = client.get_all(f"/v1/apps/{app['id']}/accessibilityDeclarations")
    return data


def iphone_declaration(client, app):
    found = [d for d in declarations(client, app) if attrs(d).get("deviceFamily") == DEVICE_FAMILY]
    return found[0] if found else None


def describe(declaration):
    a = attrs(declaration)
    print(f"  state: {a.get('state')}")
    for name in ANSWERS:
        print(f"  {name}: {a.get(name)}")


def show(client, app):
    print(f"App {app['id']}, accessibility URL: {attrs(app).get('accessibilityUrl')!r}")
    found = declarations(client, app)
    if not found:
        print("No accessibility declarations.")
    for declaration in found:
        print(f"\n{attrs(declaration).get('deviceFamily')} declaration {declaration['id']}")
        describe(declaration)


def confirm(question, yes):
    if yes:
        return True
    if not sys.stdin.isatty():
        die("it needs an answer: run it in a terminal or give --yes")
    return input(f"{question} [y/N] ").strip().lower() == "y"


def set_answers(client, app, yes, url):
    existing = iphone_declaration(client, app)
    if existing is None:
        print("No iPhone declaration yet. It will be created as a draft with:")
        for name, value in ANSWERS.items():
            print(f"  {name}: {value}")
        if confirm("Create it?", yes):
            body = {"data": {
                "type": TYPE,
                "attributes": {"deviceFamily": DEVICE_FAMILY, **ANSWERS},
                "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}},
            }}
            result = client.send("POST", "/v1/accessibilityDeclarations", body)
            print("Created.")
            describe(result["data"])
    else:
        current = attrs(existing)
        changes = {n: v for n, v in ANSWERS.items() if current.get(n) != v}
        print(f"iPhone declaration {existing['id']}, state {current.get('state')}.")
        if not changes:
            print("Its answers already match. Nothing to change.")
        else:
            for name, value in changes.items():
                print(f"  {name}: {current.get(name)} -> {value}")
            if confirm("Update it (no publish)?", yes):
                # Apple: attributes left out of an update default to false, so send them all.
                body = {"data": {"type": TYPE, "id": existing["id"], "attributes": dict(ANSWERS)}}
                result = client.send("PATCH", f"/v1/accessibilityDeclarations/{existing['id']}", body)
                print("Updated.")
                describe(result["data"])
    if url:
        current_url = attrs(app).get("accessibilityUrl")
        if current_url == url:
            print("The accessibility URL already matches.")
        else:
            print(f"Accessibility URL: {current_url!r} -> {url!r}")
            print("Apple says it goes live at once when the app is already live.")
            if confirm("Set it?", yes):
                body = {"data": {"type": "apps", "id": app["id"], "attributes": {"accessibilityUrl": url}}}
                client.send("PATCH", f"/v1/apps/{app['id']}", body)
                print("Set.")
    print("\nNot published. Publish in App Store Connect once 1.7.3 is live.")


def main(argv):
    args = argv[1:]
    if not args or args[0] not in ("show", "set"):
        die(__doc__.split("\n\n")[0])
    yes = "--yes" in args
    url = args[args.index("--url") + 1] if "--url" in args and args.index("--url") + 1 < len(args) else None
    if "--url" in args and not url:
        die("--url needs an address")
    client = Client(read_config())
    app = the_app(client)
    if args[0] == "show":
        show(client, app)
    else:
        set_answers(client, app, yes, url)


if __name__ == "__main__":
    main(sys.argv)
