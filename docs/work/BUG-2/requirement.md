# Bug: BUG-2 Blank titles are accepted

**Reproduce:** `curl -X POST localhost:3000/todos -d '{"title": "   "}'` returns 201 and an empty to-do.
**Expected:** 400, and nothing added. **Found by:** Dana, exploratory testing.
