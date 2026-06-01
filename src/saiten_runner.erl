-module(saiten_runner).
-moduledoc """
The parallel suite runner. Fans cases across a bounded pool of monitored
workers, runs the target then every scorer per case, and assembles the
scorecard. A crash in a target or a scorer fails one case with the reason
recorded; it never takes down the run.
""".

-export([run/6]).

-spec run(
    term(), [saiten:eval_case()], Target, [saiten:scorer_ref()], saiten:threshold(), pos_integer()
) ->
    saiten:scorecard()
when
    Target :: fun((saiten:eval_case()) -> saiten:output()) | undefined.
run(Name, Cases, Target, Scorers, Threshold, Concurrency) ->
    Start = erlang:monotonic_time(millisecond),
    Eval = fun(Case) -> eval_case(Case, Target, Scorers) end,
    Results = pmap(Eval, Cases, max(1, Concurrency)),
    CaseScores = lists:zipwith(fun finalise/2, Cases, Results),
    DurationMs = erlang:monotonic_time(millisecond) - Start,
    Summary = summarise(CaseScores, Scorers, DurationMs),
    #{
        name => Name,
        cases => CaseScores,
        summary => Summary,
        threshold => Threshold,
        passed => gate(Summary, Threshold),
        generated_at => erlang:system_time(second)
    }.

%% --- per-case evaluation ---

eval_case(Case0, Target, Scorers) ->
    Case = ensure_id(Case0),
    case produce_output(Case, Target) of
        {ok, Output} ->
            Scored = Case#{output => Output},
            Scores = [score_one(Ref, Scored) || Ref <- Scorers],
            Passed = Scores =/= [] andalso lists:all(fun(#{passed := P}) -> P end, Scores),
            Base = base(Scored),
            Base#{scores => Scores, passed => Passed};
        {error, Reason} ->
            Base = base(Case),
            Base#{scores => [], passed => false, error => Reason}
    end.

produce_output(Case, undefined) ->
    case Case of
        #{output := Output} -> {ok, Output};
        _ -> {error, no_output}
    end;
produce_output(Case, Target) when is_function(Target, 1) ->
    try
        {ok, Target(Case)}
    catch
        Class:Reason:St -> {error, {target_crash, Class, Reason, St}}
    end.

score_one(Ref, Case) ->
    {Mod, _Opts} = saiten_scorer:resolve(Ref),
    try
        #{score := S, passed := P} = Result = saiten_scorer:run(Ref, Case),
        #{scorer => Mod, score => S, passed => P, detail => maps:get(detail, Result, undefined)}
    catch
        Class:Reason:St ->
            #{
                scorer => Mod,
                score => 0.0,
                passed => false,
                detail => {scorer_crash, Class, Reason, St}
            }
    end.

ensure_id(#{id := _} = Case) -> Case;
ensure_id(Case) -> Case#{id => erlang:unique_integer([positive, monotonic])}.

base(Case) ->
    maps:with([id, input, expected, output, metadata], Case).

finalise(_Case, Result) when is_map(Result) ->
    Result;
finalise(Case, {error, Reason}) ->
    Base = base(ensure_id(Case)),
    Base#{scores => [], passed => false, error => {worker_down, Reason}}.

%% --- summary + gate ---

summarise(CaseScores, Scorers, DurationMs) ->
    N = length(CaseScores),
    NPassed = length([1 || #{passed := true} <- CaseScores]),
    Passes = [pass_indicator(C) || C <- CaseScores],
    CaseMeans = [mean_case_score(C) || C <- CaseScores],
    #{
        n => N,
        n_passed => NPassed,
        pass_rate => ratio(NPassed, N),
        mean_score => mean(CaseMeans),
        pass_rate_ci => saiten_stats:bootstrap_ci(Passes),
        mean_score_ci => saiten_stats:bootstrap_ci(CaseMeans),
        by_scorer => by_scorer(CaseScores, Scorers),
        duration_ms => DurationMs
    }.

pass_indicator(#{passed := true}) -> 1.0;
pass_indicator(_) -> 0.0.

mean_case_score(#{scores := []}) -> 0.0;
mean_case_score(#{scores := Scores}) -> mean([S || #{score := S} <- Scores]).

by_scorer(CaseScores, Scorers) ->
    Mods = lists:uniq([element(1, saiten_scorer:resolve(R)) || R <- Scorers]),
    #{Mod => scorer_stats(Mod, CaseScores) || Mod <- Mods}.

scorer_stats(Mod, CaseScores) ->
    Scores = [
        S
     || C <- CaseScores, S <- maps:get(scores, C, []), maps:get(scorer, S) =:= Mod
    ],
    N = length(Scores),
    NPassed = length([1 || #{passed := true} <- Scores]),
    #{
        n => N,
        n_passed => NPassed,
        pass_rate => ratio(NPassed, N),
        mean_score => mean([V || #{score := V} <- Scores])
    }.

gate(#{pass_rate := PR, mean_score := MS}, Threshold) ->
    MinPR = maps:get(min_pass_rate, Threshold, 1.0),
    MinMS = maps:get(min_mean_score, Threshold, undefined),
    PR >= MinPR andalso (MinMS =:= undefined orelse MS >= MinMS).

mean([]) -> 0.0;
mean(Xs) -> lists:sum(Xs) / length(Xs).

ratio(_, 0) -> 0.0;
ratio(A, B) -> A / B.

%% --- bounded parallel map (order-preserving, crash-capturing) ---

pmap(_Fun, [], _Max) ->
    [];
pmap(Fun, List, Max) ->
    Parent = self(),
    Indexed = lists:enumerate(List),
    Results = pmap_loop(Parent, Fun, Indexed, Max, #{}, #{}),
    [maps:get(Pos, Results) || {Pos, _Item} <- Indexed].

pmap_loop(Parent, Fun, [{Pos, Item} | Rest], Slots, Active, Results) when Slots > 0 ->
    {Pid, Ref} = spawn_monitor(fun() -> Parent ! {saiten_result, self(), run_fun(Fun, Item)} end),
    pmap_loop(Parent, Fun, Rest, Slots - 1, Active#{Pid => {Pos, Ref}}, Results);
pmap_loop(_Parent, _Fun, [], _Slots, Active, Results) when map_size(Active) =:= 0 ->
    Results;
pmap_loop(Parent, Fun, Pending, Slots, Active, Results) ->
    receive
        {saiten_result, Pid, R} ->
            {Pos, Ref} = maps:get(Pid, Active),
            demonitor(Ref, [flush]),
            pmap_loop(Parent, Fun, Pending, Slots + 1, maps:remove(Pid, Active), Results#{Pos => R});
        %% Defence-in-depth: target/scorer crashes are caught in run_fun, so this
        %% only fires when a worker dies without sending a result (e.g. an
        %% untrappable kill).
        {'DOWN', _DownRef, process, Pid, Reason} ->
            case maps:take(Pid, Active) of
                {{Pos, _Ref}, Active1} ->
                    pmap_loop(Parent, Fun, Pending, Slots + 1, Active1, Results#{
                        Pos => {error, Reason}
                    });
                error ->
                    pmap_loop(Parent, Fun, Pending, Slots, Active, Results)
            end
    end.

run_fun(Fun, Item) ->
    try
        Fun(Item)
    catch
        Class:Reason:St -> {error, {fun_crash, Class, Reason, St}}
    end.
