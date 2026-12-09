---
name: oomm-deploy
description: Oomm deploy phase. Use when someone says "it's merged", "deployed to staging", "X is live", "we shipped X", "roll it out", "did the deploy work?", or a work item's phase is deploy. Follows a released work item through each environment - confirms the right version is deployed, migrations ran, smoke tests and health checks pass - and records the evidence; rolls back if they fail.
---

# Deploy

Deployment is usually done by the pipeline or a person. This phase makes sure it happened, in the
planned order, and works.

**Where to record:** after the merge the item's branch is gone, so follow *After merge* in `.oomm/PROCESS.md`
(a short `oomm/<id>-<phase>` branch from the default branch with a small PR, or straight to the default
branch if `source_control.records_direct_to_default` is true).

1. Read *Rollout* in `release.md` and `release` in `.oomm/config.json`.
2. **Who deploys:** ask the user to say when each environment is done, or check the pipeline with the
   tools available (`gh run list`…). The assistant runs a deploy, migration or infrastructure command only if
   the environment is in `release.ai_may_deploy` **and** the user says yes for it at that moment.
3. **Release train** (`release.model`): record which release includes this item and wait; it stays in
   `deploy` until then (it shows on every branch as a follow-up).
4. For each environment in order, record in `deploy.md` (from its template): version deployed and how
   you know, migrations and config applied, smoke tests and health checks with pasted output, flag
   state. Verify before moving to the next environment.
5. **Failure:** stop, tell the user, propose the rollback from `release.md`, act only with their yes,
   record it, and open a `hotfix` or `bug` with `oomm-intake`.
6. Production verified: `oomm.sh advance <id> "<version> verified in <envs>"`; continue with the skill
   printed.
