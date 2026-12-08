/-
Dedup with per-file counts (`tally/dedup.rhm`), and theorem 3: for each
key, dedup keeps exactly as many rows as the one file with the most rows
with that key. Theorem 3b: dedup only drops rows, and keeps load order.

Model, compared with the implementation:
- Rows and keys are generic; `key` stands for Tally's dedup key (the
  account plus the key fields, text fields uppercased). One key function
  covers every account, since the account is part of the key. Rows of an
  account without a `dedup` (always kept) are not modeled.
- Files are in load order; a `load` and a `transactions` block are each
  one file.
- The dropped-count summary line is not modeled.
-/
namespace Tally

variable {α κ : Type} [DecidableEq κ] (key : α → κ)

/-- How many rows in a list have key `k`. -/
def countKey (k : κ) (rows : List α) : Nat := rows.countP (fun r => key r = k)

/-- One file. `supplied k` is the most rows with key `k` that any earlier
file had; `seen k` counts this file's rows with key `k` so far. A row is
kept only if its position among its key's rows in this file is beyond what
earlier files supplied. -/
def dedupFile (supplied : κ → Nat) : (seen : κ → Nat) → List α → List α
  | _,    []      => []
  | seen, r :: rs =>
    let n := seen (key r) + 1
    let seen' := fun k => if k = key r then n else seen k
    if n > supplied (key r) then r :: dedupFile supplied seen' rs
    else dedupFile supplied seen' rs

/-- Files in load order; after each file, `supplied` becomes the max with
that file's counts. -/
def dedupFrom (supplied : κ → Nat) : List (List α) → List α
  | []      => []
  | f :: fs => dedupFile key supplied (fun _ => 0) f
                 ++ dedupFrom (fun k => max (supplied k) (countKey key k f)) fs

def dedup (files : List (List α)) : List α := dedupFrom key (fun _ => 0) files

/-- The largest number of rows with key `k` in any one file. -/
def maxCount (k : κ) (files : List (List α)) : Nat :=
  (files.map (countKey key k)).foldr max 0

/-- One file keeps, for key `k`, the rows beyond what earlier files supplied. -/
theorem dedupFile_count (supplied seen : κ → Nat) (f : List α) (k : κ) :
    countKey key k (dedupFile key supplied seen f)
      = (seen k + countKey key k f) - max (supplied k) (seen k) := by
  induction f generalizing seen with
  | nil => simp [dedupFile, countKey]; omega
  | cons r rs ih =>
    have ih' := ih (fun k' => if k' = key r then seen (key r) + 1 else seen k')
    simp only [dedupFile]
    by_cases hk : key r = k
    · subst hk
      simp only [ite_true] at ih'
      split
      · simp only [countKey, List.countP_cons, decide_true, ite_true] at ih' ⊢
        omega
      · simp only [countKey, List.countP_cons, decide_true, ite_true] at ih' ⊢
        omega
    · have hk' : (k = key r) = False := propext ⟨fun h => hk h.symm, False.elim⟩
      simp only [hk', ite_false] at ih'
      split
      · simp only [countKey, List.countP_cons, hk, decide_false] at ih' ⊢
        simpa using ih'
      · simp only [countKey, List.countP_cons, hk, decide_false] at ih' ⊢
        simpa using ih'

/-- After earlier files supplied `supplied k`, the remaining files add what
their largest count exceeds it by. -/
theorem dedupFrom_count (supplied : κ → Nat) (fs : List (List α)) (k : κ) :
    countKey key k (dedupFrom key supplied fs) = max (supplied k) (maxCount key k fs) - supplied k := by
  induction fs generalizing supplied with
  | nil => simp [dedupFrom, countKey, maxCount]
  | cons f fs ih =>
    have h1 := dedupFile_count key supplied (fun _ => 0) f k
    have h2 := ih (fun k => max (supplied k) (countKey key k f))
    simp only [dedupFrom, countKey, List.countP_append] at h1 h2 ⊢
    simp only [maxCount, List.map_cons, List.foldr_cons] at h2 ⊢
    simp only [countKey] at h2 ⊢
    omega

/-- Theorem 3: for each key, dedup keeps exactly the largest per-file count. -/
theorem dedup_count (files : List (List α)) (k : κ) :
    countKey key k (dedup key files) = maxCount key k files := by
  have := dedupFrom_count key (fun _ => 0) files k
  simpa [dedup] using this

theorem dedupFile_sublist (supplied seen : κ → Nat) (f : List α) :
    (dedupFile key supplied seen f).Sublist f := by
  induction f generalizing seen with
  | nil => simp [dedupFile]
  | cons r rs ih =>
    simp only [dedupFile]
    split
    · exact (ih _).cons_cons r
    · exact (ih _).cons r

/-- Theorem 3b: dedup only drops rows, and keeps the rest in load order. -/
theorem dedup_sublist (files : List (List α)) : (dedup key files).Sublist files.flatten := by
  unfold dedup
  generalize (fun _ => 0 : κ → Nat) = supplied
  induction files generalizing supplied with
  | nil => simp [dedupFrom]
  | cons f fs ih =>
    simp only [dedupFrom, List.flatten_cons]
    exact (dedupFile_sublist key _ _ f).append (ih _)

end Tally
