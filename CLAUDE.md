# Tally — Budgeting DSL (CSCI 1730 Final Project)

Tally is a DSL for personal budget policy. A Tally program states budget rules; bank transaction data (CSV) is its input. Raw data is never mutated; all results (categories, effective amounts, aggregates) are derived.

Due: end of day Sunday, Dec 6, 2026. Prioritize a correct core over extras.

## Working rules for the agent
- Never run in auto mode. Propose a plan before each build stage and wait for approval.
- Rhombus is niche: do not guess APIs. Check the Rhombus docs and the course examples (Pricing Rules DSL, Liquid Shplait). If unsure, say so.
- Write tests alongside every feature: at least one passing program and one program that triggers each error/warning.
- Commit to git after each working stage.
- Use synthetic data only. Never commit real bank data.
- When an implementation choice differs from the approved proposal, log it in `DEVIATIONS.md` (what changed and why).
- If this spec is ambiguous, ask instead of inventing semantics.

## Repo layout and references
- `docs/approved-proposal.md`: the approved proposal. The source of truth for DEVIATIONS.md.
- `docs/final-dsl-assignment.md`: the final assignment handout (requirements, deliverables).
- `reference/dsl1-starter/`: the course's Pricing Rules DSL starter kit. `pricing/z3.rkt` (Z3 subprocess, SMT-LIB on stdin, string result protocol), `pricing/encode.rhm` (conditions → SMT-LIB strings) and `pricing/verifier.rhm` (pairwise `verify_mutual_exclusion`, seed retry on `unknown`, witness replay through the interpreter). Tally's overlap checker is modeled on these, with attribution.
- `reference/dsl-pricing-rules.md`: the Pricing Rules handout (language design and verifier semantics).
- `reference/refinements/` and `reference/refinements.md`: Liquid Shplait assignment, for Rhombus style. The Liquid Shplait implementation (installed at `~/Library/Racket/9.3/pkgs/liquid-shplait/shplait/liquid/`, see its `AGENTS.md` and `verifier.rkt`) is the model for running Z3 at compile time: Z3 lookup with fixed fallback paths (DrRacket launched from the Dock has no shell PATH), and skipping the check when the expansion sandbox forbids subprocesses (DrRacket background expansion).
- `private/`: real bank exports. Gitignored. Never read into tests, fixtures, or commits.

## Toolchain (verified on dev machine)
- Racket v9.3 [cs], Rhombus installed (user scope)
- Z3 on PATH (`z3 --version` works)
- Lean 4.36.0 via elan at `~/.elan/bin` (on PATH only in login shells via `~/.zprofile`; `make lean` falls back to `~/.elan/bin`). No Mathlib.
- Claude Code 2.1.318

## Planned project layout
```
Makefile  README.md  DEVIATIONS.md  .gitignore (private/, out/, compiled/)
tally/                 the collection, installed as package "tally" (--link)
  info.rkt  main.rkt (reader + #%module-begin)  ...core modules...
  z3.rkt               adapted from reference/dsl1-starter/pricing/z3.rkt
  formats.rhm          standard library: chase, capital_one, venmo (NOT core)
tests/
  unit/                Rhombus/Racket unit tests (check:)
  programs/pass/       programs that must compile and run (+ .expected output)
  programs/fail/       programs that must fail (+ .expected-error substring incl. location)
  run-tests.rkt        runs each in a subprocess and compares
examples/  data/synthetic/  tools/install.rkt  tools/check-setup.rkt
lean/                  Lean 4 model of Tally's core + proofs (lakefile, lean-toolchain pinned to v4.36.0, no Mathlib)
```
`make` = setup (idempotent `raco pkg install --link`) + build (`raco make`). Also `make test`, `make check`, `make lean` (`lake build` in `lean/`; not part of the default `make`, so graders without Lean can still build), `make clean`, `make uninstall`.

## Syntax (approved 2026-12-03)
Rhombus / Shrubbery notation (no ad hoc textual syntax). Verified with `shrubbery/parse`. Shrubbery constraints learned:
- Commas are only allowed inside `()`, `[]`, `{}`. Lists go in brackets: `dedup chase_card by [date, merchant]`.
- Decimal literals such as `40.10` are read as flonums. Money literals are converted to exact cents; more than two decimal places is a static error.
- Dates are string literals `"YYYY-MM-DD"`, validated at expansion time.
- Accounting-style parentheses for negatives cannot be expressed in Shrubbery (`(40.00)` is just grouping); used only in report output, if at all.

