---
name: oomm-outcome
description: Oomm outcome phase of an initiative. Use when someone asks "did X work?", "did we hit the goals?", "what were the results of the initiative?", or an initiative's phase is outcome. After its child work items have shipped, measures the success metrics from discovery against their baselines and targets, and recommends whether to persevere, iterate, pivot or stop.
---

# Outcome (initiative)

**Where to record:** after the merge the item's branch is gone, so follow *After merge* in `.oomm/PROCESS.md`
(a short `oomm/<id>-<phase>` branch from the default branch with a small PR, or straight to the default
branch if `source_control.records_direct_to_default` is true).

1. Read the success metrics in `discovery.md` and what shipped, when, in `breakdown.md`.
2. Get the actual numbers from the sources the user points to, or ask for them; record each source.
   Never estimate a number and present it as measured. If it's too early, say when it can be measured
   and stop.
3. Fill in `outcome.md`: baseline, target, actual; other explanations; feedback; cost against estimate.
4. Recommend **persevere**, **iterate** (with next work items), **pivot** or **stop**; record the
   decision with who made it.
5. Update `docs/product/overview.md` if the product's goals or capabilities changed. New ideas →
   `docs/improvements/`.
6. `oomm.sh advance <id> "<decision>"`; continue with `oomm-retro`. Offer to start follow-up items.
