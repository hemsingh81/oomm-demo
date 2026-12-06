---
name: oomm-security
description: Oomm security phase. Use when someone says "security review", "is this secure?", "run the scans", "check for vulnerabilities", or a work item's phase is security. Gets an independent security review of a work item's changes from the security-reviewer subagent - threat model check, secure-coding review, and the project's SAST, dependency, secrets and licence scans - fixes the findings and re-checks.
---

# Security

1. Run the `security-reviewer` subagent (see *Subagents* in `AGENTS.md`) with the work item folder path
   and the base branch only.
2. Copy `docs/work/_templates/security.md`; record scans, threat-model check and findings.
3. Fix every `critical` and `high` finding test first, then take the fix back through review
   (`oomm.sh reset <id> review "security fix"`). A `medium` or `low` finding may be accepted only by the
   user, explicitly: record who and why, and add it to `docs/known-issues/` or `docs/improvements/`.
4. A configured scan that can't run here is recorded as `not run` with the reason, and the user is told.
5. Re-launch the subagent on fixes; record under *Re-check*.
6. With no `critical` or `high` open: `oomm.sh advance <id> "<verdict>"` and continue with the skill it
   prints.
