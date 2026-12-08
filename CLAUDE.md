# Tally — Budgeting DSL (CSCI 1730 Final Project)

Tally is a DSL for personal budget policy. A Tally program states budget rules; bank transaction data (CSV) is its input. Raw data is never mutated; all results (categories, effective amounts, aggregates) are derived.

Due: Wednesday, Dec 9, 2026, noon (updated 2026-12-07). Prioritize a correct core over extras.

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
  front.rhm check.rhm run.rhm ast.rhm   parse / static checks / run / AST
  txn.rhm              Transaction record, Row/Source/Columns, Format interface
  csv.rkt values.rkt   CSV reader; money (cents) and dates (day numbers)
  csv_format.rhm       the generic `format` (column mapping), core
  pred.rhm             conditions: AST, parser, evaluator
  overlap.rhm          Z3 encoding + pairwise overlap check (modeled on the Pricing verifier)
  dedup.rhm            per-file-count dedup
  formats.rhm          standard library: chase, capital_one, venmo (NOT core)
  errors.rkt           static_error / run_error / data_error / warn
tests/
  unit/                Rhombus/Racket unit tests (check:)
  programs/pass/       programs that must compile and run (+ .expected output)
  programs/fail/       programs that must fail (+ .expected-error substring incl. location)
  programs/runfail/    programs that compile but must fail when run (+ .expected-error)
  fixtures/            small synthetic CSVs for edge and error cases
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
category Pay: income                             // income, not spending

account venmo_wallet: checking                  // Venmo is declared as checking

load "data/chase_nov.csv" using chase into chase_card
load "data/cap1_nov.csv" using capital_one:     // account number never stored
  "1234" into checking
  "5678" into savings
load "data/venmo_nov.csv" using venmo into venmo_wallet

transactions extra into checking:
  txn(date: "2026-11-05", merchant: "Cash from Alex", amount: -40.00, memo: "dinner")

// No two rules may overlap (checked with Z3), so each rule excludes the
// merchants of the others it could otherwise share a transaction with.
rule groceries:
  when: (merchant starts_with "TRADER JOE" || merchant contains "WHOLEFDS")
          && !(merchant contains "CHASE CREDIT CRD")
  then: Groceries

rule dining:
  when: (merchant contains "AL FORNO" || memo contains "dinner") && !(amount < 5.00)
          && !(merchant starts_with "TRADER JOE") && !(merchant contains "WHOLEFDS")
          && !(merchant contains "CHASE CREDIT CRD")
  then: Dining

transfer card_payment:
  when: account == checking && merchant contains "CHASE CREDIT CRD"

dedup chase_card by [date, merchant, amount, memo]

split dinner:
  charge: account == chase_card && date == "2026-11-03" && merchant contains "AL FORNO"
  share Sam: 40.00
  share Alex: 40.00

settle dinner.Sam: id == "4012345678901234567"
settle dinner.Alex: account == checking && merchant == "Cash from Alex"