```
#lang tally

account chase_card: credit
account checking: checking
account savings: savings
person Sam
person Alex
category Groceries
category Dining

load "data/chase_nov.csv" using chase into chase_card
load "data/cap1_nov.csv" using capital_one:     // account number never stored
  "1234" into checking
  "5678" into savings
load "data/venmo_nov.csv" using venmo as "@me"

transactions extra into checking:
  txn(date: "2026-11-05", merchant: "Cash from Sam", amount: -40.00, memo: "dinner")

rule groceries:
  when: merchant starts_with "TRADER JOE" || merchant contains "WHOLEFDS"
  then: Groceries

rule dining:
  when: (merchant contains "AL FORNO" || memo contains "dinner") && !(amount < 5.00)
  then: Dining

transfer card_payment:
  when: account == checking && merchant contains "CHASE CREDIT CRD"

dedup chase_card by [date, merchant, amount, memo]

split dinner:
  charge: account == chase_card && date == "2026-11-03" && merchant contains "AL FORNO"
  share Sam: 40.00
  share Alex: 40.00

settle dinner.Sam: id == "4012345678901234567"
settle dinner.Alex: account == checking && merchant == "Cash from Sam"

period paycheck: deposits where memo contains "PAYROLL"
limit Dining <= 300.00 per month
report monthly: spending by category per month
export ledger to "out/ledger.csv"
export report monthly to "out/monthly.csv"
```
The exact `load ... using <format>` options and the generic `csv` column-mapping form are finalized in the stage 2 plan.

### Predicate language (shared by `rule`, `transfer`, split `charge:`, `settle`)
- Atoms: `merchant`/`memo`/`id` with `==`, `contains`, `starts_with`; `amount` and `date` with `== < <= > >=`; `account == <name>`; `account is credit|checking|savings`.
- Combinators: `&&`, `||`, `!`, parentheses. No arbitrary code.

## Data

