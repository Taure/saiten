-module(saiten_reduce).
-moduledoc """
Pure reducers for self-consistency. Given a list of scores from repeated
sampling of the same case, collapse them to a single representative score.

A reducer is `mean`, `median`, `majority`, or a `fun(([number()]) -> number())`.
`majority` returns the most frequent value, breaking ties towards the larger
value, which is the natural choice for the `0.0`/`1.0` pass/fail scores a
deterministic-style judge emits.
""".

-export([apply/2, reduce/2]).

-export_type([reducer/0]).

-doc "How to collapse repeated scores: `mean`, `median`, `majority`, or a fun.".
-type reducer() :: mean | median | majority | fun(([number()]) -> number()).

-doc "Reduce a non-empty list of scores with the given reducer.".
-spec reduce(reducer(), [number()]) -> number().
reduce(_Reducer, []) ->
    0.0;
reduce(mean, Xs) ->
    lists:sum(Xs) / length(Xs);
reduce(median, Xs) ->
    Sorted = lists:sort(Xs),
    N = length(Sorted),
    Mid = N div 2,
    case N rem 2 of
        1 -> lists:nth(Mid + 1, Sorted);
        0 -> (lists:nth(Mid, Sorted) + lists:nth(Mid + 1, Sorted)) / 2
    end;
reduce(majority, Xs) ->
    Counts = counts(Xs),
    Ranked = lists:sort(
        fun({V1, C1}, {V2, C2}) ->
            {C1, V1} >= {C2, V2}
        end,
        maps:to_list(Counts)
    ),
    [{Winner, _} | _] = Ranked,
    Winner;
reduce(Fun, Xs) when is_function(Fun, 1) ->
    Fun(Xs).

-doc "Alias for `reduce/2` with the argument order `(scores, reducer)`.".
-spec apply([number()], reducer()) -> number().
apply(Xs, Reducer) ->
    reduce(Reducer, Xs).

counts(Xs) ->
    add_counts(Xs, #{}).

add_counts([], Acc) ->
    Acc;
add_counts([X | Rest], Acc) ->
    add_counts(Rest, maps:update_with(X, fun(C) -> C + 1 end, 1, Acc)).
