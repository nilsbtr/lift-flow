#!/usr/bin/env bash
# Signs the APKs and the app bundle in build/ with the release key and puts them
# into the current folder:
#
#   KEYSTORE_BASE64=… KEYSTORE_PASSWORD=… .github/scripts/sign.sh lift-flow-0.2.0-12
set -euo pipefail

name=$1
if [ -z "${KEYSTORE_BASE64:-}" ] || [ -z "${KEYSTORE_PASSWORD:-}" ]; then
  echo "::error::The release environment has no signing key, see docs/releases.md."
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
keystore="$tmp/release.keystore"
base64 --decode <<< "$KEYSTORE_BASE64" > "$keystore"
apksigner=$(find "$ANDROID_HOME/build-tools" -name apksigner | sort -V | tail -1)

# Fails unless the certificate in $2 is the one of the key.
expected=$(keytool -exportcert -keystore "$keystore" -storepass:env KEYSTORE_PASSWORD -alias liftflow |
  openssl x509 -inform der -noout -fingerprint -sha256 | cut -d= -f2 | tr -d : | tr '[:upper:]' '[:lower:]')
check() {
  if [ "$2" != "$expected" ]; then
    echo "::error::$1 is not signed with the release key, but with: ${2:-unknown}"
    exit 1
  fi
  echo "$1 is signed with $2"
}

for abi in arm64-v8a armeabi-v7a; do
  apk="$name-$abi.apk"
  "$apksigner" sign --ks "$keystore" --ks-pass env:KEYSTORE_PASSWORD \
    --out "$apk" "build/app/outputs/flutter-apk/app-$abi-release.apk"
  # The text before "certificate" depends on the version of the build tools.
  check "$apk" "$("$apksigner" verify --print-certs "$apk" |
    sed -nE 's/^.*certificate SHA-256 digest: ([0-9a-f]{64})$/\1/p' | sort -u)"
done

# An app bundle is signed like a JAR file, where a second signature is added to the first.
aab="$name.aab"
cp build/app/outputs/bundle/release/app-release.aab "$aab"
zip -qd "$aab" 'META-INF/*.SF' 'META-INF/*.RSA' META-INF/MANIFEST.MF
jarsigner -keystore "$keystore" -storepass:env KEYSTORE_PASSWORD "$aab" liftflow > /dev/null
jarsigner -verify "$aab" > /dev/null
check "$aab" "$(unzip -p "$aab" 'META-INF/*.RSA' | openssl pkcs7 -inform der -print_certs |
  openssl x509 -noout -fingerprint -sha256 | cut -d= -f2 | tr -d : | tr '[:upper:]' '[:lower:]')"
