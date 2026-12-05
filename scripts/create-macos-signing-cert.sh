#!/bin/bash
# Generate the stable self-signed code-signing certificate used by RiC releases.
#
# WHY: AppUpdateInstaller.swift pins updates to the running app's designated
# requirement. Ad-hoc signing produces a per-build cdhash that can never match;
# any real certificate produces `identifier "..." and certificate root = H"..."`,
# which is identical across rebuilds. It does NOT have to be an Apple
# certificate. This certificate is NOT for Gatekeeper (that still needs a
# Developer ID + notarization); it only keeps the app identity stable across
# updates, so Accessibility permission and the Keychain entry survive.
#
# Usage: bash scripts/create-macos-signing-cert.sh [output-dir]
#
# Run this ONCE on a local Mac, then store the resulting .p12 / password / base64
# as repository secrets. Rotating or losing this certificate changes the signing
# identity for every existing install and may reset granted permissions.
# This script contains no private key and no password: both are generated locally.
# The .p12, its password and its base64 are written outside the repository
# (default: $HOME/ric-signing) and must never be committed.

set -euo pipefail

CN="RiC Code Signing"
ORG="RiC"
DAYS=7300 # ~20 years; codesign refuses to sign with an expired certificate
OUT_DIR="${1:-$HOME/ric-signing}"

if [[ "$(uname)" != "Darwin" ]]; then
  echo "Run this on macOS — it uses the system keychain and codesign tooling." >&2
  exit 1
fi

# Resolve the output directory before creating anything, and refuse to write
# inside this repository even if a custom path is passed.
out_parent="$(cd "$(dirname "$OUT_DIR")" && pwd -P)"
OUT_DIR="$out_parent/$(basename "$OUT_DIR")"
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
case "$OUT_DIR/" in
  "$repo_root/"*)
    echo "Refusing to write into the repository at $repo_root (the .p12 must stay outside it)." >&2
    exit 1
    ;;
esac

KEY="$OUT_DIR/ric-signing.key"
CRT="$OUT_DIR/ric-signing.crt"
P12="$OUT_DIR/ric-signing.p12"
B64="$OUT_DIR/ric-signing.p12.base64"
PASS_FILE="$OUT_DIR/ric-signing.password"

for existing in "$KEY" "$CRT" "$P12" "$B64" "$PASS_FILE"; do
  if [[ -e "$existing" ]]; then
    echo "Refusing to overwrite $existing — replacing this certificate would break updates for existing installs." >&2
    exit 1
  fi
done

mkdir -p "$OUT_DIR"
chmod 700 "$OUT_DIR"

# LibreSSL (system openssl) and OpenSSL 3 differ in PKCS#12 defaults: macOS's
# Security framework cannot read OpenSSL 3's default AES-256/SHA-256 export,
# so use -legacy when supported.
OPENSSL=/usr/bin/openssl
[[ -x /opt/homebrew/bin/openssl ]] && OPENSSL=/opt/homebrew/bin/openssl
echo "Using $($OPENSSL version)"

P12_PASS="$("$OPENSSL" rand -hex 16)"
printf '%s\n' "$P12_PASS" > "$PASS_FILE"
chmod 600 "$PASS_FILE"

echo "Generating self-signed code-signing certificate '$CN'..."
"$OPENSSL" req -x509 -newkey rsa:2048 -sha256 -days "$DAYS" -nodes \
  -keyout "$KEY" -out "$CRT" \
  -subj "/CN=$CN/O=$ORG" \
  -addext "basicConstraints=critical,CA:false" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" >/dev/null 2>&1

if "$OPENSSL" pkcs12 -help 2>&1 | grep -q -- '-legacy'; then
  "$OPENSSL" pkcs12 -export -legacy -out "$P12" -inkey "$KEY" -in "$CRT" \
    -passout "pass:$P12_PASS"
else
  "$OPENSSL" pkcs12 -export -out "$P12" -inkey "$KEY" -in "$CRT" \
    -passout "pass:$P12_PASS"
