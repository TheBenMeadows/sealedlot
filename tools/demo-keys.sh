#!/bin/bash
# Create two testnet bidder keys (bidder-a, bidder-b) if missing and send each 6 GNOT from the deploy key.
# Passwords go to ~/lanes/gnome/keys/<name>.pw (0600). Prints only addresses and transaction results.
set -uo pipefail
K=$HOME/lanes/gnome/keys
RPC=${RPC:-https://rpc.onyx.testnets.gno.land:443}
CHAIN=${CHAIN:-onyx-1}
umask 077
addr() { gnokey list | sed -n "s/.*$1 (local) - addr: \(g1[a-z0-9]*\).*/\1/p" | head -1; }
for n in bidder-a bidder-b; do
  if [ -z "$(addr $n)" ]; then
    head -c 24 /dev/urandom | base64 | tr -d '/+=' | head -c 28 > "$K/$n.pw"
    mn=$(gnokey generate)
    printf '%s\n%s\n%s\n' "$mn" "$(cat "$K/$n.pw")" "$(cat "$K/$n.pw")" | gnokey add -recover -insecure-password-stdin -quiet "$n" >/dev/null 2>&1
    unset mn
  fi
  a=$(addr $n); echo "== $n $a"
  gnokey maketx send -send 6000000ugnot -to "$a" -gas-fee 200000ugnot -gas-wanted 2000000 -broadcast \
    -chainid "$CHAIN" -remote "$RPC" -insecure-password-stdin proofmark < <(cat "$K/key.pw"; echo) 2>&1 \
    | grep -E "^(OK|HEIGHT|--= Error|Data:)" | cut -c1-160
done
