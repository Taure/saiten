-module(saiten_scorer_tests).
-include_lib("eunit/include/eunit.hrl").

c(Out, Exp) -> #{output => Out, expected => Exp}.

%% --- exact ---

exact_pass_test() ->
    ?assertMatch(#{passed := true}, saiten_scorer_exact:score(c(~"4", ~"4"), #{})).

exact_fail_test() ->
    ?assertMatch(#{passed := false}, saiten_scorer_exact:score(c(~"5", ~"4"), #{})).

exact_trim_test() ->
    ?assertMatch(#{passed := true}, saiten_scorer_exact:score(c(~"  4 ", ~"4"), #{trim => true})).

exact_ignore_case_test() ->
    ?assertMatch(
        #{passed := true}, saiten_scorer_exact:score(c(~"YES", ~"yes"), #{ignore_case => true})
    ).

exact_non_binary_test() ->
    ?assertMatch(#{passed := true}, saiten_scorer_exact:score(c(42, 42), #{})).

%% --- contains ---

contains_pass_test() ->
    ?assertMatch(#{passed := true}, saiten_scorer_contains:score(c(~"the answer is 4", ~"4"), #{})).

contains_fail_test() ->
    ?assertMatch(#{passed := false}, saiten_scorer_contains:score(c(~"nope", ~"4"), #{})).

contains_substring_opt_test() ->
    ?assertMatch(
        #{passed := true},
        saiten_scorer_contains:score(c(~"hello world", ~"ignored"), #{substring => ~"world"})
    ).

contains_ignore_case_test() ->
    ?assertMatch(
        #{passed := true},
        saiten_scorer_contains:score(c(~"HELLO", ~"hello"), #{ignore_case => true})
    ).

contains_non_binary_test() ->
    ?assertMatch(#{passed := false}, saiten_scorer_contains:score(c(123, ~"1"), #{})).

%% --- regex ---

regex_pass_test() ->
    ?assertMatch(
        #{passed := true},
        saiten_scorer_regex:score(#{output => ~"12345"}, #{pattern => ~"^[0-9]+$"})
    ).

regex_fail_test() ->
    ?assertMatch(
        #{passed := false},
        saiten_scorer_regex:score(#{output => ~"12a45"}, #{pattern => ~"^[0-9]+$"})
    ).

%% --- json ---

json_valid_test() ->
    ?assertMatch(#{passed := true}, saiten_scorer_json:score(#{output => ~"{\"a\":1}"}, #{})).

json_required_present_test() ->
    ?assertMatch(
        #{passed := true},
        saiten_scorer_json:score(#{output => ~"{\"a\":1,\"b\":2}"}, #{required_keys => [~"a", ~"b"]})
    ).

json_required_missing_test() ->
    ?assertMatch(
        #{passed := false, detail := #{missing := [~"b"]}},
        saiten_scorer_json:score(#{output => ~"{\"a\":1}"}, #{required_keys => [~"a", ~"b"]})
    ).

json_invalid_test() ->
    ?assertMatch(#{passed := false}, saiten_scorer_json:score(#{output => ~"not json"}, #{})).

%% --- numeric ---

numeric_binary_parse_test() ->
    ?assertMatch(#{passed := true}, saiten_scorer_numeric:score(#{output => ~"4"}, #{equals => 4})).

numeric_float_range_test() ->
    ?assertMatch(
        #{passed := true},
        saiten_scorer_numeric:score(#{output => 3.5}, #{min => 3, max => 4})
    ).

numeric_out_of_range_test() ->
    ?assertMatch(
        #{passed := false},
        saiten_scorer_numeric:score(#{output => 9}, #{min => 0, max => 5})
    ).

numeric_tolerance_test() ->
    ?assertMatch(
        #{passed := true},
        saiten_scorer_numeric:score(#{output => ~"4.05"}, #{equals => 4.0, tolerance => 0.1})
    ).

numeric_not_a_number_test() ->
    ?assertMatch(
        #{passed := false}, saiten_scorer_numeric:score(#{output => ~"abc"}, #{equals => 1})
    ).

numeric_trailing_garbage_test() ->
    ?assertMatch(
        #{passed := false, detail := #{error := not_a_number}},
        saiten_scorer_numeric:score(#{output => ~"1.5abc"}, #{equals => 1.5})
    ).

numeric_invalid_utf8_test() ->
    ?assertMatch(
        #{passed := false, detail := #{error := not_a_number}},
        saiten_scorer_numeric:score(#{output => <<255, 254>>}, #{equals => 1})
    ).

numeric_trimmed_float_test() ->
    ?assertMatch(
        #{passed := true, detail := #{value := 2.5}},
        saiten_scorer_numeric:score(#{output => ~" 2.5\n"}, #{equals => 2.5})
    ).
