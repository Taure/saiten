-module(saiten_dataset).
-moduledoc """
Behaviour for case sources. `load/1` returns the cases for a suite given the
`Opts` map from the dataset reference. A dataset reference may also be an inline
list of cases, which `load/1` returns directly.
""".

-export([load/1]).

-doc "Return the cases for a suite. `Opts` comes from the dataset reference, `#{}` when bare.".
-callback load(Opts :: map()) -> {ok, [saiten:eval_case()]} | {error, term()}.

-doc "Load cases from a dataset reference or an inline list of cases.".
-spec load(saiten:dataset_ref()) -> {ok, [saiten:eval_case()]} | {error, term()}.
load(Cases) when is_list(Cases) ->
    {ok, Cases};
load({Mod, Opts}) when is_atom(Mod), is_map(Opts) ->
    Mod:load(Opts);
load(Mod) when is_atom(Mod) ->
    Mod:load(#{}).
