# 2. LLM-as-judge scorer

Date: 2026-05-28

## Status

Accepted (v0.2).

## Context

The v0.1 scorers (ADR 0001) are deterministic: exact, contains, regex, json,
numeric. They gate format and string-matchable correctness at zero API cost,
which is the right default for CI. But the outputs that agent systems actually
produce - a summary, an explanation, a tool-using dialogue - are open-ended and
cannot be graded by string match. To gate *quality* you need a model in the
loop: an LLM-as-judge that reads the case and returns a verdict.

Two constraints shape the design:

1. saiten has zero runtime dependencies and grades outputs without producing
   them (ADR 0001). It must not grow an embedded LLM client, and it must not
   take a dependency on any particular one (gakudan, an HTTP client, a vendor
   SDK).
2. CI must stay deterministic and offline. A judge scorer that always needs a
   live model would make the test suite non-deterministic and costly - the
   opposite of what saiten is for.

## Decision

Add a `saiten_judge` behaviour, a deterministic `saiten_judge_stub`, and a
`saiten_scorer_judge` scorer that drives a judge. No LLM client ships in saiten;
the dependency-bearing adapter is the caller's, and is documented, not shipped.

### `saiten_judge` behaviour

```erlang
-callback judge(request(), Opts :: map()) -> {ok, verdict()} | {error, term()}.

%% request() :: #{input => term(), output => term(), expected => term(), criteria => binary()}
%% verdict()  :: #{score := number(), passed => boolean(), reason => binary()}
```

A judge receives the case fields plus the scorer's `criteria` (the rubric) and
returns a verdict: a `score` in `0.0..1.0`, an optional explicit `passed`, and
an optional `reason`. Prompt construction, the model call, and response parsing
all live in the judge implementation, where the model-specific knowledge
belongs. The behaviour is the seam; `Opts` (from the `{Mod, Opts}` reference)
carries model, credentials, and the like.

### `saiten_scorer_judge`

A `saiten_scorer`. Opts:

- `judge` - a `saiten_judge` reference (required).
- `criteria` - the rubric passed to the judge (default `~""`).
- `pass_threshold` - score at or above which the case passes, used only when the
  verdict omits an explicit `passed` (default `0.5`).

It builds the request from the scored case, calls the judge, and maps the
verdict to a `t:saiten:score/0`. A judge that returns `{error, Reason}` (or
crashes - caught by the runner) yields a failed score carrying the reason, so a
flaky judge fails one case, never the run.

### `saiten_judge_stub`

Returns a configured verdict (`opts.verdict`, default a perfect pass) or a
configured `{error, _}` (`opts.error`). This keeps the judge scorer testable and
CI deterministic without a live model.

### The gakudan_llm adapter is documented, not shipped

A real judge wraps an LLM client. The canonical one wraps a `gakudan_llm`
backend: build a `request()` rubric prompt, call `complete/2`, read the text
block, parse a JSON verdict. That adapter needs `gakudan` as a dependency, so it
lives in the *caller's* application as a ~20-line module, shown in the
getting-started guide. Shipping it in saiten core would break the zero-dep
guarantee for every user, including those who never judge with gakudan. Same
"earned demand" principle gakudan applies to its own backends: the seam ships,
the dependency-bearing implementation does not.

## Consequences

**Positive.**

- saiten can now gate open-ended quality, not just format - the capability the
  deterministic scorers structurally cannot provide.
- Zero runtime deps preserved; CI stays deterministic and offline via the stub.
- The judge seam is client-agnostic: gakudan, a raw `httpc` call, or a vendor
  SDK all satisfy it equally.

**Negative.**

- Live judging is non-deterministic and costs API calls; that is inherent to
  LLM-as-judge and is why the deterministic scorers remain the CI default and
  the stub backs the tests.
- Verdict quality depends on the judge prompt, which lives outside saiten. We
  provide a reference prompt in the adapter snippet but do not own it.
- Self-consistency, pairwise comparison, and rubric libraries are out of scope
  here; they can build on this behaviour in a later ADR.
