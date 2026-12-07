#!/usr/bin/env python3
"""Look up the existing App Store Connect app for Codemagic."""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt  # PyJWT + cryptography

API = "https://api.appstoreconnect.apple.com"


def resolve(value: str, depth: int = 0) -> str:
    """Значение в формате Codemagic CLI: текст, `@file:<путь>` или `@env:<переменная>`."""
    value = value.strip()
    if depth < 3 and value.startswith("@file:"):
        with open(os.path.expanduser(value[6:]), encoding="utf-8") as handle:
            return resolve(handle.read(), depth + 1)
    if depth < 3 and value.startswith("@env:"):
        return resolve(os.environ.get(value[5:], ""), depth + 1)
    return value


def private_key() -> str:
    raw = os.environ["APP_STORE_CONNECT_PRIVATE_KEY"]
    key = resolve(raw)
    if "\\n" in key and "\n" not in key:
        key = key.replace("\\n", "\n")
    if "BEGIN" not in key:
        try:
            decoded = base64.b64decode(key, validate=False).decode()
            if "BEGIN" in decoded:
                key = decoded
        except (ValueError, UnicodeDecodeError):
            pass
    if "BEGIN" not in key:
        # Голое тело ключа без заголовков.
        body = "".join(key.split())
        key = "-----BEGIN PRIVATE KEY-----\n" + "\n".join(body[i:i + 64] for i in range(0, len(body), 64)) + "\n-----END PRIVATE KEY-----\n"
    return key


def token() -> str:
    key = private_key()
    now = int(time.time())
    payload = {"iss": resolve(os.environ["APP_STORE_CONNECT_ISSUER_ID"]), "iat": now, "exp": now + 15 * 60,
               "aud": "appstoreconnect-v1"}
    return jwt.encode(payload, key, algorithm="ES256",
                      headers={"kid": resolve(os.environ["APP_STORE_CONNECT_KEY_IDENTIFIER"]), "typ": "JWT"})


TOKEN = None


def call(method: str, path: str, body=None, query=None):
    url = API + path + ("?" + urllib.parse.urlencode(query) if query else "")
    data = json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": f"Bearer {TOKEN}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            raw = response.read()
            return response.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as error:
        raw = error.read()
        try:
            return error.code, json.loads(raw)
        except ValueError:
            return error.code, {"raw": raw.decode(errors="replace")[:500]}


def errors(payload) -> str:
    return "; ".join(f'{e.get("code")}: {e.get("detail") or e.get("title")}' for e in payload.get("errors", [])) or str(payload)[:300]


def main() -> int:
    global TOKEN
    bundle_id = sys.argv[1]
    TOKEN = token()

    status, apps = call("GET", "/v1/apps", query={"filter[bundleId]": bundle_id, "fields[apps]": "name,bundleId"})
    if status != 200 or not apps.get("data"):
        print(f"❌ Приложение {bundle_id} не найдено в App Store Connect ({status}: {errors(apps)})")
        return 1
    app_id = apps["data"][0]["id"]
    with open(os.environ["CM_ENV"], "a", encoding="utf-8") as handle:
        handle.write(f"APP_STORE_APPLE_ID={app_id}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
