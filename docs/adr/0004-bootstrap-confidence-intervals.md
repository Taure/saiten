# 4. Bootstrap confidence intervals in the summary

Date: 2026-06-01

## Status

Accepted (v0.3).

## Context

`saiten:compare/3` flags a regression when `pass_rate` or `mean_score` dropped
versus a baseline by more than a fixed `tolerance`. On small datasets - the
common case for an eval suite - both metrics are noisy: a few cases flipping
moves `pass_rate` by a tenth with no real change in the system under test.
Picking a single `tolerance` that absorbs that noise without also hiding real
regressions is guesswork, and a judge-based suite (ADR 0003) is noisier still.

The honest way to separate noise from signal is to quantify the sampling
uncertainty of the metric. A bootstrap confidence interval does this without
distributional assumptions, which suits the small, non-normal samples here. It
must stay pure and dependency-free, and reproducible so the scorecard and the
gate do not change between runs on identical data.

## Decision

Add a pure `saiten_stats` module computing a deterministic bootstrap CI of the
mean, carry the intervals in the summary, and make `compare/3` use them.

### `saiten_stats`

```erlang
-type ci() :: {Lo :: float(), Hi :: float()}.
-spec bootstrap_ci([number()], opts()) -> ci().
```

Percentile bootstrap of the mean: resample the values with replacement
`resamples` times (default `1000`), take the mean of each resample, and return
the `confidence` percentiles (default `0.95`). The resampling uses a fixed-seed
`rand` state (default seed configurable via `opts`), so the interval is
reproducible. Empty sample -> `{0.0, 0.0}`; singleton -> `{X, X}`.

### Summary shape

The summary gains two optional keys:

- `pass_rate_ci :: ci()` - bootstrap CI over the per-case pass indicators (1/0).
- `mean_score_ci :: ci()` - bootstrap CI over the per-case mean scores.

They are emitted on every scorecard this version produces. They are typed as
optional so a baseline read from an older JSON file (without them) is still a
valid `summary()`.

### `compare/3` semantics

When the *baseline* summary carries the interval for a metric, that metric
regresses only when the current point estimate falls below the baseline
interval's *lower* bound, minus `tolerance`. Movement inside the baseline
interval is treated as noise and is not flagged. When the baseline has no
interval (an older JSON baseline), `compare/3` falls back to the previous point
comparison (drop greater than `tolerance`). The return shape is unchanged.

### JSON round-trip

`saiten_sink_json` encodes each CI tuple as a two-element JSON array and decodes
it back, so a JSON baseline keeps interval-aware comparison. Older baseline
files without the keys decode to a summary without intervals and trigger the
fallback path.

## Consequences

**Positive.**

- `compare/3` stops flagging ordinary run-to-run noise as a regression while
  still catching drops outside the baseline's uncertainty band.
- The statistic is pure, deterministic, and dependency-free; the scorecard stays
  reproducible.
- Backward compatible: old JSON baselines still compare, via the documented
  fallback.

**Negative.**

- The CI is only as meaningful as the sample is large; on a two-case suite the
  interval is wide and the gate is permissive. That is honest, not a bug, but
  callers wanting a strict small-suite gate should keep using `tolerance` and a
  high `min_pass_rate` threshold.
- The bootstrap adds `resamples` mean computations per run; negligible for
  realistic suite sizes, and bounded by the fixed default.
