-module(saiten_scorer_judge).
-moduledoc """
Scores a case with an LLM-as-judge. Builds a request from the scored case and
the rubric, calls the configured `saiten_judge`, and maps its verdict to a
`t:saiten:score/0`.

Opts:
- `judge => saiten_judge:ref()` - the judge to use (required).
- `criteria => binary()` - the rubric passed to the judge (default `~""`).
- `pass_threshold => number()` - score at or above which the case passes (default
  `0.5`). With a single epoch this is used only when the verdict omits an
  explicit `passed`; with multiple epochs it always decides the reduced verdict.
- `epochs => pos_integer()` - run the judge this many times and reduce the scores
  for self-consistency (default `1`). Tames judge variance so a judge-based gate
  is stable.
- `reducer => saiten_reduce:reducer()` - how to collapse the per-epoch scores
  (`mean` | `median` | `majority` | a fun); default `mean`. Only used when
  `epochs > 1`.
""".
-behaviour(saiten_scorer).

-export([score/2]).

-doc """
Score a case with the configured judge. A judge error fails the case with
`{judge_error, Reason}` as the detail. The examples use `saiten_judge_stub`.

```erlang
1> saiten_scorer_judge:score(
  #{input => ~"2 + 2", output => ~"4"},
  #{judge => {saiten_judge_stub, #{verdict => #{score => 0.8, reason => ~"close enough"}}}}).
#{detail => #{reason => <<"close enough">>,score => 0.8},
  score => 0.8,passed => true}
2> saiten_scorer_judge:score(
  #{output => ~"4"},
  #{judge => {saiten_judge_stub, #{error => timeout}}}).
#{detail => {judge_error,timeout},
  score => 0.0,passed => false}
3> saiten_scorer_judge:score(#{output => ~"4"}, #{judge => saiten_judge_stub, epochs => 3}).
#{detail =>
      #{epochs => 3,reducer => mean,n_ok => 3,n_error => 0,
        scores => [1.0,1.0,1.0]},
  score => 1.0,passed => true}
```
""".
-spec score(saiten:eval_case(), map()) -> saiten:score().
score(Case, Opts) ->
    Request = #{
        input => maps:get(input, Case, undefined),
        output => maps:get(output, Case, undefined),
        expected => maps:get(expected, Case, undefined),
        criteria => maps:get(criteria, Opts, ~"")
    },
    case maps:get(epochs, Opts, 1) of
        N when is_integer(N), N > 1 -> multi(Request, Opts, N);
        _ -> single(Request, Opts)
    end.

single(Request, Opts) ->
    case saiten_judge:run(maps:get(judge, Opts), Request) of
        {ok, Verdict} -> to_score(Verdict, Opts);
        {error, Reason} -> #{score => 0.0, passed => false, detail => {judge_error, Reason}}
    end.

multi(Request, Opts, N) ->
    Judge = maps:get(judge, Opts),
    Results = [saiten_judge:run(Judge, Request) || _ <- lists:seq(1, N)],
    Verdicts = [V || {ok, V} <- Results],
    Errors = [R || {error, R} <- Results],
    case Verdicts of
        [] ->
            #{score => 0.0, passed => false, detail => {judge_error, {all_failed, Errors}}};
        _ ->
            Reducer = maps:get(reducer, Opts, mean),
            Scores = [maps:get(score, V) || V <- Verdicts],
            Reduced = saiten_reduce:reduce(Reducer, Scores),
            Passed = Reduced >= maps:get(pass_threshold, Opts, 0.5),
            #{
                score => Reduced,
                passed => Passed,
                detail => #{
                    epochs => N,
                    n_ok => length(Verdicts),
                    n_error => length(Errors),
                    reducer => reducer_name(Reducer),
                    scores => Scores
                }
            }
    end.

reducer_name(R) when is_atom(R) -> R;
reducer_name(R) when is_function(R) -> custom.

to_score(Verdict, Opts) ->
    Score = maps:get(score, Verdict),
    Passed =
        case Verdict of
            #{passed := P} -> P;
            _ -> Score >= maps:get(pass_threshold, Opts, 0.5)
        end,
    #{score => Score, passed => Passed, detail => maps:with([score, reason], Verdict)}.
