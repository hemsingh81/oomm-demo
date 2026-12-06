# Team additions to Oomm's skills

Put your team's own rules for a skill here, in a file named after the skill: for example
`oomm-review.md` ("also check every SQL query for an index") or `oomm-security.md` ("payments code needs
a second security reviewer").

- The assistant reads the file for each skill it runs, after the skill itself. Where the two differ,
  yours wins.
- `oomm.sh upgrade` replaces Oomm's own skills but never your files here, so your rules survive upgrades.
  (Upgrades may update this README.)
- Keep each file short and specific. Process changes (stages, gates, approvers) belong in
  `.oomm/config.json` (`oomm-init`), not here.
