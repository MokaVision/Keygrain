#!/bin/bash
set -euo pipefail
umask 077

signing_dir="${KEYGRAIN_SIGNING_DIR:-$HOME/Library/Application Support/Keygrain/Signing}"
working="$(mktemp -d /private/tmp/keygrain-sign.XXXXXX)"
keychain="$working/build.keychain-db"
pending=""
lock=""
cleanup() {
    if [[ -f "$keychain" ]]; then
        security delete-keychain "$keychain" >/dev/null 2>&1 || true
    fi
    if [[ -n "$pending" ]]; then rm -rf "$pending"; fi
    if [[ -n "$lock" ]]; then rmdir "$lock"; fi
    rm -rf "$working"
}
trap cleanup EXIT

if [[ "${1:-}" == "--init" ]]; then
    if [[ -e "$signing_dir" ]]; then
        printf 'Keygrain signing identity already exists at %s\n' "$signing_dir"
        exit 0
    fi

    parent="$(dirname "$signing_dir")"
    mkdir -p "$parent"
    if ! mkdir "$signing_dir.lock"; then
        printf 'Another Keygrain signing setup is in progress.\n' >&2
        exit 1
    fi
    lock="$signing_dir.lock"
    if [[ -e "$signing_dir" ]]; then exit 0; fi
    pending="$(mktemp -d "$parent/.signing.XXXXXX")"
    cat > "$working/certificate.conf" <<'EOF'
[req]
prompt = no
distinguished_name = subject
x509_extensions = signing
[subject]
CN = Keygrain Local Signing
[signing]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
EOF
    openssl rand -hex 32 > "$pending/password"
    openssl req -new -x509 -newkey rsa:2048 -nodes -sha256 -days 3650 \
        -config "$working/certificate.conf" -keyout "$working/private.pem" -out "$working/certificate.pem"
    openssl pkcs12 -export -inkey "$working/private.pem" -in "$working/certificate.pem" \
        -out "$pending/identity.p12" -passout "file:$pending/password"
    openssl x509 -in "$working/certificate.pem" -noout -fingerprint -sha1 \
        | cut -d= -f2 | tr -d ':' > "$pending/fingerprint"
    mv "$pending" "$signing_dir"
    pending=""
    printf 'Keygrain signing identity is ready at %s\n' "$signing_dir"
    exit 0
fi

if [[ $# != 1 || ! -d "$1" ]]; then
    printf 'Usage: %s --init | /path/to/Keygrain.app\n' "$0" >&2
    exit 2
fi

app="$1"
[[ -f "$signing_dir/password" && -f "$signing_dir/identity.p12" && -f "$signing_dir/fingerprint" ]] || {
    printf 'Keygrain’s local signing identity is incomplete at %s\n' "$signing_dir" >&2
    exit 1
}
fingerprint="$(cat "$signing_dir/fingerprint")"
[[ "$fingerprint" =~ ^[[:xdigit:]]{40}$ ]] || {
    printf 'Invalid Keygrain certificate fingerprint.\n' >&2
    exit 1
}
password="$(cat "$signing_dir/password")"
temp_password="$(openssl rand -hex 32)"
security create-keychain -p "$temp_password" "$keychain"
security unlock-keychain -p "$temp_password" "$keychain"
security import "$signing_dir/identity.p12" -k "$keychain" -P "$password" -T /usr/bin/codesign -x >/dev/null
security set-key-partition-list -S apple-tool:,apple: -t private -s -k "$temp_password" "$keychain" >/dev/null

requirement="identifier \"app.keygrain.local\" and certificate leaf = H\"$fingerprint\""
codesign --force --sign "$fingerprint" --keychain "$keychain" --timestamp=none \
    -r="designated => $requirement" "$app"
codesign --verify --strict -R="$requirement" "$app"
