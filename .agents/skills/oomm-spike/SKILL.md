---
name: oomm-spike
description: Oomm spike phase. Use when someone says "can we…?", "is it possible to…", "try out library X", "prototype…", "how long would X take?", or a work item's phase is spike. Runs a time-boxed investigation or throwaway prototype to answer one question (feasibility, choice of library or approach, estimate) and records findings and a recommendation.
---

# Spike

A spike produces **knowledge, not shippable code**.

**Drafting on the deep model** (*Models* in `.oomm/PROCESS.md`): the investigating and prototyping are yours;
record the evidence as you go (pasted output, measurements) in the item folder. Then, where your tool has
subagents, have `author` write `spike.md` (give it `docs/work/<id>/` and `spike`), check it against this
skill and present it. Without subagents, write it yourself.

1. Re-read the question, time box and exit criteria in `requirement.md`. Stay inside them.
2. Investigate: code, docs, options, and the smallest prototype that answers the question. The prototype
   stays on the spike branch and is never merged (code edits are allowed in a spike for this reason).
3. Copy `docs/work/_templates/spike.md` and fill it in: what you tried, the evidence (pasted output,
   measurements), options compared, the answer, and a recommendation with the work items it implies.
4. If the time box runs out first, stop and record what's known and what isn't.
5. Keep the knowledge: a significant choice becomes an ADR (`oomm.sh kb new adr`), ideas become
   improvements, and a line goes in `docs/work/LEARNINGS.md`.
6. Present the answer; `oomm.sh advance <id> "<answer in one line>"`. Offer to start the recommended
   work items with `oomm-intake`, and say the spike branch can be deleted once the findings are merged.