period paycheck: every 2 weeks from "2026-11-06"
limit Dining <= 300.00 per month
report monthly: spending by category per month
export ledger to "out/ledger.csv"
export report monthly to "out/monthly.csv"
```
### Loading and inline data (finalized in stage 2)
- `load "<file>" using <format> into <account>` for formats that hold one account (chase, venmo, program formats).
- `load "<file>" using <format>:` followed by `"<key>" into <account>` lines for keyed formats (capital_one: key = last 4 digits). Using the wrong form for a format is a static error.
- File paths are relative to the program file's directory.
- `as "@me"` (earlier draft) dropped: Venmo direction comes from the amount sign.
- A program's own CSV format (header = first row):
  ```
  format mybank:
    date: column "Posted Date" as "MM/DD/YYYY"   // required, with a pattern
    merchant: column "Payee"                      // required
    amount: column "Amount" negated               // required; `negated` if purchases are negative
    memo: column "Notes"                          // optional
    id: column "Ref"                              // optional
  ```
  Date patterns: `MM/DD/YYYY`, `MM/DD/YY` (20YY), `YYYY-MM-DD`, `YYYY-MM-DDThh:mm:ss` (time ignored). `using X` looks up the program's formats first, then the standard library.
- Inline data: `transactions <name> into <account>:` followed by `txn(date: "YYYY-MM-DD", merchant: "...", amount: 0.00, memo: "...", id: "...")` lines (memo, id optional). Checked at compile time. Block names are unique among `transactions` blocks; format names among formats (separate from the account/person/category namespace).
- Until reports exist, running a program prints its ledger (date, account, amount, category or `-`, merchant, memo). Account numbers are never printed; the test harness checks this.

### Predicate language (shared by `rule`, `transfer`, split `charge:`, `settle`)
- Atoms: `merchant`/`memo`/`id` with `==`, `contains`, `starts_with`; `amount` and `date` with `== < <= > >=`; `account == <name>`; `account is credit|checking|savings`.
- Combinators: `&&`, `||`, `!`, parentheses. No arbitrary code. `!` binds tighter than `&&`, which binds tighter than `||` (implemented in `tally/pred.rhm`, stage 3).
- A transaction without an id matches no `id` atom (so `!(id == "...")` holds for it).
- `rule <name>:` takes `when:` and `then: <Category>` (either order); `transfer <name>:` takes only `when:`. `then: Transfer` is an error (use `transfer`). Rule names (category and transfer together) are unique, in their own namespace.

### Rules: decided 2026-12-04 (stage 3)
- Rows the source marks as transfers (Chase Payment, Venmo Standard Transfer) are Transfer; rules are not applied to them.
- Every pair of rules is checked: category vs category, transfer vs category, transfer vs transfer.
- Z3 not found at compile time (with 2+ rules): static error saying how to install it or set `TALLY_Z3`. Programs with fewer than 2 rules never run Z3. Expansion sandbox forbids subprocesses (DrRacket background expansion): the check is skipped silently.
- Z3 `unknown` after the seed retries, or a timeout (10 s per pair): compile-time warning that the overlap could not be ruled out. At run time, a transaction matching two rules is then an error.
- Overlap witnesses: Z3's strings are made into real keys (characters that uppercasing would change are replaced by one that appears in no literal of the two rules), replayed through `eval_pred`, then reported with only the fields the two rules mention.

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

### Source formats (confirmed by the user against real exports, 2026-12-03)
All comma-delimited. Synthetic fixtures in `data/synthetic/` (see its README) match these exactly. Do not read `private/`.

**Chase (credit card)**
```
Transaction Date,Post Date,Description,Category,Type,Amount,Memo
11/04/2026,11/06/2026,MERCHANT1,Food & Drink,Sale,-100.00,
```
- Dates MM/DD/YYYY. Use Transaction Date (not Post Date) for periods and dedup.
- Purchases are negative: the format negates. Memo is often empty.
- Description → merchant. Chase's own Category is informational only; Tally categories come from Tally rules.
- `Type = Payment` → transfer (automatic). Returns are positive in Chase, so negative after negation (refunds). Every other Type (Sale, Return, Fee, Adjustment, ...) counts normally (decided 2026-12-04).

**Capital One (checking/savings)**
```
Account Number,Transaction Description,Transaction Date,Transaction Type,Transaction Amount,Balance
0000,Withdrawal from VENMO PAYMENT,12/02/26,Debit,100,1000.00
0000,Withdrawal from CHASE CREDIT CRD EPAY,12/02/26,Debit,10.50,1010.50
```
- Dates MM/DD/YY (two-digit year).
- Amount is unsigned with inconsistent decimals ("100", "10.50"). Debit → positive, Credit → negative.
- Account Number is the last 4 digits only. Map it to a user-declared account name at load time; never store, print or export it.
- Rows appear newest-first: never rely on row order.

**Venmo**
```
Account Statement - (@user) ,,,,,,,,,,,,,,,,,,,,,
Account Activity,,,,,,,,,,,,,,,,,,,,,
,ID,Datetime,Type,Status,Note,From,To,Amount (total),...,Disclaimer
,,,,,,,,,,,,,,,,$10.50,,,,,                         <- beginning balance row
,000000000000000002,2026-12-01T20:39:33,Payment,Complete,🏠,John Doe,Jane Doe,- $100.00,,0,,0,,Capital One Personal Checking *0000,,,,,Venmo,,
,000000000000000001,2026-12-01T20:39:45,Standard Transfer,Issued,,,,- $10.50,,,,,,,Capital One *0000,,,,Venmo,,
,,,,,,,,,,,,,,,,,$0.00,$0.00,,$0.00,"In case of errors or questions about your
        electronic transfers:..."                    <- trailing summary row (multi-line quoted)
```
- Skip the 2 preamble lines, the beginning-balance row and the trailing summary row. Leading empty column.
- The CSV parser MUST handle quoted fields containing newlines (the disclaimer).
- Amount (total) looks like `- $100.00` / `+ $40.00` (space after the sign); negative = outgoing. The format negates.
- ID: long digit strings, may have leading zeros. Keep as text.
- Datetime is ISO without timezone; Tally uses the date part.
- Note → memo; notes may contain emoji. From/To are display names; direction comes from the amount sign, not the names.
- Merchant = the other party: `To` for money sent, `From` for money received (decided 2026-12-04). A Standard Transfer's merchant is `Standard Transfer`. Funding Source / Destination are not stored (they contain last-4 digits).
- Type/Status: `Payment`/`Complete` counts. `Standard Transfer`/`Issued` is a cash-out to the bank: a transfer (kept, not dropped). A known Type with any other status: warn and do not count. Any Type other than Payment or Standard Transfer (e.g. `Charge`): warn and do not count (decided 2026-12-04).
- A Venmo account is declared as `checking` (decided 2026-12-04).

**Cross-source double counting (must handle)**
- A Venmo payment funded by checking or the Chase card appears twice. The Venmo row is the spending; the funding leg (Capital One `VENMO PAYMENT` withdrawal, or the Chase Venmo charge) is a transfer.
- A Venmo Standard Transfer and its Capital One deposit are both transfers.
- A card payment appears in both Chase (automatic transfer) and Capital One (needs a user `transfer` rule).
Per-account dedup keys do not catch these; transfer classification must.

## Semantics

### Names
Accounts, people and categories share one namespace (approved). `Transfer` and `Overpaid` (built-in categories) and `Spending`, `Income`, `Net` (limit subjects, decided 2026-12-07) are reserved, and so is `for` (it ends a settle's condition, decided 2026-12-07).

### Implementation notes (approved)
- The program is parsed twice: at compile time (static checks, in `#%module-begin`) and again at run time from the embedded syntax (`quote-syntax`), so run-time errors can point at source locations too.

