# AGENTS.md

Working agreement for agents and contributors on **saiten** (採点, "scoring") -
eval and scoring primitives for LLM and agent systems on the BEAM. A small,
zero-dependency OTP library: no Nova, no DSL, bring-your-own everything.

## Ecosystem

Part of a BEAM-native multi-agent stack (all under https://github.com/Taure):

- **[gakudan](https://github.com/Taure/gakudan)** - agent orchestration
  runtime: per-run supervision, pluggable routers/tools/LLM-backends, MCP
  *client*, persistence, streaming, guardrails, audit, cost budgets.
- **saiten** - runtime-agnostic eval/scoring + CI gate: grades any output (a
  gakudan run, a raw API call, a Claude Code transcript) with deterministic +
  LLM-judge scorers.
- **[madoguchi](https://github.com/Taure/madoguchi)** - MCP *server* framework:
  expose any BEAM service as MCP tools; the server counterpart to gakudan's MCP
  client.
- **[sekisho](https://github.com/Taure/sekisho)** - LLM gateway / control plane:
  virtual keys, budgets, and audit in front of Anthropic + OpenAI (chat **and
  embeddings**) + Vertex.
- **[bunko](https://github.com/Taure/bunko)** - agent memory + RAG (pgvector).
- **[banto](https://github.com/Taure/banto)** - multi-agent repo concierge; the
  showcase consumer that wires the pillars together.

Gakudan sister libs: **gakudan_metrics**, **gakudan_otel**, **gakudan_tickets**
(+ **gakudan_tickets_github**), **gakudan_liveboard**.

**This repo** is the eval / governance layer. Runtime-agnostic on purpose: it
depends on none of the others and grades all of them - plus raw provider calls
and Claude Code transcripts - and gates CI.

## Design pillars

- **Primitives, not a framework.** Four behaviours (scorer, judge, dataset,
  sink) and a parallel runner.
- **Runtime-agnostic.** A case is `#{input, output, expected, metadata}`. saiten
  grades any output - a gakudan run, a raw API call, or a recorded transcript
  (including Claude Code sessions). It is not tied to any agent runtime.
- **Zero runtime deps.** Only `kernel` + `stdlib`. JSON via the OTP `json`
  module. The deterministic scorers cost no API calls, so CI can gate merges
  for free.
- **Parallel by default.** The runner fans cases across schedulers with
  per-case crash isolation - the BEAM's structural advantage over single-process
  eval tools.
- **Pluggable everything.** Scorers, datasets, and sinks all swap freely.

## Scope - what belongs here

- **In:** the three behaviours; the parallel runner; deterministic scorers
  (exact, contains, regex, json, numeric, tool_calls); the LLM-as-judge scorer
  (`saiten_scorer_judge` + the `saiten_judge` behaviour + `saiten_judge_stub`,
  client-agnostic - wrap a `gakudan_llm` backend yourself); dataset loaders
  (terms, json, jsonl); sinks (console, json, JUnit XML); the threshold gate +
  baseline comparison.
- **Out (deferred):** audit-grade hash-chained scorecards; telemetry; YAML
  datasets (needs a dep); embedding/semantic similarity.
- **Out forever:** anything that warps the library for a single consumer, or a
  bundled LLM client. saiten grades outputs; producing them is the caller's job
  (pass a `target` fun).

## Commands

```bash
rebar3 compile
rebar3 eunit
rebar3 fmt          # erlfmt (write); CI runs fmt --check
rebar3 xref
rebar3 dialyzer
rebar3 ex_doc       # fix any new warnings
```

## Pre-push checklist

`fmt --check` -> `xref` -> `dialyzer` -> `eunit`, all green.

## Conventions

- OTP 29+. The `~"..."` sigil for binaries, never `<<"...">>`.
- No `lists:foldl/foldr` - list comprehensions + `maps:from_list`, or explicit
  named recursion.
- Docs: OTP `-moduledoc` / `-doc`; ex_doc guides under `docs/`.
- `{vsn, "git"}` in `.app.src` - the version derives from git tags, never
  hand-edited.
- Default to zero comments; comment only non-obvious *why*.

## Extension points (behaviours)

`saiten_scorer`, `saiten_judge`, `saiten_dataset`, `saiten_sink`. Implement one
in your own module and pass it via the suite; the built-ins are the reference
implementations.

## Decisions live in ADRs

Before changing a behaviour or a contract, read [docs/adr/](docs/adr/). Write a
new ADR (Nygard format) for any new behaviour or contract change.

## Git and PRs

Conventional commits (`feat:`, `fix:`, `chore:`, `docs:`, `test:`, `refactor:`).
Always open a PR - never push to `main`. Every merge to `main` tags a release,
so keep each PR coherent.
