When this unit is done:
- `importOnce` stops a hung import at `IMPORT_LIMIT_MS` (900 s), writes the Godot command and the limit to that try's log and to stderr, and starts no further try, so the bands-B or bands-C step returns 3.
- Each checkpoint `bot_run.gd` seed stops at 15 min with a "bot run failed" row that names the command.
- `runPerf` stops waiting on `claude-open` at 15 min and prints the stopped line.
- Three new Node tests failed before the change and pass after it.
- Only the four owned files changed, and the sketch-lint baseline is untouched; no comment added; every check passes.
