-module(saiten_stats_tests).
-include_lib("eunit/include/eunit.hrl").

empty_test() ->
    ?assertEqual({0.0, 0.0}, saiten_stats:bootstrap_ci([])).

singleton_test() ->
    ?assertEqual({1.0, 1.0}, saiten_stats:bootstrap_ci([1])).

all_same_is_degenerate_test() ->
    ?assertEqual({1.0, 1.0}, saiten_stats:bootstrap_ci([1.0, 1.0, 1.0, 1.0])).

ci_brackets_mean_test() ->
    Xs = [0.0, 1.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0],
    {Lo, Hi} = saiten_stats:bootstrap_ci(Xs),
    Mean = saiten_stats:mean(Xs),
    ?assert(Lo =< Mean),
    ?assert(Mean =< Hi),
    ?assert(Lo >= 0.0),
    ?assert(Hi =< 1.0).

deterministic_test() ->
    Xs = [0.0, 1.0, 0.5, 0.7, 0.2, 1.0, 0.9],
    ?assertEqual(saiten_stats:bootstrap_ci(Xs), saiten_stats:bootstrap_ci(Xs)).

confidence_widens_test() ->
    Xs = [0.0, 1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0],
    {Lo90, Hi90} = saiten_stats:bootstrap_ci(Xs, #{confidence => 0.90}),
    {Lo99, Hi99} = saiten_stats:bootstrap_ci(Xs, #{confidence => 0.99}),
    ?assert(Hi99 - Lo99 >= Hi90 - Lo90).
