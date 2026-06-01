# Architecture Decision Records

The decision log for saiten. Each ADR captures the *why* behind a behaviour,
backend, or contract - the context an agent or contributor needs before
changing it.

## When to write one

Write a new ADR for any new behaviour, backend, or change to an existing
contract (a behaviour callback, a public API shape, a persisted format). Small
fixes and refactors that preserve contracts do not need one.

Use the [Nygard format](https://github.com/joelparkerhenderson/architecture-decision-record):
**Context** (the forces), **Decision** (what we chose), **Consequences** (the
trade-offs). Number sequentially; never rewrite a merged ADR - supersede it
with a new one.

## Index

| ADR | Title |
| --- | --- |
| [0001](0001-eval-primitives.md) | Eval primitives |
| [0002](0002-llm-judge.md) | LLM-as-judge scorer |
| [0003](0003-self-consistency.md) | Self-consistency for the judge path |
| [0004](0004-bootstrap-confidence-intervals.md) | Bootstrap confidence intervals |
| [0005](0005-per-scorer-gate.md) | Per-scorer thresholds and weighting |
| [0006](0006-latency-and-dataset-hash.md) | Per-case latency, dataset hash, assert_no_regression/1 |
