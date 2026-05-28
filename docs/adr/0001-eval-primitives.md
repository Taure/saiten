# 1. Eval primitives

Date: 2026-05-28

## Status

Accepted (v0.1).

## Context

Agent and LLM systems are non-deterministic. To ship them into regulated code
paths, into CI, and into teams that need a shared bar for quality, you need a
way to assert "this system still produces good answers" against a dataset, and
to fail a build when it regresses.

The BEAM has the runtime (gakudan) and its observability, but no general eval
layer. gakudan's own `gakudan_eval` asserts *collaboration shape* (did the
planner hand off to the coder, turn and token bounds) for a single gakudan run
against a stubbed LLM. That is a unit-test of orchestration, not a measure of
output quality, and it cannot grade anything that is not a gakudan run.

What teams actually need, and what no BEAM library provides, is **output
scoring**: run a dataset of cases through a system under test, score each output,
summarise, and gate. It must be runtime-agnostic, because the same governance
bar has to apply to a gakudan run, a raw provider call, and a Claude Code
transcript alike.

Python has promptfoo, Braintrust, Ragas, and DeepEval. They are single-process
and bottlenecked on large suites, and most assume their own runner. The BEAM's
opening is parallel, crash-isolated case execution and zero-cost deterministic
gating.

## Decision

saiten ships three behaviours and a parallel runner. Nothing is tied to gakudan;
the only runtime deps are `kernel` and `stdlib` (JSON via the OTP `json`
module).

### Case and suite shape

A **case** is the unit being scored:

```erlang
#{
    id       => term(),    %% optional; defaults to the 1-based index
    input    => term(),    %% what the system was asked
    expected => term(),    %% the reference answer (optional)
    output   => term(),    %% the produced answer (filled by target, or given)
    metadata => map()      %% opaque, carried through to the scorecard
}
```

A **suite** wires the run together:

```erlang
#{
    name        => term(),
    dataset     := dataset_ref() | [case()],
    target      => fun((case()) -> output()),   %% optional
    scorers     := [scorer_ref()],
    threshold   => #{min_pass_rate => float(), min_mean_score => float()},
    concurrency => pos_integer()                 %% default: schedulers_online
}
```

`target` is the system under test. When present the runner calls it per case to
produce `output`; when absent each case must already carry `output` (scoring a
recorded dataset). saiten never embeds an LLM client - producing output is the
caller's job. This is the seam that keeps saiten runtime-agnostic.

`dataset_ref()` and `scorer_ref()` follow the gakudan convention:
`module() | {module(), map()}`, where the map is the per-call `Opts`.

### Behaviours

```erlang
%% saiten_scorer
-callback score(case(), Opts :: map()) -> result().
%% result() :: #{score := number(), passed := boolean(), detail => term()}

%% saiten_dataset
-callback load(Opts :: map()) -> {ok, [case()]} | {error, term()}.

%% saiten_sink
-callback write(scorecard(), Opts :: map()) -> ok | {error, term()}.
```

A scorer returns a `score` in `0.0..1.0` and a `passed` boolean; deterministic
scorers set `score` to `1.0`/`0.0` mirroring `passed`. The split lets future
graded scorers (LLM-judge, similarity) report partial credit without changing
the contract.

### Built-ins (v0.1)

- Scorers: `exact`, `contains`, `regex`, `json` (valid JSON + required keys),
  `numeric` (parse + range/equals). Deterministic, no API calls.
- Datasets: `terms` (inline), `json` (a JSON array file or a `.jsonl` file).
- Sinks: `console` (summary), `json` (scorecard to a file - the baseline
  format).

### Runner

`saiten:run/1` resolves the dataset to cases, then runs them through a bounded
parallel map (`concurrency` workers, each a monitored process). Per case it runs
`target` (if any) then every scorer, and records the scores. A case that crashes
- in the target or a scorer - is captured as a failed case with the crash
reason, never taking down the run. This per-case crash isolation is the reason
saiten lives on the BEAM rather than wrapping a Python tool.

### Scorecard, gate, and baseline

`run/1` returns `{ok, scorecard()}` for any completed run and `{error, Reason}`
only for harness errors (a dataset that fails to load). The scorecard holds
per-case scores, a summary (`n`, `n_passed`, `pass_rate`, `mean_score`,
per-scorer breakdown, `duration_ms`), and a `passed` boolean derived from the
suite `threshold` (default: every case must pass).

- `saiten:assert_passed/1` crashes with a descriptive reason when `passed` is
  `false`. Dropped into an EUnit or CT test, it turns the existing `rebar3 ct`
  CI step into the merge gate - no new infrastructure.
- `saiten:compare/3` takes a baseline scorecard, a current scorecard, and a
  tolerance, and reports whether `pass_rate` or `mean_score` regressed. Pair it
  with `saiten_sink_json` to gate on "no regression versus the committed
  baseline".

## Consequences

**Positive.**

- One governance bar across every runtime: gakudan, raw calls, Claude Code
  transcripts. Eval-gating is the load-bearing lever for regulated agent use,
  and saiten provides it without dictating a runtime.
- Deterministic scorers gate CI at zero API cost; large suites run in parallel.
- Per-case crash isolation: a misbehaving target or scorer fails one case, not
  the suite.
- Zero runtime deps lowers adoption friction for OSS users.

**Negative.**

- Deterministic scorers cannot judge open-ended quality. That needs LLM-judge or
  similarity scorers, deferred to a later ADR (a `judge` behaviour, a stub for
  offline CI, and an optional adapter over a `gakudan_llm` backend so saiten
  stays client-free).
- The scorecard is not yet tamper-evident. Audit-grade, hash-chained scorecards
  (reusing the gakudan_audit pattern) are deferred; they turn an eval result into
  AI Act Annex IV accuracy/robustness evidence and are the regulated wedge for a
  later release.
- No telemetry surface yet; deferred to keep the dependency set empty in v0.1.
