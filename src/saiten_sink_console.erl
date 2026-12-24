-module(saiten_sink_console).
-moduledoc "Prints a one-line scorecard summary to standard output.".
-behaviour(saiten_sink).

-export([write/2]).

-doc false.
-spec write(saiten:scorecard(), map()) -> ok.
write(#{name := Name, summary := S, passed := Passed}, _Opts) ->
    #{n := N, n_passed := NP, pass_rate := PR, mean_score := MS, duration_ms := Ms} = S,
    io:format(
        "saiten: ~tp ~s  ~p/~p passed  pass_rate=~.3f  mean_score=~.3f  (~pms)~n",
        [Name, status(Passed), NP, N, float(PR), float(MS), Ms]
    ).

status(true) -> "PASS";
status(false) -> "FAIL".
