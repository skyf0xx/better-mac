#!/bin/bash
# Makes the certificate that public builds are signed with, once. It names no person, unlike an Apple certificate.
# macOS ties permissions to the certificate, so users would have to allow everything again if it were lost. Back up the
# keychain file and its password.
set -euo pipefail
source "$(dirname "$0")/release-env.sh"
[ -e "$release_keychain" ] && { echo "already exists: $release_keychain"; exit 0; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
password=$(openssl rand -hex 24)
cat > "$work/config" <<EOF
[req]
distinguished_name = name
x509_extensions = usage
prompt = no
[name]
CN = $release_identity
[usage]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$work/config" -keyout "$work/key" -out "$work/cert" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$work/key" -in "$work/cert" -out "$work/both.p12" -passout "pass:$password"
security create-keychain -p "$password" "$release_keychain"
security set-keychain-settings "$release_keychain"
security import "$work/both.p12" -k "$release_keychain" -P "$password" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$release_keychain" >/dev/null
security add-generic-password -U -a "$release_identity" -s "$release_keychain_item" -w "$password"
echo "made $release_keychain"
