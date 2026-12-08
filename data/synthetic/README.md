# Synthetic data (all values fake)

One month (November 2026) for a fictional user, Jamie Doe (`@jamie-doe`),
in the exact export formats of Chase, Capital One and Venmo. No real bank
data is ever committed.

Accounts: Chase card (`*9012`), Capital One checking (last 4 `4821`),
Capital One savings (last 4 `7350`), Venmo.

## Files
- `chase_nov.csv`: Chase card, November. Dates MM/DD/YYYY, purchases
  negative, Memo usually empty, newest first.
- `chase_dec.csv`: Chase card, 11/26–12/05. Overlaps `chase_nov.csv`
  (the 11/28 Trader Joe's row is in both) for dedup.
- `chase_nov_late.csv`: a second Chase download for 11/20–11/30 (for the
  demos in `examples/`). It repeats three rows of `chase_nov.csv` (11/22
  payment, 11/25 AL FORNO, 11/28 Trader Joe's) and has two identical
  Blue Bottle coffees on 11/29, which are two real purchases.
- `riverside_cu_nov.csv`: a made-up credit union, read with a program's
  own `format` (examples): MM/DD/YYYY dates, purchases negative, a Ref
  column, newest first.
- `cap1_nov.csv`: Capital One checking and savings in one file. Dates
  MM/DD/YY, amounts unsigned with inconsistent decimals ("40", "60.00"),
  Debit/Credit gives direction, newest first, Balance per account.
- `venmo_nov.csv`: Venmo statement, generated with Python's `csv` module
  so the multi-line disclaimer is quoted correctly.
- `../../tests/fixtures/venmo_pending.csv`: a Venmo payment with status
  `Pending` and one with Type `Charge` (each must warn and not count)
  next to a `Complete` payment.
- `../../tests/fixtures/mybank.csv`: a made-up bank for a program's own
  `format`: byte-order mark, CRLF line endings, a note spanning two lines.
- `../../tests/fixtures/chase_*.csv`, `cap1_bad_type.csv`: one defect
  each (three decimal places, February 30, missing column, unclosed
  quote, Transaction Type `Hold`) for the run-time error tests.

## Cases covered
| Case | Where |
|---|---|
| Chase card payment (Type Payment, positive) and its checking side | chase 11/22 `Payment Thank You-Mobile` 850.00; cap1 11/22 `CHASE CREDIT CRD EPAY` Debit 850 |
| Venmo payment funded by the Chase card | venmo 11/18 Jordan Kim `- $45.00` (Visa Credit *9012); chase 11/18 `VENMO *JORDAN KIM` -45.00 |
| Venmo payment funded by checking | venmo 11/19 Taylor Ng `- $60.00`; cap1 11/19 `VENMO PAYMENT` Debit 60.00 |
| Venmo payment from the Venmo balance (appears once) | venmo 11/04 `🍕 pizza night` `- $8.00` |
| Venmo cash-out to the bank (both legs are transfers) | venmo 11/29 Standard Transfer, Issued, `- $40.00`; cap1 11/30 `VENMO CASHOUT` Credit 40 |
| Transfer between own accounts | cap1 11/03 checking `Withdrawal to SAVINGS` 300 / savings `Deposit from CHECKING` 300 |
| Split dinner | chase 11/25 `AL FORNO` -100.00 (shares: Sam 40, Alex 40) |
| Reimbursement by Venmo ID (leading zero) | venmo 11/26 Sam Lee `+ $40.00`, ID `0412398750918273641` |
| Reimbursement in instalments | venmo 11/27 Alex Kim `+ $25.00`, 11/30 `+ $15.00` |
| Unlinked reimbursement | venmo 11/27 Jordan Kim `+ $12.00` `gas money ⛽` |
| Refund in a later month | chase_dec 12/03 Amazon Return 24.99 for chase 11/10 -24.99 |
| Duplicate across overlapping exports | chase 11/28 Trader Joe's -54.20 in both Chase files (and in `chase_nov_late.csv`) |
| Identical rows in one export (both kept) | `chase_nov_late.csv` 11/29 two Blue Bottle Coffee -5.95 |
| Paycheck deposits | cap1 11/14 and 11/28 `ACME CORP PAYROLL` |
| Quoted field with a comma | chase 11/12 `"SQ *JOE'S PIZZA, INC"` |
| Mixed case and non-ASCII merchants | chase `Blue Bottle Coffee`, `CAFÉ LUNA` |
| Emoji in notes | venmo notes |
| Venmo preamble, beginning-balance row, trailing summary row with multi-line quoted disclaimer | venmo_nov.csv |

Venmo balance: $10.50 − 8 + 40 + 25 + 12 − 40 + 15 = $54.50 (card- and
bank-funded payments do not touch it).
