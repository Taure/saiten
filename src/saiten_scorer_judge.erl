-module(saiten_scorer_judge).
-moduledoc """
Scores a case with an LLM-as-judge. Builds a request from the scored case and
the rubric, calls the configured `saiten_judge`, and maps its verdict to a
`t:saiten:score/0`.

Opts:
- `judge => saiten_judge:ref()` - the judge to use (required).
- `criteria => binary()` - the rubric passed to the judge (default `~""`).
- `pass_threshold => number()` - score at or above which the case passes, used
  only when the verdict omits an explicit `passed` (default `0.5`).
""".
-behaviour(saiten_scorer).

-export([score/2]).

-spec score(saiten:eval_case(), map()) -> saiten:score().
score(Case, Opts) ->
    Request = #{
        input => maps:get(input, Case, undefined),
        output => maps:get(output, Case, undefined),
        expected => maps:get(expected, Case, undefined),
        criteria => maps:get(criteria, Opts, ~"")
    },
    case saiten_judge:run(maps:get(judge, Opts), Request) of
        {ok, Verdict} -> to_score(Verdict, Opts);
        {error, Reason} -> #{score => 0.0, passed => false, detail => {judge_error, Reason}}
    end.

to_score(Verdict, Opts) ->
    Score = maps:get(score, Verdict),
    Passed =
        case maps:find(passed, Verdict) of
            {ok, P} -> P;
            error -> Score >= maps:get(pass_threshold, Opts, 0.5)
        end,
    #{score => Score, passed => Passed, detail => maps:with([score, reason], Verdict)}.
