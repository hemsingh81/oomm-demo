# To-do API

A small HTTP API for to-do lists, built by a four-person team as the demo project for
[Oomm](https://github.com/hemsingh81/oomm). Every change goes through Oomm's process: look in
`docs/work/` for the work items, and at the open pull requests for work in progress.

    npm test      # run the tests
    npm start     # the API on port 3000: GET/POST /todos, PATCH/DELETE /todos/:id

## Endpoints

| Method | Path | What it does |
|--------|------|--------------|
| GET | `/todos?done=true` | list to-dos, optionally only done or not done |
| POST | `/todos` | add one: `{"title": "Buy milk"}` |
| PATCH | `/todos/:id` | change its title or mark it done |
| DELETE | `/todos/:id` | remove it |

To-dos may have a due date: `{"title": "Pay rent", "due": "2026-01-31"}`. `GET /todos?overdue=true` lists
the open ones past their date.
