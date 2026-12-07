/-
Tally's predicates, rules and categorization, and theorem 1: if no two
rules overlap, every transaction matches at most one rule (so it gets at
most one category, Transfer counting as a category).

Model, compared with the implementation (`tally/pred.rhm`, `tally/run.rhm`):
- Amounts and dates are integers (cents, day numbers); accounts are indices.
- Text fields are character lists. The implementation compares uppercase
  keys; uppercasing is not modeled (the theorem does not depend on how
  atoms are evaluated).
- A transaction without an id matches no `id` atom, as in Tally.
- `NoOverlap` is the semantic property. That Tally's Z3 check establishes
  it (the SMT-LIB encoding matches `eval`, and Z3 is sound) is not proved
  here.
-/
namespace Tally

inductive Kind | credit | checking | savings
  deriving DecidableEq

structure Txn where
  date     : Int
  merchant : List Char
  memo     : List Char
  id       : Option (List Char)
  amount   : Int
  account  : Nat

inductive Cmp | eq | lt | le | gt | ge
inductive SField | merchant | memo | id

inductive Pred
  | strEq       (f : SField) (s : List Char)
  | contains    (f : SField) (s : List Char)
  | startsWith  (f : SField) (s : List Char)
  | amount      (op : Cmp) (n : Int)
  | date        (op : Cmp) (d : Int)
  | accountIs   (a : Nat)
  | accountKind (k : Kind)
  | and (p q : Pred)
  | or  (p q : Pred)
  | not (p : Pred)

def Cmp.eval : Cmp → Int → Int → Bool
  | .eq, a, b => decide (a = b)
  | .lt, a, b => decide (a < b)
  | .le, a, b => decide (a ≤ b)
  | .gt, a, b => decide (a > b)
  | .ge, a, b => decide (a ≥ b)

def SField.get (t : Txn) : SField → Option (List Char)
  | .merchant => some t.merchant
  | .memo     => some t.memo
  | .id       => t.id

/-- `needle` occurs somewhere in `hay`. -/
def isInfix (needle : List Char) : List Char → Bool
  | []      => needle.isPrefixOf []
  | c :: cs => needle.isPrefixOf (c :: cs) || isInfix needle cs

/-- A text atom: false when the field is absent (a transaction without an id). -/
def textAtom (test : List Char → Bool) : Option (List Char) → Bool
  | some v => test v
  | none   => false

def eval (kindOf : Nat → Kind) : Pred → Txn → Bool
  | .strEq f s,      t => textAtom (fun v => v == s) (f.get t)
  | .contains f s,   t => textAtom (isInfix s) (f.get t)
  | .startsWith f s, t => textAtom (s.isPrefixOf ·) (f.get t)
  | .amount op n,    t => op.eval t.amount n
  | .date op d,      t => op.eval t.date d
  | .accountIs a,    t => decide (t.account = a)
  | .accountKind k,  t => decide (kindOf t.account = k)
  | .and p q,        t => eval kindOf p t && eval kindOf q t
  | .or p q,         t => eval kindOf p t || eval kindOf q t
  | .not p,          t => !eval kindOf p t

inductive Target | category (name : String) | transfer

structure Rule where
  pred   : Pred
  target : Target

/-- The rules a transaction matches. -/
def matching (kindOf : Nat → Kind) (rules : List Rule) (t : Txn) : List Rule :=
  rules.filter (fun r => eval kindOf r.pred t)

/-- The category a transaction gets (the first matching rule's target). -/
def categorize (kindOf : Nat → Kind) (rules : List Rule) (t : Txn) : Option Target :=
  (rules.find? (fun r => eval kindOf r.pred t)).map (·.target)

/-- No overlap: rules at two different positions never both match a transaction. -/
def NoOverlap (kindOf : Nat → Kind) (rules : List Rule) : Prop :=
  ∀ i j (hi : i < rules.length) (hj : j < rules.length), i ≠ j →
    ∀ t, ¬ (eval kindOf rules[i].pred t = true ∧ eval kindOf rules[j].pred t = true)

theorem NoOverlap.tail {kindOf : Nat → Kind} {r : Rule} {rs : List Rule}
    (h : NoOverlap kindOf (r :: rs)) : NoOverlap kindOf rs := by
  intro i j hi hj hij t
  have := h (i + 1) (j + 1) (by simp; omega) (by simp; omega) (by omega) t
  simpa using this

/-- If the first rule matches, no later rule does. -/
theorem NoOverlap.head_excludes {kindOf : Nat → Kind} {r : Rule} {rs : List Rule}
    (h : NoOverlap kindOf (r :: rs)) {t : Txn} (hr : eval kindOf r.pred t = true) :
    ∀ r' ∈ rs, eval kindOf r'.pred t = false := by
  intro r' hmem
  obtain ⟨k, hk, rfl⟩ := List.getElem_of_mem hmem
  have := h 0 (k + 1) (by simp) (by simp; omega) (by omega) t
  simp only [List.getElem_cons_zero, List.getElem_cons_succ] at this
  cases hq : eval kindOf rs[k].pred t
  · rfl
  · exact absurd ⟨hr, hq⟩ this

/-- Theorem 1: with no overlapping rules, a transaction matches at most one rule. -/
theorem at_most_one {kindOf : Nat → Kind} {rules : List Rule}
    (h : NoOverlap kindOf rules) (t : Txn) :
    (matching kindOf rules t).length ≤ 1 := by
  induction rules with
  | nil => simp [matching]
  | cons r rs ih =>
    unfold matching
    by_cases hr : eval kindOf r.pred t = true
    · have hnil : rs.filter (fun r => eval kindOf r.pred t) = [] := by
        rw [List.filter_eq_nil_iff]
        intro r' hmem
        simp [h.head_excludes hr r' hmem]
      simp [hr, hnil]
    · have := ih h.tail
      simp only [matching] at this
      simp [hr, this]

/-- Corollary: with no overlapping rules, the category does not depend on
the order the rules are written in. -/
theorem order_irrelevant {kindOf : Nat → Kind} {rules rules' : List Rule}
    (h : NoOverlap kindOf rules) (hp : rules.Perm rules') (t : Txn) :
    categorize kindOf rules t = categorize kindOf rules' t := by
  have hm : (matching kindOf rules t).Perm (matching kindOf rules' t) := hp.filter _
  have h1 := at_most_one h t
  have find_eq : ∀ l : List Rule,
      l.find? (fun r => eval kindOf r.pred t) = (matching kindOf l t).head? := by
    intro l
    simp [matching, List.head?_filter]
  unfold categorize
  rw [find_eq, find_eq]
  -- A list of length at most 1 is determined by its permutations.
  match hl : matching kindOf rules t, hm with
  | [], hm' => rw [← hm'.nil_eq]
  | [a], hm' => rw [List.perm_singleton.mp hm'.symm]
  | _ :: _ :: _, _ => rw [hl] at h1; simp at h1

end Tally
