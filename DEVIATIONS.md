# Deviations from the approved proposal

The approved proposal is `docs/approved-proposal.md`. Each entry says
what changed and why.

## Syntax
- **Shrubbery notation instead of the proposal's C-like syntax.** The
  final assignment asks us to avoid ad hoc textual syntaxes; Tally
  programs are `#lang tally` modules in Rhombus's Shrubbery notation.
- **No accounting parentheses for negative numbers.** The proposal's
  "Notations" section suggested `(40.00)` for negatives. In Shrubbery,
  `(40.00)` is just a parenthesized `40.00`. Instead, the sign
  convention is explicit: money leaving the user is positive, money
  coming in is negative.

## Data
- **One fixed transaction record instead of user-declared schemas.** The
  proposal declared schemas (`new Purchases(Date, Merchant, Amount,
  Memo)`). Every transaction now has the same fields (date, merchant,
  amount, memo, account, optional id), so the Z3 encoding of rules is
  fixed and the dedup-key check can still catch misspelled fields.
- **Bank formats are a library, not part of the language.** CSV loading
  goes through one generic form, `load "file" using <format>`, plus a
  generic `csv` format with a column mapping. Chase, Capital One and
  Venmo are definitions in a standard-library module.
- **`load` names a format and an account, not columns.** The proposal's
  `load "my_purchases" as nov_purchases(Date, Merchant, Amount, Memo)`
  becomes `load "file" using <format> into <account>`. Column names
  live in the format (a program declares its own with `format`), and
  every loaded transaction belongs to a declared account. A Capital One
  export holds several accounts, so its load maps each account's last 4
  digits to a declared account instead; the digits are never stored or
  printed.
- **Inline data uses `txn(...)` records** in a `transactions` block, with
  the same fields as loaded data, checked at compile time.

## Semantics
- **String matching is case-insensitive.** Bank exports are mostly
  uppercase; fields and literals are both normalized to uppercase.
- **Static checks run at compile time.** Overlapping rules, bad dedup
  keys and impossible splits stop `raco make`, with the error at the
  source location (as in Liquid Shplait), rather than only when the
  program runs.
- **Dedup is by key.** The proposal's `NOT EQUAL` examples are replaced
  by a declared key: records equal on all key fields are duplicates.
  Dedup is scoped to one account, across all files loaded into it.
- **Dedup counts per file instead of keeping only the first copy.** One
  export can hold real repeats (two identical coffees on one day), which
  "keep the first" would wrongly drop. Instead, for each key, an account
  keeps as many rows as the single file (a `load` or `transactions`
  block) with the most rows with that key. Files are taken in load
  order, so when copies differ in a field outside the key, the row from
  the earliest-loaded file is kept. Text fields are compared
  case-insensitively, as rules match. A consequence: dedup is not
  idempotent if its output keeps its file boundaries, so the planned
  Lean "dedup is idempotent" theorem was restated: for each key, dedup
  keeps exactly the largest per-file count (proved, see below).
- **Splits and reimbursements are explicit.** The proposal's
  by-merchant split is replaced by `split` (identifies exactly one
  charge, declares shares) and `settle` (links a specific reimbursement,
  by Venmo ID or by predicate, to one share; `... for 15.00` divides one
payment across several shares, the parts adding up exactly to the
payment). A share may be settled in
  several instalments; their total may not exceed the share, unless a
  settle is marked `overpaid` (`settle dinner.Sam overpaid: ...`). A
  marked overpayment counts only up to what remains of the share, so a
  charge's effective amount never drops below what the shares leave; the
  excess is reported ("Sam overpaid by 1.51"), is never spending, and
  counts as income in a built-in `Overpaid` bucket.
- **Transfers are a built-in category.** Card payments and other moves
  between the user's own accounts are classified by `transfer` rules,
  which take part in the overlap check with category rules. Rows a bank
  export itself marks as transfers (Chase card payments, Venmo
  cash-outs) are Transfer without a rule.
- **Overlapping rules are an error, not resolved by order.** No
  transaction may match two rules; Z3 checks every pair at compile time.
  When Z3 cannot decide a pair, compiling warns, and a transaction that
  matches both is an error when the program runs.
- **Names share one namespace.** Accounts, people and categories may not
  reuse each other's names (so a name means one thing everywhere).

## Added
- **Income categories.** `category X: income` declares an income
  category (paychecks, interest, statement credits); plain `category X`
  is spending. Income is never counted as spending. Reports show Income
  (in positive dollars), Spending, and Net = Income - Spending, and an
  income category whose outflows exceed its inflows in a period is a
  run-time error. Without this, paychecks were either uncategorized or a
  category with large negative "spending".
- Negative category spending in a period is a warning.
- **Limits are explicit, per-program properties, and broken limits are
  warnings.** `limit <category | Spending | Income | Net> <= | >= <amount>
  [per <period>]`. The proposal's "negative limits" are floors (`>=`)
  and limits on Net (which may be negative: `limit Net >= -100.00`).
  There are no limits on inflows. A broken limit is a warning, not an
  error: errors mean the data is wrong, warnings mean the budget is off.
  `Spending`, `Income` and `Net` are reserved names.
- **Negative savings balance uses a declared opening balance**
  (`account savings: savings opening 1000.00`, default 0) and the
  account's own transactions, not the bank export's Balance column
  (which is not part of the transaction record).
- **Known limitation: paycheck windows are fixed.** `period paycheck:
  every 2 weeks from "2026-11-06"` makes fixed two-week windows anchored
  on a date, as the proposal describes. There are no overrides for
  off-cycle paychecks: a paycheck that arrives early lands in the
  previous window.
- **CSV export of reports and warnings**, besides the ledger:
  `export report <name> to "file"` and `export warnings to "file"`.
- **A Lean 4 model of the core** (`lean/`, `make lean`; not part of
  `make`, so building Tally does not need Lean). Proved, with no `sorry`:
  with no overlapping rules a transaction matches at most one rule (and
  the category does not depend on rule order); a split charge's
  effective amount is between 0 and the charge, and never below the
  charge minus its shares, with settles (whole or divided with `for`,
  `overpaid` or not) capped at what remains of each share; a payment is
  its applied parts plus its excess. Caveats: the proofs are about the
  no-overlap property itself, not about the Z3 check (that the SMT-LIB
  encoding matches the model's `eval` and that Z3 is sound is not
  proved); text is modeled as character lists without uppercasing; date
  order, matching settles to transactions, and "parts add up to the
  payment" are run-time checks the model takes as given. The planned
  "dedup is idempotent" theorem is false with per-file counts (see
  Dedup); it is replaced by: for each key, dedup keeps exactly as many
  rows as the file with the most rows with that key, and its output is a
  sublist of the loaded rows (only drops, keeps load order). The dedup
  model's key is generic (uppercasing and field selection are not
  modeled).
