# Plan: DUE-1 Due dates on to-dos

- **Store:** add `due` (string or null) to each to-do; validate with a `YYYY-MM-DD` pattern and a real date.
- **Overdue:** computed on read by comparing with today's date (UTC), so nothing needs updating at midnight.
- **API:** `?overdue=true` on `GET /todos`; validation errors return `{ "error": … }` with 400.
- **Risk:** low. In-memory store, no migration.
