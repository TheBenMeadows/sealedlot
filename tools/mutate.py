#!/usr/bin/env python3
"""Mutation check for proofmark's own tests.

For each mutant, copies the package to a scratch directory, applies one deliberate bug, and runs
`gno test`. A mutant the tests still pass on is a hole in the suite. Exit status 1 when any survives.

Usage: mutate.py <package dir>   (GNOROOT and PATH must already point at a gno toolchain)
"""
import os
import shutil
import subprocess
import sys
import tempfile

MUTANTS = [
    ("winner pays its own bid (first price)", "sealedlot.gno",
     "\t\tl.Price = l.Reserve\n", "\t\tl.Price = best.Amount\n"),
    ("reserve is ignored when picking the winner", "sealedlot.gno",
     "\t\tif !b.Revealed || b.Amount < l.Reserve {", "\t\tif !b.Revealed {"),
    ("a tie goes to the later bid", "sealedlot.gno",
     "\t\tif best == nil || b.Amount > best.Amount {", "\t\tif best == nil || b.Amount >= best.Amount {"),
    ("unrevealed deposits are kept", "sealedlot.gno",
     "\t\trefund := b.Deposit\n", "\t\trefund := b.Deposit\n\t\tif !b.Revealed {\n\t\t\trefund = 0\n\t\t}\n"),
    ("a reveal may exceed the deposit", "sealedlot.gno",
     "\tif amount > b.Deposit {\n\t\treturn ErrOverDeposit\n\t}", "\tif amount > b.Deposit+1000 {\n\t\treturn ErrOverDeposit\n\t}"),
    ("the seller may bid", "sealedlot.gno",
     "\tif bidder == l.Seller {\n\t\treturn ErrSellerBid\n\t}", ""),
    ("the commit window is one block longer", "sealedlot.gno",
     "\tcase h <= l.CommitEnd:", "\tcase h <= l.CommitEnd+1:"),
    ("a lot can be settled twice", "sealedlot.gno",
     "\tif l.Settled {\n\t\treturn ErrSettled\n\t}\n\tif l.PhaseAt(now) != Ended {", "\tif l.PhaseAt(now) == Commit || l.PhaseAt(now) == Reveal {"),
    ("withdraw does not clear the credit", "sealedlot.gno",
     "\tdelete(hs.credits, addr)\n", ""),
    ("the commitment ignores the bidder", "sealedlot.gno",
     "strconv.Itoa(id) + \":\" + string(bidder) + \":\"", "strconv.Itoa(id) + \":\" + \":\""),
]


def run_tests(pkg: str) -> bool:
    res = subprocess.run(["gno", "test", "."], cwd=pkg, capture_output=True, text=True, timeout=600)
    return res.returncode == 0


def main() -> int:
    src = os.path.abspath(sys.argv[1])
    survivors = 0
    for name, fname, old, new in MUTANTS:
        if fname.endswith(":skip"):
            continue
        scratch = tempfile.mkdtemp(prefix="pm-mut-")
        pkg = os.path.join(scratch, "proofmark")
        shutil.copytree(src, pkg)
        path = os.path.join(pkg, fname)
        text = open(path).read()
        if text.count(old) != 1:
            print(f"SETUP  {name}: pattern found {text.count(old)} times in {fname}")
            survivors += 1
            shutil.rmtree(scratch)
            continue
        open(path, "w").write(text.replace(old, new))
        passed = run_tests(pkg)
        print(f"{'SURVIVED' if passed else 'killed  '}  {name}")
        survivors += passed
        shutil.rmtree(scratch)
    print(f"{survivors} surviving or broken mutants out of {sum(1 for m in MUTANTS if not m[1].endswith(':skip'))}")
    return 1 if survivors else 0


if __name__ == "__main__":
    sys.exit(main())
