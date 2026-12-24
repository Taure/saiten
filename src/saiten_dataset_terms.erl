-module(saiten_dataset_terms).
-moduledoc """
An inline dataset: the cases are given directly in `opts.cases`.

Opts:
- `cases => [saiten:eval_case()]` - the cases (default `[]`).
""".
-behaviour(saiten_dataset).

-export([load/1]).

-doc false.
-spec load(map()) -> {ok, [saiten:eval_case()]}.
load(Opts) ->
    {ok, maps:get(cases, Opts, [])}.
