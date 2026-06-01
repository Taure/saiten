-module(saiten_judge_tests).
-include_lib("eunit/include/eunit.hrl").

stub(Verdict) -> {saiten_judge_stub, #{verdict => Verdict}}.

%% --- scorer mapping ---

judge_default_pass_test() ->
    ?assertMatch(
        #{passed := true, score := 1.0},
        saiten_scorer_judge:score(#{output => ~"x"}, #{judge => saiten_judge_stub})
    ).

judge_fail_test() ->
    Ref = stub(#{score => 0.0, passed => false}),
    ?assertMatch(
        #{passed := false, score := +0.0},
        saiten_scorer_judge:score(#{output => ~"x"}, #{judge => Ref})
    ).

judge_threshold_pass_test() ->
    Ref = stub(#{score => 0.6}),
    ?assertMatch(
        #{passed := true},
        saiten_scorer_judge:score(#{output => ~"x"}, #{judge => Ref, pass_threshold => 0.5})
    ).

judge_threshold_fail_test() ->
    Ref = stub(#{score => 0.6}),
    ?assertMatch(
        #{passed := false},
        saiten_scorer_judge:score(#{output => ~"x"}, #{judge => Ref, pass_threshold => 0.7})
    ).

judge_explicit_passed_overrides_threshold_test() ->
    Ref = stub(#{score => 0.2, passed => true}),
    ?assertMatch(
        #{passed := true},
        saiten_scorer_judge:score(#{output => ~"x"}, #{judge => Ref, pass_threshold => 0.9})
    ).

judge_error_is_failed_score_test() ->
    Ref = {saiten_judge_stub, #{error => timeout}},
    ?assertMatch(
        #{passed := false, detail := {judge_error, timeout}},
        saiten_scorer_judge:score(#{output => ~"x"}, #{judge => Ref})
    ).

judge_reason_in_detail_test() ->
    Ref = stub(#{score => 1.0, passed => true, reason => ~"clear and correct"}),
    #{detail := Detail} = saiten_scorer_judge:score(#{output => ~"x"}, #{judge => Ref}),
    ?assertEqual(~"clear and correct", maps:get(reason, Detail)).

%% --- end-to-end through the runner ---

judge_via_run_test() ->
    Ref = stub(#{score => 1.0, passed => true}),
    {ok, SC} = saiten:run(#{
        dataset => [#{id => 1, input => ~"q", output => ~"a"}],
        scorers => [{saiten_scorer_judge, #{judge => Ref, criteria => ~"is it good"}}]
    }),
    ?assertMatch(#{passed := true}, SC).

judge_crash_is_isolated_test() ->
    {ok, SC} = saiten:run(#{
        dataset => [#{id => 1, output => ~"a"}],
        scorers => [{saiten_scorer_judge, #{judge => crash_judge}}]
    }),
    #{cases := [#{scores := [Score], passed := P}]} = SC,
    ?assertEqual(false, P),
    ?assertMatch(#{detail := {scorer_crash, error, intentional_judge_crash, _}}, Score).

%% --- judge ref resolution ---

resolve_test() ->
    ?assertEqual({m, #{}}, saiten_judge:resolve(m)),
    ?assertEqual({m, #{a => 1}}, saiten_judge:resolve({m, #{a => 1}})).

%% --- self-consistency (multi-epoch) ---

epochs_mean_reducer_test() ->
    ok = seq_judge:start([#{score => 1.0}, #{score => 0.0}, #{score => 1.0}, #{score => 1.0}]),
    Result = saiten_scorer_judge:score(
        #{output => ~"x"},
        #{judge => seq_judge, epochs => 4, reducer => mean, pass_threshold => 0.6}
    ),
    ?assertMatch(#{score := 0.75, passed := true, detail := #{epochs := 4, n_ok := 4}}, Result),
    ok = seq_judge:stop().

epochs_majority_reducer_test() ->
    ok = seq_judge:start([#{score => 0.0}, #{score => 1.0}, #{score => 1.0}]),
    Result = saiten_scorer_judge:score(
        #{output => ~"x"},
        #{judge => seq_judge, epochs => 3, reducer => majority, pass_threshold => 0.5}
    ),
    ?assertMatch(#{score := 1.0, passed := true}, Result),
    ok = seq_judge:stop().

epochs_majority_fails_when_minority_passes_test() ->
    ok = seq_judge:start([#{score => 1.0}, #{score => 0.0}, #{score => 0.0}]),
    Result = saiten_scorer_judge:score(
        #{output => ~"x"},
        #{judge => seq_judge, epochs => 3, reducer => majority, pass_threshold => 0.5}
    ),
    ?assertMatch(#{score := +0.0, passed := false}, Result),
    ok = seq_judge:stop().

epochs_all_errors_is_failed_test() ->
    Ref = {saiten_judge_stub, #{error => timeout}},
    Result = saiten_scorer_judge:score(#{output => ~"x"}, #{judge => Ref, epochs => 3}),
    ?assertMatch(#{passed := false, detail := {judge_error, {all_failed, _}}}, Result).

epochs_default_single_test() ->
    Result = saiten_scorer_judge:score(
        #{output => ~"x"}, #{judge => saiten_judge_stub, epochs => 1}
    ),
    ?assertMatch(#{passed := true, score := 1.0}, Result).
