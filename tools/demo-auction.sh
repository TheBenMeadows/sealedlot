#!/bin/bash
# Run one full auction on the Onyx testnet with real coins, the way a user would with gnokey: the seller opens
# a lot, two bidders commit hashes computed with sha256sum, reveal, anyone settles, everyone withdraws.
# Keys: proofmark (seller), bidder-a, bidder-b; passwords in ~/lanes/gnome/keys/<name>.pw.
set -uo pipefail
K=$HOME/lanes/gnome/keys
RPC=${RPC:-https://rpc.onyx.testnets.gno.land:443}
CHAIN=${CHAIN:-onyx-1}
COMMIT=${COMMIT:-40}
REVEAL=${REVEAL:-40}
addr() { gnokey list | sed -n "s/.*$1 (local) - addr: \(g1[a-z0-9]*\).*/\1/p" | head -1; }
SELLER=$(addr proofmark); A=$(addr bidder-a); B=$(addr bidder-b)
REALM=gno.land/r/$SELLER/sealedlot
pw() { [ "$1" = proofmark ] && echo "$K/key.pw" || echo "$K/$1.pw"; }
height() { curl -s --max-time 15 "$RPC/status" | python3 -c 'import json,sys; print(json.load(sys.stdin)["result"]["sync_info"]["latest_block_height"])'; }
call() { # key func send args...
  local key=$1 fn=$2 send=$3; shift 3
  local a=(); for x in "$@"; do a+=(-args "$x"); done
  local s=(); [ -n "$send" ] && s=(-send "$send")
  gnokey maketx call -pkgpath "$REALM" -func "$fn" "${a[@]}" "${s[@]}" -gas-fee 200000ugnot -gas-wanted 20000000 \
    -broadcast -chainid "$CHAIN" -remote "$RPC" -insecure-password-stdin "$key" < <(cat "$(pw "$key")"; echo) 2>&1 \
    | grep -E "^(\(|OK|GAS USED|HEIGHT|--= Error|Data:)" | tr '\n' ' ' | cut -c1-200; echo
}
wait_until() { while [ "$(height)" -le "$1" ]; do sleep 4; done; }
render() { gnokey query vm/qrender -data "$REALM:$1" -remote "$RPC" 2>&1 | sed -n '/^data:/,$p' | sed 's/^data: //'; }
bal() { gnokey query bank/balances/$1 -remote "$RPC" 2>&1 | sed -n 's/^data: //p'; }

echo "== balances before: seller $(bal $SELLER) A $(bal $A) B $(bal $B)"
echo "== Open"; out=$(call proofmark Open "" "Demo lot: proofmark sticker, first print" 1000000 "$COMMIT" "$REVEAL"); echo "$out"
ID=$(echo "$out" | sed -n 's/.*(\([0-9]*\) int).*/\1/p'); [ -n "$ID" ] || { echo "no lot id"; exit 1; }
SA=$(head -c 12 /dev/urandom | base64 | tr -d '/+='); SB=$(head -c 12 /dev/urandom | base64 | tr -d '/+=')
HA=$(printf '%s' "$ID:$A:3500000:$SA" | sha256sum | cut -d' ' -f1)
HB=$(printf '%s' "$ID:$B:2250000:$SB" | sha256sum | cut -d' ' -f1)
echo "== Bid A (deposit 5 GNOT, sealed bid 3.5)"; call bidder-a Bid 5000000ugnot "$ID" "$HA"
echo "== Bid B (deposit 2.25 GNOT, sealed bid 2.25)"; call bidder-b Bid 2250000ugnot "$ID" "$HB"
echo "== lot page while sealed"; render "lot/$ID" | head -16
CE=$(render "lot/$ID" | sed -n 's/.*Bids accepted through block \([0-9]*\).*/\1/p')
RE=$(render "lot/$ID" | sed -n 's/.*reveals through block \([0-9]*\).*/\1/p')
echo "== waiting for block $CE"; wait_until "$CE"
echo "== Reveal A"; call bidder-a Reveal "" "$ID" 3500000 "$SA"
echo "== Reveal B"; call bidder-b Reveal "" "$ID" 2250000 "$SB"
echo "== waiting for block $RE"; wait_until "$RE"
echo "== Settle (by B)"; call bidder-b Settle "" "$ID"
echo "== Withdraw"; for k in proofmark bidder-a bidder-b; do echo -n "$k: "; call $k Withdraw ""; done
echo "== lot page after"; render "lot/$ID" | head -20
echo "== home page"; render "" | head -8
echo "== balances after: seller $(bal $SELLER) A $(bal $A) B $(bal $B)"
