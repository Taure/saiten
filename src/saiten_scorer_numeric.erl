-module(saiten_scorer_numeric).
-moduledoc """
Parses `output` as a number and passes when it satisfies the configured bounds.

Opts (all optional; all given bounds must hold):
- `min => number()` - lower bound (inclusive).
- `max => number()` - upper bound (inclusive).
- `equals => number()` - target value.
- `tolerance => number()` - allowed absolute difference for `equals` (default `0.0`).
""".
-behaviour(saiten_scorer).

-export([score/2]).

-doc """
Score a case: passes when `output`, a number or a binary holding one, satisfies
every given bound.

```erlang
1> saiten_scorer_numeric:score(#{output => ~" 3.14 "}, #{equals => 3.14159, tolerance => 0.01}).
#{detail => #{value => 3.14},score => 1.0,passed => true}
2> saiten_scorer_numeric:score(#{output => ~"12"}, #{min => 0, max => 10}).
#{detail => #{value => 12},score => 0.0,passed => false}
3> saiten_scorer_numeric:score(#{output => ~"many"}, #{}).
#{detail => #{error => not_a_number,got => <<"many">>},
  score => 0.0,passed => false}
```
""".
-spec score(saiten:eval_case(), map()) -> saiten:score().
score(Case, Opts) ->
    case to_number(maps:get(output, Case, undefined)) of
        {ok, N} ->
            saiten_scorer:bool(in_range(N, Opts), #{value => N});
        error ->
            saiten_scorer:bool(false, #{
                error => not_a_number, got => maps:get(output, Case, undefined)
            })
    end.

to_number(N) when is_number(N) ->
    {ok, N};
to_number(B) when is_binary(B) ->
    case unicode:characters_to_list(B) of
        Str when is_list(Str) -> parse(string:trim(Str));
        _ -> error
    end;
to_number(_) ->
    error.

parse(Str) ->
    case string:to_float(Str) of
        {F, []} when is_float(F) -> {ok, F};
        _ -> parse_integer(Str)
    end.

parse_integer(Str) ->
    case string:to_integer(Str) of
        {I, []} when is_integer(I) -> {ok, I};
        _ -> error
    end.

in_range(N, Opts) ->
    MinOk = check(maps:find(min, Opts), fun(M) -> N >= M end),
    MaxOk = check(maps:find(max, Opts), fun(M) -> N =< M end),
    EqOk = check(maps:find(equals, Opts), fun(E) -> abs(N - E) =< maps:get(tolerance, Opts, 0.0) end),
    MinOk andalso MaxOk andalso EqOk.

check(error, _Pred) -> true;
check({ok, V}, Pred) -> Pred(V).
