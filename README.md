[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/TheBenMeadows/sealedlot/badge)](https://scorecard.dev/viewer/?uri=github.com/TheBenMeadows/sealedlot)

# Sealed Lot

Sealed Lot is a sealed-bid auction house on Gno.land. Bidders send the SHA-256 hash of their bid together with a deposit, so no one, the seller included, can read a bid until the reveal window opens. The highest revealed bid at or above the reserve wins and pays the second-highest revealed bid, or the reserve if that is higher. In this second-price (Vickrey) auction, bidding your true value is the best strategy: bidding more risks paying more than the lot is worth to you, and bidding less only risks losing a lot you would have paid for.

- Demo video (60 s, captions, no audio): [media/sealedlot-demo.mp4](media/sealedlot-demo.mp4)
- Live realm on the Onyx testnet: https://onyx.testnets.gno.land/r/g1fd6tza6czancjdkyjxktg95pe7fqca4z9wfgcm/sealedlot
- Rules package: `gno.land/p/g1fd6tza6czancjdkyjxktg95pe7fqca4z9wfgcm/sealedlot`
- Realm: `gno.land/r/g1fd6tza6czancjdkyjxktg95pe7fqca4z9wfgcm/sealedlot`

## A lot on the testnet

Lot 2 ran on `onyx-1` with real ugnot, using only `gnokey` and `sha256sum` (`tools/demo-auction.sh`):

| Block | Action |
|---|---|
| 1691448 | The seller opens lot 2 with a reserve of 1 GNOT, 40 blocks for bids and 40 for reveals. |
| 1691449 | Bidder A sends a 5 GNOT deposit with the hash of a 3.5 GNOT bid. |
| 1691450 | Bidder B sends a 2.25 GNOT deposit with the hash of a 2.25 GNOT bid. |
| 1691491, 1691492 | Both bidders reveal amount and salt. |
| 1691531 | Bidder B settles the lot. A wins at B's price, 2.25 GNOT. |
| 1691532 to 1691534 | Withdrawals: the seller receives 2.25 GNOT, A receives the 2.75 GNOT left of the deposit, B receives the whole 2.25 GNOT deposit. |

After the withdrawals the realm held 0 GNOT and owed 0 GNOT. Lot 1, opened a minute earlier, shows the other end: its only bid was never revealed, so it settled unsold and the deposit returned in full.

## How to bid

1. Pick an amount in ugnot and a random salt, then compute the commitment on your own machine:

   ```
   printf '%s' '<lot id>:<your address>:<amount>:<salt>' | sha256sum
   ```

2. During the commit window, call `Bid` with the lot id and the commitment, and send a deposit of at least the amount:

   ```
   gnokey maketx call -pkgpath gno.land/r/g1fd6tza6czancjdkyjxktg95pe7fqca4z9wfgcm/sealedlot \
     -func Bid -args 2 -args <commitment> -send 5000000ugnot \
     -gas-fee 200000ugnot -gas-wanted 20000000 -broadcast -chainid onyx-1 \
     -remote https://rpc.onyx.testnets.gno.land:443 <key>
   ```

   A deposit larger than the amount hides how much you bid.

3. During the reveal window, call `Reveal` with the amount and the salt. A bid that is never revealed cannot win, and its deposit is refunded.
4. After the reveal window, anyone can call `Settle`. Then each participant calls `Withdraw` to collect their credits.

The commitment includes the bidder's address, so a bidder who copies another bidder's hash cannot reveal it.

## Design

The rules live in a pure package, `p/sealedlot`, that never moves coins. The realm, `r/sealedlot`, takes deposits, calls the package, and pays out credits.

- Settlement turns every deposit into credits: the price to the seller, the rest of the winner's deposit to the winner, and every other deposit to its bidder. Nothing is sent during settlement.
- `Withdraw` pays each address its own credits. No call ever sends coins to an address other than its caller, so a failing or hostile recipient cannot block a settlement.
- `Bid`, `Reveal` and `Withdraw` require an origin call. A realm that called `Bid` on a user's behalf would otherwise collect that user's refund.
- Only ugnot is accepted as a deposit.
- Lot titles pass through `gno.land/p/nt/markdown/sanitize/v0`, so a title cannot add links or markup to the pages.
- On a tie, the earlier bid wins, at that same price.

The home page compares the realm's actual ugnot balance with what it owes (deposits on open lots plus unclaimed credits) and recomputes both from chain state on every view.

## Tests

The rules package is tested against an independent model with [proofmark](https://github.com/TheBenMeadows/proofmark), a property-based testing library for Gno. `TestHouseMatchesModel` runs 400 random sequences of up to 30 steps: opening lots, sealed bids from four actors, correct and wrong reveals, block advances, settlements and withdrawals. After every step it checks:

- Conservation: everything deposited equals the deposits still held plus unclaimed credits plus withdrawals.
- Every actor's credits equal the model's.
- Every settled lot has the model's winner, price and sold state.
- Every refused call returns the error the model predicts.

`tools/mutate.py` plants 10 bugs in the rules, one at a time, and checks that the tests catch each one. The current tests catch all 10. The bugs include first-price payment, an ignored reserve, ties going to the later bid, kept unrevealed deposits, a reveal above the deposit, a seller bidding on their own lot, a commit window one block too long, double settlement, a withdrawal that keeps the credit, and a commitment that leaves out the bidder.

The realm tests run a full auction with coins and check every balance, that the realm ends with nothing owed and nothing held, that other coins are refused as deposits, and that a title cannot inject Markdown.

```
cd p/sealedlot && gno test .
cd r/sealedlot && gno test .
```

The package tests import proofmark. Put this repository and proofmark's `p/proofmark` in one Gno workspace (a directory with a `gnowork.toml`).

## License

MIT. See [LICENSE](LICENSE).
