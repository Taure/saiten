-module(saiten_scorer_json).
-moduledoc """
Passes when `output` is valid JSON. When `required_keys` is given, the decoded
value must be a JSON object containing every key.

Opts:
- `required_keys => [binary()]` - top-level keys that must be present.
""".
-behaviour(saiten_scorer).

-export([score/2]).

-spec score(saiten:eval_case(), map()) -> saiten:score().
score(Case, Opts) ->
    Required = maps:get(required_keys, Opts, []),
    case decode(maps:get(output, Case, undefined)) of
        {ok, Decoded} ->
            Missing = missing_keys(Decoded, Required),
            saiten_scorer:bool(Missing =:= [], #{missing => Missing});
        error ->
            saiten_scorer:bool(false, #{error => invalid_json})
    end.

decode(Bin) when is_binary(Bin) ->
    try
        {ok, json:decode(Bin)}
    catch
        _:_ -> error
    end;
decode(_) ->
    error.

missing_keys(Decoded, Required) when is_map(Decoded) ->
    [K || K <- Required, not maps:is_key(K, Decoded)];
missing_keys(_Decoded, []) ->
    [];
missing_keys(_Decoded, Required) ->
    Required.
