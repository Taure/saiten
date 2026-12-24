-module(saiten_scorer_tool_calls).
-moduledoc """
Deterministic scorer for an agent's tool-call sequence. Compares the *actual*
calls an agent made against the *expected* calls, by name and (optionally) args,
ordered or unordered.

Runtime-agnostic: a tool call is a normalised map `#{name => term(), args =>
map()}`. saiten does not parse any runtime's transcript - the caller supplies
the normalised lists on the case. By default the actual calls are read from
`metadata.tool_calls` and the expected from `metadata.expected_tool_calls`;
either source can be redirected with opts.

Opts:
- `actual => [tool_call()]` - the actual calls (overrides the field lookup).
- `expected => [tool_call()]` - the expected calls (overrides the field lookup).
- `actual_path => [term()]` - the key path into the case for the actual calls
  (default `[metadata, tool_calls]`).
- `expected_path => [term()]` - the key path for the expected calls (default
  `[metadata, expected_tool_calls]`).
- `ordered => boolean()` - require the same order (default `false`).
- `match_args => boolean()` - require args to match, not just the name (default
  `true`).
""".
-behaviour(saiten_scorer).

-export([score/2]).

-export_type([tool_call/0]).

-doc "A normalised tool call. A bare term in a call list is read as a name with no args.".
-type tool_call() :: #{name := term(), args => map(), term() => term()}.

-doc """
Score a case: passes when the actual tool calls match the expected ones. The
detail carries both lists after normalisation.

```erlang
1> saiten_scorer_tool_calls:score(
  #{metadata => #{tool_calls => [search, fetch], expected_tool_calls => [fetch, search]}},
  #{match_args => false}).
#{detail =>
      #{ordered => false,
        expected => [#{name => fetch},#{name => search}],
        actual => [#{name => search},#{name => fetch}],
        match_args => false},
  score => 1.0,passed => true}
2> saiten_scorer_tool_calls:score(
  #{},
  #{actual => [search, fetch], expected => [fetch, search],
    ordered => true, match_args => false}).
#{detail =>
      #{ordered => true,
        expected => [#{name => fetch},#{name => search}],
        actual => [#{name => search},#{name => fetch}],
        match_args => false},
  score => 0.0,passed => false}
```
""".
-spec score(saiten:eval_case(), map()) -> saiten:score().
score(Case, Opts) ->
    Actual = resolve(actual, actual_path, [metadata, tool_calls], Case, Opts),
    Expected = resolve(expected, expected_path, [metadata, expected_tool_calls], Case, Opts),
    Ordered = maps:get(ordered, Opts, false),
    MatchArgs = maps:get(match_args, Opts, true),
    A = [normalise(C, MatchArgs) || C <- Actual],
    E = [normalise(C, MatchArgs) || C <- Expected],
    Passed = compare(A, E, Ordered),
    saiten_scorer:bool(Passed, #{
        ordered => Ordered,
        match_args => MatchArgs,
        actual => A,
        expected => E
    }).

resolve(DirectKey, PathKey, Default, Case, Opts) ->
    case maps:get(DirectKey, Opts, undefined) of
        List when is_list(List) -> List;
        _ -> dig(maps:get(PathKey, Opts, Default), Case)
    end.

dig([], V) when is_list(V) ->
    V;
dig([], _V) ->
    [];
dig([K | Rest], M) when is_map(M), is_map_key(K, M) ->
    dig(Rest, maps:get(K, M));
dig(_Path, _Other) ->
    [].

normalise(#{name := Name} = Call, true) ->
    #{name => Name, args => maps:get(args, Call, #{})};
normalise(#{name := Name}, false) ->
    #{name => Name};
normalise(Name, true) ->
    #{name => Name, args => #{}};
normalise(Name, false) ->
    #{name => Name}.

compare(A, E, true) ->
    A =:= E;
compare(A, E, false) ->
    length(A) =:= length(E) andalso multiset_equal(A, E).

multiset_equal(A, E) ->
    lists:sort(A) =:= lists:sort(E).
