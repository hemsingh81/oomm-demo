---
title: Architecture overview
owner: tech-lead
last_reviewed: YYYY-MM-DD
sources:
status: draft
---

# Architecture overview

## System context
Who and what the system talks to.

```mermaid
flowchart LR
  user([User]) --> app[This system]
  app --> ext[(External service)]
```

## Containers
The deployable parts and how they communicate.

```mermaid
flowchart LR
  web[Web app] -->|HTTPS/JSON| api[API]
  api --> db[(Database)]
```

| Container | Technology | Responsibility | Code |
|-----------|------------|----------------|------|

## Cross-cutting concerns
- **Authentication and authorisation:**
- **Configuration and secrets:**
- **Logging, metrics, tracing:**
- **Error handling:**
- **Deployment and environments:**

## Key decisions
<Links to the ADRs that shaped this architecture.>
