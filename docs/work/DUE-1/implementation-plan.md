# Implementation plan: DUE-1 Due dates on to-dos

1. `src/store.js`: `due` on add and update, with validation; `list({ overdue })`. Tests: criteria 1-4.
2. `src/server.js`: pass `?overdue=true` through; 400 for an invalid date.
3. README: document `due` and `?overdue=true`.
