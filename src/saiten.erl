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

-export([run/1, assert_passed/1, compare/3]).

-export_type([
    eval_case/0,
    output/0,
    score/0,
    scorer_ref/0,
    dataset_ref/0,
    sink_ref/0,
    threshold/0,
    suite/0,
    case_score/0,
    summary/0,
    scorecard/0,
    comparable/0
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

-type threshold() :: #{min_pass_rate => float(), min_mean_score => float()}.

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
    by_scorer := #{module() => map()},
    duration_ms := non_neg_integer()
}.

-type scorecard() :: #{
    name := term(),
    cases := [case_score()],
    summary := summary(),
    threshold := threshold(),
    passed := boolean(),
    generated_at := integer()
}.

-type comparable() :: #{summary := summary(), _ => _}.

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
Compare a current scorecard against a baseline. Reports a regression when
`pass_rate` or `mean_score` dropped by more than `tolerance` (default `0.0`).
""".
-spec compare(comparable(), comparable(), #{tolerance => float()}) ->
    ok | {regressed, #{tolerance := float(), deltas := [tuple()]}}.
compare(Baseline, Current, Opts) ->
    Tol = maps:get(tolerance, Opts, 0.0),
    #{summary := #{pass_rate := BPR, mean_score := BMS}} = Baseline,
    #{summary := #{pass_rate := CPR, mean_score := CMS}} = Current,
    Deltas =
        [{pass_rate, BPR, CPR} || CPR < BPR - Tol] ++
            [{mean_score, BMS, CMS} || CMS < BMS - Tol],
    case Deltas of
        [] -> ok;
        _ -> {regressed, #{tolerance => Tol, deltas => Deltas}}
    end.

-spec write_sinks([sink_ref()], scorecard()) -> ok.
write_sinks(Sinks, Scorecard) ->
    lists:foreach(fun(Sink) -> _ = saiten_sink:write(Sink, Scorecard) end, Sinks).
