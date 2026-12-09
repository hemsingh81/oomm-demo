# Plan: BUG-2 Blank titles are accepted

**Root cause:** `add` and `update` convert any title to a string without checking it.
**Fix:** trim the title; refuse an empty one with `{ "error": "title is required" }` (400).
