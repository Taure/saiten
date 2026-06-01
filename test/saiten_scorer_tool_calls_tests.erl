-module(saiten_scorer_tool_calls_tests).
-include_lib("eunit/include/eunit.hrl").

call(Name, Args) -> #{name => Name, args => Args}.

case_with(Actual, Expected) ->
    #{metadata => #{tool_calls => Actual, expected_tool_calls => Expected}}.

exact_match_unordered_test() ->
    A = [call(~"search", #{q => ~"x"}), call(~"open", #{id => 1})],
    E = [call(~"open", #{id => 1}), call(~"search", #{q => ~"x"})],
    ?assertMatch(#{passed := true}, saiten_scorer_tool_calls:score(case_with(A, E), #{})).

ordered_mismatch_fails_test() ->
    A = [call(~"search", #{}), call(~"open", #{})],
    E = [call(~"open", #{}), call(~"search", #{})],
    ?assertMatch(
        #{passed := false},
        saiten_scorer_tool_calls:score(case_with(A, E), #{ordered => true})
    ).

ordered_match_test() ->
    A = [call(~"a", #{}), call(~"b", #{})],
    ?assertMatch(
        #{passed := true},
        saiten_scorer_tool_calls:score(case_with(A, A), #{ordered => true})
    ).

args_mismatch_fails_test() ->
    A = [call(~"search", #{q => ~"x"})],
    E = [call(~"search", #{q => ~"y"})],
    ?assertMatch(#{passed := false}, saiten_scorer_tool_calls:score(case_with(A, E), #{})).

ignore_args_passes_test() ->
    A = [call(~"search", #{q => ~"x"})],
    E = [call(~"search", #{q => ~"y"})],
    ?assertMatch(
        #{passed := true},
        saiten_scorer_tool_calls:score(case_with(A, E), #{match_args => false})
    ).

missing_call_fails_test() ->
    A = [call(~"search", #{})],
    E = [call(~"search", #{}), call(~"open", #{})],
    ?assertMatch(#{passed := false}, saiten_scorer_tool_calls:score(case_with(A, E), #{})).

empty_both_passes_test() ->
    ?assertMatch(#{passed := true}, saiten_scorer_tool_calls:score(case_with([], []), #{})).

bare_name_calls_test() ->
    Case = #{metadata => #{tool_calls => [~"a", ~"b"], expected_tool_calls => [~"a", ~"b"]}},
    ?assertMatch(
        #{passed := true},
        saiten_scorer_tool_calls:score(Case, #{match_args => false})
    ).

direct_opts_override_test() ->
    Result = saiten_scorer_tool_calls:score(#{}, #{
        actual => [call(~"a", #{})],
        expected => [call(~"a", #{})]
    }),
    ?assertMatch(#{passed := true}, Result).

custom_path_test() ->
    Case = #{output => [call(~"a", #{})], expected => [call(~"a", #{})]},
    Result = saiten_scorer_tool_calls:score(Case, #{
        actual_path => [output], expected_path => [expected]
    }),
    ?assertMatch(#{passed := true}, Result).

via_run_test() ->
    Case = #{
        id => 1,
        output => done,
        metadata => #{
            tool_calls => [call(~"search", #{q => ~"x"})],
            expected_tool_calls => [call(~"search", #{q => ~"x"})]
        }
    },
    {ok, SC} = saiten:run(#{dataset => [Case], scorers => [saiten_scorer_tool_calls]}),
    ?assertMatch(#{passed := true}, SC).
