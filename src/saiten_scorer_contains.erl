-module(saiten_scorer_contains).
-moduledoc """
Passes when `output` contains a substring. The needle defaults to the case
`expected`, or `opts.substring` when given.

Opts:
- `substring => binary()` - the needle to search for (overrides `expected`).
- `ignore_case => boolean()` - case-insensitive search.
""".
-behaviour(saiten_scorer).

-export([score/2]).

-doc """
Score a case: passes when the binary `output` contains the needle. A
non-binary `output` fails.

```erlang
1> saiten_scorer_contains:score(
  #{output => ~"The answer is 42.", expected => ~"42"}, #{}).
#{detail => #{needle => <<"42">>},
  score => 1.0,passed => true}
2> saiten_scorer_contains:score(
  #{output => ~"Hello World"},
  #{substring => ~"world", ignore_case => true}).
#{detail => #{needle => <<"world">>},
  score => 1.0,passed => true}
3> saiten_scorer_contains:score(#{output => 42, expected => ~"42"}, #{}).
#{detail => #{error => not_a_binary,got => 42},
  score => 0.0,passed => false}
```
""".
-spec score(saiten:eval_case(), map()) -> saiten:score().
score(Case, Opts) ->
    Needle = maps:get(substring, Opts, maps:get(expected, Case, ~"")),
    Out = maps:get(output, Case, undefined),
    case is_binary(Out) andalso is_binary(Needle) of
        true ->
            Passed = contains(Out, Needle, maps:get(ignore_case, Opts, false)),
            saiten_scorer:bool(Passed, #{needle => Needle});
        false ->
            saiten_scorer:bool(false, #{error => not_a_binary, got => Out})
    end.

contains(_Out, ~"", _IgnoreCase) -> true;
contains(Out, Needle, false) -> binary:match(Out, Needle) =/= nomatch;
contains(Out, Needle, true) -> binary:match(lower(Out), lower(Needle)) =/= nomatch.

-spec lower(binary()) -> binary().
lower(B) ->
    case unicode:characters_to_binary(string:lowercase(B)) of
        Bin when is_binary(Bin) -> Bin;
        _ -> B
    end.
