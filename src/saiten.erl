-module(saiten).
-moduledoc """
Eval and scoring primitives for LLM and agent systems on the BEAM.

A *suite* runs a dataset of cases through a *target* (the system under test),
scores each output, and gates on the result. saiten is runtime-agnostic: a case
is `#{input, output, expected}`, so it grades a gakudan run, a raw API call, or
a recorded transcript with the same scorers.

```erlang
{ok, Scorecard} = saiten:run(#{
    name => arithmetic,
    dataset => {saiten_dataset_terms, #{cases => [
        #{id => 1, input => ~"2 + 2", expected => ~"4"}
    ]}},
    target => fun(#{input := In}) -> my_model:answer(In) end,
    scorers => [saiten_scorer_exact],
    threshold => #{min_pass_rate => 1.0}
}),
ok = saiten:assert_passed({ok, Scorecard}).
```
""".

-export([run/1, assert_passed/1, assert_no_regression/1, compare/3]).

-export_type([
    eval_case/0,
    output/0,
    score/0,
    scorer_ref/0,
    dataset_ref/0,
    sink_ref/0,
    threshold/0,
    scorer_threshold/0,
    suite/0,
    case_score/0,
    summary/0,
    scorecard/0,
    comparable/0,
    comparable_summary/0
]).

-type eval_case() :: #{
    id => term(),
    input => term(),
    expected => term(),
    output => output(),
    metadata => map(),
    term() => term()
}.

-type output() :: term().

-type score() :: #{score := number(), passed := boolean(), detail => term()}.

-type scorer_ref() :: module() | {module(), map()}.
-type dataset_ref() :: module() | {module(), map()} | [eval_case()].
-type sink_ref() :: module() | {module(), map()}.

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

-type suite() :: #{
    name => term(),
    dataset := dataset_ref(),
    target => fun((eval_case()) -> output()),
    scorers := [scorer_ref()],
    threshold => threshold(),
    concurrency => pos_integer(),
    sinks => [sink_ref()]
}.

-type case_score() :: #{
    id := term(),
    scores := [scored()],
    passed := boolean(),
    duration_ms => float(),
    output => output(),
    input => term(),
    expected => term(),
    metadata => map(),
    error => term()
}.

-type scored() :: #{scorer := module(), score := number(), passed := boolean(), detail => term()}.

-type summary() :: #{
    n := non_neg_integer(),
    n_passed := non_neg_integer(),
    pass_rate := float(),
    mean_score := float(),
    pass_rate_ci => saiten_stats:ci(),
    mean_score_ci => saiten_stats:ci(),
    by_scorer := #{module() => map()},
    duration_ms := non_neg_integer()
}.

-type scorecard() :: #{
    name := term(),
    cases := [case_score()],
    summary := summary(),
    threshold := threshold(),
    dataset_hash := binary(),
    passed := boolean(),
    generated_at := integer()
}.

-type comparable() :: #{summary := comparable_summary(), dataset_hash => binary(), _ => _}.

-type comparable_summary() :: #{
    pass_rate := float(),
    mean_score := float(),
    pass_rate_ci => saiten_stats:ci(),
    mean_score_ci => saiten_stats:ci(),
    _ => _
}.

