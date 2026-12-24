# Getting started

saiten grades the output of a system against a dataset of cases and gates your
CI on the result. This guide builds up a suite from scratch.

## A case

A case is a plain map. Everything is optional, but a useful case has at least an
`input` and an `expected`:

```erlang
#{id => 1, input => ~"2 + 2", expected => ~"4"}.
```

## A target

The target is the system under test - a function from a case to an output:

```erlang
Target = fun(#{input := In}) -> my_model:answer(In) end.
```

If you already have recorded outputs, skip the target and put `output` straight
on each case.

## Scorers

A scorer grades one scored case. Built-ins cover the common deterministic
checks:

```erlang
[saiten_scorer_exact]                                   %% output == expected
[{saiten_scorer_contains, #{ignore_case => true}}]      %% expected is a substring
[{saiten_scorer_regex, #{pattern => ~"^[0-9]+$"}}]      %% output matches a regex
[{saiten_scorer_numeric, #{equals => 4, tolerance => 0.0}}]
```

A scorer is one callback:

```erlang
-module(my_scorer).
-behaviour(saiten_scorer).
-export([score/2]).

score(#{output := Out, expected := Exp}, _Opts) ->
    Passed = my_checks:check(Out, Exp),
    #{score => case Passed of true -> 1.0; false -> 0.0 end, passed => Passed}.
```

## Running a suite

```erlang
Suite = #{
    name => arithmetic,
    dataset => {saiten_dataset_terms, #{cases => [
        #{id => 1, input => ~"2 + 2", expected => ~"4"},
        #{id => 2, input => ~"10 / 2", expected => ~"5"}
    ]}},
    target => Target,
    scorers => [saiten_scorer_exact],
    threshold => #{min_pass_rate => 1.0}
},

{ok, Scorecard} = saiten:run(Suite).
```

`Scorecard` is a map:

```erlang
#{
    name         => arithmetic,
    cases        => [#{id => 1, output => ~"4", passed => true, duration_ms => 0.4,
                       scores => [...]}, ...],
    summary      => #{n => 2, n_passed => 2, pass_rate => 1.0, mean_score => 1.0,
                      pass_rate_ci => {1.0, 1.0}, mean_score_ci => {1.0, 1.0},
                      by_scorer => #{}, duration_ms => 1},
    threshold    => #{min_pass_rate => 1.0},
    dataset_hash => ~"1A2B3C4D",
    passed       => true,
    generated_at => 1234567890
}
```

## Gating CI

Put the suite in an EUnit or CT test and assert:

```erlang
eval_test() ->
    ok = saiten:assert_passed(saiten:run(arithmetic_suite())).
```

`assert_passed/1` crashes when the scorecard `passed` is `false`, so `rebar3
eunit` / `rebar3 ct` fails the build. Deterministic scorers make this free - no
API calls.

## Gating on no-regression

Write a baseline scorecard to disk, commit it, and compare future runs:

```erlang
{ok, Current}  = saiten:run(Suite),
{ok, Baseline} = saiten_sink_json:read("baseline.json"),
case saiten:compare(Baseline, Current, #{tolerance => 0.02}) of
    ok                  -> ok;
    {regressed, Detail} -> error({regression, Detail})
end.
```

Every scorecard carries bootstrap confidence intervals (`pass_rate_ci`,
`mean_score_ci`) on its summary. When the baseline has them, `compare/3` flags a
regression only when the current metric falls below the baseline interval's
lower bound (minus `tolerance`), so run-to-run noise inside the interval is not
flagged. See [ADR 0004](adr/0004-bootstrap-confidence-intervals.md). The
convenience wrapper `saiten:assert_no_regression/1` mirrors `assert_passed/1`.

## Per-scorer gating and weighting

The default gate fails a case unless every scorer passes. To target individual
scorers - "format must pass, quality should average 0.7, exact-match is advisory"
- use `by_scorer` and `weights` in the threshold:

```erlang
threshold => #{
    min_pass_rate => 1.0,
    by_scorer => #{
        my_format_scorer  => #{min_pass_rate => 1.0},
        my_quality_scorer => #{min_mean_score => 0.7},
        saiten_scorer_exact => #{advisory => true}   %% reported, never gates
    },
    weights => #{my_quality_scorer => 2.0}            %% weights the composite mean_score
}
```

