-module(crash_scorer).
-behaviour(saiten_scorer).

-export([score/2]).

score(_Case, _Opts) ->
    error(intentional_scorer_crash).
