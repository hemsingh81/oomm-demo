---
name: oomm-monitor
description: Oomm monitor phase. Use when someone asks "how is X doing?", "any errors since the release?", "can we ramp the flag?", "should we roll back?", or a work item's phase is monitor. Watches a deployed change through its observation window - errors, latency, saturation, logs, alerts, feature-flag ramp and the success metric - against the baseline, and decides with the user to keep, ramp up or roll back.
---

# Monitor

**Where to record:** after the merge the item's branch is gone, so follow *After merge* in `.oomm/PROCESS.md`
(a short `oomm/<id>-<phase>` branch from the default branch with a small PR, or straight to the default
branch if `source_control.records_direct_to_default` is true).

1. Read *Post-release checks* in `release.md`, the success metric in `spec.md` (or the goal in
   `requirement.md`), and `observability` and `release.watch_window` in the config.
2. Collect evidence for the window, each against its pre-release baseline: error rate, latency,
   traffic, saturation, new errors, alerts, the success metric. Use the tools you can reach; otherwise
   ask the user to paste numbers. Never invent a number.
3. Operability: promised alerts and dashboards exist, each alert has a runbook in `docs/runbooks/`,
   on-call knows.
4. Record in `monitor.md` with a recommendation: **keep** (ramp the flag; add "remove flag" to
   `docs/improvements/`), or **roll back / flag off** (tell the user now; act only with their yes; open
   a `hotfix` or `bug`). Problems found but accepted → `docs/known-issues/`.
5. Agree the decision with the user, then `oomm.sh advance <id> "<decision>"`; continue with the skill
   printed.