An `advisory` scorer is excluded from the case-pass decision and the per-scorer
gate; `weights` make `mean_score` (and its CI) a weighted mean. See
[ADR 0005](adr/0005-per-scorer-gate.md).

## Grading quality with an LLM judge

Deterministic scorers cannot grade an open-ended answer. `saiten_scorer_judge`
delegates to a `saiten_judge` - a module that reads the case and returns a
verdict `#{score, passed, reason}`:

```erlang
{saiten_scorer_judge, #{
    judge => {my_judge, #{model => ~"claude-sonnet-4-6"}},
    criteria => ~"factually correct, concise, no hallucinated detail",
    pass_threshold => 0.7
}}
```

saiten ships `saiten_judge_stub` (deterministic, for tests) but no LLM client.
A real judge lives in your application and wraps whatever model client you have.
Here is one over a `gakudan_llm` backend:

```erlang
-module(my_judge).
-behaviour(saiten_judge).
-export([judge/2]).

judge(Req, Opts) ->
    Prompt = iolist_to_binary([
        "Grade the answer against the criteria.\n",
        "Criteria: ", b(maps:get(criteria, Req, ~"")), "\n",
        "Question: ", b(maps:get(input, Req, undefined)), "\n",
        "Answer: ", b(maps:get(output, Req, undefined)), "\n",
        "Reference: ", b(maps:get(expected, Req, undefined)), "\n",
        "Reply with JSON only: {\"score\": <0.0-1.0>, \"reason\": \"...\"}."
    ]),
    Request = #{
        model => maps:get(model, Opts, ~"claude-sonnet-4-6"),
        system => ~"You are a strict, fair grader.",
        tools => [],
        messages => [#{role => ~"user", content => Prompt}]
    },
    case gakudan_llm_anthropic:complete(Request, Opts) of
        {ok, #{content := Content}} ->
            #{~"score" := Score} = V = json:decode(first_text(Content)),
            {ok, #{score => Score, reason => maps:get(~"reason", V, ~"")}};
        {error, _} = Error ->
            Error
    end.

first_text([#{type := text, text := T} | _]) -> T;
first_text([_ | Rest]) -> first_text(Rest);
first_text([]) -> ~"".

b(undefined) -> ~"";
b(X) when is_binary(X) -> X.
```

A judge that returns `{error, _}` or crashes fails only that case, never the
run. Keep deterministic scorers for CI gating (free, offline) and reserve the
judge for the suites where answer quality is the thing under test.

### Self-consistency

A single judge sample is noisy. To stabilise a judge-based gate, run the judge
several times per case and reduce the scores:

```erlang
{saiten_scorer_judge, #{
    judge => my_judge,
    criteria => ~"factually correct, concise",
    epochs => 5,
    reducer => mean,            %% mean | median | majority | fun(([number()]) -> number())
    pass_threshold => 0.6
}}
```

With `epochs > 1` the reduced score decides `passed` against `pass_threshold`.
This trades API calls for variance reduction. See
[ADR 0003](adr/0003-self-consistency.md).

## Scoring tool calls

`saiten_scorer_tool_calls` grades an agent's tool-call sequence against an
expected one, deterministically. A tool call is a normalised map
`#{name => term(), args => map()}`. saiten reads the actual calls from
`metadata.tool_calls` and the expected from `metadata.expected_tool_calls` by
default - it parses no runtime's transcript, so you stay runtime-agnostic by
normalising into those fields yourself (or point `actual_path`/`expected_path`
elsewhere).

```erlang
Case = #{
    id => 1,
    output => done,
    metadata => #{
        tool_calls => [#{name => ~"search", args => #{q => ~"erlang"}}],
        expected_tool_calls => [#{name => ~"search", args => #{q => ~"erlang"}}]
    }
}.

%% default: unordered, args must match
saiten_scorer_tool_calls
%% or with opts:
{saiten_scorer_tool_calls, #{ordered => true, match_args => false}}
```

## Datasets from files

```erlang
{saiten_dataset_json, #{path => "cases.json"}}   %% a JSON array of case objects
{saiten_dataset_json, #{path => "cases.jsonl"}}  %% one case object per line
```

JSON object keys map to case fields: `input`, `expected`, `output`, `id`,
`metadata`.
