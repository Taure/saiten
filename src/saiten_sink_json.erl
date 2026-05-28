-module(saiten_sink_json).
-moduledoc """
Writes a scorecard to a file as JSON, and reads one back.

Terms that JSON cannot represent (tuples in crash details, references) are
stringified, so the written file is always valid JSON. `read/1` reconstructs the
subset of the scorecard that `saiten:compare/3` needs (name, passed, summary).

Opts:
- `path => file:name_all()` - the file to write (required).
""".
-behaviour(saiten_sink).

-export([write/2, read/1]).

-spec write(saiten:scorecard(), map()) -> ok | {error, term()}.
write(Scorecard, Opts) ->
    Path = maps:get(path, Opts),
    file:write_file(Path, json:encode(to_json_safe(Scorecard))).

-doc "Read a previously written scorecard back for baseline comparison.".
-spec read(file:name_all()) -> {ok, saiten:comparable()} | {error, term()}.
read(Path) ->
    case file:read_file(Path) of
        {ok, Bin} ->
            try
                {ok, from_json(json:decode(Bin))}
            catch
                _:Reason -> {error, {json, Reason}}
            end;
        {error, Reason} ->
            {error, {read, Path, Reason}}
    end.

%% --- encode ---

to_json_safe(M) when is_map(M) ->
    maps:from_list([{key(K), to_json_safe(V)} || K := V <- M]);
to_json_safe(L) when is_list(L) ->
    [to_json_safe(E) || E <- L];
to_json_safe(B) when is_binary(B) ->
    B;
to_json_safe(N) when is_number(N) ->
    N;
to_json_safe(true) ->
    true;
to_json_safe(false) ->
    false;
to_json_safe(null) ->
    null;
to_json_safe(undefined) ->
    null;
to_json_safe(A) when is_atom(A) ->
    atom_to_binary(A);
to_json_safe(Other) ->
    iolist_to_binary(io_lib:format("~tp", [Other])).

key(K) when is_atom(K) -> atom_to_binary(K);
key(K) when is_binary(K) -> K;
key(K) -> iolist_to_binary(io_lib:format("~tp", [K])).

%% --- decode (compare subset) ---

from_json(M) when is_map(M) ->
    Summary = maps:get(~"summary", M, #{}),
    #{
        name => maps:get(~"name", M, unnamed),
        passed => maps:get(~"passed", M, false),
        summary => #{
            n => round(num(maps:get(~"n", Summary, 0))),
            n_passed => round(num(maps:get(~"n_passed", Summary, 0))),
            pass_rate => num(maps:get(~"pass_rate", Summary, 0)),
            mean_score => num(maps:get(~"mean_score", Summary, 0)),
            by_scorer => #{},
            duration_ms => 0
        }
    }.

num(N) when is_number(N) -> float(N);
num(_) -> 0.0.
