-- A Lean 4 model of Tally's core, with proofs (no Mathlib).
--   Tally.Rules   predicates, rules, categorization; theorem 1 (at most one category)
--   Tally.Splits  splits, settles and divided payments; theorem 2 (effective-amount bounds)
--   Tally.Dedup   dedup with per-file counts; theorem 3 (kept count = max per-file count), 3b (sublist)
--   Tally.Examples  sanity checks: hypotheses satisfiable; numbers from the tests
import Tally.Rules
import Tally.Splits
import Tally.Dedup
import Tally.Examples
