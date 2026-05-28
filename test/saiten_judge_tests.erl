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
