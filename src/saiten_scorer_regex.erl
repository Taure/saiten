-module(saiten_scorer_regex).
-moduledoc """
Passes when `output` matches a regular expression.

Opts:
- `pattern => iodata()` - the regex (required), compiled by the `re` module.
""".
-behaviour(saiten_scorer).

-export([score/2]).

-spec score(saiten:eval_case(), map()) -> saiten:score().
score(Case, Opts) ->
    Pattern = maps:get(pattern, Opts),
    case maps:get(output, Case, undefined) of
        Out when is_binary(Out) ->
            Passed = re:run(Out, Pattern, [{capture, none}]) =:= match,
            saiten_scorer:bool(Passed, #{pattern => Pattern});
        Other ->
            saiten_scorer:bool(false, #{error => not_a_binary, got => Other})
    end.
