-module(saiten_sink_junit_tests).
-include_lib("eunit/include/eunit.hrl").

scorecard() ->
    #{
        name => arithmetic,
        cases => [
            #{id => 1, passed => true, duration_ms => 12, scores => []},
            #{
                id => 2,
                passed => false,
                duration_ms => 8,
                scores => [
                    #{scorer => saiten_scorer_exact, passed => false, detail => #{got => ~"5"}}
                ]
            },
            #{id => 3, passed => false, error => {target_crash, error, boom, []}}
        ],
        summary => #{n => 3, n_passed => 1, duration_ms => 100},
        passed => false
    }.

render_root_test() ->
    Xml = saiten_sink_junit:render(scorecard()),
    ?assert(is_binary(Xml)),
    ?assertMatch({_, _}, binary:match(Xml, ~"<?xml version=\"1.0\"")),
    ?assertMatch({_, _}, binary:match(Xml, ~"tests=\"3\"")),
    ?assertMatch({_, _}, binary:match(Xml, ~"failures=\"1\"")),
    ?assertMatch({_, _}, binary:match(Xml, ~"errors=\"1\"")).

render_passed_case_self_closes_test() ->
    Xml = saiten_sink_junit:render(scorecard()),
    ?assertMatch(
        {_, _}, binary:match(Xml, ~"name=\"1\" classname=\"arithmetic\" time=\"0.012\"/>")
    ).

render_failure_element_test() ->
    Xml = saiten_sink_junit:render(scorecard()),
    ?assertMatch(
        {_, _}, binary:match(Xml, ~"<failure message=\"failed scorers: saiten_scorer_exact\"")
    ).

render_error_element_test() ->
    Xml = saiten_sink_junit:render(scorecard()),
    ?assertMatch({_, _}, binary:match(Xml, ~"<error message=\"target_crash\"")).

render_suite_time_seconds_test() ->
    Xml = saiten_sink_junit:render(scorecard()),
    ?assertMatch({_, _}, binary:match(Xml, ~"time=\"0.100\"")).

escapes_special_chars_test() ->
    SC = #{
        name => ~"a&b",
        cases => [
            #{
                id => ~"<x>",
                passed => false,
                scores => [
                    #{
                        scorer => saiten_scorer_exact,
                        score => 0.0,
                        passed => false,
                        detail => ~"a<b>&\"c"
                    }
                ]
            }
        ],
        summary => #{
            n => 1,
            n_passed => 0,
            pass_rate => 0.0,
            mean_score => 0.0,
            by_scorer => #{},
            duration_ms => 0
        },
        threshold => #{},
        dataset_hash => ~"",
        passed => false,
        generated_at => 0
    },
    Xml = saiten_sink_junit:render(SC),
    ?assertMatch({_, _}, binary:match(Xml, ~"name=\"a&amp;b\"")),
    ?assertMatch({_, _}, binary:match(Xml, ~"&lt;x&gt;")),
    ?assertEqual(nomatch, binary:match(Xml, ~"a<b>&\"c")).

write_to_file_test() ->
    Path = filename:join(test_dir(), "junit.xml"),
    ok = saiten_sink_junit:write(scorecard(), #{path => Path}),
    {ok, Bin} = file:read_file(Path),
    ?assertMatch({_, _}, binary:match(Bin, ~"<testsuite")),
    file:delete(Path).

via_run_test() ->
    Path = filename:join(test_dir(), "junit_run.xml"),
    {ok, _} = saiten:run(#{
        name => suite,
        dataset => [#{id => 1, output => ~"4", expected => ~"4"}],
        scorers => [saiten_scorer_exact],
        sinks => [{saiten_sink_junit, #{path => Path}}]
    }),
    {ok, Bin} = file:read_file(Path),
    ?assertMatch({_, _}, binary:match(Bin, ~"<testsuite name=\"suite\"")),
    file:delete(Path).

test_dir() ->
    Dir = filename:join("/tmp", "saiten_junit_test"),
    ok = filelib:ensure_path(Dir),
    Dir.
