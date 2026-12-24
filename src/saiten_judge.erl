-module(saiten_judge).
-moduledoc """
Behaviour for LLM-as-judge backends. A judge reads a case (the input, the
produced output, an optional reference, and the scorer's criteria) and returns
a `t:verdict/0`.

saiten ships no LLM client: a judge implementation builds its own prompt, calls
its own model, and parses the response. The `Opts` map (from the `{Mod, Opts}`
reference) carries model, credentials, and the like. `saiten_judge_stub` is the
deterministic reference used in tests; the getting-started guide shows a judge
that wraps a `gakudan_llm` backend.
""".

-export([resolve/1, run/2]).

-export_type([request/0, verdict/0, ref/0]).

-doc "What a judge sees: the case `input`, `output` and `expected`, and the scorer's `criteria`.".
-type request() :: #{
    input => term(),
    output => term(),
    expected => term(),
    criteria => binary()
}.

-doc """
A judge result: a `score`, an optional `passed` and an optional `reason`. When
`passed` is absent, `saiten_scorer_judge` compares `score` with its
`pass_threshold`.
""".
-type verdict() :: #{score := number(), passed => boolean(), reason => binary()}.

-doc "A judge module, bare or as `{Module, Opts}`.".
-type ref() :: module() | {module(), map()}.

-doc "Judge one request. `Opts` comes from the judge reference.".
-callback judge(request(), Opts :: map()) -> {ok, verdict()} | {error, term()}.

-doc "Normalise a judge reference to `{Module, Opts}`.".
-spec resolve(ref()) -> {module(), map()}.
resolve({Mod, Opts}) when is_atom(Mod), is_map(Opts) -> {Mod, Opts};
resolve(Mod) when is_atom(Mod) -> {Mod, #{}}.

-doc "Run a judge reference against a request.".
-spec run(ref(), request()) -> {ok, verdict()} | {error, term()}.
run(Ref, Request) ->
    {Mod, Opts} = resolve(Ref),
    Mod:judge(Request, Opts).
