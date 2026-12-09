---
name: oomm-release
description: Oomm release phase. Use when someone says "is X ready to ship?", "prepare the PR", "write the release notes", "let's release X", "can we merge?", or a work item's phase is release. Checks the Definition of Done, confirms the knowledge base is updated, prepares the PR description, changelog and release notes, confirms CI is green, writes the rollout and rollback plan, and waits for approval to ship.
---

# Release (readiness)

Release decides **whether this exact change is ready to ship**. After approval the code is frozen (a
hook enforces it) until `oomm.sh reset <id> implement` reopens it.

1. **Definition of Done** (`docs/engineering/standards.md`) against the documents and the code; fix or
   explain each unticked item.
2. **Knowledge base:** every page in the plan's *Knowledge base impact* is updated; `oomm.sh drift`
   is clean (or each remaining item is explained); known issues fixed by this work are set to
   `status: fixed` with the work item linked; `oomm.sh index` run. Anything learned that stays true
   after release is **promoted** from the work item into the living docs now.
3. Copy `docs/work/_templates/release.md` and fill it in: change summary and links; version and
   CHANGELOG per `source_control.versioning` (change the version only if the policy says the assistant does);
   release notes; rollout steps, owners and communication; rollback; post-release checks and watch
   window (`release.watch_window`); the PR description, linking the work item folder.
4. **CI:** if a PR exists and `gh` (or the host's CLI) is available, paste its check status. Commit,
   push or open a PR only if the config allows it or the user asks.
5. **Gate.** Commit the code first (or tell the user to): the release approval freezes the code as
   committed, and `approve` refuses while code is uncommitted. Show the DoD result, docs updated,
   rollout and rollback, risks.
   `oomm.sh wait <id> "<approver roles>: approve release"` and **stop**. Approvers can also comment
   `/oomm approve release` on the pull request (the Oomm workflow records it).
6. On approval: `oomm.sh approve <id> release --quote "<their words>"`. Continue with the skill it prints, or, if the item is
   done (no deploy stage), tell the user it's ready to merge.
