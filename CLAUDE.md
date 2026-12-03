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
- `reference/dsl1-starter/`: the course's Pricing Rules DSL starter kit. Its `verify_mutual_exclusion` checks pairwise rule overlap with Z3, which is the same problem as Tally's overlap check. Read how it calls Z3 from Rhombus before designing Tally's checker, and model Tally's on it where possible.
- `reference/dsl-pricing-rules.md`: the Pricing Rules handout (language design and verifier semantics).
- `reference/refinements/` and `reference/refinements.md`: Liquid Shplait assignment, for Rhombus style.
- `private/`: real bank exports. Gitignored. Never read into tests, fixtures, or commits.

## Toolchain (verified on dev machine)
- Racket v9.3 [cs], Rhombus installed (user scope)
- Z3 on PATH (`z3 --version` works)
- Claude Code 2.1.318

## Syntax
- Built on Rhombus / Shrubbery notation (no ad hoc textual syntax), as the assignment requires.
- Propose concrete syntax for approval before implementing. Illustrative sketch only (not final):

```
schema Purchase: date, merchant, amount, memo, account
load "nov.csv" as nov: Purchase
category Groceries
rule groceries: merchant == "Trader Joe's" => Groceries
dedup nov: key date, merchant, amount, memo
split dinner: charge nov(date: 2026-11-03, merchant: "Al Forno", amount: 100)
  share Sam: 40
  share Alex: 40
settle venmo_17 -> dinner.Sam
limit Dining <= 300 per month
period paycheck: deposits where memo contains "PAYROLL"
export nov to "out.csv"
```

## Data
- Transactions: date, merchant, amount, memo, account. Loaded from CSV or declared inline.
- Accounts are typed: credit, checking, savings.
- Single currency (USD). Multi-currency is out of scope.
- Refunds, reversals and statement credits are negative amounts that reduce spending in their category.
- Card payments (appearing as a credit on the card and an outflow from checking) are transfers between the user's own accounts and never count as spending. Card balances are assumed paid in full.
- People: named parties in splits.

## Source formats (real export headers; synthetic fixtures must match these)
Confirm delimiter (comma vs tab), quoting, date format and amount sign conventions against a real file before finalizing loaders. Do not assume.

**Chase (credit card)**
`Transaction Date, Post Date, Description, Category, Type, Amount, Memo`
- Use Transaction Date (not Post Date) for periods and dedup.
- Description → merchant. Chase's own Category is informational only; Tally categories come from Tally rules.
- Type likely distinguishes purchases, payments and returns: use it to classify card payments as transfers and returns as refunds.

**Capital One (checking/savings)**
`Account Number, Transaction Description, Transaction Date, Transaction Type, Transaction Amount, Balance`
- Account Number is sensitive: map it to a user-declared account name at load time, never store, print or export it.
- Transaction Type (credit/debit) plus Amount determine sign; verify the convention.
- Balance enables the negative-savings-balance check.

**Venmo**
- Two preamble lines before the header (`Account Statement - (@username)`, `Account Activity`) and a leading empty column; likely trailing summary/disclaimer rows. The loader must skip these.
- Header: `ID, Datetime, Type, Status, Note, From, To, Amount (total), Amount (tip), Amount (tax), Amount (fee), Tax Rate, Tax Exempt, Funding Source, Destination, Beginning Balance, Ending Balance, Statement Period Venmo Fees, Terminal Location, Year to Date Venmo Fees, Disclaimer`
- ID is a natural key for settle declarations. Note → memo. From/To → people. Amount (total) format (sign, $, spaces) must be verified.
- Only completed transactions (Status) should count.

**Cross-source double counting (must handle)**
- A Venmo payment funded by the Chase card appears in both Venmo and Chase.
- A Venmo transfer to the bank appears in both Venmo and Capital One.
- A card payment appears in both Chase and Capital One.
These are transfers or duplicates across sources, not new spending. Per-source dedup keys do not catch them; transfer classification must.

## Semantics

### Categorization rules
- A rule maps a predicate to a category. Categories are user-declared.
- Predicates are a restricted language so overlap is statically decidable: string tests on merchant/memo (equals, contains, prefix), amount ranges, date ranges, account, combined with and/or/not. No arbitrary code in predicates.
- Baked-in property: no two rules may overlap. Checked statically with Z3: two rules overlap iff their predicates' conjunction is satisfiable. Report the overlapping rules and, if possible, Z3's example transaction.

### Dedup
- User declares a key (subset of fields). Two records are duplicates iff they are equal on ALL key fields. Keep the first, drop the rest.
- Static check: every key field exists in the schema.

### Splits and reimbursements (manual linking, dedicated language forms)
- `split` identifies exactly one charge and declares each person's share.
- `settle` links one reimbursement (Venmo, Cash App, check, etc.; method is just an attribute) to one person's share.
- Effective amount = charge minus linked reimbursements. Raw amount unchanged.
- Queries: outstanding balance per person.

### Periods and aggregates
- Calendar periods: week, month, year.
- Paycheck windows: periods between deposits matching a rule (event-defined, not calendar-defined). Lower priority; may be cut.
- Aggregates: spending per category per period, using effective amounts.

### Limits (custom, per-program properties)
- e.g. `limit Dining <= 300 per month`, checked dynamically against data.

## Errors and warnings
Static errors:
- Overlapping categorization rules (Z3)
- Dedup key field not in schema
- Split shares exceed the charge (when amounts are known statically)
- A split that does not identify exactly one charge (for inline data)

Dynamic errors:
- Split charge matches zero or multiple transactions in loaded data
- Reimbursement exceeds the share it settles
- One reimbursement settled against two shares
- Limit violated
- Negative savings balance (indicates bad or missing data)

Warnings:
- Negative category spending in a period (e.g. refund in a later month)
- Uncategorized transactions
- Unlinked reimbursements

Error messages use domain terms and point to the source location, e.g. "rules `groceries` and `shopping` both match merchant \"Trader Joe's\"".

## Build order
1. Project skeleton, `make` build, test harness
2. Data model + CSV load + inline data
3. Categorization rules + Z3 overlap checker
4. Dedup
5. Transfers and refunds
6. Split / settle + checks + outstanding balances
7. Periods and aggregates (paycheck windows last)
8. Limits + warnings
9. CSV export
10. Demo programs and synthetic data for the video

## Open (pending TA answer)
- Is modeling the overlap checker on the Pricing Rules verifier acceptable? (Check `reference/dsl1-starter/` first.)
- Graders' environment for `make` (Racket version, Z3 installed?).
- Is synthetic data fine for the demo video?

## Known deviations to log in DEVIATIONS.md
- Syntax: ad hoc C-like syntax replaced with Rhombus/Shrubbery, per the final assignment.
- Dedup: `NOT EQUAL` examples replaced with key-based dedup (all key fields equal).
- Splits: by-merchant split replaced with `split`/`settle` forms identifying one charge and linking specific reimbursements.
- Negative category spending added as a warning (not in approved proposal).
- Spending limits made explicit as custom per-program properties.
- Periods: paycheck windows are event-defined (deposits), not calendar dates.

## Deliverables
- Zip of codebase that builds with `make`
- `DEVIATIONS.md`: differences from the approved proposal
- 3–5 min video with chapters per proposal-template item, showing errors being caught
