#!/usr/bin/env bash
# Publishes a notarized DMG to the CDN and points installed copies at it. CI only, see package.yml.
# Needs VERSION, BUILD, DMG, SPARKLE_PRIVATE_KEY, R2_* and AWS_*.
set -euo pipefail

for name in VERSION BUILD DMG SPARKLE_PRIVATE_KEY R2_ACCOUNT_ID R2_BUCKET R2_PUBLIC_URL AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY; do
  [[ -n "${!name:-}" ]] || { echo "::error::$name is not set, see README.md" >&2; exit 1; }
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
BUCKET="s3://$R2_BUCKET/approute"
PUBLIC="${R2_PUBLIC_URL%/}/approute"
NAME="$(basename "$DMG")"
FOREVER="public, max-age=31536000, immutable"

s3() { aws s3 "$@" --endpoint-url "https://$R2_ACCOUNT_ID.r2.cloudflarestorage.com" --no-progress; }
# Downloads $1 to $2; false when it does not exist. Any other failure stops the script.
fetch() {
  local error
  if error="$(s3 cp "$BUCKET/$1" "$2" 2>&1)"; then return 0; fi
  [[ "$error" == *"(404)"* ]] && return 1
  echo "$error" >&2
  exit 1
}

SHA="$(sha256sum "$DMG" | cut -d' ' -f1)"
echo "$SHA  $NAME" > "$WORK/sha256"

# Copies of a published version are cached forever, so its contents can't change.
if fetch "v$VERSION/$NAME.sha256" "$WORK/published"; then
  [[ "$(cut -d' ' -f1 "$WORK/published")" == "$SHA" ]] || { echo "::error::$VERSION is already published with other contents" >&2; exit 1; }
fi
if fetch appcast.xml "$WORK/current.xml"; then
  CURRENT="$(sed -n 's:.*<sparkle\:version>\([0-9]*\)</sparkle\:version>.*:\1:p' "$WORK/current.xml")"
  [[ "$CURRENT" -le "$BUILD" ]] || { echo "::error::build $CURRENT is already published, $BUILD is older" >&2; exit 1; }
fi

# The signature has to match the key the app was built with, or every update is rejected.
printf '%s\n' "$SPARKLE_PRIVATE_KEY" > "$WORK/key.pem"
openssl pkeyutl -sign -rawin -inkey "$WORK/key.pem" -in "$DMG" -out "$WORK/signature"
{
  printf '\x30\x2a\x30\x05\x06\x03\x2b\x65\x70\x03\x21\x00'
  sed -n '/<key>SUPublicEDKey</{n;s:.*<string>\(.*\)</string>.*:\1:p;}' "$ROOT/App/Info.plist" | base64 -d
} > "$WORK/public.der"
openssl pkeyutl -verify -rawin -pubin -keyform DER -inkey "$WORK/public.der" -in "$DMG" -sigfile "$WORK/signature"

MINIMUM="$(sed -n 's/^ *MACOSX_DEPLOYMENT_TARGET: "\(.*\)"/\1/p' "$ROOT/project.yml" | head -1)"
URL="$PUBLIC/v$VERSION/$NAME"
cat > "$WORK/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>AppRoute</title>
    <item>
      <title>$VERSION</title>
      <pubDate>$(date -uR)</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MINIMUM</sparkle:minimumSystemVersion>
      <enclosure url="$URL" length="$(stat -c %s "$DMG")" type="application/octet-stream" sparkle:edSignature="$(base64 -w0 "$WORK/signature")"/>
    </item>
  </channel>
</rss>
XML
jq -n --arg version "$VERSION" --arg build "$BUILD" --arg url "$URL" --arg sha256 "$SHA" \
  '{version: $version, build: ($build | tonumber), url: $url, sha256: $sha256}' > "$WORK/latest.json"

s3 cp "$DMG" "$BUCKET/v$VERSION/$NAME" --content-type application/x-apple-diskimage --cache-control "$FOREVER"
s3 cp "$WORK/sha256" "$BUCKET/v$VERSION/$NAME.sha256" --content-type text/plain --cache-control "$FOREVER"
curl -fsS --retry 5 --retry-all-errors "$URL" | sha256sum | grep -q "^$SHA " || { echo "::error::$URL does not serve this DMG" >&2; exit 1; }

# Installed copies see the new version from here on.
s3 cp "$DMG" "$BUCKET/AppRoute-macos-arm64.dmg" --content-type application/x-apple-diskimage --cache-control no-cache
s3 cp "$WORK/latest.json" "$BUCKET/latest.json" --content-type application/json --cache-control no-cache
s3 cp "$WORK/appcast.xml" "$BUCKET/appcast.xml" --content-type application/xml --cache-control no-cache
echo "published $VERSION ($BUILD): $URL"
