/-
Splits, settles and divided payments (`tally/split.rhm`), and theorem 2:
a split charge's effective amount stays between 0 and the charge.

Model:
- Amounts are magnitudes in cents (`Nat`): a share, a charge, and each part
  of a reimbursement (reimbursements are compared by absolute value).
- A *part* is one settle's claim on a payment: its `for` amount, or the
  whole payment when the settle has no `for`. A payment divided with `for`
  contributes one part to each share it covers.
- `applyFrom` applies a share's parts in order (Tally orders them by date,
  then load order; the model takes the list as already ordered), each
  capped at what remains of the share. An unmarked part larger than what
  remains is rejected (`none`, a run-time error in Tally); a part marked
  `overpaid` applies what remains and the rest is its excess.
- Not modeled (checked at run time): matching settles to transactions,
  "a payment settles a share at most once", and "a payment's parts add up
  to it" (taken as the hypothesis `hsum` in `payment_balance`).
-/
namespace Tally

structure Part where
  paid     : Nat
  overpaid : Bool

/-- A share's parts in order, starting from what remains of the share:
(applied, excess) per part, or `none` if an unmarked part pays more than
remains. -/
def applyFrom : Nat → List Part → Option (List (Nat × Nat))
  | _,   []      => some []
  | rem, p :: ps =>
    if p.paid ≤ rem then (applyFrom (rem - p.paid) ps).map ((p.paid, 0) :: ·)
    else if p.overpaid then (applyFrom 0 ps).map ((rem, p.paid - rem) :: ·)
    else none

/-- A charge's effective amount, from its shares: (share amount, the
applied amount of each part on it). -/
def effective (charge : Nat) (shares : List (Nat × List Nat)) : Int :=
  (charge : Int) - ((shares.map (fun sh => sh.2.sum)).sum : Nat)

/-- What is applied to the shares is at most the shares. -/
theorem applied_le_shares (shares : List (Nat × List Nat))
    (hshare : ∀ sh ∈ shares, sh.2.sum ≤ sh.1) :
    (shares.map (fun sh => sh.2.sum)).sum ≤ (shares.map (·.1)).sum := by
  induction shares with
  | nil => simp
  | cons sh rest ih =>
    have h1 := hshare sh (by simp)
    have h2 := ih (fun s hs => hshare s (by simp [hs]))
    simp only [List.map_cons, List.sum_cons]
    omega

/-- Theorem 2: if the parts applied to each share add up to at most the
share, and the shares to at most the charge, then 0 ≤ effective ≤ charge. -/
theorem effective_bounds (charge : Nat) (shares : List (Nat × List Nat))
    (hshare : ∀ sh ∈ shares, sh.2.sum ≤ sh.1)
    (htotal : (shares.map (·.1)).sum ≤ charge) :
    0 ≤ effective charge shares ∧ effective charge shares ≤ charge := by
  have := applied_le_shares shares hshare
  unfold effective
  omega

/-- (a) Capping: what a share's parts apply never exceeds the share. -/
theorem applyFrom_applied_le {share : Nat} {parts : List Part} {r : List (Nat × Nat)}
    (h : applyFrom share parts = some r) : (r.map (·.1)).sum ≤ share := by
  induction parts generalizing share r with
  | nil =>
    simp [applyFrom] at h
    subst h
    simp
  | cons p ps ih =>
    unfold applyFrom at h
    split at h
    · obtain ⟨r', hr', rfl⟩ := Option.map_eq_some_iff.mp h
      have := ih hr'
      simp only [List.map_cons, List.sum_cons]
      omega
    · split at h
      · obtain ⟨r', hr', rfl⟩ := Option.map_eq_some_iff.mp h
        have := ih hr'
        simp only [List.map_cons, List.sum_cons]
        omega
      · simp at h

/-- `Forall₂ R as bs`: the lists have the same length and `R` holds pairwise.
(Core Lean has no `List.Forall₂`; that one is in Mathlib.) -/
inductive Forall₂ {α β : Type} (R : α → β → Prop) : List α → List β → Prop
  | nil  : Forall₂ R [] []
  | cons {a : α} {b : β} {as : List α} {bs : List β} :
      R a b → Forall₂ R as bs → Forall₂ R (a :: as) (b :: bs)

/-- The applied amounts of a charge's shares, from `applyFrom`'s results. -/
def appliedOf (shares : List (Nat × List Part)) (rs : List (List (Nat × Nat))) :
    List (Nat × List Nat) :=
  (shares.zip rs).map (fun p => (p.1.1, p.2.map (·.1)))

