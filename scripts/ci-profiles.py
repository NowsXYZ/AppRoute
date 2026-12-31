"""Check and install the Developer ID provisioning profiles from the repository secrets. CI only.

Reads APPLE_PROFILE_APP / APPLE_PROFILE_EXT (base64 of the .provisionprofile files; "TODO" means not
filled in yet) and CERT_SERIAL, the hex serial number of the signing certificate. Appends the profile
names to $GITHUB_ENV. Exits with status 3 when a secret is not filled in, 1 when a profile is wrong.
"""
import base64
import datetime
import os
import pathlib
import plistlib
import re
import subprocess
import sys

PROFILES = {
    "APPLE_PROFILE_APP": "xyz.nows.approute",
    "APPLE_PROFILE_EXT": "xyz.nows.approute.ProxyExtension",
}
FOLDERS = [
    pathlib.Path.home() / "Library/MobileDevice/Provisioning Profiles",
    pathlib.Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles",
]


def serial_of(certificate):
    result = subprocess.run(["openssl", "x509", "-inform", "DER", "-noout", "-serial"], input=certificate, capture_output=True, check=True)
    return result.stdout.decode().strip().split("=")[1].upper().lstrip("0")


def problem(plist, bundle):
    """Why this profile can't sign the bundle, or None."""
    granted = plist["Entitlements"]
    application = granted.get("com.apple.application-identifier", "")
    if application != "SWKH4B9DH8." + bundle:
        return f"it is for {application}, not SWKH4B9DH8.{bundle}"
    if not plist.get("ProvisionsAllDevices"):
        return "it is not a Developer ID profile"
    if plist["ExpirationDate"] < datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None):
        return "it has expired"
    if os.environ["CERT_SERIAL"].upper().lstrip("0") not in [serial_of(c) for c in plist["DeveloperCertificates"]]:
        return "it does not include the certificate in APPLE_SIGN_P12"
    if "app-proxy-provider-systemextension" not in granted.get("com.apple.developer.networking.networkextension", []):
        return "its App ID lacks the Network Extensions capability"
    if bundle == "xyz.nows.approute" and not granted.get("com.apple.developer.system-extension.install"):
        return "its App ID lacks the System Extension capability"
    return None


values = {secret: os.environ.get(secret, "").strip() for secret in PROFILES}
unfilled = [secret for secret, value in values.items() if value in ("", "TODO")]
if unfilled:
    print(f"::warning::secrets not filled in: {', '.join(unfilled)}")
    sys.exit(3)

for secret, bundle in PROFILES.items():
    try:
        content = base64.b64decode(values[secret])
        plist = plistlib.loads(re.search(rb"<\?xml.*</plist>", content, re.S).group())
    except (ValueError, AttributeError):
        sys.exit(f"::error::{secret} is not the base64 of a .provisionprofile file")
    reason = problem(plist, bundle)
    if reason:
        sys.exit(f"::error::{secret} can't be used: {reason}")
    for folder in FOLDERS:
        folder.mkdir(parents=True, exist_ok=True)
        (folder / f"{plist['UUID']}.provisionprofile").write_bytes(content)
    with open(os.environ["GITHUB_ENV"], "a") as env:
        env.write(f"{secret}_NAME={plist['Name']}\n")
    print(f"installed {secret}: {plist['Name']}")
