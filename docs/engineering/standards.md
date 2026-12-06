# Engineering standards

The baseline every change is designed, built and reviewed against. It is generic on purpose: adjust
it to the project, and record project-specific rules under each heading. Where the codebase already
has an established pattern, the pattern wins; note the difference here.

Reviewers cite these sections by number (for example "§3 Security") in their findings.

## 1. Code design
- **Readable first.** Clear names that say what, not how. Small functions with one job. No clever
  tricks where plain code works.
- **SOLID where it helps:** single responsibility, depend on abstractions at boundaries (I/O, network,
  time, randomness) so they can be tested, open for extension without rewriting callers.
- **No duplication of knowledge.** One source of truth for each rule, constant and schema.
- **YAGNI.** Build what the spec asks for. No speculative options, flags or layers.
- **Boundaries.** Validate and convert input at the edge; keep the core free of transport and
  framework details.
- **Errors.** Fail loudly and early; never swallow an exception. Errors carry enough context to act on,
  and user-facing messages don't leak internals. Distinguish expected errors (validation, not found)
  from unexpected ones.
- **Resources.** Timeouts on every network call. Close what you open. Bounded retries with backoff,
  only for idempotent operations.
- **Concurrency.** Shared state is avoided or guarded; writes that can be retried are idempotent.
- **Comments** explain why, not what. No commented-out code. No `TODO` without a ticket id.
- **Size.** Prefer small, reviewable changes. Split a change that mixes refactoring with behaviour.

Project-specific:

## 2. Testing
- **Test first.** Write the test, watch it fail for the right reason, then make it pass.
- **Pyramid.** Mostly fast unit tests, fewer integration tests, a few end-to-end tests for critical
  journeys.
- **Every acceptance criterion** has at least one test that would fail if it broke. Every bug fix has
  a regression test that reproduced the bug.
- **Deterministic.** No dependence on time, order, network or shared state. No sleeps; inject clocks.
- **Readable.** Arrange / act / assert. One behaviour per test. Names state the behaviour.
- **Test the contract, not the implementation.** Mock only at boundaries you own.
- **Coverage** at or above the threshold `commands.coverage_min` in `.oomm/config.json` for changed code. Coverage is a
  floor, not the goal.
- **Test data** is synthetic. Never real personal data.

Project-specific:

## 3. Security (secure by default)
- **Input:** validate type, length, range and format on the server. Use allow-lists.
- **Injection:** parameterised queries, no string-built SQL, shell commands or queries; encode output
  for its context (HTML, URL, JSON).
- **Authentication and authorisation:** checked on every request, server side, deny by default.
  Check ownership of the resource, not only the role.
- **Secrets:** never in code, config files in the repo, logs, URLs or error messages. Use the secret
  store. Rotate anything that leaked.
- **Data protection:** TLS in transit; sensitive data encrypted at rest; least data collected; personal
  data never logged.
- **Dependencies:** maintained, pinned, free of known critical vulnerabilities, with acceptable
  licences. Adding one needs a reason in the plan.
- **Least privilege** for services, tokens, database users and CI.
- **Security-relevant events** (login, permission change, data export) are audit-logged.
- **Threat model** in the plan for any change that adds an entry point, handles sensitive data, or
  changes authentication or authorisation (assets, entry points, threats by STRIDE, mitigations).
- Baseline reference: OWASP Top 10 and OWASP ASVS.

Project-specific:

## 4. API and interface design
- Consistent naming, status codes and error format across the API.
- **Backward compatible by default.** Breaking changes need a new version and a migration path for
  consumers.
- Idempotency for retried writes; pagination for lists; limits on request size and rate.
- Contracts (OpenAPI, schemas, event definitions) are updated in the same change as the code.

Project-specific:

## 5. Data and migrations
- Migrations are versioned, forward-only, and run automatically in every environment.
- **Expand, then contract:** add new structures, migrate, switch readers and writers, then remove the
  old ones in a later release, so every release can be rolled back.
- Large data changes run in batches, are resumable, and are tested on production-sized data.
- Retention and deletion rules for personal data are defined.

Project-specific:

## 6. Observability and operability
- **Structured logs** with a correlation id; the right level; no secrets or personal data.
- **Metrics** for the golden signals of anything new: traffic, errors, latency, saturation.
- **Traces** across service boundaries where the stack supports them.
- **Alerts** on symptoms users feel, each linked to a runbook in `docs/runbooks/`.
- **Health checks** and graceful shutdown for services.
- **Feature flags** for risky or incremental releases, with an owner and a removal date.

Project-specific:

## 7. Performance and reliability
- Know the expected load. Avoid N+1 queries, unbounded loops and unbounded memory.
- Index for the queries you add. Cache only with a clear invalidation rule.
- Define what happens when each dependency is slow or down (timeouts, fallbacks, circuit breakers).

Project-specific:

## 8. User interface (if there is one)
- Accessibility: WCAG 2.2 AA (keyboard, labels, contrast, focus, screen readers).
- Every state is designed: loading, empty, error, success.
- Responsive at the supported sizes. Text is ready for translation if the product is localised.

Project-specific:

## 9. Documentation
- README: how to set up, run, test and deploy.
- Architecture decisions as ADRs in `docs/adr/` (context, decision, consequences).
- Architecture, flows and data model in `docs/architecture/`, as Mermaid diagrams.
- API docs generated from, or kept next to, the contract.
- Runbooks in `docs/runbooks/` for every alert and operational task.
- CHANGELOG entry per user-visible change, according to `source_control.versioning` in the config.
- The knowledge base in `docs/` (map: `docs/README.md`) is updated **in the same change** as the code
  it describes: feature pages, flows, architecture and data-model diagrams, API pages, glossary.
  Every living page has `owner`, `sources` and `last_reviewed` front matter.

Project-specific:

## 10. Source control and collaboration
- One work item per branch. Small PRs that do one thing.
- Commit messages follow `source_control.commit_convention` and say why.
- Push the branch early (after intake) and at every handoff, so the team board (`oomm-status`)
  shows the work.
- The PR description links the work item folder and states how it was tested.
- CI must be green before merge: build, lint, type-check, tests, coverage, security scans.
- No force-push to shared branches.

Project-specific:

## Definition of Ready (before implement)
- [ ] Requirement is clear; open questions are answered.
- [ ] Acceptance criteria are testable (features), or the bug is reproduced (bugs).
- [ ] Plan and implementation plan are approved (where the tier has them).
- [ ] Dependencies, access, environments and test data are available.

## Definition of Done (before the release is approved)
- [ ] Every acceptance criterion passes, with evidence in `qa.md`.
- [ ] Tests written with the code; full suite, lint, type-check and build pass; coverage meets the threshold.
- [ ] Review approved with no open blocking findings; security review passed.
- [ ] Docs updated: README, API contract, ADRs, runbooks, CHANGELOG, as they apply.
- [ ] Knowledge base updated as listed in the plan; `oomm.sh drift` clean or each item explained.
- [ ] Observability in place for new behaviour (logs, metrics, alerts).
- [ ] Migrations, feature flags and config changes are in the rollout plan, with a rollback.
- [ ] No secrets, debug code, commented-out code or untracked `TODO`s.
- [ ] CI is green on the PR.
