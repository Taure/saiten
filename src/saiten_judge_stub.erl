-module(saiten_judge_stub).
-moduledoc """
A deterministic judge for tests and offline CI. Returns a configured verdict, or
a configured error.

Opts:
- `error => term()` - return `{error, term()}`.
- `verdict => saiten_judge:verdict()` - the verdict to return (default a perfect pass).
""".
-behaviour(saiten_judge).

-export([judge/2]).

-doc false.
-spec judge(saiten_judge:request(), map()) -> {ok, saiten_judge:verdict()} | {error, term()}.
judge(_Request, #{error := Reason}) ->
    {error, Reason};
judge(_Request, Opts) ->
    {ok, maps:get(verdict, Opts, #{score => 1.0, passed => true})}.
