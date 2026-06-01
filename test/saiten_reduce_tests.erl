-module(saiten_reduce_tests).
-include_lib("eunit/include/eunit.hrl").

mean_test() ->
    ?assertEqual(2.0, saiten_reduce:reduce(mean, [1, 2, 3])).

median_odd_test() ->
    ?assertEqual(2, saiten_reduce:reduce(median, [3, 1, 2])).

median_even_test() ->
    ?assertEqual(2.5, saiten_reduce:reduce(median, [1, 2, 3, 4])).

majority_test() ->
    ?assertEqual(1.0, saiten_reduce:reduce(majority, [1.0, 1.0, 0.0])).

majority_tie_breaks_high_test() ->
    ?assertEqual(1.0, saiten_reduce:reduce(majority, [1.0, 0.0])).

custom_fun_test() ->
    ?assertEqual(3, saiten_reduce:reduce(fun lists:max/1, [1, 3, 2])).

empty_is_zero_test() ->
    ?assertEqual(0.0, saiten_reduce:reduce(mean, [])).

apply_alias_test() ->
    ?assertEqual(2.0, saiten_reduce:apply([1, 2, 3], mean)).
