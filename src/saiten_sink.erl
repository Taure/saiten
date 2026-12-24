-module(saiten_sink).
-moduledoc """
Behaviour for scorecard sinks. `write/2` is given a completed scorecard and the
`Opts` map from the sink reference, and persists or reports it.
""".

-export([write/2]).

-doc "Persist or report a completed scorecard. `Opts` comes from the sink reference, `#{}` when bare.".
-callback write(saiten:scorecard(), Opts :: map()) -> ok | {error, term()}.

-doc "Write a scorecard via a sink reference.".
-spec write(saiten:sink_ref(), saiten:scorecard()) -> ok | {error, term()}.
write({Mod, Opts}, Scorecard) when is_atom(Mod), is_map(Opts) ->
    Mod:write(Scorecard, Opts);
write(Mod, Scorecard) when is_atom(Mod) ->
    Mod:write(Scorecard, #{}).
