<img width="321" height="132" alt="Screenshot 2026-12-06 at 11 27 12 PM" src="https://github.com/user-attachments/assets/8545048e-82c1-4e18-887c-3daafe604a4a" />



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
- Stage 5: transfers and refunds. Money moving between your own
  accounts is `Transfer` and never counts as spending; refunds are
  negative and reduce their category.
- Income categories: `category Pay: income`. Their transactions
  (paychecks, interest, statement credits) are not spending; the
  spending line shows their total separately, in positive dollars.
- Stage 6: splits. `split` names one charge and each person's share;
  `settle` links a reimbursement to a share (by Venmo ID or any
  condition). The ledger shows each transaction's raw and effective
  amount: a split charge drops by what has been paid back, and the
  reimbursement itself counts 0 (status `settles dinner.Sam`). After the
  ledger, each split's summary and what each person still owes.
- Stage 7: reports. `report monthly: spending by category per month`
  prints a table of spending per category, Spending, Income and Net per
  period; `report cards: accounts [chase_card, checking] per month`
  prints Charged, Reimbursed, Spent and Money back per account. Periods:
  `week` (Monday start), `month`, `year`, or a declared
  `period paycheck: every 2 weeks from "2026-11-06"`; without `per`, a
  report covers the whole date range. Every run ends with a Totals line.
  An overpayment's excess is income (`Overpaid`).
- Stage 8: limits and warnings. `limit Dining <= 300.00 per month`,
  `limit Income >= 4000.00 per month`, `limit Net >= -100.00 per month`
  (a category, or the totals Spending, Income, Net; without `per`, the
  whole range). A broken limit is a warning, one per period, with
  partial periods labeled. Also warned: every uncategorized outflow,
  every unlinked inflow (money in that nothing accounts for), and a
  spending category that is negative in a month. Errors, because the
  data must be wrong: a savings account below 0 (declare a starting
  balance with `account savings: savings opening 1000.00`), and an
  income category that is negative in a month. Warnings go to stderr.
- Stage 9: CSV export. `export ledger to "out/ledger.csv"` (one row per
  transaction: date, account, merchant, memo, id, raw and effective
  amount, status), `export report monthly to "out/monthly.csv"` (a
  report's table) and `export warnings to "out/warnings.csv"` (every
  run-time warning: kind, period or date, subject, amount, limit,
  partial, message). Paths are relative to the program; files are written
  only if the run succeeds. `TALLY_TEST_OUT` is a test-only hook that
  redirects exports into a temporary directory.
- Stage 10: demos. `examples/` has one program per proposal-template
  chapter (Domain, Data, Operations, Semantic Properties, Errors,
  Exclusions, Human Factors, Notations, Tooling) plus an overview; see
  `examples/README.md`. `make test` checks their output too.

Errors print as one line, `file:line:col: message`, with no Racket stack
trace.

## Lean model
`lean/` models Tally's rules, splits and dedup in Lean 4 (v4.36.0, no Mathlib).
`make lean` checks the proofs (not part of `make`):
- `Tally/Rules.lean`: theorem 1, `at_most_one` (no overlapping rules ⇒ a
  transaction matches at most one rule), and `order_irrelevant`.
- `Tally/Splits.lean`: theorem 2, `effective_bounds` (0 ≤ effective ≤
  charge), and, with settles applied by `applyFrom` (capped per share,
  per `for` part): `applyFrom_applied_le`, `effective_bounds_of_apply`,
  `effective_floor` (effective ≥ charge - shares), `payment_balance`,
  `applyFrom_parts`.
- `Tally/Dedup.lean`: theorem 3, `dedup_count` (for each key, dedup keeps
  exactly the largest per-file count), and `dedup_sublist` (dedup only
  drops rows, keeping load order).
- `Tally/Examples.lean`: sanity checks. Each theorem instantiated with
  concrete values that satisfy its hypotheses, and `decide` checks that
  the model reproduces numbers from the tests (`split_overpaid`,
  `split_divided`, `dedup_per_file`, `examples/03_operations.rhm`).

These prove the no-overlap property, not that the Z3 check is faithful
to it.

## Splits
```
split dinner:
  charge: account == chase_card && date == "2026-11-25" && merchant == "AL FORNO"
  share Sam: 40.00
  share Alex: 40.00

settle dinner.Sam: id == "0412398750918273641"           // a Venmo ID
settle dinner.Alex: account == venmo_wallet && memo == "dinner pt 1"
settle dinner.Alex: account == venmo_wallet && memo == "dinner pt 2"
```
A charge and each settle must match exactly one transaction. A share may
be paid back in instalments, but not past the share: if someone really
did pay too much, write `settle dinner.Sam overpaid: ...`, and only what
remains of the share is applied (the summary shows the overpayment).

One payment can cover several shares, of different people or splits.
Divide it with `for`; the parts must add up exactly to the payment:
```
settle lunch.Jim: id == "1111" for 15.00
settle dinner.Jim: id == "1111" for 25.00
```
Every settle on a divided payment needs `for` (`overpaid` works per
part), and its ledger status lists every share: `settles lunch.Jim,
dinner.Jim`. `for` is a reserved name.

## Writing rules
No transaction may match two rules (Z3 checks every pair when the
program compiles), so rules have to be disjoint. Two habits make that
easy:
- **Name the account** (`account == chase_card && ...`). Rules about
  different accounts can never overlap.
- **Prefer `starts_with` to `contains`.** Bank descriptions start with
  the merchant; two prefixes that don't extend each other are disjoint,
  while two `contains` conditions overlap (a merchant can contain both).

### Transfers that need a rule
Some transfers are marked by the bank export itself: a Chase card
payment (Type `Payment`) and a Venmo cash-out (Standard Transfer) are
`Transfer` without any rule, and rules are not applied to them. The
other side of each, and every Venmo funding leg, needs a `transfer`
rule. With the standard formats:
```
// Checking side of a Chase card payment.
transfer card_payment:
  when: account == checking && merchant starts_with "WITHDRAWAL FROM CHASE CREDIT CRD"

// A Venmo payment paid by card or checking appears twice; the Venmo row
// is the spending, the funding charge is a transfer.
transfer venmo_from_card:
  when: account == chase_card && merchant starts_with "VENMO *"
transfer venmo_from_checking:
  when: account == checking && merchant starts_with "WITHDRAWAL FROM VENMO PAYMENT"

// Checking side of a Venmo cash-out.
transfer venmo_cashout:
  when: account == checking && merchant starts_with "DEPOSIT FROM VENMO CASHOUT"

// Moves between checking and savings: both legs.
transfer savings_moves:
  when: (account == checking && merchant starts_with "WITHDRAWAL TO SAVINGS")
          || (account == savings && merchant starts_with "DEPOSIT FROM CHECKING")
```
A funding rule written too broadly (`merchant contains "VENMO"` with no
account) overlaps the rules for spending from the Venmo account, and
compiling says so.

### Refunds and amount floors
A refund is negative (money coming back), so a rule meant to skip small
purchases with `!(amount < 5.00)` also skips every refund, which then
stays uncategorized. To keep refunds, exclude only small purchases:
```
rule shopping:
  when: account == chase_card && merchant starts_with "AMAZON"
          && !(amount >= 0.00 && amount < 5.00)
  then: Shopping
```

See `CLAUDE.md` for the full plan and `DEVIATIONS.md` for differences
from the approved proposal.

## Credits
`tally/z3.rkt`, `tools/install.rkt` and `tools/check-setup.rkt` are
adapted from the course's Pricing Rules starter kit. The Z3 lookup and
sandbox handling follow Liquid Shplait's verifier.
