---
id: <id>
title: <title>
owner: tech-lead
last_reviewed: YYYY-MM-DD
sources:                  # code on this flow's path
status: draft
---

# Flow: <title>

**Trigger:** <what starts it> · **Outcome:** <what's true when it ends>

```mermaid
sequenceDiagram
  actor U as User
  participant A as API
  participant D as Database
  U->>A: request
  A->>D: query
  D-->>A: result
  A-->>U: response
```

## Steps
| # | Step | Code | Notes |
|---|------|------|-------|

## Failure handling
| What fails | What happens | What the user sees |
|------------|--------------|--------------------|

## Related
<Features, APIs, ADRs, runbooks, known issues.>