theorem appliedOf_le (shares : List (Nat × List Part)) (rs : List (List (Nat × Nat)))
    (happly : Forall₂ (fun sh r => applyFrom sh.1 sh.2 = some r) shares rs) :
    ((appliedOf shares rs).map (fun sh => sh.2.sum)).sum ≤ (shares.map (·.1)).sum := by
  induction happly with
  | nil => simp [appliedOf]
  | cons hhead _ ih =>
    have := applyFrom_applied_le hhead
    simp only [appliedOf, List.zip_cons_cons, List.map_cons, List.sum_cons] at ih ⊢
    omega

/-- (d) Theorem 2 with the applied amounts computed by `applyFrom`: the
bounds hold with no assumption on applied amounts. -/
theorem effective_bounds_of_apply (charge : Nat) (shares : List (Nat × List Part))
    (rs : List (List (Nat × Nat)))
    (happly : Forall₂ (fun sh r => applyFrom sh.1 sh.2 = some r) shares rs)
    (htotal : (shares.map (·.1)).sum ≤ charge) :
    0 ≤ effective charge (appliedOf shares rs) ∧ effective charge (appliedOf shares rs) ≤ charge := by
  have := appliedOf_le shares rs happly
  unfold effective
  omega

/-- (e) The overpayment guarantee: a charge's effective amount never goes
below the charge minus its shares (an overpayment's excess never reduces
it further). -/
theorem effective_floor (charge : Nat) (shares : List (Nat × List Part))
    (rs : List (List (Nat × Nat)))
    (happly : Forall₂ (fun sh r => applyFrom sh.1 sh.2 = some r) shares rs) :
    effective charge (appliedOf shares rs) ≥ (charge : Int) - ((shares.map (·.1)).sum : Nat) := by
  have := appliedOf_le shares rs happly
  unfold effective
  omega

theorem sum_map_add (r : List (Nat × Nat)) :
    (r.map (fun x => x.1 + x.2)).sum = (r.map (·.1)).sum + (r.map (·.2)).sum := by
  induction r with
  | nil => simp
  | cons x xs ih =>
    simp only [List.map_cons, List.sum_cons, ih]
    omega

/-- (c) The payment side: when a payment's parts add up to it, the payment
is its total applied amount plus its total excess (so its effective
amount, minus the total excess, satisfies raw = -applied + effective), and
what it applies is at most the payment. -/
theorem payment_balance (amount : Nat) (parts : List Nat) (r : List (Nat × Nat))
    (hsum : parts.sum = amount) (hpart : r.map (fun x => x.1 + x.2) = parts) :
    (r.map (·.1)).sum + (r.map (·.2)).sum = amount ∧ (r.map (·.1)).sum ≤ amount := by
  have := sum_map_add r
  rw [hpart, hsum] at this
  omega

/-- (b) Each part is its applied amount plus its excess, and only a part
marked `overpaid` has an excess. -/
theorem applyFrom_parts {rem : Nat} {parts : List Part} {r : List (Nat × Nat)}
    (h : applyFrom rem parts = some r) :
    r.map (fun x => x.1 + x.2) = parts.map (·.paid) ∧
    ∀ x ∈ r.zip parts, x.1.2 > 0 → x.2.overpaid = true := by
  induction parts generalizing rem r with
  | nil =>
    simp [applyFrom] at h
    subst h
    simp
  | cons p ps ih =>
    unfold applyFrom at h
    split at h
    · obtain ⟨r', hr', rfl⟩ := Option.map_eq_some_iff.mp h
      obtain ⟨h1, h2⟩ := ih hr'
      refine ⟨by simp [h1], ?_⟩
      intro x hx hpos
      simp only [List.zip_cons_cons, List.mem_cons] at hx
      rcases hx with rfl | hx
      · simp at hpos
      · exact h2 x hx hpos
    · rename_i hgt
      split at h
      · rename_i hmark
        obtain ⟨r', hr', rfl⟩ := Option.map_eq_some_iff.mp h
        obtain ⟨h1, h2⟩ := ih hr'
        refine ⟨by simp [h1]; omega, ?_⟩
        intro x hx hpos
        simp only [List.zip_cons_cons, List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact hmark
        · exact h2 x hx hpos
      · simp at h

end Tally
