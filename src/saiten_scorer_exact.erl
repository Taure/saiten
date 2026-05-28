-module(saiten_scorer_exact).
-moduledoc """
Passes when `output` equals `expected`.

Opts:
- `trim => boolean()` - trim surrounding whitespace from binary values.
- `ignore_case => boolean()` - case-insensitive comparison of binary values.
""".
-behaviour(saiten_scorer).

-export([score/2]).

-spec score(saiten:eval_case(), map()) -> saiten:score().
score(Case, Opts) ->
    Out = maps:get(output, Case, undefined),
    Exp = maps:get(expected, Case, undefined),
    Passed = transform(Out, Opts) =:= transform(Exp, Opts),
    saiten_scorer:bool(Passed, #{got => Out, expected => Exp}).

transform(V, Opts) when is_binary(V) ->
    V1 =
        case maps:get(trim, Opts, false) of
            true -> string:trim(V);
            false -> V
        end,
    case maps:get(ignore_case, Opts, false) of
        true -> string:lowercase(V1);
        false -> V1
    end;
transform(V, _Opts) ->
    V.
