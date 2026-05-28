-module(crash_judge).
-behaviour(saiten_judge).

-export([judge/2]).

judge(_Request, _Opts) ->
    error(intentional_judge_crash).