### Transaction record (fixed schema)
Every transaction has exactly these fields: `date`, `merchant`, `amount`, `memo`, `account`, and optional `id` (a source's natural key, e.g. the Venmo ID). There are no user-declared schemas. Sources map onto this record through a format.
- Accounts are typed: credit, checking, savings. Accounts and people are user-declared.
- Single currency (USD), amounts in exact integer cents. Multi-currency is out of scope.
- People: named parties in splits.

### Sign convention (applies everywhere)
**Money leaving the user is positive; money coming in is negative.**
- Purchases and outflows (debits, payments sent): positive.
- Refunds, reversals, statement credits, deposits, paychecks, reimbursements received: negative. Refunds therefore reduce spending in their category.
- Formats convert each source's convention into this one at load time (e.g. if Chase exports purchases as negative, the chase format negates). Each source's actual convention must be verified against a real file before its format is finalized.
- Predicates (`amount < 5.00`), split shares, limits and exports all use this convention. Shares and limits are written as positive amounts of spending. A reimbursement's size compared against a share is its absolute value. Exports write amounts with this convention, unchanged.

### Card payments and transfers
- Card payments (a credit on the card and an outflow from checking) are transfers between the user's own accounts and never count as spending. Card balances are assumed paid in full.
- Transfer is a built-in category. `transfer` rules assign it and take part in the overlap check together with category rules.
- The `chase` format classifies `Type = Payment` rows as transfers automatically. The checking side of a card payment needs a user-written `transfer` rule.

## Formats (standard library, not core)
- The core language has one generic form, `load "file" using <format>`, and a generic `csv` format with a user-written column mapping.
- `chase`, `capital_one` and `venmo` are definitions in a separate standard-library module (`tally/formats`), written against the same format interface a user could use. They are not language keywords.

### Source formats (real export headers; synthetic fixtures must match these)
Confirm delimiter (comma vs tab), quoting, date format and amount sign conventions against a real file before finalizing formats. Do not assume.

**Chase (credit card)**
`Transaction Date, Post Date, Description, Category, Type, Amount, Memo`
- Use Transaction Date (not Post Date) for periods and dedup.
- Description → merchant. Chase's own Category is informational only; Tally categories come from Tally rules.
- `Type = Payment` → transfer (automatic). Returns → refunds (negative amounts).

**Capital One (checking/savings)**
`Account Number, Transaction Description, Transaction Date, Transaction Type, Transaction Amount, Balance`
- Account Number is sensitive: map it to a user-declared account name at load time, never store, print or export it.
- Transaction Type (credit/debit) plus Amount determine sign; verify the convention.
- Balance enables the negative-savings-balance check.

**Venmo**
- Two preamble lines before the header (`Account Statement - (@username)`, `Account Activity`) and a leading empty column; likely trailing summary/disclaimer rows. The format must skip these.
- Header: `ID, Datetime, Type, Status, Note, From, To, Amount (total), Amount (tip), Amount (tax), Amount (fee), Tax Rate, Tax Exempt, Funding Source, Destination, Beginning Balance, Ending Balance, Statement Period Venmo Fees, Terminal Location, Year to Date Venmo Fees, Disclaimer`
- ID → `id` (kept as text, never parsed as a number). Note → memo. From/To → people. Amount (total) format (sign, $, spaces) must be verified.
- Only completed transactions (Status) count.

**Cross-source double counting (must handle)**
- A Venmo payment funded by the Chase card appears in both Venmo and Chase.
- A Venmo transfer to the bank appears in both Venmo and Capital One.
- A card payment appears in both Chase and Capital One.
These are transfers or duplicates across sources, not new spending. Per-account dedup keys do not catch them; transfer classification must.

## Semantics

### String matching
Case-insensitive. Both the field values and the predicate literals are normalized to uppercase: literals at expansion time, fields at load time. Lowercase literals are allowed. The Z3 encoding works on the normalized strings, so overlap witnesses are shown in uppercase.

### Categorization rules
- A rule maps a predicate to a category. Categories are user-declared; Transfer is built in.
- Predicates are a restricted language so overlap is statically decidable.
- Baked-in property: no two rules (category or transfer) may overlap. Checked statically with Z3: two rules overlap iff their predicates' conjunction is satisfiable. Report both rules and Z3's example transaction, after replaying it through the interpreter to confirm both rules match (as the Pricing verifier does).
- Z3 encoding: merchant/memo/id as Z3 `String` (`str.contains`, `str.prefixof`, `=`); amount as `Int` cents; date as `Int` day number; account as `Int` index into declared accounts. String literals must be escaped SMT-LIB style (`""` for a quote, `\u{...}` for non-ASCII); backslash escapes are rejected by Z3.
- One Z3 run per pair first. Batch with push/pop only if measurably slow.

### Dedup
- `dedup <account> by [fields]`: within one account, across all files loaded into it, two records are duplicates iff they are equal on ALL key fields. Keep the first, drop the rest.
- Static check: every key field is a field of the transaction record.

### Splits and reimbursements
- `split` identifies exactly one charge (by predicate) and declares each person's share.
- `settle` links one reimbursement to one person's share. Primary form: Venmo ID (`id == "..."`). Fallback: any predicate. A settle predicate must match exactly one transaction, or it is an error.
- A share may have several settles (e.g. paid back in instalments). The constraint is per share: the settles on a share must add up to <= the share (reimbursements compared by absolute value). Each reimbursement settles at most one share.
- Effective amount = charge minus linked reimbursements. Raw amount unchanged.
- Queries: outstanding balance per person.

### Periods and aggregates
- Calendar periods: week, month, year.
- Paycheck windows: periods between deposits matching a rule (event-defined, not calendar-defined). Lower priority; may be cut.
- Aggregates: spending per category per period, using effective amounts.

### Limits (custom, per-program properties)
- e.g. `limit Dining <= 300.00 per month`, checked dynamically against data.

## When checks run
Static checks run at COMPILE TIME, like Liquid Shplait: overlap (Z3), dedup keys, split shares. All declarations in the module are collected first (via the language's `#%module-begin`), then checked during expansion, so `raco make` fails and errors point to source locations. Dynamic checks run when the program runs.
- Timebox for getting compile-time checking working: ~2 hours. If it is not working by then, stop and tell the user before falling back to checks at program start.

## Errors and warnings
Static (compile-time) errors:
- Overlapping rules (Z3)
- Dedup key field not in the transaction record
- Split shares exceed the charge (when amounts are known statically)
- A split that does not identify exactly one charge (for inline data)

Dynamic errors:
- Split charge matches zero or multiple transactions in loaded data
- Settle predicate matches zero or multiple transactions
- Reimbursements settled against a share add up to more than the share
- One reimbursement settled against two shares
- Limit violated
- Negative savings balance (indicates bad or missing data)

Warnings:
- Negative category spending in a period (e.g. refund in a later month)
- Uncategorized transactions
- Unlinked reimbursements

Error messages use domain terms and point to the source location, e.g. "rules `groceries` and `shopping` both match merchant \"TRADER JOE'S\"".

## Build order
1. Project skeleton, `make` build, test harness, adapted z3.rkt with its own test, compile-time check spike
2. Data model + formats (generic csv, then chase/capital_one/venmo in tally/formats) + inline data
3. Categorization rules + Z3 overlap checker
4. Dedup
5. Transfers and refunds
6. Split / settle + checks + outstanding balances
7. Periods and aggregates (paycheck windows last)
8. Limits + warnings
9. Lean 4 model of the core (see below). Timebox ~3 hours.
10. CSV export
11. Demo programs and synthetic data for the video

### Stage 9: Lean model (`lean/`, no Mathlib)
A small model of the core: transactions (amounts as `Int` cents), predicates and their evaluation, categorization, splits/settles and effective amount, and (optionally) dedup. Show the user the theorem statements (and the model definitions they depend on) BEFORE writing proofs.
Required theorems:
1. If no two categorization rules overlap (for distinct rules r1, r2 and every transaction t, not both match t), every transaction gets at most one category.
2. If, for every share, the settles on it sum to <= the share, and the shares sum to <= the charge, then 0 <= effective amount <= charge. (Decided: several settles per share are allowed, so the hypothesis is the per-share total.)
Optional:
3. Dedup is idempotent: `dedup k (dedup k ts) = dedup k ts`.
Points to settle when stating them:
- (1) is about the semantic no-overlap property. The link to the Z3 check (encoding faithful, Z3 sound) is not proved in Lean; say so in DEVIATIONS/README. Transfer rules count as rules.
- (2) needs settles and shares to be non-negative magnitudes (reimbursements are inflows; compared by absolute value per the sign convention).
- Timebox: if a proof is not done in ~3 hours total, stop and report which theorems are proved, which are `sorry`, and why.

## Open (pending TA answer)
- Is modeling the overlap checker on the Pricing Rules verifier acceptable?
- Graders' environment for `make` (Racket version, Z3 installed?). Z3 is now needed at compile time.
- Is synthetic data fine for the demo video?

## Known deviations to log in DEVIATIONS.md
- Syntax: ad hoc C-like syntax replaced with Rhombus/Shrubbery, per the final assignment.
- Schema: user-declared schemas (`new Purchases(Date, Merchant, Amount, Memo)`) replaced with one fixed transaction record (date, merchant, amount, memo, account, optional id), so the Z3 encoding is fixed.
- Formats: CSV loading goes through a generic `load ... using <format>` form; bank formats (Chase, Capital One, Venmo) are standard-library definitions, not part of the core language.
- String matching is case-insensitive (fields and literals normalized to uppercase).
- Static checks run at compile time (`raco make` fails), not only when the program runs.
- Accounting parentheses for negative numbers (proposal "Notations") not used in source syntax: Shrubbery reads `(40.00)` as grouping. Sign convention is explicit instead (outflows positive, inflows negative).
- Dedup: `NOT EQUAL` examples replaced with key-based dedup (all key fields equal), scoped per account.
- Splits: by-merchant split replaced with `split`/`settle` forms identifying one charge and linking specific reimbursements (Venmo ID primary, predicate fallback).
- Transfers added as a built-in category whose rules join the overlap check.
- Negative category spending added as a warning (not in approved proposal).
- Spending limits made explicit as custom per-program properties.
- Periods: paycheck windows are event-defined (deposits), not calendar dates.
- Added: a Lean 4 model of the core with proofs of rule exclusivity and effective-amount bounds (not in the proposal; the assignment suggests Lean).

## Deliverables
- Zip of codebase that builds with `make`
- `DEVIATIONS.md`: differences from the approved proposal
- 3–5 min video with chapters per proposal-template item, showing errors being caught
