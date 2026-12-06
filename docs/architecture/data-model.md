---
title: Data model
owner: tech-lead
last_reviewed: YYYY-MM-DD
sources:                  # e.g. src/models/, migrations/
status: draft
---

# Data model

```mermaid
erDiagram
  CUSTOMER ||--o{ ORDER : places
```

| Entity | Purpose | Owner (service) | Personal data? | Retention |
|--------|---------|-----------------|----------------|-----------|

## Migrations
<Where they live, how they run, the expand-then-contract rule.>
