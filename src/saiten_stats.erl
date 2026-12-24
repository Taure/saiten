-module(saiten_stats).
-moduledoc """
Pure statistics for the summary: a deterministic bootstrap confidence interval.

The bootstrap resamples the per-case values with replacement many times,
computes the statistic (here always the mean) on each resample, and takes the
empirical percentiles as the interval. It is distribution-free, which suits the
small, non-normal samples an eval suite produces.

Determinism: the resampling uses a fixed-seed `rand` state, so the same sample
always yields the same interval. That keeps the scorecard reproducible and the
gate stable across runs.
""".

-export([bootstrap_ci/1, bootstrap_ci/2, mean/1]).

-export_type([ci/0, opts/0]).

-doc "A confidence interval as `{Lo, Hi}`.".
-type ci() :: {Lo :: float(), Hi :: float()}.

-doc """
Bootstrap options: `resamples` (default `1000`), `confidence` (default `0.95`)
and the `rand` `seed` (default `{1, 2, 3}`).
""".
-type opts() :: #{
    resamples => pos_integer(),
    confidence => float(),
    seed => {integer(), integer(), integer()}
}.

-define(DEFAULT_RESAMPLES, 1000).
-define(DEFAULT_CONFIDENCE, 0.95).
-define(DEFAULT_SEED, {1, 2, 3}).

-doc "Bootstrap CI of the mean with default options.".
-spec bootstrap_ci([number()]) -> ci().
bootstrap_ci(Xs) ->
    bootstrap_ci(Xs, #{}).

-doc """
Bootstrap CI of the mean of `Xs`. Returns `{Lo, Hi}`. An empty sample yields
`{0.0, 0.0}`; a singleton yields `{X, X}` (the bootstrap is degenerate there).
""".
-spec bootstrap_ci([number()], opts()) -> ci().
bootstrap_ci([], _Opts) ->
    {0.0, 0.0};
bootstrap_ci([X], _Opts) ->
    F = float(X),
    {F, F};
bootstrap_ci(Xs, Opts) ->
    R = maps:get(resamples, Opts, ?DEFAULT_RESAMPLES),
    Conf = maps:get(confidence, Opts, ?DEFAULT_CONFIDENCE),
    Seed = maps:get(seed, Opts, ?DEFAULT_SEED),
    State0 = rand:seed_s(exsss, Seed),
    Vec = list_to_tuple(Xs),
    N = tuple_size(Vec),
    {Means, _State} = resample_means(R, Vec, N, State0, []),
    Sorted = lists:sort(Means),
    Alpha = (1.0 - Conf) / 2.0,
    {percentile(Sorted, Alpha), percentile(Sorted, 1.0 - Alpha)}.

-doc "Arithmetic mean; `0.0` on the empty list.".
-spec mean([number()]) -> float().
mean([]) -> 0.0;
mean(Xs) -> lists:sum(Xs) / length(Xs).

resample_means(0, _Vec, _N, State, Acc) ->
    {Acc, State};
resample_means(R, Vec, N, State, Acc) ->
    {Sum, State1} = sample_sum(N, Vec, N, State, 0),
    resample_means(R - 1, Vec, N, State1, [Sum / N | Acc]).

sample_sum(0, _Vec, _N, State, Sum) ->
    {Sum, State};
sample_sum(K, Vec, N, State, Sum) ->
    {I, State1} = rand:uniform_s(N, State),
    sample_sum(K - 1, Vec, N, State1, Sum + element(I, Vec)).

percentile(Sorted, P) ->
    N = length(Sorted),
    Rank = P * (N - 1),
    Lo = trunc(Rank),
    Frac = Rank - Lo,
    A = lists:nth(Lo + 1, Sorted),
    case Lo + 1 >= N of
        true -> float(A);
        false -> float(A) + Frac * (lists:nth(Lo + 2, Sorted) - A)
    end.
