#!/bin/bash
# Deploy the sealedlot package and realm to the Onyx testnet. Needs the gnokey key KEY and its password in
# PWFILE. Run from the repository root. The chain refuses a package path that already exists, and the
# refusal is printed; it changes nothing.
set -uo pipefail
KEY=${KEY:-proofmark}
PWFILE=${PWFILE:-$HOME/lanes/gnome/keys/key.pw}
RPC=${RPC:-https://rpc.onyx.testnets.gno.land:443}
CHAIN=${CHAIN:-onyx-1}
ADDR=$(gnokey list | sed -n "s/.*$KEY (local) - addr: \(g1[a-z0-9]*\).*/\1/p" | head -1)
PKG=gno.land/p/$ADDR/sealedlot
REALM=gno.land/r/$ADDR/sealedlot

deploy() {
  echo "== deploy $1"
  gnokey maketx addpkg -pkgpath "$1" -pkgdir "$2" -gas-fee 2000000ugnot -gas-wanted 80000000 -broadcast \
    -chainid "$CHAIN" -remote "$RPC" -insecure-password-stdin "$KEY" < <(cat "$PWFILE"; echo) 2>&1 \
    | grep -E "^(OK|GAS USED|HEIGHT|TX HASH|--= Error|Data:)" | cut -c1-200
  sleep 6
}
deploy "$PKG" ./p/sealedlot
deploy "$REALM" ./r/sealedlot
height() { curl -s --max-time 15 "$RPC/status" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["sync_info"]["latest_block_height"])'; }
h1=$(height); sleep 30; h2=$(height)
echo "== blocks in 30 s: $h1 -> $h2"