fi
chmod 600 "$KEY" "$CRT" "$P12"
# CI expects a single-line base64 value.
base64 -i "$P12" | tr -d '\n' > "$B64"
chmod 600 "$B64"

# Prove the certificate can actually sign before anyone wires it into CI.
KC="$OUT_DIR/.verify.keychain-db"
KC_PASS="$(openssl rand -base64 24)"
TMPAPP="$OUT_DIR/.verify.app"
CSRC="$OUT_DIR/.verify.c"
keychains_file="$OUT_DIR/.verify-keychains.txt"
security list-keychains -d user \
  | python3 -c 'import shlex, sys; print("\n".join(p for line in sys.stdin for p in shlex.split(line)))' \
  > "$keychains_file"

cleanup() {
  set +e
  original_keychains=()
  while IFS= read -r k; do
    if [[ -n "$k" ]]; then original_keychains+=("$k"); fi
  done < "$keychains_file"
  if [[ ${#original_keychains[@]} -gt 0 ]]; then
    security list-keychains -d user -s "${original_keychains[@]}"
  fi
  security delete-keychain "$KC" 2>/dev/null
  rm -f "$keychains_file" "$CSRC"
  rm -rf "$TMPAPP"
}
trap cleanup EXIT

security delete-keychain "$KC" 2>/dev/null || true
security create-keychain -p "$KC_PASS" "$KC" >/dev/null
security unlock-keychain -p "$KC_PASS" "$KC" >/dev/null
security set-keychain-settings "$KC"
# -A is required: an untrusted self-signed identity imported with only
# -T /usr/bin/codesign is listed by find-identity but rejected by codesign.
security import "$P12" -k "$KC" -P "$P12_PASS" -A >/dev/null
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KC_PASS" "$KC" >/dev/null
original_keychains=()
while IFS= read -r k; do
  if [[ -n "$k" ]]; then original_keychains+=("$k"); fi
done < "$keychains_file"
if [[ ${#original_keychains[@]} -gt 0 ]]; then
  security list-keychains -d user -s "$KC" "${original_keychains[@]}"
else
  security list-keychains -d user -s "$KC"
fi

mkdir -p "$TMPAPP/Contents/MacOS" "$TMPAPP/Contents/Resources"
printf 'int main(void){return 0;}\n' > "$CSRC"
xcrun clang -o "$TMPAPP/Contents/MacOS/v" "$CSRC"
cat > "$TMPAPP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>v</string>
  <key>CFBundleIdentifier</key><string>app.ric.verify</string>
  <key>CFBundleName</key><string>v</string>
  <key>CFBundlePackageType</key><string>APPL</string>
</dict>
</plist>
PLIST

codesign --force --sign "$CN" --keychain "$KC" "$TMPAPP" >/dev/null
codesign --verify --deep --strict "$TMPAPP" >/dev/null
DR="$(codesign -d -r- "$TMPAPP" 2>&1 | grep 'designated =>' | sed 's/^#* *designated => //')"
if [[ -z "$DR" ]]; then
  echo "FAILED: the certificate could not sign anything. Do not use it." >&2
  exit 1
fi

echo
echo "Certificate '$CN' is ready in $OUT_DIR:"
echo "  $P12        (keep private; back it up securely)"
echo "  $PASS_FILE  (generated .p12 password)"
echo "  $B64        (single-line base64 of the .p12)"
echo
echo "Designated requirement RiC builds will carry:"
echo "  $DR"
echo "This string must stay identical across releases — AppUpdateInstaller.swift, Accessibility permission and the Keychain all match on it."
echo
echo "Next: store the values as repository secrets (never commit the files):"
echo "  gh secret set MACOS_SIGN_P12_BASE64 < \"$B64\""
echo "  gh secret set MACOS_SIGN_P12_PASSWORD < \"$PASS_FILE\""
echo
echo "Keep $OUT_DIR out of any repository, and back up the .p12 and its password somewhere durable."
