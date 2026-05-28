-module(saiten_io_tests).
-include_lib("eunit/include/eunit.hrl").

tmp_dir() ->
    case os:getenv("TMPDIR") of
        false -> "/tmp";
        D -> D
    end.

tmp_file(Ext) ->
    Name = "saiten_test_" ++ integer_to_list(erlang:unique_integer([positive])) ++ Ext,
    filename:join(tmp_dir(), Name).

with_file(Content, Ext, Fun) ->
    Path = tmp_file(Ext),
    ok = file:write_file(Path, Content),
    try
        Fun(Path)
    after
        _ = file:delete(Path)
    end.

%% --- dataset: json array ---

dataset_json_array_test() ->
    Json = ~"[{\"input\":\"2 + 2\",\"expected\":\"4\"},{\"input\":\"a\",\"expected\":\"b\"}]",
    with_file(Json, ".json", fun(Path) ->
        {ok, Cases} = saiten_dataset_json:load(#{path => Path}),
        ?assertEqual(2, length(Cases)),
        ?assertMatch([#{input := ~"2 + 2", expected := ~"4"} | _], Cases)
    end).

dataset_jsonl_test() ->
    Jsonl = ~"{\"input\":\"x\",\"expected\":\"y\"}\n{\"input\":\"p\",\"expected\":\"q\"}\n",
    with_file(Jsonl, ".jsonl", fun(Path) ->
        {ok, Cases} = saiten_dataset_json:load(#{path => Path}),
        ?assertEqual(2, length(Cases)),
        ?assertMatch([#{input := ~"x"}, #{input := ~"p"}], Cases)
    end).

dataset_json_missing_file_test() ->
    ?assertMatch(
        {error, {read, _, enoent}}, saiten_dataset_json:load(#{path => "/no/such/file.json"})
    ).

%% --- sink: console ---

sink_console_test() ->
    {ok, SC} = saiten:run(#{
        dataset => [#{id => 1, output => ~"a", expected => ~"a"}],
        scorers => [saiten_scorer_exact]
    }),
    ?assertEqual(ok, saiten_sink_console:write(SC, #{})).

%% --- sink: json round-trip + compare ---

sink_json_roundtrip_test() ->
    {ok, SC} = saiten:run(#{
        name => roundtrip,
        dataset => [#{id => 1, output => ~"a", expected => ~"a"}],
        scorers => [saiten_scorer_exact]
    }),
    Path = tmp_file(".json"),
    try
        ok = saiten_sink_json:write(SC, #{path => Path}),
        {ok, Bin} = file:read_file(Path),
        _ = json:decode(Bin),
        {ok, Baseline} = saiten_sink_json:read(Path),
        ?assertEqual(ok, saiten:compare(Baseline, SC, #{}))
    after
        _ = file:delete(Path)
    end.

%% crash detail must not break json encoding
sink_json_encodes_crash_detail_test() ->
    {ok, SC} = saiten:run(#{
        dataset => [#{id => 1, output => ~"a", expected => ~"a"}],
        scorers => [crash_scorer]
    }),
    Path = tmp_file(".json"),
    try
        ?assertEqual(ok, saiten_sink_json:write(SC, #{path => Path})),
        {ok, Bin} = file:read_file(Path),
        ?assert(is_map(json:decode(Bin)))
    after
        _ = file:delete(Path)
    end.

%% sink wired through the suite
suite_writes_sink_test() ->
    Path = tmp_file(".json"),
    try
        {ok, _SC} = saiten:run(#{
            dataset => [#{id => 1, output => ~"a", expected => ~"a"}],
            scorers => [saiten_scorer_exact],
            sinks => [{saiten_sink_json, #{path => Path}}]
        }),
        ?assert(filelib:is_file(Path))
    after
        _ = file:delete(Path)
    end.
