#!/bin/sh
# Creates clipt's long-lived self-signed code-signing certificate. Run once.
#
# macOS ties the Accessibility permission to this certificate (see
# docs/adr/0001-self-signed-dmg-releases-built-by-ci.md). Losing or replacing it
# makes every user grant Accessibility again, so back up the .p12 it writes.
#
# Usage: scripts/make-signing-cert.sh [output-dir]
#   CERT_NAME  common name (default: "clipt Release Signing")
#   CERT_DAYS  validity in days (default: 7300, 20 years)
set -eu

name="${CERT_NAME:-clipt Release Signing}"
days="${CERT_DAYS:-7300}"
out="${1:-.}"
p12="$out/clipt-release-signing.p12"

if [ -e "$p12" ]; then
  echo "error: $p12 already exists; refusing to overwrite it." >&2
  exit 1
fi
mkdir -p "$out"

work="$(mktemp -d)"
# Restore echo too, in case the script stops at the password prompt.
trap 'stty echo 2>/dev/null || true; rm -rf "$work"' EXIT
trap 'exit 130' INT TERM

cat >"$work/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $name
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
subjectKeyIdentifier = hash
EOF

# /usr/bin/openssl (LibreSSL) writes a .p12 that `security import` accepts.
# Homebrew's OpenSSL 3 would need -legacy for that.
ssl=/usr/bin/openssl

"$ssl" req -x509 -newkey rsa:3072 -nodes -sha256 -days "$days" \
  -config "$work/cert.cnf" -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null

printf 'Password for the .p12 (store it as RELEASE_CERT_PASSWORD): ' >&2
[ -t 0 ] && stty -echo
read -r password
[ -t 0 ] && stty echo
echo >&2
if [ -z "$password" ]; then
  echo "error: the .p12 needs a password." >&2
  exit 1
fi

PASSWORD="$password" "$ssl" pkcs12 -export -name "$name" \
  -inkey "$work/key.pem" -in "$work/cert.pem" \
  -passout env:PASSWORD -out "$p12"
chmod 600 "$p12"

echo
echo "Created $p12"
"$ssl" x509 -in "$work/cert.pem" -noout -subject -enddate -fingerprint -sha1
echo
echo "Add these secrets to the release environment (Settings → Environments → release):"
echo "  RELEASE_CERT_PASSWORD  the password you just typed"
echo "  RELEASE_CERT_P12       the base64 text below"
echo
base64 -i "$p12"
echo
echo "To build releases locally, import it into your login keychain:"
echo "  security import \"$p12\" -k ~/Library/Keychains/login.keychain-db -T /usr/bin/codesign"
echo
echo "IMPORTANT: back up $p12 and its password outside GitHub (for example in a"
echo "password manager). GitHub secrets can't be read back, and a new certificate"
echo "makes every user grant Accessibility again."
