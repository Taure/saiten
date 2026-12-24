-module(saiten_scorer_regex).
-moduledoc """
Passes when `output` matches a regular expression.

Opts:
- `pattern => iodata()` - the regex (required), compiled by the `re` module.
""".
-behaviour(saiten_scorer).

-export([score/2]).

-doc """
Score a case: passes when the binary `output` matches `pattern`. A non-binary
`output` fails.

```erlang
1> saiten_scorer_regex:score(#{output => ~"order-1234"}, #{pattern => ~"^order-[0-9]+$"}).
#{detail => #{pattern => <<"^order-[0-9]+$">>},
  score => 1.0,passed => true}
2> saiten_scorer_regex:score(#{output => ~"order-abc"}, #{pattern => ~"^order-[0-9]+$"}).
#{detail => #{pattern => <<"^order-[0-9]+$">>},
  score => 0.0,passed => false}
```
""".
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
