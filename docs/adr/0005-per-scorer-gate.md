# 5. Per-scorer thresholds and scorer weighting in the gate

Date: 2026-06-01

## Status

Accepted (v0.3).

## Context

The gate had one rule: a case passes only when *every* scorer passes, and the
suite passes when `pass_rate`/`mean_score` clear the global threshold. That is
too blunt for real suites that mix scorers of different authority. A typical
suite wants "the regex (format) scorer must always pass, the judge (quality)
scorer should average at least 0.7, and the exact-match scorer is advisory - I
want to see it but it must not fail CI." The all-must-pass rule cannot express
this: an advisory scorer that fails drags the whole case to failed, and there is
no way to target a single scorer's pass rate or mean. The runner already
computes `by_scorer` stats, so the data to gate per scorer is present - only the
gate semantics were missing.

## Decision

Extend the `threshold()` with per-scorer thresholds and scorer weights.

### `threshold()` additions

```erlang
-type threshold() :: #{
    min_pass_rate => float(),
    min_mean_score => float(),
    by_scorer => #{module() => scorer_threshold()},
    weights => #{module() => number()}
}.

-type scorer_threshold() :: #{
    min_pass_rate => float(),
    min_mean_score => float(),
    advisory => boolean()
}.
```

### Advisory scorers

A scorer marked `advisory => true` is excluded from the case-pass decision: a
case passes when every *non-advisory* scorer passes. An advisory scorer's score
still appears in `by_scorer` and in the case `scores`, so it informs without
gating. This replaces the blunt all-must-pass rule for any scorer the caller
declares advisory; with no `by_scorer` config the behaviour is the previous
all-must-pass.

### Per-scorer thresholds

For each entry in `by_scorer`, the gate checks that scorer's `by_scorer` summary
stats against its `min_pass_rate` (default `0.0`) and `min_mean_score` (default
none). An advisory entry skips this check. A scorer named in `by_scorer` but not
present in the run is treated as satisfied. The per-scorer checks are ANDed with
the global `min_pass_rate`/`min_mean_score` gate.

### Scorer weights

`weights` assigns a relative weight per scorer (default `1.0` for any scorer not
listed). The per-case mean used for `mean_score` (and its CI) becomes the
weighted mean of that case's scorer scores. This lets `min_mean_score` and the
no-regression comparison emphasise the scorers that matter without changing
pass/fail. With no `weights` the mean is unweighted, as before.

## Consequences

**Positive.**

- The gate can target individual scorers - "format must pass, quality >= 0.7,
  exact advisory" - instead of one all-or-nothing rule.
- Weights let a composite `mean_score` reflect scorer importance, improving both
  the threshold gate and the no-regression comparison.
- Backward compatible: an empty `by_scorer`/`weights` reproduces the prior
  semantics exactly.

**Negative.**

- The threshold map is richer and so is the gate logic; the per-scorer config is
  keyed by module, so a `{Mod, Opts}` scorer used twice with different opts
  shares one gate entry (the existing `by_scorer` aggregation already collapses
  by module).
- Weighting changes `mean_score` semantics when enabled, so a baseline written
  with one weight set is not directly comparable to a run with another - the
  weights belong with the suite definition, not per run.
