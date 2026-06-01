# 3. Self-consistency for the judge path

Date: 2026-06-01

## Status

Accepted (v0.3).

## Context

The LLM-as-judge scorer (ADR 0002) calls a model once per case. A single judge
sample is noisy: the same case judged twice can disagree, so a judge-based CI
gate flickers between pass and fail on identical inputs. That defeats the point
of a gate. The standard remedy is self-consistency - sample the judge several
times and reduce the samples to one representative score - but the reduction
must stay pure and dependency-free, and the existing single-sample behaviour
must remain the default so nothing changes for callers who do not opt in.

## Decision

Add multi-sample (epoch) scoring to `saiten_scorer_judge`, plus a pure
`saiten_reduce` module that collapses a list of per-epoch scores.

### `saiten_reduce`

```erlang
-type reducer() :: mean | median | majority | fun(([number()]) -> number()).
-spec reduce(reducer(), [number()]) -> number().
```

`mean` and `median` are the obvious statistics; `majority` returns the most
frequent value and breaks ties towards the larger value, which is the right
choice for the `0.0`/`1.0` scores a binary judge emits. A custom fun is allowed
for callers who want a trimmed mean or a quantile. The module is pure, total on
a non-empty list, and returns `0.0` for the empty list.

### `saiten_scorer_judge` opts

- `epochs => pos_integer()` - run the judge this many times (default `1`).
- `reducer => saiten_reduce:reducer()` - how to collapse the scores (default
  `mean`); only consulted when `epochs > 1`.

With `epochs > 1` the scorer runs the judge N times, drops `{error, _}` samples,
reduces the surviving scores, and decides `passed` from the reduced score
against `pass_threshold`. The per-epoch explicit `passed` is intentionally
ignored in this mode: with multiple samples the reduced score is the single
consistent signal, and mixing it with majority-of-booleans would be ambiguous.
If every epoch errors, the scorer fails the case with
`{judge_error, {all_failed, Reasons}}` - the same failure-isolation contract as
the single-sample path. The `detail` records `epochs`, `n_ok`, `n_error`, the
reducer name, and the raw scores for debugging.

`epochs => 1` (the default) is byte-for-byte the old single-sample behaviour,
including honouring an explicit `passed` in the verdict.

## Consequences

**Positive.**

- A judge-based gate can be made stable by trading API calls for variance
  reduction, with the cost/stability dial (`epochs`) in the caller's hands.
- The reducer is pure and reusable; zero runtime deps preserved; CI stays
  offline via the stub.
- No contract change for existing callers - opt-in only.

**Negative.**

- N epochs cost N judge calls per case; self-consistency is a deliberate
  cost/stability trade, not a free win.
- The epochs run sequentially inside one scorer call, under the runner's
  existing per-case parallelism. Parallelising the epochs themselves is deferred
  until measurement shows it matters.
