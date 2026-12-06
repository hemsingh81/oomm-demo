---
name: oomm-requirement
description: Oomm requirement phase. Use when someone says "write the requirement for X", "write the PRD", "capture the bug", "reproduce the issue", "what exactly are we asking for?", or a work item's phase is requirement. Writes requirement.md for a work item - a product requirements document for an initiative, the request and goal for a feature or technical change, a reproduced bug, an incident record for a hotfix, or the question for a spike.
---

# Requirement

The requirement records **what is needed and why**, in the requester's terms, before any solution.

1. If the item has a ticket, start from it: `docs/work/<id>/ticket.md` is the ticket as imported
   (`oomm.sh tracker link <id> <key>` fetches it again if it's missing or out of date). Use its words for
   *Request*, link it, and ask about whatever it leaves unclear rather than guessing.
   Copy `docs/work/_templates/requirement.md`. Fill in the common sections and the one section for the
   tier; delete the other tier sections.
2. By tier:
   - **initiative (PRD):** personas, user journeys, capabilities grouped into epics, non-functional
     needs, MVP and later, dependencies, out of scope. Build on `discovery.md`; don't repeat it.
   - **feature:** the request, the problem and who it's for, constraints. Read the feature's page in
     `docs/product/features/` and the related flows so the requirement uses the current behaviour and
     the glossary's terms.
   - **bug:** reproduce it first: exact steps, expected and actual, pasted evidence, environment and
     version. Check `docs/known-issues/` and link the entry if it exists. If you can't reproduce it, say
     so and ask.
   - **tech:** the current pain with evidence, why now, and a measurable goal.
   - **hotfix:** the incident: what's broken, impact, severity, start time, current mitigation, evidence.
     Keep it short; speed matters.
   - **spike:** the one question, why it matters, the time box, and what a good-enough answer looks like.
3. Put what you can't find out under *Open questions* and ask. In a team, questions for another role go
   in the table with that role's name, and `oomm.sh wait <id> "<role>: answer open questions"`. Questions
   that change behaviour must be answered before moving on.
4. New domain terms → add them to `docs/product/glossary.md`.
5. `oomm.sh advance <id> "<one-line summary>"` and continue with the skill it prints.