-doc """
Run a suite. Returns `{ok, Scorecard}` for any completed run (whether or not it
passed the threshold) and `{error, Reason}` only on a harness error such as a
dataset that fails to load.
""".
-spec run(suite()) -> {ok, scorecard()} | {error, term()}.
run(Suite) ->
    DatasetRef = maps:get(dataset, Suite),
    case saiten_dataset:load(DatasetRef) of
        {ok, Cases} ->
            Name = maps:get(name, Suite, unnamed),
            Target = maps:get(target, Suite, undefined),
            Scorers = maps:get(scorers, Suite, []),
            Threshold = maps:get(threshold, Suite, #{min_pass_rate => 1.0}),
            Concurrency = maps:get(concurrency, Suite, erlang:system_info(schedulers_online)),
            Scorecard = saiten_runner:run(Name, Cases, Target, Scorers, Threshold, Concurrency),
            ok = write_sinks(maps:get(sinks, Suite, []), Scorecard),
            {ok, Scorecard};
        {error, Reason} ->
            {error, {dataset, Reason}}
    end.

-doc """
Crash with a descriptive reason when the scorecard did not pass its threshold,
or when the run returned a harness error. Drop into an EUnit or CT test to gate
CI on a suite.
""".
-spec assert_passed({ok, scorecard()} | {error, term()}) -> ok | no_return().
assert_passed({ok, #{passed := true}}) ->
    ok;
assert_passed({ok, #{name := Name, summary := Summary, passed := false}}) ->
    error({saiten_failed, Name, Summary});
assert_passed({error, Reason}) ->
    error({saiten_error, Reason}).

-doc """
Crash when `compare/3` reports a regression or a dataset mismatch; return `ok`
otherwise. Mirrors `assert_passed/1`: drop it in an EUnit or CT test to gate CI
on no-regression against a committed baseline.
""".
-spec assert_no_regression(ok | {regressed, map()} | {mismatch, map()}) -> ok | no_return().
assert_no_regression(ok) ->
    ok;
assert_no_regression({regressed, Detail}) ->
    error({saiten_regressed, Detail});
assert_no_regression({mismatch, Detail}) ->
    error({saiten_dataset_mismatch, Detail}).

-doc """
Compare a current scorecard against a baseline.

When both carry a `dataset_hash` (any scorecard produced by this version) and the
hashes differ, returns `{mismatch, _}` - the comparison would not be
apples-to-apples, so no regression verdict is issued.

When the baseline summary carries bootstrap confidence intervals (`pass_rate_ci`,
`mean_score_ci`, present on any scorecard produced by this version), a metric
regresses only when the current point estimate falls below the *lower* bound of
the baseline's interval, minus `tolerance`. This stops ordinary run-to-run noise
inside the interval from being flagged as a regression.

When the baseline has no interval (e.g. a JSON baseline written by an older
version), it falls back to the point comparison: a regression when the metric
dropped by more than `tolerance` (default `0.0`).
""".
-spec compare(comparable(), comparable(), #{tolerance => float()}) ->
    ok | {regressed, #{tolerance := float(), deltas := [tuple()]}} | {mismatch, map()}.
compare(Baseline, Current, Opts) ->
    case dataset_match(Baseline, Current) of
        ok -> compare_metrics(Baseline, Current, Opts);
        {mismatch, _} = Mismatch -> Mismatch
    end.

dataset_match(#{dataset_hash := B}, #{dataset_hash := C}) when B =/= C ->
    {mismatch, #{baseline => B, current => C}};
dataset_match(_Baseline, _Current) ->
    ok.

compare_metrics(Baseline, Current, Opts) ->
    Tol = maps:get(tolerance, Opts, 0.0),
    #{summary := BS} = Baseline,
    #{summary := CS} = Current,
    Deltas =
        delta(pass_rate, pass_rate_ci, BS, CS, Tol) ++
            delta(mean_score, mean_score_ci, BS, CS, Tol),
    case Deltas of
        [] -> ok;
        _ -> {regressed, #{tolerance => Tol, deltas => Deltas}}
    end.

delta(Metric, CiKey, BS, CS, Tol) ->
    B = maps:get(Metric, BS),
    C = maps:get(Metric, CS),
    Floor = lower_bound(maps:get(CiKey, BS, B)),
    [{Metric, B, C} || C < Floor - Tol].

lower_bound({Lo, _Hi}) -> Lo;
lower_bound(Point) -> Point.

-spec write_sinks([sink_ref()], scorecard()) -> ok.
write_sinks(Sinks, Scorecard) ->
    lists:foreach(fun(Sink) -> _ = saiten_sink:write(Sink, Scorecard) end, Sinks).
