# Spec: DUE-1 Due dates on to-dos

## Behaviour
- A to-do may have `due`, a calendar date (`YYYY-MM-DD`). Without one it has `"due": null`.
- `POST /todos` and `PATCH /todos/:id` accept `due`; an invalid date is refused with 400.
- `GET /todos?overdue=true` lists to-dos that aren't done and whose due date is before today.

## Acceptance criteria
1. Adding `{"title": "Pay rent", "due": "2026-01-31"}` returns it with that due date.
2. Adding with `"due": "31/01/2026"` returns 400 and adds nothing.
3. A done to-do is never overdue.
4. Existing clients that send no `due` see no change apart from the new `"due": null` field.
