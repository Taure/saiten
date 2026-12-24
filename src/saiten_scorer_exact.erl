-module(saiten_scorer_exact).
-moduledoc """
Passes when `output` equals `expected`.

Opts:
- `trim => boolean()` - trim surrounding whitespace from binary values.
- `ignore_case => boolean()` - case-insensitive comparison of binary values.
""".
-behaviour(saiten_scorer).

-export([score/2]).

-doc """
Score a case: passes when `output` equals `expected` after the configured
transforms.

```erlang
1> saiten_scorer_exact:score(#{output => ~"4", expected => ~"4"}, #{}).
#{detail => #{expected => <<"4">>,got => <<"4">>},
  score => 1.0,passed => true}
2> saiten_scorer_exact:score(
  #{output => ~" Paris\n", expected => ~"paris"},
  #{trim => true, ignore_case => true}).
#{detail => #{expected => <<"paris">>,got => <<" Paris\n">>},
  score => 1.0,passed => true}
3> saiten_scorer_exact:score(#{output => ~"5", expected => ~"4"}, #{}).
#{detail => #{expected => <<"4">>,got => <<"5">>},
  score => 0.0,passed => false}
```
""".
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