### String matching
Case-insensitive. Both the field values and the predicate literals are normalized to uppercase: literals at expansion time, fields at load time. Lowercase literals are allowed. The Z3 encoding works on the normalized strings, so overlap witnesses are shown in uppercase.

### Categorization rules
- A rule maps a predicate to a category. Categories are user-declared; Transfer is built in.
- Predicates are a restricted language so overlap is statically decidable.
- Baked-in property: no two rules (category or transfer) may overlap. Checked statically with Z3: two rules overlap iff their predicates' conjunction is satisfiable. Report both rules and Z3's example transaction, after replaying it through the interpreter to confirm both rules match (as the Pricing verifier does).
- Z3 encoding: merchant/memo/id as Z3 `String` (`str.contains`, `str.prefixof`, `=`); amount as `Int` cents; date as `Int` day number; account as `Int` index into declared accounts. String literals must be escaped SMT-LIB style (`""` for a quote, `\u{...}` for non-ASCII); backslash escapes are rejected by Z3.
- One Z3 run per pair first. Batch with push/pop only if measurably slow.
- Splitting into cases (decided 2026-12-05, `tally/overlap.rhm`): Z3's string solver timed out (every seed, even at 20 s) on `merchant contains "CHASE CREDIT CRD"` against `merchant starts_with "TRADER JOE" || merchant contains "WHOLEFDS"`, though each disjunct alone takes under 0.05 s. So each rule's condition is put in negation normal form (`!(x && y)` becomes `!x || !y`) and split at its `||`s into `||`-free cases; every pair of cases (one per rule) is a separate query. Any sat case pair is an overlap error, even if another pair is unknown; only "no sat, some unknown" warns; all unsat means no overlap. Above 64 case pairs for one pair of rules, the two whole conditions are asked in one query (as before). Each case pair is its own Z3 run (the existing z3.rkt protocol, seed retries and 10 s timeout per query), not push/pop in one process: simpler, and fast enough for rules of this size. Test hook: `tests/fixtures/fake-z3-undecided` answers unknown to queries mentioning `UNDECIDED` and passes the rest to the real z3.

### Dedup (decided 2026-12-05, stage 4; implemented in `tally/dedup.rhm`)
- `dedup <account> by [fields]`: within one account, across all files loaded into it, two records are copies iff they are equal on ALL key fields. Text fields (merchant, memo, id) are compared as their uppercase keys, like rules.
- Per-file counts (replaces "keep the first"): for each key, the account keeps as many rows as the single file with the most rows with that key. A `load` and a `transactions` block each count as one file. So two identical $5.95 coffees in one export are two purchases; the same two in an overlapping export are copies.
- Which row is kept: files are processed in load order; a file contributes only the rows beyond what earlier files supplied. When copies differ in a field outside the key, the row from the earliest-loaded file is kept. Within a file, for a key an earlier file supplied n times, that file's first n rows with the key are dropped.
- Key fields: date, merchant, amount, memo, id. `account` is rejected (constant within one dedup). Static errors: unknown, repeated or non-name field; empty key; undeclared or non-account name; a second `dedup` for one account.
- Dedup runs after loading, before categorizing. Running a program prints `Dedup <account>: dropped N duplicates`.
- Lean (optional theorem 3): with per-file counts, dedup is NOT idempotent if its output keeps its file boundaries (files [A] then [A, A] keep A from file 1 and one A from file 2; deduplicating those again keeps only 1). It is idempotent when its output is treated as one file, which is trivial. State theorem 3 as: dedup's result has, for each key, exactly the maximum per-file count (or drop theorem 3).

### Splits and reimbursements
- `split` identifies exactly one charge (by predicate) and declares each person's share.
- `settle` links one reimbursement to one person's share. Primary form: Venmo ID (`id == "..."`). Fallback: any predicate. A settle predicate must match exactly one transaction, or it is an error.
- A share may have several settles (e.g. paid back in instalments). The constraint is per share: the settles on a share must add up to <= the share (reimbursements compared by absolute value).

### Divided reimbursements (decided 2026-12-07, implemented before Lean)
- One payment may be divided across several shares, of any people and splits: `settle lunch.Jim: id == "1111" for 15.00` and `settle dinner.Jim: id == "1111" for 25.00` (also `settle <s>.<P> overpaid: <cond> for <amount>`). The condition ends at the last top-level `for`; `for` is a reserved name.
- A payment is settled whole by exactly one settle without `for`, or divided: every settle on it has `for`, and the parts add up EXACTLY to the payment (absolute value). Otherwise an error: static when a settle matches one inline transaction, else at run time. A payment settles a share at most once. This is per payment: other payments on the same split may be whole. Without `for`, a settle behaves exactly as before.
- Each part is applied like a settle of its own (date order, then load order); `overpaid` works per part. A settled payment's effective amount = -(total excess over its parts), 0 if none; |raw| = sum of applied parts + total excess (asserted at run time).
- Status lists every share in program order: `settles lunch.Jim, dinner.Jim`. Per-account Reimbursed counts each part under its own charge's account and period. Excess is `Overpaid` income in the payment's period and Money back on the account that received it, as before.
- `for` amount: positive, at most 2 decimals, a number; otherwise a static error.
- Tests: pass `split_divided` (Jim divided across lunch and dinner, Bob whole; ledger export), `split_divided_overpaid`; runfail `divided_parts_sum`, `divided_part_exceeds`, `divided_mixed`, `divided_same_share`; fail `for_*`, `divided_*_inline`, `reserved_for`.
- Effective amount = charge minus linked reimbursements. Raw amount unchanged.
- Queries: outstanding balance per person.

