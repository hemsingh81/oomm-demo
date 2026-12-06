# Implementation plan: BUG-2 Blank titles are accepted

1. `src/store.js`: trim and refuse a blank title in `add` and `update`. Test first: blank, spaces only, missing.
2. `src/server.js`: return 400 for the error.
