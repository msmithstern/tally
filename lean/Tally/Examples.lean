/-
Sanity checks for the model (no new theorems).

Part 1: for each theorem with hypotheses, concrete values that satisfy
all of them, so the hypotheses are not contradictory (the theorem is not
vacuous). Theorems without hypotheses (`sum_map_add`, `dedupFile_count`,
`dedupFrom_count`, `dedup_count`, `dedupFile_sublist`, `dedup_sublist`)
are instantiated too.

Part 2: the model reproduces numbers from Tally's tests, checked by
`decide` or `rfl`. Amounts are cents.
-/
import Tally.Rules
import Tally.Splits
import Tally.Dedup

namespace Tally.Examples

open Tally

/-! ## Part 1: hypotheses are satisfiable -/

-- Theorem 1 and its lemmas: two rules that never overlap (money out vs
-- money in), and a transaction.
def kindOf : Nat → Kind := fun _ => .credit
def outRule : Rule := ⟨.amount .ge 0, .category "Dining"⟩
def inRule  : Rule := ⟨.amount .lt 0, .transfer⟩
def rules : List Rule := [outRule, inRule]
def alForno : Txn :=
  { date := 0, merchant := "AL FORNO".toList, memo := [], id := none, amount := 10000, account := 0 }

theorem rules_noOverlap : NoOverlap kindOf rules := by
  intro i j hi hj hij t
  simp only [rules, List.length_cons, List.length_nil] at hi hj
  match i, j, hi, hj, hij with
  | 0, 0, _, _, h => exact absurd rfl h
  | 1, 1, _, _, h => exact absurd rfl h
  | 0, 1, _, _, _ => simp [rules, outRule, inRule, eval, Cmp.eval]
  | 1, 0, _, _, _ => simp [rules, outRule, inRule, eval, Cmp.eval]

example : NoOverlap kindOf [inRule] := (rules_noOverlap).tail
example : ∀ r' ∈ [inRule], eval kindOf r'.pred alForno = false :=
  NoOverlap.head_excludes rules_noOverlap (by decide)
example : (matching kindOf rules alForno).length ≤ 1 := at_most_one rules_noOverlap alForno
example : categorize kindOf rules alForno = categorize kindOf [inRule, outRule] alForno :=
  order_irrelevant rules_noOverlap (List.Perm.swap inRule outRule []) alForno
-- And the conclusion is not trivially about an empty match: AL FORNO matches exactly one rule.
example : (matching kindOf rules alForno).length = 1 := by decide

-- Theorem 2 and its lemmas: a 100.00 charge with shares 40.00 and 40.00,
-- the first paid in two instalments.
def shares : List (Nat × List Nat) := [(4000, [2500, 1500]), (4000, [4000])]

example : (shares.map (fun sh => sh.2.sum)).sum ≤ (shares.map (·.1)).sum :=
  applied_le_shares shares (by decide)
example : 0 ≤ effective 10000 shares ∧ effective 10000 shares ≤ 10000 :=
  effective_bounds 10000 shares (by decide) (by decide)

def partShares : List (Nat × List Part) := [(4000, [⟨2500, false⟩, ⟨1500, false⟩]), (4000, [⟨4151, true⟩])]
def partResults : List (List (Nat × Nat)) := [[(2500, 0), (1500, 0)], [(4000, 151)]]
theorem partApply : Forall₂ (fun sh r => applyFrom sh.1 sh.2 = some r) partShares partResults :=
  .cons rfl (.cons rfl .nil)

example : ([(2500, 0), (1500, 0)].map (·.1)).sum ≤ 4000 :=
  applyFrom_applied_le (share := 4000) (parts := [⟨2500, false⟩, ⟨1500, false⟩]) rfl
example : ((appliedOf partShares partResults).map (fun sh => sh.2.sum)).sum ≤ (partShares.map (·.1)).sum :=
  appliedOf_le partShares partResults partApply
example : 0 ≤ effective 10000 (appliedOf partShares partResults)
          ∧ effective 10000 (appliedOf partShares partResults) ≤ 10000 :=
  effective_bounds_of_apply 10000 partShares partResults partApply (by decide)
example : effective 10000 (appliedOf partShares partResults) ≥ (10000 : Int) - ((partShares.map (·.1)).sum : Nat) :=
  effective_floor 10000 partShares partResults partApply
example : ([(1500, 0), (2500, 0)].map (fun x => x.1 + x.2)).sum
          = ([(1500, 0), (2500, 0)].map (·.1)).sum + ([(1500, 0), (2500, 0)].map (·.2)).sum :=
  sum_map_add _
example : ([(1500, 0), (2500, 0)].map (·.1)).sum + ([(1500, 0), (2500, 0)].map (·.2)).sum = 4000
          ∧ ([(1500, 0), (2500, 0)].map (·.1)).sum ≤ 4000 :=
  payment_balance 4000 [1500, 2500] [(1500, 0), (2500, 0)] (by decide) (by decide)
example : [(4000, 151)].map (fun x => x.1 + x.2) = [(⟨4151, true⟩ : Part)].map (·.paid)
          ∧ ∀ x ∈ [(4000, 151)].zip [(⟨4151, true⟩ : Part)], x.1.2 > 0 → x.2.overpaid = true :=
  applyFrom_parts (rem := 4000) rfl