### Settled reimbursements (decided 2026-12-05)
- A transaction linked by `settle` counts only through its charge's effective amount: it is not categorized, not in any aggregate, and never reported as uncategorized. The ledger shows its status as `settles <split>.<person>`.
- If a rule (category or transfer) also matches a settled transaction: compile/run warning, rule ignored for it.
- The reduction belongs to the charge's period (a December payback for a November charge reduces November).
- Refunds (inflows not linked by `settle`) keep their rule's category and reduce that category's spending.
Stage 6 tests: a settled reimbursement that a rule also matches (warning, counted once), and a December payback for a November charge (reduces November).

### Overpayments (decided 2026-12-06, stage 6)
- Syntax: `settle <split>.<Person> overpaid: <condition>`. Any other word after `<split>.<Person>` is a static error.
- A share's settles are applied in transaction date order (ties: load order), each reducing what remains of the share. An unmarked settle larger than what remains is a run-time error. A marked one applies only what remains; the rest is the excess. So a marked overpayment followed (by date) by an unmarked settle on a used-up share is still an error. A marked settle with no excess is fine (no warning).
- The charge's effective amount never goes below charge - shares. A settled row's effective amount is minus its excess (0 if none), so raw = applied + effective on every settled row.
- The split summary shows "Sam overpaid by 1.51". The excess is never spending. It is income (decided 2026-12-07): it goes in the built-in income bucket `Overpaid` (reserved, like `Transfer`), in the period of the reimbursement that overpaid, and it is Money back on the account that received it, in that same period. In the ledger and export the settled row keeps effective amount -excess and status `settles <split>.<Person>`: that row is where the excess appears.

