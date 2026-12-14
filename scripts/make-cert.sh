#!/bin/zsh
# Creates the self-signed code-signing identity "Kosmonavt Dev" in the login keychain (once).
# A stable signature keeps macOS's Accessibility permission across rebuilds (ad-hoc signatures lose it).
set -euo pipefail
NAME="Kosmonavt Dev"
if security find-certificate -c "$NAME" >/dev/null 2>&1; then echo "$NAME already exists"; exit 0; fi
T=$(mktemp -d); trap 'rm -rf $T' EXIT
cat > $T/cfg <<CFG
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CFG
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config $T/cfg -keyout $T/key.pem -out $T/cert.pem 2>/dev/null
openssl pkcs12 -export -inkey $T/key.pem -in $T/cert.pem -out $T/id.p12 -passout pass:kosmonavt -name "$NAME" -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 2>/dev/null
security import $T/id.p12 -k ~/Library/Keychains/login.keychain-db -P kosmonavt -T /usr/bin/codesign
echo "Created $NAME"
