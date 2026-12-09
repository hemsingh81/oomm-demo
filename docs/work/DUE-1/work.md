---
id: DUE-1
title: Due dates on to-dos
tier: feature   # one of the tiers enabled in .oomm/config.json
branch: feature/due-dates
phase: review   # one of the tier's phases, or done
parent: none   # the initiative this belongs to, if any
ticket: none   # its Jira / GitHub / Azure Boards ticket; set by oomm.sh new --ticket, import or tracker link
requested_by: Asha Rao <asha@example.com>
owner: Asha Rao <asha@example.com>   # who is driving it now
waiting_on: tech-lead: review   # who or what it is blocked on, e.g. "product-owner: approve spec"
created: 2026-12-06   # last activity = last row of log.md
# Approvals. Recorded by .oomm/oomm.sh approve, which checks the approver's role.
discovery_approved: false
discovery_approved_by:
spec_approved: true
spec_approved_by: Asha Rao <asha@example.com> on 2026-12-06
plan_approved: true
plan_approved_by: Ben Okafor <ben@example.com> on 2026-12-06
breakdown_approved: false
breakdown_approved_by:
impl_plan_approved: true
impl_plan_approved_by: Ben Okafor <ben@example.com> on 2026-12-06
qa_approved: false
qa_approved_by:
release_approved: false
release_approved_by:
# Emergency only (oomm.sh expedite): approvals before implement were deferred and must be confirmed.
expedited: false
expedite_confirmed_by:
---

# <title>

## Context and decisions
<!-- Anything decided outside the documents (in chat, a meeting, Slack): what, who, when, why.
     If it isn't written here or in a document, the rest of the team doesn't know it. -->
| Date | Decision or context | Who | Source |
|------|---------------------|-----|--------|

## Handoff
<!-- Rewritten (not appended) whenever someone stops working on this item. The next person,
     or the next AI session, starts here. -->
- **State:** Phase review since 2026-12-06. Last: Implemented with tests for every acceptance criterion.
- **Next step:** Ben: review the pull request (oomm-review).
- **Open questions:** none
- **Watch out for:** nothing yet

The history (phase changes, approvals with the approver's words, resets) is in `log.md`, written by
`oomm.sh`.
