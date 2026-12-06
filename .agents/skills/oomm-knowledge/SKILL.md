---
name: oomm-knowledge
description: The project knowledge base. Use when someone asks how the product, a feature, a flow, an API or the architecture works, why something was decided, whether something is a known issue, or what a term means; or asks to log a known issue, add an improvement or tech-debt idea, record a decision (ADR), document a flow, feature or API, add a glossary term or write a runbook. No work item is needed for any of this.
---

# Knowledge base

`docs/README.md` is the map. Living pages describe the system as it is now; work items in `docs/work/`
are the history behind it.

## Answering questions
1. Find the page through the map (and `grep -ril` in `docs/` for the terms). Check related work items
   and ADRs for the *why*.
2. **Verify against the code.** Read the page's `sources`. If the code disagrees with the page, or the
   page's `last_reviewed` is older than the code's last change (`oomm.sh stale` tells you), trust the
   code, say the page is out of date, and offer to fix it.
3. Answer briefly, citing pages and `path:line`. If nothing documents it, answer from the code, then
   offer to add the page so the next person doesn't have to ask.

## Adding or updating knowledge
Use `.oomm/oomm.sh kb new <type> "<title>"` to create the file from its template (dated name,
owner, front matter, index updated), then fill it in:

| The user says | Type | Notes |
|---------------|------|-------|
| "log a known issue…", "this is broken but…" | `known-issue` | Severity, impact, reproduction, workaround. Check for a duplicate first. |
| "we should…", "tech debt…", "idea:…" | `improvement` | Type, priority, problem, proposal, value. |
| "we decided…", "record a decision…" | `adr` | Context, options, decision, consequences. Link the work item. |
| "document the … flow" | `flow` | Sequence diagram in Mermaid from the code; failure handling. |
| "document the … feature" | `feature` | Behaviour today, rules, limits; link flows and APIs. |
| "document the … API" | `api` | Link the contract file if there is one; don't copy it. |
| "write a runbook for…" | `runbook` | Exact commands; what good and bad look like. |
| "add … to the glossary" | edit `docs/product/glossary.md` | |

These are the default types. The project's own list, with each type's folder, is `knowledge.types` in
`.oomm/config.json` (`oomm.sh process` shows it). Use a type the team added (an RFC, a postmortem…) when the
request fits its `about`.

Rules for every page:
- Fill `sources` with the code the page describes, so drift and stale checks work.
- Every statement must be true of the code now; cite `path:line`; diagrams in Mermaid.
- Set `last_reviewed` to today when you have checked the page against the code.
- Record decisions people make in chat: in the active work item's *Context and decisions* table, and as
  an ADR when the decision is significant.
- If a page belongs to an owner role other than the user's, say so in the summary so they can review it.
- Run `oomm.sh index` after adding register entries (`kb new` does it for you).