-- Theorem 3 and its lemmas: keys are merchants.
def coffeeKey : String → String := id
def twoFiles : List (List String) := [["COFFEE", "COFFEE"], ["COFFEE", "COFFEE", "COFFEE"]]

example := dedupFile_count coffeeKey (fun _ => 0) (fun _ => 0) ["COFFEE"] "COFFEE"
example := dedupFrom_count coffeeKey (fun _ => 0) twoFiles "COFFEE"
example : countKey coffeeKey "COFFEE" (dedup coffeeKey twoFiles) = maxCount coffeeKey "COFFEE" twoFiles :=
  dedup_count coffeeKey twoFiles "COFFEE"
example := dedupFile_sublist coffeeKey (fun _ => 0) (fun _ => 0) ["COFFEE"]
example : (dedup coffeeKey twoFiles).Sublist twoFiles.flatten := dedup_sublist coffeeKey twoFiles

/-! ## Part 2: the model reproduces numbers from the tests -/

-- tests/programs/pass/split_overpaid.rhm: Sam's share is 40.00 and he
-- pays 41.51, marked `overpaid`. 40.00 is applied, the excess is 1.51,
-- and the 100.00 charge's effective amount is 60.00.
example : applyFrom 4000 [⟨4151, true⟩] = some [(4000, 151)] := by decide
example : effective 10000 [(4000, [4000])] = 6000 := by decide
-- The same payment unmarked is rejected (Tally: a run-time error).
example : applyFrom 4000 [⟨4151, false⟩] = none := by decide

-- tests/programs/pass/split_divided.rhm: Jim pays 40.00 once, divided
-- `for 15.00` (lunch.Jim, share 15.00) and `for 25.00` (dinner.Jim,
-- share 25.00); Bob pays his 25.00 whole. DELI 30.00 → effective 15.00;
-- AL FORNO 75.00 → effective 25.00; Jim's payment = its applied parts,
-- no excess (its effective amount is 0.00).
example : applyFrom 1500 [⟨1500, false⟩] = some [(1500, 0)] := by decide
example : applyFrom 2500 [⟨2500, false⟩] = some [(2500, 0)] := by decide
example : effective 3000 [(1500, [1500])] = 1500 := by decide
example : effective 7500 [(2500, [2500]), (2500, [2500])] = 2500 := by decide
example : ([(1500, 0), (2500, 0)].map (·.1)).sum = 4000
          ∧ ([(1500, 0), (2500, 0)].map (·.2)).sum = 0 := by decide

-- examples/03_operations.rhm (and 00_overview.rhm): chase_card's three
-- overlapping downloads, keyed by [date, merchant, amount] (date as the
-- day, amount in cents; the inline NOODLE BAR block is a fourth file).
-- Tally prints "Dedup chase_card: dropped 4 duplicates" and keeps both
-- identical 11/29 Blue Bottle coffees, which are in one file.
abbrev Row := Nat × String × Int
def chaseNov : List Row :=
  [(28, "TRADER JOE'S #552", 5420), (25, "AL FORNO", 10000), (22, "PAYMENT THANK YOU-MOBILE", -85000),
   (18, "VENMO *JORDAN KIM", 4500), (15, "WHOLEFDS PVD 10234", 3875), (12, "SQ *JOE'S PIZZA, INC", 2210),
   (10, "AMAZON MKTPL*XY98ZW", 2499), (8, "UBER *TRIP", 1740), (5, "BLUE BOTTLE COFFEE", 645),
   (2, "CAFÉ LUNA", 980)]
def chaseNovLate : List Row :=
  [(29, "BLUE BOTTLE COFFEE", 595), (29, "BLUE BOTTLE COFFEE", 595), (28, "TRADER JOE'S #552", 5420),
   (25, "AL FORNO", 10000), (22, "PAYMENT THANK YOU-MOBILE", -85000)]
def chaseDec : List Row :=
  [(34, "TRADER JOE'S #552", 6103), (33, "AMAZON MKTPL*XY98ZW", -2499), (31, "STARBUCKS STORE 1234", 595),
   (28, "TRADER JOE'S #552", 5420)]
def lunchBlock : List Row := [(20, "NOODLE BAR", 4500)]
def chaseFiles : List (List Row) := [chaseNov, chaseNovLate, lunchBlock, chaseDec]

example : (dedup id chaseFiles).length = 16 := by decide
example : chaseFiles.flatten.length - (dedup id chaseFiles).length = 4 := by decide
example : countKey id (29, "BLUE BOTTLE COFFEE", 595) (dedup id chaseFiles) = 2 := by decide
example : countKey id (28, "TRADER JOE'S #552", 5420) (dedup id chaseFiles) = 1 := by decide

-- tests/programs/pass/dedup_per_file.rhm (and the unit test "Max per
-- file: 2 then 3 keeps 3"): file A has two identical $5.95 coffees,
-- file B three; the card keeps three.
def coffee : Row := (20, "STARBUCKS STORE 1234", 595)
example : countKey id coffee (dedup id [[coffee, coffee], [coffee, coffee, coffee]]) = 3 := by decide
-- tests/unit/dedup-test.rhm, "A file's own repeats are kept".
example : dedup id [[coffee, coffee]] = [coffee, coffee] := by decide

end Tally.Examples
