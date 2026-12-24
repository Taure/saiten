-module(saiten_dataset_json).
-moduledoc """
Loads cases from a JSON file. A `.json` file is read as a JSON array of case
objects; a `.jsonl` file is read as one case object per line. Object keys map to
case fields: `id`, `input`, `expected`, `output`, `metadata`.

Opts:
- `path => file:name_all()` - the file to read (required).
""".
-behaviour(saiten_dataset).

-export([load/1]).

-define(FIELDS, [id, input, expected, output, metadata]).

-doc false.
-spec load(map()) -> {ok, [saiten:eval_case()]} | {error, term()}.
load(Opts) ->
    Path = maps:get(path, Opts),
    case file:read_file(Path) of
        {ok, Bin} -> parse(Path, Bin);
        {error, Reason} -> {error, {read, Path, Reason}}
    end.

parse(Path, Bin) ->
    case is_jsonl(Path) of
        true -> parse_jsonl(Bin);
        false -> parse_array(Bin)
    end.

is_jsonl(Path) ->
    Ext = filename:extension(Path),
    Ext =:= ".jsonl" orelse Ext =:= ~".jsonl".

parse_array(Bin) ->
    try json:decode(Bin) of
        Items when is_list(Items) -> {ok, [to_case(I) || I <- Items]};
        _ -> {error, not_an_array}
    catch
        _:Reason -> {error, {json, Reason}}
    end.

parse_jsonl(Bin) ->
    Lines = [L || L <- binary:split(Bin, ~"\n", [global]), string:trim(L) =/= ~""],
    try
        {ok, [to_case(json:decode(L)) || L <- Lines]}
    catch
        _:Reason -> {error, {json, Reason}}
    end.

to_case(Obj) when is_map(Obj) ->
    maps:from_list([{F, V} || F <- ?FIELDS, {ok, V} <- [maps:find(atom_to_binary(F), Obj)]]);
to_case(Other) ->
    error({invalid_case, Other}).
