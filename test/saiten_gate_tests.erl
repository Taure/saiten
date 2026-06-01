-module(saiten_gate_tests).
-include_lib("eunit/include/eunit.hrl").

%% A case where exact passes but regex fails.
mixed_case() ->
    #{id => 1, output => ~"hello", expected => ~"hello"}.

scorers() ->
    [saiten_scorer_exact, {saiten_scorer_regex, #{pattern => ~"^[0-9]+$"}}].

run(Threshold) ->
    {ok, SC} = saiten:run(#{
        dataset => [mixed_case()],
        scorers => scorers(),
        threshold => Threshold
    }),
    SC.

all_must_pass_fails_test() ->
    ?assertMatch(#{passed := false}, run(#{min_pass_rate => 1.0})).

advisory_scorer_excluded_from_case_pass_test() ->
    SC = run(#{
        min_pass_rate => 1.0,
        by_scorer => #{saiten_scorer_regex => #{advisory => true}}
    }),
    ?assertMatch(#{passed := true, cases := [#{passed := true}]}, SC).

per_scorer_threshold_enforced_test() ->
    SC = run(#{
        min_pass_rate => 0.0,
        by_scorer => #{saiten_scorer_exact => #{min_pass_rate => 1.0}}
    }),
    ?assertMatch(#{passed := true}, SC).

per_scorer_threshold_blocks_test() ->
    SC = run(#{
        min_pass_rate => 0.0,
        by_scorer => #{saiten_scorer_regex => #{min_pass_rate => 1.0}}
    }),
    ?assertMatch(#{passed := false}, SC).

per_scorer_min_mean_score_test() ->
    SC = run(#{
        min_pass_rate => 0.0,
        by_scorer => #{
            saiten_scorer_exact => #{min_mean_score => 0.9},
            saiten_scorer_regex => #{advisory => true}
        }
    }),
    ?assertMatch(#{passed := true}, SC).

weighting_changes_mean_score_test() ->
    %% exact=1.0, regex=0.0. Unweighted mean=0.5.
    Unweighted = run(#{min_pass_rate => 0.0}),
    ?assertMatch(#{summary := #{mean_score := 0.5}}, Unweighted),
    %% weight exact x3, regex x1 -> (3*1 + 1*0)/4 = 0.75
    Weighted = run(#{
        min_pass_rate => 0.0,
        weights => #{saiten_scorer_exact => 3, saiten_scorer_regex => 1}
    }),
    ?assertMatch(#{summary := #{mean_score := 0.75}}, Weighted).

advisory_combined_with_gating_scorer_test() ->
    SC = run(#{
        min_pass_rate => 1.0,
        by_scorer => #{
            saiten_scorer_exact => #{min_pass_rate => 1.0},
            saiten_scorer_regex => #{advisory => true}
        }
    }),
    ?assertMatch(#{passed := true}, SC).
