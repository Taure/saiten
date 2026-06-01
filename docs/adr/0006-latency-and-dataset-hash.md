# 6. Per-case latency, dataset hash, and assert_no_regression/1

Date: 2026-06-01

## Status

Accepted (v0.3).

## Context

Three gaps in the scorecard and the gate:

1. The scorecard reports the suite's total `duration_ms` but nothing per case, so
   a slow case is invisible. The JUnit sink (the CI-native report) wants per-case
   timing, and latency is itself something a gate may want to watch.
2. `compare/3` compares two scorecards with no check that they graded the *same*
   dataset. Comparing a current run against a baseline built from a different
   dataset is meaningless, and silently so - it can hide or invent regressions.
3. `assert_passed/1` gates a single run, but there is no matching one-liner to
   gate `compare/3`. Callers had to hand-write the case expression. This was a
   prior open finding.

## Decision

### Per-case latency

The runner times each case (target plus all scorers) and records
`duration_ms => float()` on the case scorecard. It is the per-case wall-clock in
milliseconds. The JUnit sink emits it as the `<testcase time>`.

### Dataset hash

The runner computes `dataset_hash => binary()` on the scorecard from the content
of the cases (`id`, `input`, `expected`, `output`, `metadata`) via
`erlang:phash2/2`, rendered as an uppercase hex binary. phash2 keeps the library
on `kernel`+`stdlib` (no `crypto` dependency); the hash is an integrity tag for
apples-to-apples comparison, not a security digest, so a fast non-cryptographic
hash is the right tool. The hash is stable across runs of the same dataset and
changes when any graded case content changes.

`compare/3` now returns `{mismatch, #{baseline, current}}` when both scorecards
carry a `dataset_hash` and the hashes differ; it issues no regression verdict in
that case. When either side lacks the hash (an older baseline), it compares as
before. `saiten_sink_json` round-trips the hash so a JSON baseline keeps the
check.

### `assert_no_regression/1`

```erlang
-spec assert_no_regression(ok | {regressed, map()} | {mismatch, map()}) ->
    ok | no_return().
```

Takes the result of `compare/3`. `ok` returns `ok`; `{regressed, _}` crashes with
`{saiten_regressed, _}`; `{mismatch, _}` crashes with
`{saiten_dataset_mismatch, _}`. Mirrors `assert_passed/1` for use directly in an
EUnit or CT test.

## Consequences

**Positive.**

- Per-case latency is visible in the scorecard and the JUnit report; a latency
  gate can build on it later.
- `compare/3` refuses to compare across datasets, removing a silent source of
  bogus regression verdicts; the `dataset_hash` documents which dataset a
  baseline was built from.
- `assert_no_regression/1` closes the symmetry gap with `assert_passed/1`.

**Negative.**

- The scorecard shape grows two keys (`duration_ms` per case, `dataset_hash` on
  the card). Both are additive; existing consumers that ignore unknown keys are
  unaffected, and the JSON baseline decode tolerates their absence.
- phash2 is not collision-proof; for an integrity tag the residual collision
  probability over realistic dataset sizes is negligible, and a false "match"
  only relaxes the check to the prior behaviour.
