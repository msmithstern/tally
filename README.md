# Tally

A DSL for personal budget policy (CSCI 1730 final project). A Tally
program states budget rules; bank transaction data (CSV) is its input.
Programs are written in Shrubbery notation as `#lang tally`.

## Requirements
- Racket 9.3 with Rhombus
- Z3 on `PATH` (or set `TALLY_Z3=/path/to/z3`). Tally's static checks
  run Z3 **at compile time**, so it is needed to compile programs.

## Build and test
```
make          # installs #lang tally as a linked package and compiles it
make test     # runs every test
make check    # checks Racket, Z3, and that static checks run
```

Run a program with `racket program.rhm`. Compile it (and run its static
checks) with `raco make program.rhm`.

## Status
- Stage 1: declarations of accounts, people and categories, with
  compile-time checks for duplicate names.
- Stage 2: loading CSV data (`load "file" using <format> into <account>`)
  with the standard-library formats `chase`, `capital_one` and `venmo`
  (`tally/formats.rhm`) or a program's own `format`, and inline
  `transactions`. Running a program prints its ledger. Sample data is in
  `data/synthetic/` (all fake).
- Stage 3: categorization rules (`rule`) and transfer rules (`transfer`)
  over a small condition language. Compiling checks every pair of rules
  with Z3 and rejects any two that one transaction could match, with an
  example transaction. If Z3 cannot decide a pair, compiling warns and
  the program checks at run time instead. Programs with fewer than two
  rules do not need Z3.
- Stage 4: `dedup <account> by [fields]` removes copies from
  overlapping exports, counting per file so real repeated purchases in
  one export are kept.

See `CLAUDE.md` for the full plan and `DEVIATIONS.md` for differences
from the approved proposal.

## Credits
`tally/z3.rkt`, `tools/install.rkt` and `tools/check-setup.rkt` are
adapted from the course's Pricing Rules starter kit. The Z3 lookup and
sandbox handling follow Liquid Shplait's verifier.
