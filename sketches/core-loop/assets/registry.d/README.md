# Asset registry fragments

Each asset unit owns one JSON file here. Use an `assets` array with the same rows
as `assets/registry.json`. This example follows the existing chunks row:

```json
{
 "assets": [
  {
   "path": "res://assets/models/chunks.glb",
   "class": "chunk",
   "ships": true,
   "loader": "src/presentation/hero_assets.gd:dress_chunk"
  }
 ]
}
```

The example is a schema reference. Copying it into a fragment while that row
remains in the registry causes a duplicate error. Register new models in your
own fragment. An optional `id` names an asset; otherwise its `path` is its ID,
matching the current registry. Both IDs and paths must be unique.

A `loader` names the code that loads the asset, and `provenance.recipe` (or
`provenance.helper`) names the script that made it. When the field starts with a
path (its first word holds a `/` or ends in a file extension, with or without
`res://`), git must track that file under `sketches/core-loop`, and a
`path:name` must name a function or constant the file defines (`func` or
`const` in GDScript, `def` in Python). A line number goes stale with the next
edit, so the check refuses `path:number` and `path:number-number`; name the
function or constant instead. Any other first word is free text. A later word
in the field is a path, and is checked the same way, when it holds a `/` and
ends in a file name with an extension (`src/a.gd`, `res://assets/b.glb`,
`tools/c.py:build`); punctuation that closes a sentence is dropped. A word with
`%`, `*`, `<`, `>`, `{` or `}` (a format string or a pattern), a web address, a
folder ending in `/`, a bare file name such as `PARK.md` and a word such as
`dropped/held` are prose. A field may name several scripts, as in
`tools/a.py, then tools/b.py`. `node scripts/registry-refs.mjs`
checks every fragment; its test runs in the Node tests, and `sketch:fast` runs
it for a change to a fragment, to `assets/registry.json`, to
`tools/fold_registry.py` or to a script under `src/boss`, `src/build`,
`src/combat`, `src/presentation` or `src/world`. It also fails when a row
of `assets/registry.json` has no fragment, when a row's `path` names a file git
does not track, and when `assets/registry.json` differs from its fragments
folded again (`fold_registry.py --check`, which writes nothing).

Run from the repository root:

```sh
python3 sketches/core-loop/tools/fold_registry.py
```

The fold sorts rows by path, validates fragment GLB paths, and writes only after
all fragments pass. The generated `fragment_ids` field records which rows came
from fragments. Keep that field with the registry. A second fold replaces those
rows from their fragments and produces identical bytes. Editing or deleting a
fragment updates or removes its generated rows on the next fold. The coordinator
owns the folded registry; asset units write only their fragments.

Use `--root /path/to/core-loop` to fold a scratch project without changing this
worktree's registry. `--check` folds without writing and exits 1 when the
result differs from `assets/registry.json`; it skips the test that each GLB is
on disk, since a partial checkout leaves the models out, and the registry check
asks git for each row's `path` instead. Check the fold with `node --test scripts/fold-registry.test.mjs`.
