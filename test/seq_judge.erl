-module(seq_judge).
-behaviour(saiten_judge).

-export([judge/2, start/1, stop/0]).

start(Verdicts) ->
    _ = stop(),
    Pid = spawn(fun() -> loop(Verdicts) end),
    register(?MODULE, Pid),
    ok.

stop() ->
    case whereis(?MODULE) of
        undefined ->
            ok;
        Pid ->
            exit(Pid, kill),
            ok
    end.

loop([V | Rest]) ->
    receive
        {next, From} ->
            From ! {verdict, V},
            loop(
                case Rest of
                    [] -> [V];
                    _ -> Rest
                end
            )
    end.

judge(_Request, _Opts) ->
    ?MODULE ! {next, self()},
    receive
        {verdict, V} -> {ok, V}
    after 1000 -> {error, timeout}
    end.
