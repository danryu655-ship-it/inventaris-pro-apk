#!/usr/bin/env bash
# Buat keystore release khusus Inventaris Pro (sekali saja, jangan diulang -
# keystore yang sama harus dipakai untuk semua update APK ini).
set -euo pipefail
KS="$HOME/workspace/keystore/inventoryopname-release.keystore"
PASSFILE="$HOME/workspace/keystore/inventoryopname-release.pass"
PROPS="$HOME/workspace/inventory-opname-flutter/android/key.properties"
if [ -f "$KS" ]; then echo "keystore sudah ada, tidak dibuat ulang"; exit 0; fi
PASS="$(openssl rand -base64 24 | tr -d '\n')"
printf '%s' "$PASS" > "$PASSFILE"
chmod 600 "$PASSFILE"
"$HOME/workspace/jdk17/bin/keytool" -genkeypair \
  -keystore "$KS" -alias inventoryopname -keyalg RSA -keysize 2048 -validity 10000 \
  -storepass "$PASS" -keypass "$PASS" -storetype PKCS12 \
  -dname "CN=Danryu, OU=Inventaris Pro, O=Danryu, C=ID"
{
  printf 'storePassword=%s\n' "$PASS"
  printf 'keyPassword=%s\n' "$PASS"
  printf 'keyAlias=%s\n' "inventoryopname"
  printf 'storeFile=%s\n' "$KS"
} > "$PROPS"
chmod 600 "$PROPS"
echo "keystore dibuat: $KS"
echo "password tersimpan di: $PASSFILE (mode 600, JANGAN dibagikan)"
