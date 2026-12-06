# Plan: <title>

<Fill every section that applies; write "n/a" and why for the rest.>

## Context
<What exists today: the code paths, files and patterns this change touches. Cite file:line.>

## Root cause (bug, hotfix)
<What causes it, with evidence. For a hotfix, say if it is provisional.>

## Approach
<The design: components, responsibilities and how they fit the existing architecture. For an
initiative: the target architecture (context, containers, integrations, cross-cutting concerns).
Why this approach.>

### Alternatives considered
| Option | Why not |
|--------|---------|

## Decisions (ADRs)
| ADR | Decision | Status |
|-----|----------|--------|

## Interfaces and contracts
<APIs, events, schemas, UI contracts. Versioning and backward compatibility.>

## Data and migrations
<Model changes, migration steps (expand → migrate → contract), volumes, retention, personal data.>

## Security and privacy
<Authentication and authorisation, sensitive data, secrets, compliance.>

### Threat model (if there's a new entry point, sensitive data, or an auth change)
| Asset / entry point | Threat (STRIDE) | Mitigation |
|---------------------|-----------------|------------|

## Observability
<Logs, metrics, traces, alerts, dashboards, runbooks to add.>

## Performance and reliability
<Expected load, how the non-functional targets are met, timeouts, retries, failure modes.>

## Rollout and rollback
<Feature flag, migration order, environments, backward compatibility during deploy; exact rollback.>

## Cost
<New infrastructure, services or licences, and their cost.>

## Risks
| Risk | Likelihood | Impact | Mitigation |
|------|------------|--------|------------|

## Knowledge base impact
<Every living page this work creates or changes. Release checks this list.>

| Page (docs/…) | Create / update | What changes | Done |
|---------------|-----------------|--------------|------|

## Follow-ups (out of scope)
<Worth keeping? Add them to docs/improvements/.>

## Approval
Recorded by `oomm.sh approve`, not here: who and when in `work.md`, their words in `log.md`.
