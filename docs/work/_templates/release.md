# Release: <title>

## Change summary
<What ships, in one paragraph. Links: review.md, security.md, qa.md.>

## Definition of Done
<From docs/engineering/standards.md. Every unticked item has a reason.>
- [ ] Every acceptance criterion passes, with evidence in qa.md.
- [ ] Tests written with the code; full suite, lint, type-check and build pass; coverage meets the threshold.
- [ ] Review approved; security review passed.
- [ ] Docs updated: README, API contract, ADRs, runbooks, CHANGELOG.
- [ ] Knowledge base: every page in the plan's *Knowledge base impact* updated; `oomm.sh drift` clean; fixed known issues closed.
- [ ] Observability in place for new behaviour.
- [ ] Migrations, flags and config are in the rollout plan, with a rollback.
- [ ] No secrets, debug code, commented-out code or untracked TODOs.
- [ ] CI is green on the PR.

## Version and changelog
<Version per the project policy, and the CHANGELOG entry.>

## Release notes
<For users or support, if anything user-visible changed.>

## Rollout
| # | Step (migration, config, flag, deploy) | Environment | Who | Done |
|---|----------------------------------------|-------------|-----|------|

**Communication:** <who needs to know: support, other teams, customers>

## Rollback
<Exact steps. What can't be rolled back (data) and the mitigation.>

## Post-release checks
| Signal (errors, latency, success metric…) | Baseline | Acceptable | Watch for |
|-------------------------------------------|----------|------------|-----------|

## CI
```
<pasted CI status, e.g. gh pr checks>
```

## PR description
<Ready to paste. Links docs/work/<id>/ and says how it was tested.>

## Approval
Recorded by `oomm.sh approve`, not here: who and when in `work.md`, their words in `log.md`.
