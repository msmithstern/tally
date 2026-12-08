# Tally demos (video chapters)

One demo per item of the proposal template, plus an overview. All data is
synthetic (`../data/synthetic/`, see its README). Run from this directory:

```
raco make 01_domain.rhm && racket 01_domain.rhm
```

`raco make` runs the static checks (Z3 included), so a program with a
static error fails there with one line: `file:line:col: message`.
`make test` checks every demo's output (expectations in
`../tests/examples/`).

| # | Chapter | Target | Run | Point at |
|---|---|---|---|---|
| 0 | Overview | ~40 s | `racket 00_overview.rhm` | Five accounts at four banks; ledger with categories, transfers and `settles`; split summaries and "Owed to you"; monthly, paycheck and per-account reports; limit warnings; Totals line; `out/*.csv` |
| 1 | Domain | ~25 s | `racket 01_domain.rhm` | A budget is a policy (accounts, categories, rules); the bank export is input, never changed; report per month |
| 2 | Data | ~25 s | `racket 02_data.rhm 2>/dev/null` | Chase, Capital One (two accounts in one file, keyed by last 4 digits, never printed), Venmo, the program's own `format riverside`, inline `transactions`; one fixed record; sign convention (money in is negative). Without `2>/dev/null` every row warns (no rules) |
| 3 | Operations | ~60 s | `racket 03_operations.rhm` | `Dedup chase_card: dropped 4 duplicates` (three overlapping downloads; the two identical 11/29 coffees are both kept); categories; `split`/`settle` with effective amounts (AL FORNO 100.00 → 20.00); Taylor's one payment divided with `for` (`settles lunch.Taylor, cab.Taylor`); monthly and paycheck reports; the Dining limit warning |
| 4 | Semantic Properties | ~40 s | `raco make 04_overlap_error.rhm`, then `racket 04_overlap_fixed.rhm`, then `raco make 04_shares_exceed.rhm` | The proposal's own example: Trader Joe's as Groceries and as Shopping is rejected at compile time with an example transaction; the fixed rules; shares above the charge rejected. Lean: `make lean` (at most one category; 0 ≤ effective ≤ charge; dedup keeps the max per-file count) |
| 5 | Errors | ~60 s | `sh errors/run.sh` | Static: undeclared category, bad `for` amount. Dynamic: over-reimbursement, negative savings balance. Warnings: uncategorized outflow, unlinked inflows, broken limit. Each error is one line with its location |
| 6 | Exclusions | ~25 s | `racket 06_exclusions.rhm`, then `raco make 06_currency_field.rhm` | One currency: a purchase abroad is recorded in the dollars the card charged; a `currency` field is an unknown-field error |
| 7 | Human Factors | ~25 s | `raco make 07_human_factors_naive.rhm`, then `racket 07_human_factors.rhm` | For programmers, and unforgiving: Z3 finds a contrived overlap (a Venmo friend named "WHOLEFDS"); the idiom is to name the account and use `starts_with` |
| 8 | Notations | ~25 s | `racket 08_notations.rhm`, then `raco make 08_three_decimals.rhm` | Shrubbery syntax; outflows positive, refunds negative; exact cents (a third decimal is an error); dates as strings; case-insensitive matching; why `(4.20)` cannot mean negative |
| 9 | Tooling | ~25 s | `racket 09_tooling.rhm`, then `cat out/*.csv` | CSV in through a format, CSV out (ledger, report, warnings); `raco make` checks at compile time; DrRacket highlights errors at their location; `make test`, `make lean` |

Total about 6 minutes at these targets; the assignment asks for 3–5
(at most 10), so trim the overview or Operations if needed.

Exports go to `examples/out/` (ignored by git).
