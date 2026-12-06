---
name: oomm-sync
description: Reserved command "oomm-sync" (also "/oomm-sync", "oomm sync"). Keeps the project knowledge base in docs/ true to the code - regenerates indexes, finds pages whose code changed (drift and stale checks), promotes knowledge from finished work items into the living docs, and with "oomm-sync bootstrap" writes the first draft of the docs for an existing codebase. Use when the user types oomm-sync, or asks to update, check or create the project documentation.
---

# oomm-sync: keep the knowledge base true

The living docs in `docs/` (see `docs/README.md`) must describe the system as it is. This command finds
where they don't and fixes it with the user. Argument `bootstrap` runs the first-time documentation of
an existing codebase.

## Regular sync
1. Run, and collect the output of:
   - `.oomm/oomm.sh index` (regenerates the register and folder indexes);
   - `.oomm/oomm.sh stale` (pages whose code changed since their last review, or overdue);
   - `.oomm/oomm.sh drift` (on a feature branch: pages this branch's code changes affect).
2. **Promote from finished work.** For work items whose phase is past `release` or `done` and whose
   *Knowledge base impact* table in `plan.md` isn't marked done: check each listed page was updated;
   update it if not.
3. **Registers.** Known issues whose `work_item` is now `done` → ask whether to set `status: fixed`.
   Improvements picked up by a work item → set `status: in-progress` or `done`.
4. **Gaps.** Check the map in `docs/README.md` against the code: important flows, services, APIs or
   entities with no page; ADR-worthy decisions in recent merged plans with no ADR; alerts with no
   runbook.
5. Report as a short checklist: stale pages (with owner), drift, gaps, register updates. Ask which to
   fix now (as a multi-select question; recommend fixing pages whose code changed).
6. For each page to fix: read the code it describes (`sources`), update the page so every statement is
   true and cites `path:line`, update diagrams, set `last_reviewed` to today and `status: current`.
   Tell the page owner's role what changed in the final summary, so they can review it.
7. Run `oomm.sh index` again. List the files changed for the user to commit.

## Bootstrap (existing codebase, first time)
Goal: a first, honest draft of the living docs that a new team member could use, every statement
backed by code. Mark everything `status: draft` until its owner reviews it.
1. **Survey** the codebase. For a large one, use parallel subagents if your tool has them, one per area (entry
   points and services; data and persistence; APIs and integrations; build, deploy and configuration).
   Ask each for findings with `path:line`, not prose.
2. Write, in this order, from the templates and with `sources` filled in:
   1. `docs/architecture/overview.md`: system context and container diagrams in Mermaid, the
      technology table, cross-cutting concerns.
   2. `docs/architecture/data-model.md`: Mermaid ER diagram of the main entities.
   3. `docs/api/`: link the contract files; one page per API group if there's no contract.
   4. `docs/architecture/flows/`: ask the user to pick the 3–6 most important flows (offer a list you
      found), then one page each with a sequence diagram.
   5. `docs/product/overview.md` and `docs/product/glossary.md`: from the README, UI text and domain
      names in the code; mark guesses with "(to confirm)".
   6. `docs/quality/test-strategy.md`: what test levels and tools exist today.
   7. Suggestions only, for the user to accept: known issues (failing or skipped tests, `TODO`/`FIXME`
      that describe defects) and improvements (outdated or vulnerable dependencies, obvious tech debt).
      Create entries with `oomm.sh kb new` only for the ones accepted.
3. Don't invent intent: where the code doesn't say why, write "Unknown — ask <role>" rather than guess.
4. Run `oomm.sh index`, then summarise what was written, what needs which owner's review, and the
   files to commit.
