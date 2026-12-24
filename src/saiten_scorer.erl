-module(saiten_scorer).
-moduledoc """
Behaviour for scorers. A scorer grades one scored case (a case with its
`output` filled in) and returns a `t:saiten:score/0`.

`score/2` receives the case and the `Opts` map from the scorer reference
(`{Mod, Opts}`, or `#{}` when referenced bare as `Mod`). Return a `score` in
`0.0..1.0` and a `passed` boolean; deterministic scorers set `score` to mirror
`passed`. Use `bool/1` / `bool/2` to build the result.
""".

-export([resolve/1, run/2, bool/1, bool/2]).

-doc "Grade a scored case. `Opts` comes from the scorer reference, `#{}` when bare.".
-callback score(saiten:eval_case(), Opts :: map()) -> saiten:score().

-doc "Normalise a scorer reference to `{Module, Opts}`.".
-spec resolve(saiten:scorer_ref()) -> {module(), map()}.
resolve({Mod, Opts}) when is_atom(Mod), is_map(Opts) -> {Mod, Opts};
resolve(Mod) when is_atom(Mod) -> {Mod, #{}}.

-doc "Run a scorer reference against a scored case.".
-spec run(saiten:scorer_ref(), saiten:eval_case()) -> saiten:score().
run(Ref, Case) ->
    {Mod, Opts} = resolve(Ref),
    Mod:score(Case, Opts).

-doc "Build a binary (pass/fail) score result.".
-spec bool(boolean()) -> saiten:score().
bool(Passed) -> #{score => score_of(Passed), passed => Passed}.

-doc "Build a binary score result carrying a detail term.".
-spec bool(boolean(), term()) -> saiten:score().
bool(Passed, Detail) -> #{score => score_of(Passed), passed => Passed, detail => Detail}.

-spec score_of(boolean()) -> float().
score_of(true) -> 1.0;
score_of(false) -> 0.0.
