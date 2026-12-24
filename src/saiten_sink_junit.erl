-module(saiten_sink_junit).
-moduledoc """
Writes a scorecard as JUnit XML - the format CI servers natively render as a
test report. One `<testsuite>` for the suite, one `<testcase>` per case. A failed
case carries a `<failure>` with the per-scorer detail; a case whose target
errored carries an `<error>`.

Timing: the suite `time` is the run's wall-clock duration; each case `time` is
its per-case latency (`duration_ms` on the case scorecard) when present, else
`0`. The values are seconds, as JUnit expects.

Opts:
- `path => file:name_all()` - the file to write (required).
""".
-behaviour(saiten_sink).

-export([write/2, render/1]).

-doc false.
-spec write(saiten:scorecard(), map()) -> ok | {error, term()}.
write(Scorecard, Opts) ->
    Path = maps:get(path, Opts),
    file:write_file(Path, render(Scorecard)).

-doc "Render a scorecard to JUnit XML as a binary.".
-spec render(saiten:scorecard()) -> binary().
render(Scorecard) ->
    Name = maps:get(name, Scorecard, unnamed),
    Cases = maps:get(cases, Scorecard, []),
    Summary = maps:get(summary, Scorecard, #{}),
    N = maps:get(n, Summary, length(Cases)),
    NPassed = maps:get(n_passed, Summary, 0),
    Failures = count_failures(Cases),
    NErrors = N - NPassed - Failures,
    DurationS = ms_to_s(maps:get(duration_ms, Summary, 0)),
    Body = [testcase(C, Name) || C <- Cases],
    Header = ~"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n",
    Open = iolist_to_binary([
        ~"<testsuite name=\"",
        attr(to_bin(Name)),
        ~"\" tests=\"",
        integer_to_binary(N),
        ~"\" failures=\"",
        integer_to_binary(Failures),
        ~"\" errors=\"",
        integer_to_binary(max(0, NErrors)),
        ~"\" time=\"",
        DurationS,
        ~"\">\n"
    ]),
    iolist_to_binary([Header, Open, Body, ~"</testsuite>\n"]).

count_failures(Cases) ->
    length([1 || C <- Cases, is_failure(C)]).

is_failure(#{passed := true}) -> false;
is_failure(#{error := _}) -> false;
is_failure(_) -> true.

testcase(Case, SuiteName) ->
    Id = to_bin(maps:get(id, Case, ~"")),
    TimeS = ms_to_s(maps:get(duration_ms, Case, 0)),
    Open = [
        ~"  <testcase name=\"",
        attr(Id),
        ~"\" classname=\"",
        attr(to_bin(SuiteName)),
        ~"\" time=\"",
        TimeS,
        ~"\""
    ],
    case Case of
        #{error := Reason} ->
            [Open, ~">\n", error_el(Reason), ~"  </testcase>\n"];
        #{passed := true} ->
            [Open, ~"/>\n"];
        _ ->
            [Open, ~">\n", failure_el(maps:get(scores, Case, [])), ~"  </testcase>\n"]
    end.

failure_el(Scores) ->
    Failed = [S || #{passed := false} = S <- Scores],
    Msg = attr(summarise_failed(Failed)),
    Text = text(detail_text(Failed)),
    [~"    <failure message=\"", Msg, ~"\">", Text, ~"</failure>\n"].

error_el(Reason) ->
    [
        ~"    <error message=\"",
        attr(to_bin(error_kind(Reason))),
        ~"\">",
        text(to_bin(Reason)),
        ~"</error>\n"
    ].

error_kind(Reason) when is_tuple(Reason) -> element(1, Reason);
error_kind(Reason) -> Reason.

summarise_failed([]) ->
    ~"case failed";
summarise_failed(Failed) ->
    Names = [atom_to_binary(maps:get(scorer, S)) || S <- Failed],
    iolist_to_binary([~"failed scorers: ", lists:join(~", ", Names)]).

detail_text(Failed) ->
    iolist_to_binary(
        lists:join(~"\n", [
            iolist_to_binary([
                atom_to_binary(maps:get(scorer, S)),
                ~": ",
                to_bin(maps:get(detail, S, undefined))
            ])
         || S <- Failed
        ])
    ).

ms_to_s(Ms) when is_number(Ms) ->
    iolist_to_binary(io_lib:format("~.3f", [Ms / 1000])).

to_bin(B) when is_binary(B) -> B;
to_bin(A) when is_atom(A) -> atom_to_binary(A);
to_bin(I) when is_integer(I) -> integer_to_binary(I);
to_bin(F) when is_float(F) -> float_to_binary(F, [{decimals, 6}, compact]);
to_bin(Other) -> iolist_to_binary(io_lib:format("~tp", [Other])).

attr(B) -> binary:replace(text(B), ~"\"", ~"&quot;", [global]).

text(B) ->
    B1 = binary:replace(B, ~"&", ~"&amp;", [global]),
    B2 = binary:replace(B1, ~"<", ~"&lt;", [global]),
    binary:replace(B2, ~">", ~"&gt;", [global]).
