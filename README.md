# saiten

[![CI](https://github.com/Taure/saiten/actions/workflows/ci.yml/badge.svg)](https://github.com/Taure/saiten/actions/workflows/ci.yml)
[![OTP](https://img.shields.io/badge/OTP-29%2B-blue)](https://www.erlang.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](https://github.com/Taure/saiten/blob/main/LICENSE)

**採点** ("scoring") - eval and scoring primitives for LLM and agent systems on
the BEAM.

saiten grades the output of any system against a dataset and gates your CI on
the result. It is runtime-agnostic: a case is just
`#{input, output, expected}`, so saiten scores a [gakudan](https://github.com/Taure/gakudan)
run, a raw API call, or a recorded transcript (a Claude Code session, say) with
the same scorers. Deterministic scorers cost zero API calls, so they gate
merges for free, and the runner fans cases across schedulers with per-case
crash isolation.

Zero runtime dependencies: `kernel` + `stdlib` only.

## Install

```erlang
%% rebar.config
{deps, [{saiten, {git, "https://github.com/Taure/saiten.git", {branch, "main"}}}]}.
```

## 60-second tour

```erlang
Suite = #{
    name => sentiment,
    dataset => {saiten_dataset_terms, #{cases => [
        #{id => 1, input => ~"I love this", expected => ~"positive"},
        #{id => 2, input => ~"this is awful", expected => ~"negative"}
    ]}},
    target => fun(#{input := In}) -> classify(In) end,
    scorers => [saiten_scorer_exact],
    threshold => #{min_pass_rate => 1.0}
},

{ok, Scorecard} = saiten:run(Suite),
ok = saiten:assert_passed({ok, Scorecard}).
```

`run/1` always returns `{ok, Scorecard}` for a successful run (pass or fail) and
`{error, Reason}` only on a harness error. `Scorecard` carries per-case scores,
a summary (`pass_rate`, `mean_score`, per-scorer breakdown), and a `passed`
boolean computed from the suite `threshold`. `assert_passed/1` crashes when
`passed` is `false` - drop it in an EUnit or CT test and CI gates the merge.

## The model

A **suite** wires together:

| Field | Meaning |
| --- | --- |
| `dataset` | where cases come from - a `saiten_dataset` ref or an inline `[case()]` |
| `target` | optional `fun((case()) -> output())`; the system under test. If omitted, each case must already carry `output` |
| `scorers` | a list of `saiten_scorer` refs run against every case |
| `threshold` | the gate: `min_pass_rate`, `min_mean_score`, per-scorer `by_scorer` thresholds (incl. `advisory`), and scorer `weights` |
| `concurrency` | max cases in flight (default: schedulers online) |
| `sinks` | optional list of `saiten_sink` refs the scorecard is written to after the run |

A **case** is `#{id, input, expected, metadata}` (all optional). After the
target runs, the scored case also has `output`.

## Built-in scorers

| Scorer | Passes when |
| --- | --- |
| `saiten_scorer_exact` | `output` equals `expected` (opts: `trim`, `ignore_case`) |
| `saiten_scorer_contains` | `output` contains `expected` or `opts.substring` |
| `saiten_scorer_regex` | `output` matches `opts.pattern` |
| `saiten_scorer_json` | `output` is valid JSON with all `opts.required_keys` |
| `saiten_scorer_numeric` | `output` parses to a number within `opts.min`/`max`/`equals` |
| `saiten_scorer_tool_calls` | an agent's tool calls match the expected calls (ordered or not, args optional) |

Write your own by implementing the one-callback `saiten_scorer` behaviour.

### LLM-as-judge

Deterministic scorers gate format and string-matchable correctness for free.
To grade open-ended quality, `saiten_scorer_judge` calls a `saiten_judge`:

```erlang
{saiten_scorer_judge, #{judge => my_judge, criteria => ~"factually correct and concise"}}
```

A judge reads the case and returns `#{score, passed, reason}`. saiten ships no
LLM client - `saiten_judge_stub` backs the tests, and the
[getting-started guide](docs/getting-started.md) shows a judge that wraps a
`gakudan_llm` backend. Keeping the client out of saiten core preserves the
zero-dependency guarantee.

## Datasets and sinks

- Datasets: `saiten_dataset_terms` (inline), `saiten_dataset_json` (a JSON array
  or `.jsonl` file, one case per line).
- Sinks: `saiten_sink_console` (summary to stdout), `saiten_sink_json` (write
  the scorecard as JSON - the baseline format for `saiten:compare/3`),
  `saiten_sink_junit` (JUnit XML for CI test reports).

## Roadmap

The LLM-as-judge scorer (`saiten_scorer_judge`) is shipped (see above).

Deferred, in rough order: telemetry spans, audit-grade hash-chained scorecards
for regulated evidence (AI Act Annex IV), and embedding-based semantic scorers.

## License

MIT.
