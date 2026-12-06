"""What scripts/asc-launch-check.py, scripts/asc-prepare-submission.py and
scripts/pro-offer-codes.py share: the API key, the token and a small App Store Connect API client.

The API key lives outside the repo, in ~/.appstoreconnect/config.env:
  ASC_ISSUER_ID, ASC_KEY_ID and ASC_KEY_PATH (the .p8 file). The token is signed with openssl,
so the scripts need no Python packages.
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


def die(message):
    print(f"ERROR: {message}", file=sys.stderr)
    sys.exit(2)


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
    """A token lasts 15 minutes, so a client that waits longer makes a new one."""

    def __init__(self, config):
        self.config = config
        self.token_made = 0
        self.token = None

    def _authorization(self):
        if time.time() - self.token_made > 10 * 60:
            self.token = make_token(self.config)
            self.token_made = time.time()
        return f"Bearer {self.token}"

    def _request(self, method, path, params=None, body=None):
        url = path if path.startswith("http") else API + path
        if params:
            url += "?" + urllib.parse.urlencode(params)
        headers = {"Authorization": self._authorization()}
        data = None
        if body is not None:
            data = json.dumps(body).encode()
            headers["Content-Type"] = "application/json"
        request = urllib.request.Request(url, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                text = response.read()
                return json.loads(text) if text else {}
        except urllib.error.HTTPError as error:
            if error.code == 404 and method == "GET":
                return None
            text = error.read().decode(errors="replace")
            try:
                detail = "; ".join(e.get("detail", e.get("title", "")) for e in json.loads(text)["errors"])
            except (ValueError, KeyError):
                detail = text[:300]
            die(f"{method} {path} returned {error.code}: {detail}")
        except urllib.error.URLError as error:
            die(f"{method} {path} failed: {error.reason}")

    def get(self, path, params=None):
        """One GET. Returns the decoded JSON, or None for a 404."""
        return self._request("GET", path, params)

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

    def send(self, method, path, body):
        """A POST or PATCH. Stops the script on any error."""
        return self._request(method, path, body=body)


def attrs(resource):
    return (resource or {}).get("attributes", {}) or {}


def the_app(client):
    apps, _ = client.get_all("/v1/apps", {"filter[bundleId]": BUNDLE_ID})
    apps = [a for a in apps if attrs(a).get("bundleId") == BUNDLE_ID]
    if not apps:
        die(f"no app with bundle ID {BUNDLE_ID}")
    return apps[0]
