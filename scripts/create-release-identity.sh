#!/bin/zsh
# MAINTAINERS ONLY. Creates, once, the code-signing identity used for official releases of
# Snapfeel Helper.
#
# Why: macOS remembers the Accessibility permission by the app's "designated requirement".
# With this certificate it is
#   identifier "<bundle id>" and certificate leaf = H"<this certificate>"
# which stays the same in every release, so users grant the permission once and keep it
# across updates. (An ad-hoc signature changes with every build and would ask again.)
#
# Free: a self-signed certificate, no Apple Developer account. It is NOT trusted by
# Gatekeeper, and does not need to be: the installer downloads with curl, which does not
# quarantine files. The installer verifies the SHA-256 of the download and that the app is
# signed by this certificate (its SHA-1 is pinned in scripts/install.sh).
#
# The private key must never be committed or shared. Default location is OUTSIDE the repo:
#   SNAPFEEL_SIGNING_DIR (default: ../snapfeel-signing next to the repository)
# Keep a backup of that folder: losing it means a new identity, and every user would have
# to grant the Accessibility permission again after the next update.
set -e
REPO="${0:A:h:h}"
DIR="${SNAPFEEL_SIGNING_DIR:-$REPO/../snapfeel-signing}"
mkdir -p "$DIR"; DIR="${DIR:A}"
KC="$DIR/SnapfeelRelease.keychain-db"
PWFILE="$DIR/keychain-password"
NAME="Snapfeel Release Signing"
if [[ -f "$KC" ]]; then echo "identity already exists: $KC"; exit 0; fi

umask 077
openssl rand -hex 24 > "$PWFILE"
PW=$(cat "$PWFILE")
TMP=$(mktemp -d)
cat > "$TMP/cert.cnf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF
openssl req -x509 -newkey rsa:3072 -nodes -days 7300 -sha256 \
  -keyout "$TMP/key.pem" -out "$TMP/cert.pem" -config "$TMP/cert.cnf" 2>/dev/null
openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
  -out "$TMP/id.p12" -passout pass:"$PW"

# Dedicated keychain: not added to the search list, login keychain untouched.
security create-keychain -p "$PW" "$KC"
security set-keychain-settings "$KC"
security unlock-keychain -p "$PW" "$KC"
security import "$TMP/id.p12" -k "$KC" -P "$PW" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$PW" "$KC" >/dev/null
security lock-keychain "$KC"
cp "$TMP/cert.pem" "$DIR/certificate.pem"
rm -rf "$TMP"
SHA1=$(openssl x509 -in "$DIR/certificate.pem" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
echo "$SHA1" > "$DIR/certificate.sha1"
echo "created: $KC"
echo "certificate SHA-1: $SHA1"
echo "Now pin it: scripts/build-release.sh does this automatically in scripts/install.sh."
