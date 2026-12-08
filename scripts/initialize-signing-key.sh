#!/usr/bin/env bash
# Read the passphrase once from the terminal and pass it through anonymous pipes.
set +x +a
set -euo pipefail
umask 077
unset signing_passphrase signing_confirmation

directory="$HOME/.config/tabletka-signing"
private="$directory/tabletka-ed25519-private.pem"
public="$directory/tabletka-ed25519-public.pem"
hex="$directory/tabletka-ed25519-public.hex"
mkdir -p -- "$directory"
chmod 700 -- "$directory"

verify_new_pair() {
    local private_file=$1 public_file=$2 hex_file=$3
    openssl pkey -in "$private_file" -passin fd:3 -pubout -out "$public_file" \
        3< <(builtin printf '%s\n' "$signing_passphrase")
    printf 'TABLETKA signing-key verification\n' > "$scratch/probe"
    openssl pkeyutl -sign -rawin -inkey "$private_file" -passin fd:3 -in "$scratch/probe" -out "$scratch/probe.sig" \
        3< <(builtin printf '%s\n' "$signing_passphrase")
    openssl pkeyutl -verify -rawin -pubin -inkey "$public_file" -in "$scratch/probe" -sigfile "$scratch/probe.sig"
    openssl pkey -pubin -in "$public_file" -outform DER |
        python3 -c 'import sys; der = sys.stdin.buffer.read(); prefix = bytes.fromhex("302a300506032b6570032100"); assert len(der) == len(prefix) + 32 and der.startswith(prefix), "Expected Ed25519 SPKI"; print(der[len(prefix):].hex())' > "$hex_file"
}

scratch=$(mktemp -d "$directory/.signing-XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
if [[ -e "$private" || -e "$public" || -e "$hex" || -L "$private" || -L "$public" || -L "$hex" ]]; then
    printf '%s\n' 'Signing files already exist. Existing files were kept.' >&2
    exit 1
fi

IFS= read -r -s -p 'Enter pass phrase: ' signing_passphrase </dev/tty
printf '\n' >/dev/tty
if [[ -z "$signing_passphrase" || "$signing_passphrase" == *$'\r'* ]]; then
    printf '%s\n' 'Enter a nonempty passphrase without carriage returns.' >&2
    exit 1
fi

if [[ ${1:-} == --recover ]]; then
    # Export only the public key. The encrypted original keeps its path and contents.
    verify_new_pair "$directory/tabletka-private.pem" "$scratch/public.pem" "$scratch/public.hex"
else
    IFS= read -r -s -p 'Confirm pass phrase: ' signing_confirmation </dev/tty
    printf '\n' >/dev/tty
    if [[ "$signing_passphrase" != "$signing_confirmation" ]]; then
        unset signing_passphrase signing_confirmation
        printf '%s\n' 'Passphrases do not match. No signing files were created.' >&2
        exit 1
    fi
    unset signing_confirmation
    openssl genpkey -algorithm ED25519 -aes-256-cbc -pass fd:3 -out "$scratch/private.pem" \
        3< <(builtin printf '%s\n' "$signing_passphrase")
    verify_new_pair "$scratch/private.pem" "$scratch/public.pem" "$scratch/public.hex"
    chmod 600 -- "$scratch/private.pem"
    ln -- "$scratch/private.pem" "$private"
fi
unset signing_passphrase
ln -- "$scratch/public.pem" "$public"
ln -- "$scratch/public.hex" "$hex"
printf 'Verified public key paths: %s and %s\n' "$public" "$hex"
