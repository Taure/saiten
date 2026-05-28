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
    Passed = my_check(Out, Exp),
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
    name    => arithmetic,
    cases   => [#{id => 1, output => ~"4", passed => true, scores => [...]}, ...],
    summary => #{n => 2, n_passed => 2, pass_rate => 1.0, mean_score => 1.0, ...},
    passed  => true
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

## Datasets from files

```erlang
{saiten_dataset_json, #{path => "cases.json"}}   %% a JSON array of case objects
{saiten_dataset_json, #{path => "cases.jsonl"}}  %% one case object per line
```

JSON object keys map to case fields: `input`, `expected`, `output`, `id`,
`metadata`.
