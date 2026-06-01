-module(saiten_tests).
-include_lib("eunit/include/eunit.hrl").

cases() ->
    [
        #{id => 1, input => ~"2 + 2", expected => ~"4"},
        #{id => 2, input => ~"10 / 2", expected => ~"5"}
    ].

good_target() ->
    fun(#{expected := E}) -> E end.

%% --- run ---

run_all_pass_test() ->
    {ok, SC} = saiten:run(#{
        name => arithmetic,
        dataset => {saiten_dataset_terms, #{cases => cases()}},
        target => good_target(),
        scorers => [saiten_scorer_exact],
        threshold => #{min_pass_rate => 1.0}
    }),
    ?assertMatch(#{passed := true, summary := #{n := 2, n_passed := 2, pass_rate := 1.0}}, SC),
    ?assertEqual(ok, saiten:assert_passed({ok, SC})).

run_inline_dataset_test() ->
    {ok, SC} = saiten:run(#{
        dataset => cases(),
        target => good_target(),
        scorers => [saiten_scorer_exact]
    }),
    ?assertMatch(#{passed := true}, SC).

run_failure_lowers_pass_rate_test() ->
    Target = fun(#{input := In}) ->
        case In of
            ~"2 + 2" -> ~"4";
            _ -> ~"wrong"
        end
    end,
    {ok, SC} = saiten:run(#{
        dataset => cases(),
        target => Target,
        scorers => [saiten_scorer_exact],
        threshold => #{min_pass_rate => 1.0}
    }),
    ?assertMatch(#{passed := false, summary := #{n_passed := 1, pass_rate := 0.5}}, SC),
    ?assertError({saiten_failed, _, _}, saiten:assert_passed({ok, SC})).

run_recorded_output_test() ->
    Recorded = [#{id => 1, output => ~"4", expected => ~"4"}],
    {ok, SC} = saiten:run(#{dataset => Recorded, scorers => [saiten_scorer_exact]}),
    ?assertMatch(#{passed := true}, SC).

run_missing_output_is_failed_case_test() ->
    {ok, SC} = saiten:run(#{
        dataset => [#{id => 1, expected => ~"4"}],
        scorers => [saiten_scorer_exact]
    }),
    ?assertMatch(#{passed := false, cases := [#{error := no_output}]}, SC).

%% --- crash isolation ---

target_crash_is_isolated_test() ->
    Target = fun(#{id := Id}) ->
        case Id of
            2 -> error(boom);
            _ -> ~"4"
        end
    end,
    {ok, SC} = saiten:run(#{
        dataset => cases(),
        target => Target,
        scorers => [saiten_scorer_exact]
    }),
    #{cases := [C1, C2], summary := #{n := 2}} = SC,
    ?assertMatch(#{passed := true}, C1),
    ?assertMatch(#{passed := false, error := {target_crash, error, boom, _}}, C2).

scorer_crash_is_isolated_test() ->
    {ok, SC} = saiten:run(#{
        dataset => [#{id => 1, output => ~"x", expected => ~"x"}],
        scorers => [crash_scorer]
    }),
    #{cases := [#{scores := [Score], passed := P}]} = SC,
    ?assertEqual(false, P),
    ?assertMatch(#{detail := {scorer_crash, error, intentional_scorer_crash, _}}, Score).

%% --- parallelism: order preserved across many cases ---

order_preserved_test() ->
    Cases = [
        #{id => N, output => integer_to_binary(N), expected => integer_to_binary(N)}
     || N <- lists:seq(1, 200)
    ],
    {ok, #{cases := Scored}} = saiten:run(#{
        dataset => Cases,
        scorers => [saiten_scorer_exact],
        concurrency => 16
    }),
    Ids = [Id || #{id := Id} <- Scored],
    ?assertEqual(lists:seq(1, 200), Ids).

order_preserved_sequential_test() ->
    Cases = [
        #{id => N, output => integer_to_binary(N), expected => integer_to_binary(N)}
     || N <- lists:seq(1, 20)
    ],
    {ok, #{cases := Scored}} = saiten:run(#{
        dataset => Cases,
        scorers => [saiten_scorer_exact],
        concurrency => 1
    }),
    Ids = [Id || #{id := Id} <- Scored],
    ?assertEqual(lists:seq(1, 20), Ids).

%% --- threshold via mean_score ---

mean_score_gate_test() ->
    Cases = [
        #{id => 1, output => ~"a", expected => ~"a"}, #{id => 2, output => ~"b", expected => ~"c"}
    ],
    {ok, SC} = saiten:run(#{
        dataset => Cases,
        scorers => [saiten_scorer_exact],
        threshold => #{min_pass_rate => 0.0, min_mean_score => 0.75}
    }),
    ?assertMatch(#{passed := false, summary := #{mean_score := 0.5}}, SC).

%% --- compare ---

compare_no_regression_test() ->
    Base = #{summary => #{pass_rate => 0.9, mean_score => 0.9}},
    Cur = #{summary => #{pass_rate => 0.92, mean_score => 0.9}},
    ?assertEqual(ok, saiten:compare(Base, Cur, #{})).

compare_regression_test() ->
    Base = #{summary => #{pass_rate => 0.9, mean_score => 0.9}},
    Cur = #{summary => #{pass_rate => 0.8, mean_score => 0.9}},
    ?assertMatch({regressed, #{deltas := [{pass_rate, 0.9, 0.8}]}}, saiten:compare(Base, Cur, #{})).

compare_within_tolerance_test() ->
    Base = #{summary => #{pass_rate => 0.9, mean_score => 0.9}},
    Cur = #{summary => #{pass_rate => 0.89, mean_score => 0.9}},
    ?assertEqual(ok, saiten:compare(Base, Cur, #{tolerance => 0.02})).

%% --- compare with confidence intervals ---

compare_ci_absorbs_noise_test() ->
    Base = #{
        summary => #{
            pass_rate => 0.9,
            mean_score => 0.9,
            pass_rate_ci => {0.7, 1.0},
            mean_score_ci => {0.7, 1.0}
        }
    },
    Cur = #{summary => #{pass_rate => 0.75, mean_score => 0.75}},
    ?assertEqual(ok, saiten:compare(Base, Cur, #{})).

compare_ci_flags_below_lower_bound_test() ->
    Base = #{
        summary => #{
            pass_rate => 0.9,
            mean_score => 0.9,
            pass_rate_ci => {0.8, 1.0},
            mean_score_ci => {0.8, 1.0}
        }
    },
    Cur = #{summary => #{pass_rate => 0.7, mean_score => 0.9}},
    ?assertMatch(
        {regressed, #{deltas := [{pass_rate, 0.9, 0.7}]}}, saiten:compare(Base, Cur, #{})
    ).

summary_has_cis_test() ->
    {ok, #{summary := S}} = saiten:run(#{
        dataset => [
            #{id => 1, output => ~"a", expected => ~"a"},
            #{id => 2, output => ~"b", expected => ~"c"}
        ],
        scorers => [saiten_scorer_exact]
    }),
    ?assertMatch(#{pass_rate_ci := {_, _}, mean_score_ci := {_, _}}, S).

%% --- per-case latency ---

per_case_latency_recorded_test() ->
    {ok, #{cases := Cases}} = saiten:run(#{
        dataset => cases(),
        target => good_target(),
        scorers => [saiten_scorer_exact]
    }),
    [?assert(is_number(maps:get(duration_ms, C))) || C <- Cases],
    [?assert(maps:get(duration_ms, C) >= 0) || C <- Cases].

%% --- dataset hash ---

dataset_hash_in_scorecard_test() ->
    {ok, SC} = saiten:run(#{
        dataset => cases(),
        target => good_target(),
        scorers => [
            saiten_scorer_exact
        ]
    }),
    ?assertMatch(#{dataset_hash := H} when is_binary(H), SC).

dataset_hash_stable_test() ->
    Run = fun() ->
        {ok, #{dataset_hash := H}} = saiten:run(#{
            dataset => cases(), target => good_target(), scorers => [saiten_scorer_exact]
        }),
        H
    end,
    ?assertEqual(Run(), Run()).

dataset_hash_differs_on_content_test() ->
    {ok, #{dataset_hash := H1}} = saiten:run(#{
        dataset => cases(), target => good_target(), scorers => [saiten_scorer_exact]
    }),
    Other = [#{id => 9, input => ~"1 + 1", expected => ~"2"}],
    {ok, #{dataset_hash := H2}} = saiten:run(#{
        dataset => Other, target => good_target(), scorers => [saiten_scorer_exact]
    }),
    ?assertNotEqual(H1, H2).

compare_mismatch_on_different_dataset_test() ->
    Base = #{dataset_hash => ~"AAAA", summary => #{pass_rate => 0.9, mean_score => 0.9}},
    Cur = #{dataset_hash => ~"BBBB", summary => #{pass_rate => 0.9, mean_score => 0.9}},
    ?assertMatch(
        {mismatch, #{baseline := ~"AAAA", current := ~"BBBB"}},
        saiten:compare(
            Base, Cur, #{}
        )
    ).

compare_ok_on_same_dataset_test() ->
    Base = #{dataset_hash => ~"AAAA", summary => #{pass_rate => 0.9, mean_score => 0.9}},
    Cur = #{dataset_hash => ~"AAAA", summary => #{pass_rate => 0.9, mean_score => 0.9}},
    ?assertEqual(ok, saiten:compare(Base, Cur, #{})).

%% --- assert_no_regression ---

assert_no_regression_ok_test() ->
    ?assertEqual(ok, saiten:assert_no_regression(ok)).

assert_no_regression_regressed_test() ->
    ?assertError(
        {saiten_regressed, _}, saiten:assert_no_regression({regressed, #{deltas => []}})
    ).

assert_no_regression_mismatch_test() ->
    ?assertError(
        {saiten_dataset_mismatch, _}, saiten:assert_no_regression({mismatch, #{}})
    ).

json_roundtrip_preserves_ci_test() ->
    {ok, SC} = saiten:run(#{
        name => rt,
        dataset => [
            #{id => 1, output => ~"a", expected => ~"a"},
            #{id => 2, output => ~"b", expected => ~"c"}
        ],
        scorers => [saiten_scorer_exact]
    }),
    Path = filename:join("/tmp", "saiten_ci_rt.json"),
    ok = saiten_sink_json:write(SC, #{path => Path}),
    {ok, Baseline} = saiten_sink_json:read(Path),
    ?assertMatch(#{summary := #{pass_rate_ci := {_, _}, mean_score_ci := {_, _}}}, Baseline),
    ?assertEqual(maps:get(dataset_hash, SC), maps:get(dataset_hash, Baseline)),
    ?assertEqual(ok, saiten:compare(Baseline, SC, #{})),
    file:delete(Path).