### Periods and aggregates
- Calendar periods: week, month, year.
- Paycheck windows (decided 2026-12-07, replaces the event-defined design): `period <name>: every <N> weeks from "<YYYY-MM-DD>"`. Fixed N-week blocks anchored on that date, extended backward and forward to cover all transactions, each labeled by its start date; empty windows are shown, like weeks. No matching on deposits, no "before first paycheck" window, no run-time error for a missing paycheck, no overrides for off-cycle paychecks (known limitation, in DEVIATIONS.md: a paycheck that arrives early lands in the previous window). Static errors: invalid anchor date; N not a positive integer; a period name clashing with week/month/year; duplicate period names. Matches the approved proposal ("periods defined by specific dates within a calendar (month/paycheck)").
- Stage 7 decisions (2026-12-07):
  - Reports: `report <name>: spending by category [per week|month|year|<period>]` and `report <name>: accounts [<account>, ...] [per ...]`; no `per` = the whole loaded range. Layout: a table, periods as rows. Category report columns: each spending category (sorted), `Uncategorized`, then Spending, Income (positive dollars), Net = Income - Spending.
  - Weeks start on Monday and are labeled by the Monday's date. Months `2026-11`, years `2026`. Every period from the first to the last transaction is shown, empty ones as zeros.
  - A transaction counts in the period of its own date; a split charge carries its paybacks in its effective amount, so a later payback reduces the charge's period.
  - Income = income-category rows (in positive dollars) + `Overpaid` (overpayment excess, in the overpaying reimbursement's period).
  - The Totals line replaces the stage 5/6 spending line and always prints: `Total: Income X (...), Spending Y (...), Net Z; N unlinked inflows not counted`.
  - Output order: program summary, dedup lines, ledger (always), split summaries, "Owed to you", reports in program order, Totals line.
  - Invariant, asserted at run time (internal error if violated) and tested: Spent summed over all accounts = total spending = sum of effective amounts over spending rows.
- Aggregates: spending per category per period, using effective amounts.

### Limits (custom, per-program properties)
- e.g. `limit Dining <= 300.00 per month`, checked dynamically against data.
- Decided 2026-12-07 (stage 8). Principle: errors mean the data is wrong; warnings mean the budget is off.
  - Form: `limit <thing> <= | >= <amount> [per <period>]`; without `per`, the whole range. "Negative limits" in the proposal = floors (`>=`) and Net. No limits on inflows.
  - `<thing>`: a declared category (spending or income), or `Spending`, `Income`, `Net`. `Transfer` and `Overpaid` are rejected. Amounts are as the reports show them: Spending and spending categories are money out, positive; Income and income categories money in, positive; Net = Income - Spending. Category values use effective amounts.
  - A negative amount is allowed only for Net (`limit Net >= -100.00`; Shrubbery reads `-100.00` as one negative literal); anywhere else a static error. More than 2 decimals: static error.
  - A broken limit is a WARNING (stderr, like every warning), one per period: `limit Dining <= 300.00 per month: 2026-11 has 312.40, over by 12.40`; for `>=`, `short by`. Every period is checked; a period that starts before the first transaction or ends after the last is labeled partial, e.g. `(partial: data through 2026-12-06)`, `(partial: data from 2026-11-01)`. The Totals line ends with `; N limit warnings`.

### Savings balance and unlinked inflows (decided 2026-12-06, implement in stage 8)
- Negative savings balance: savings accounts only. Optional opening balance on the account declaration, default 0. Syntax (decided 2026-12-07): `account savings: savings opening 1000.00` (the preferred block form, `opening: 1000.00` on an indented line, does not parse in Shrubbery: "wrong indentation"). `opening` on a non-savings account, more than 2 decimals, or a negative opening balance is a static error (a savings account cannot start overdrawn). Balance = opening - sum(amounts) (inflows are negative, so they raise it). Run-time error if the balance goes below 0 on any date; the message names the account, the date and the balance, and says to check for missing data or declare an opening balance.
- Unlinked inflow warning: an inflow (negative amount) that is not settled, not a Transfer, and not categorized (a spending category makes it a refund, an income category makes it income). Message example: "unlinked inflow: 40.00 from ALEX on 2026-11-06". This replaces "unlinked reimbursements" and covers the proposal's "unmatched transactions" warning.
- Stage 8 tests: Jordan Kim's -12.00 "gas money" (venmo_nov.csv, 2026-11-27) produces the unlinked inflow warning. A negative-income period (an income category whose outflows exceed its inflows) is a runfail test.

### Income categories (decided 2026-12-06, implemented in stage 5b)
- `category <Name>: income` declares an income category; plain `category <Name>` is spending. Any other kind is a static error.
- Income categories are excluded from spending. Until stage 7 the spending line shows the income total separately, in positive dollars.
- Stage 7: per-period reports show Income (positive dollars), Spending, and Net = Income - Spending.
- Stage 8: run-time error if an income category's total in a period is negative income (its outflows exceed its inflows). Income categories are exempt from the negative-category-spending warning.

### Warnings export (decided 2026-12-07, stage 9 extra; cut after paycheck windows)
- `export warnings to "out/warnings.csv"`: all warnings in one table (limits, uncategorized outflows, unlinked inflows, negative category spending, rules matching settled rows, Venmo rows).
- Columns: kind, period or date, subject, amount, limit amount (if any), partial (yes/no), message.
- Implemented 2026-12-07 (`warn_record` / `recorded_warnings` in `tally/errors.rkt`). Header `kind,period_or_date,subject,amount,limit,partial,message`; rows in the order the warnings were printed. Kinds: `venmo` (subject = Venmo ID, amount empty: the row is not counted), `settled_rule` (subject = rule name, the settled row's amount), `uncategorized_outflow` / `unlinked_inflow` (subject = merchant in its original text, amount in the sign convention), `negative_spending` (period, category, its value), `limit` (period, subject, value, limit amount, partial). The message is the warning text without its location. Compile-time warnings (Z3 could not rule out an overlap) are not run-time warnings and are not exported. Tests: `limits`, `venmo_warnings`, `split_settle_rule_warning` (each with `X.files/out/warnings.csv`).

### Ledger export (decided 2026-12-06, stage 9)
- Stage 9 decisions (2026-12-07): `export ledger to "<file>"` (must-have, built first), `export report <name> to "<file>"` and `export warnings to "<file>"` (extras, cut first). Paths relative to the program's directory; directories created; files overwritten; written after the Totals line and only if the run had no error (a failed run writes no files). CSV: RFC 4180 quoting (fields with a comma, quote or newline), UTF-8, LF line endings, amounts as plain decimals in the sign convention, ISO dates. Ledger columns: date, account, merchant, memo, id, amount, effective, status (`uncategorized` for none); rows in the printed ledger's order; merchant and memo in their original text. Static errors: unknown report name; one target file for two exports; ledger or warnings exported twice; malformed export.
- Test hook `TALLY_TEST_OUT` (test-only, like `TALLY_Z3` and the fake z3s): when set, export paths are resolved against that directory instead of the program's, so `make test` writes nothing into the repo. The harness compares each file in `tests/programs/pass/X.files/` with the exported file of the same name, and runs the account-number leak check on exported files.
- One row per transaction: date, account, merchant, memo, id, raw amount, effective amount, status.
- Status: the category, `Transfer`, `settles <split>.<person>`, or `uncategorized`.
- A settled reimbursement's effective amount is -excess (0 if none; see Overpayments) (it counts only through its charge), Transfer and income rows keep effective = raw (decided 2026-12-06). The sum of effective amounts over spending rows (spending categories + uncategorized outflows) = total spending; readers filter by status.
- Never export account numbers (they are never stored).

### Per-account report (decided 2026-12-06, stage 7; export in stage 9)
- Proposed syntax (to confirm at stage 7): `report <name>: accounts [chase_card, checking]`, with optional `per month` / `per week` / `per year` / `per <period name>` (e.g. `per paycheck`) like other reports. Without `per`, it covers the whole loaded date range.
- Per account, transfers excluded:
  - Charged: raw purchases minus refunds (inflows in a spending category). A fully refunded purchase nets to 0. Refunds are not linked to purchases.
  - Reimbursed counts only settles on charges that are spending rows; a split charge in an income category is in neither Charged nor Reimbursed (decided 2026-12-07, keeps the invariant).
  - Reimbursed: settled reimbursements against charges on this account (attributed to the charge's account and period, wherever the reimbursement arrived, e.g. a Venmo payback for a Chase charge counts under chase_card).
  - Spent: Charged - Reimbursed (= the sum of effective amounts over the account's spending rows: spending categories + uncategorized outflows).
  - Money back: income-category inflows on this account (e.g. statement credits categorized as `Rewards: income`), plus overpayment excess received on this account (decided 2026-12-07).
- Uncategorized outflows count in Charged; the report says how many there are.
- Decided 2026-12-06:
  - Uncategorized outflows count in total spending as an `Uncategorized` bucket, on the spending line too (from stage 6). Invariant, with a test (stage 7): Spent summed over all accounts = total spending = sum of effective amounts over spending rows.
  - Unlinked inflows (uncategorized, unsettled, non-transfer inflows) are in neither Charged nor Money back. The report prints "N unlinked inflows not counted". They warn in stage 8.
  - `per paycheck` stays (paycheck windows are calendar-defined, decided 2026-12-07).

## When checks run
Static checks run at COMPILE TIME, like Liquid Shplait: overlap (Z3), dedup keys, split shares. All declarations in the module are collected first (via the language's `#%module-begin`), then checked during expansion, so `raco make` fails and errors point to source locations. Dynamic checks run when the program runs.
- Timebox for getting compile-time checking working: ~2 hours. If it is not working by then, stop and tell the user before falling back to checks at program start.

## Errors and warnings
Implemented in stages 1–2 (each has a test in `tests/programs/{fail,runfail,pass}`):
- Static: duplicate/reserved names; unknown declaration; malformed forms; loading into an undeclared or non-account name; unknown format; keyed/single load form mismatch; bad, repeated (message never repeats the key) or unmapped-to-account keys; inline transactions with bad dates, more than 2 decimals, non-literal values, unknown/missing/repeated fields; `format` declarations with unknown/missing/repeated fields, unsupported date patterns, `as` or `negated` on the wrong field; duplicate format or transactions names.
- Dynamic (data errors are `file:line: message`, no stack trace): missing data file (at the `load`); missing header column; bad amount/date in a file; malformed CSV quoting; unmapped Capital One account (number not printed); Capital One Transaction Type not Debit/Credit or signed amount.
- Warning: Venmo row with an unknown Type or unexpected Status (not counted).

Implemented in stage 3:
- Static: overlapping rules (Z3, any two rules, with an example transaction); Z3 not found; undeclared/non-category `then:`; `then: Transfer`; missing/repeated/unknown rule clauses; `then:` on a transfer; duplicate rule names; conditions with unknown fields, wrong operators, wrong literal types, more than 2 decimals, invalid dates, undeclared or non-account names, unknown account kinds, leftover or missing terms.
- Warning (compile time): Z3 could not rule out an overlap.
- Dynamic: a transaction matching two rules (only possible after that warning).
- Test hooks: `tests/programs/X.env` sets environment variables for one program; `TALLY_TEST_OUT` redirects exports (stage 9); `tests/fixtures/fake-z3-unknown` is a z3 that always answers unknown.

Implemented in stage 4: static dedup errors (see Dedup).

Implemented in stage 5 (decided 2026-12-05):
- No new mechanism: source-marked transfers, `transfer` rules and the overlap check (stage 3) already classify every double-counting pattern. `tests/programs/pass/transfers_refunds.rhm` shows each one end to end (Chase-funded Venmo by an explicit `transfer` rule on chase_card), plus a refund (Chase Return, negative) reducing Shopping. Fail test: a funding rule written too broadly overlaps a spending rule.
- Running a program ends with a spending line (format updated in stage 6, below): spending categories summed (refunds reduce them); income categories in positive dollars (added with income categories, 2026-12-06). A stand-in until stage 7's aggregates replace it.
- Not done (decided): no warning for an unpaired transfer leg. README documents the refund pitfall with amount floors (`!(amount >= 0.00 && amount < 5.00)` keeps refunds) instead of a check.

Implemented in stage 6 (decided 2026-12-06): `split` / `settle` (`tally/split.rhm`, checks in `tally/check.rhm`).
- Static: split without/with repeated `charge:`, unknown clause, no shares; share for an undeclared or non-person name, repeated person, <= 0, more than 2 decimals; duplicate split name; settle naming an unknown split or a person without a share in it; malformed settle; bad `overpaid` marker; undeclared accounts in conditions. Against the inline `transactions` (deduplicated on their own, a lower bound on what the run keeps): a charge or settle condition matching 2+ inline rows; matching none when the program has no `load`s; shares exceeding a charge known from one inline match or a top-level `amount == X`.
- Dynamic: charge or settle condition matching 0 or 2+ transactions; charge not an outflow, or a Transfer; one transaction the charge of two splits; shares exceeding the charge; settled transaction not an inflow, or marked a transfer by its bank export; one reimbursement settling two shares without `for`; settles on a share exceeding it (unless `overpaid`). Divided payments (2026-12-07): parts not adding up to the payment; whole and `for` mixed on one payment; a payment settling one share twice; a part exceeding what remains of its share (unless `overpaid`). Static (2026-12-07): bad `for` amount (missing, not a number, <= 0, more than 2 decimals, extra terms, no condition before it); the divided-payment errors when detectable on inline data; declaring `for`.
- Interpretation: a settled transaction that a `transfer` rule matches is a warning (rule ignored), like any rule, per "Settled reimbursements"; only a transfer marked by the source itself is an error.
- Warning (run time only): a rule (category or transfer) that also matches a settled transaction; the rule is ignored for it.
- Ledger: every row has raw and effective amounts and a status (category, `Transfer`, `settles <split>.<Person>`, or `-`). After the ledger, one summary line per split ("Split dinner: AL FORNO on 2026-11-25, 100.00, effective 20.00; Sam owes 0.00 of 40.00; ...") and "Owed to you: <Person> <amount>, ...".
- Spending line (stage 6 stand-in; replaced in stage 7 by the Totals line).

Implemented in stage 7 (decided 2026-12-07): reports and periods (`tally/report.rhm`; see "Periods and aggregates" for the decisions).
- Static: report kind other than `spending by category` / `accounts [...]`; anything but `per <period>` after it; unknown period; duplicate report name; empty, repeated, undeclared or non-account names in an accounts list; period anchor not a valid date; weeks not a whole number >= 1; unit other than `weeks`; period named week/month/year; duplicate period name; malformed period; declaring `Overpaid`.
- Output: ledger, split summaries, "Owed to you", reports in program order, `Total: Income X (...), Spending Y (...), Net Z; N unlinked inflows not counted`. The per-account invariant is asserted on every run.
- Tests: report_monthly (category + accounts reports over the split data, every cell checked by hand; Spent over all accounts = 1912.98 = total spending), split_december_payback (November reduced), split_overpaid (Overpaid in December Income/Net, Money back on venmo, Totals), report_week_year, report_paycheck (anchor mid-data, empty window, early paycheck in the previous window), 16 fail tests, period unit tests (including dates before 1970).

Implemented in stage 8 (decided 2026-12-07; `tally/report.rhm`, checks in `tally/check.rhm`):
- Static: limit subject undeclared, not a category, `Transfer` or `Overpaid`; operator other than `<=`/`>=`; missing or malformed amount; more than 2 decimals; negative amount on anything but Net; unknown period; declaring `Spending`/`Income`/`Net`; `opening` on a non-savings account, negative, more than 2 decimals, or not an amount.
- Dynamic errors: savings balance below 0 at the end of a date (checked after dedup, before the ledger); an income category negative in a calendar month (checked after the split summaries are computed, before the reports; the ledger is already printed, which helps find the miscategorized row).
- Warnings (stderr, prefixed `warning: <location>:`): broken limits (location of the limit; partial periods labeled); negative spending per category per calendar month (location of the category declaration); one per uncategorized outflow and per unlinked inflow (location: the data file line or inline txn), e.g. `unlinked inflow: 12.00 from JORDAN KIM on 2026-11-27`. Merchant names in these warnings are the uppercase keys.
- Totals line ends with `; N limit warnings`.

Static (compile-time) errors:
- Overlapping rules (Z3)
- Dedup key field not in the transaction record
- Split shares exceed the charge (when amounts are known statically)
- A split that does not identify exactly one charge (for inline data)

Dynamic errors:
- Split charge matches zero or multiple transactions in loaded data
- Settle predicate matches zero or multiple transactions
- Reimbursements settled against a share add up to more than the share
- One reimbursement settled against two shares without `for`; `for` parts not adding up exactly to their payment; whole and `for` mixed on one payment; a payment settling one share twice
- Negative income in a calendar month for an income category (see "Income categories"; fixed calendar months regardless of reports, decided 2026-12-07)
- Negative savings balance (indicates bad or missing data; see "Savings balance and unlinked inflows")

Warnings:
- Negative category spending in a calendar month (e.g. refund in a later month): spending categories only; income categories and Overpaid exempt; fixed calendar months regardless of reports (decided 2026-12-07)
- Uncategorized outflows: one warning per transaction (decided 2026-12-07); uncategorized inflows are unlinked inflows
- Broken limits (see Limits)
- Unlinked inflows (see "Savings balance and unlinked inflows")

Error messages use domain terms and point to the source location, e.g. "rules `groceries` and `shopping` both match merchant \"TRADER JOE'S\"".
- Error display (decided 2026-12-07, `tally/errors.rkt`): static and run-time Tally errors are `exn:fail:tally`, a subtype of `exn:fail:user` with empty continuation marks and the location as `prop:exn:srclocs`. Racket prints only `file:line:col: message` (no `context...:`, `compilation context...:` or `location...:` lines; `raco make` still exits 1). DrRacket highlighting is kept: its REPL and background expansion read `exn:srclocs` for an `exn:fail:user` too (checked in `drracket/private/debug.rkt`, `rep.rkt`, `expanding-place.rkt`; not tried in the DrRacket GUI). Tally's internal errors (`error`) keep their stack trace. The test harness fails any fail/runfail program whose output contains `context...:` or `location...:`.

## Build order
1. Project skeleton, `make` build, test harness, adapted z3.rkt with its own test, compile-time check spike
2. Data model + formats (generic csv, then chase/capital_one/venmo in tally/formats) + inline data
3. Categorization rules + Z3 overlap checker
4. Dedup
5. Transfers and refunds
6. Split / settle + checks + outstanding balances
7. Periods and aggregates (paycheck windows last, ~1 h timebox)
8. Limits + warnings
9. CSV export
- Then: Lean 4 model of the core (see below): theorems 1–2 required, 3 optional. Timebox ~3 hours.
10. Demo programs and synthetic data for the video (done 2026-12-07: `examples/`, one per template chapter + overview, target times in `examples/README.md`; expectations in `tests/examples/`, an example with `X.expected-error` must fail; new data `chase_nov_late.csv`, `riverside_cu_nov.csv`)

### Lean model (after stage 9; `lean/`, no Mathlib)
A small model of the core: transactions (amounts as `Int` cents), predicates and their evaluation, categorization, splits/settles and effective amount, and (optionally) dedup. Show the user the theorem statements (and the model definitions they depend on) BEFORE writing proofs.
Required theorems:
1. If no two categorization rules overlap (for distinct rules r1, r2 and every transaction t, not both match t), every transaction gets at most one category.
2. (Updated 2026-12-07 to cover `overpaid`.) Model each settle's APPLIED amount: settles on a share are applied in order, each capped at what remains of its share (an unmarked settle larger than what remains is rejected, a marked one is capped). Hypotheses are on applied amounts: for every share, the applied amounts on it sum to <= the share, and the shares sum to <= the charge. Conclusion: 0 <= effective amount <= charge, where effective = charge - sum of applied amounts. (Several settles per share allowed.) Updated 2026-12-07 for divided payments: the model uses applied amounts per PART (a `for` part, or a whole payment), and a payment-side lemma shows each payment = sum of its applied parts + its excess. Show the user the theorem statements and the definitions they depend on BEFORE writing proofs.
Optional:
3. Dedup: originally "idempotent", but with per-file counts that is false (see Dedup). Restate before proving (e.g. the kept count per key equals the max per-file count), or drop it.
Points to settle when stating them:
- (1) is about the semantic no-overlap property. The link to the Z3 check (encoding faithful, Z3 sound) is not proved in Lean; say so in DEVIATIONS/README. Transfer rules count as rules.
- (2) needs settles and shares to be non-negative magnitudes (reimbursements are inflows; compared by absolute value per the sign convention). The capping (applied = min(paid, remaining)) is part of the model, so the per-share hypothesis can be proved from the capping rather than assumed, if time allows.
- Timebox: if a proof is not done in ~3 hours total, stop and report which theorems are proved, which are `sorry`, and why.
- Done 2026-12-07 (`lean/Tally/Rules.lean`, `lean/Tally/Splits.lean`; `make lean`): all proved, no `sorry` (`#print axioms`: only propext, Classical.choice, Quot.sound). Theorem 1 `at_most_one` + `order_irrelevant`; theorem 2 `effective_bounds`; (a) `applyFrom_applied_le`, (b) `applyFrom_parts`, (c) `payment_balance`, (d) `effective_bounds_of_apply`, (e) `effective_floor`. (d)/(e) use a local `Forall₂` (core Lean has no `List.Forall₂`; it is in Mathlib). Theorem 3 done 2026-12-07 (`lean/Tally/Dedup.lean`): `dedup_count` (kept count per key = max per-file count) and 3b `dedup_sublist` (output is a sublist of the loaded rows); generic key, no `sorry`.

## Open (pending TA answer)
- Is modeling the overlap checker on the Pricing Rules verifier acceptable?
- Graders' environment for `make` (Racket version, Z3 installed?). Z3 is now needed at compile time.
- Is synthetic data fine for the demo video?

Decide at the named stage (ask the user, don't invent):
- Stage 8 plan must ask the user: (1) what "negative limits" means; (2) to confirm the savings `opening` syntax.
- Stage 8: what "negative limits" means (the approved proposal promises "spending limits or negative limits").
- Sunday, DEVIATIONS.md and the video's Human Factors chapter: the no-overlap rule forces wordy rules. In practice every rule names its account, uses `starts_with` rather than `contains`, and sometimes adds `!` exclusions (see the CLAUDE.md example's dining rule), or Z3 finds a contrived overlap (e.g. a Venmo friend named "WHOLEFDS").
- Sunday, DEVIATIONS.md: the Lean caveat (proves the no-overlap property, not that the Z3 encoding is faithful); Z3 is required to build; every cut feature; any change to limits.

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
- Added: a Lean 4 model of the core with proofs of rule exclusivity and effective-amount bounds (not in the proposal; the assignment suggests Lean).

## Deliverables
- Zip of codebase that builds with `make`
- `DEVIATIONS.md`: differences from the approved proposal
- 3–5 min video with chapters per proposal-template item, showing errors being caught
