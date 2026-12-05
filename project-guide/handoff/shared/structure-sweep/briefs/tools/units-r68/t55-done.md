These things are true when the unit is done:
- Only the two test files differ from the base.
- Every header label prints in quotes, and the two near-miss headers are proved unswapped.
- PATTERN and FIELD_PATTERN share one `CONTEXT_NAME` stem that covers `ctx_ref`, `context` and `game`, and FIELD_PATTERN accepts a trailing comment.
- A game.gd-only check rejects a field filled from `progress` or `self.progress`.
- The PR shows each of the 5 planted faults passing the base test and failing the new one.
- No comment is added, and every check passes.
