import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { gitExec } from "./lib/git.mjs";
import { anchorFindings, isleFindings } from "./solid-shapes.mjs";

const MODELS = "assets/models/park";
const VARIANTS = ["a", "b"];
const sha = (text) => createHash("sha256").update(text).digest("hex");

function withSketch(body) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "solid-shapes-"));
  try {
    const put = (rel, text) => {
      mkdirSync(path.join(dir, path.dirname(rel)), { recursive: true });
      writeFileSync(path.join(dir, rel), text);
    };
    body(dir, put);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const recipes = ({ overrides = "", hulls = "anchor_paths(recipe)" } = {}) => `
const ANCHOR_KITS := ["anchor_cairn", "anchor_hoodoo"]
const ANCHOR_VARIANTS := ["a", "b"]
const ANCHOR_VISUAL_OVERRIDES := {
${overrides}
}

static func anchor_hulls(recipe: String) -> Array:
\treturn ${hulls}

static func other() -> String:
\treturn _anchor_visual_path("x", 0)
`;

function anchors(put, { recipe = recipes(), height = 9, edit = () => {} } = {}) {
  const table = { glbs: {}, fits: {}, measured: { anchor_cairn: [9, 12] } };
  for (const variant of VARIANTS) {
    const key = `anchor_cairn_${variant}`;
    put(`${MODELS}/${key}.glb`, key);
    table.glbs[key] = sha(key);
    table.fits[key] = [{ size: 9 }];
  }
  edit(table);
  put("src/world/park/park_recipes.gd", recipe);
  put("src/world/park/anchors/anchor_fit.json", JSON.stringify(table));
  put(
    "src/world/park/park_x.json",
    `{"pieces": [\n{"id": "post_1", "recipe": "anchor_cairn", "size": [3, ${height}, 3]}\n]}`,
  );
}

const messages = (dir) => anchorFindings(dir).map(({ file, message }) => `${file}: ${message}`);

test("a fitted anchor that matches its table says nothing", () => {
  withSketch((dir, put) => {
    anchors(put);
    assert.deepEqual(messages(dir), []);
  });
});

test("a model changed after it was measured is named", () => {
  withSketch((dir, put) => {
    anchors(put);
    put(`${MODELS}/anchor_cairn_b.glb`, "rebuilt");
    const found = messages(dir);
    assert.equal(found.length, 1);
    assert.match(found[0], /anchor_cairn_b\.glb: .*another version/);
  });
});

test("an anchor that parks draw and the table has no row for is named", () => {
  withSketch((dir, put) => {
    anchors(put, { edit: (table) => delete table.glbs.anchor_cairn_a });
    const found = messages(dir);
    assert.equal(found.length, 1);
    assert.match(found[0], /anchor_cairn_a\.glb: drawn, but has no row/);
  });
});

test("a post drawn as one model and solid as another is named", () => {
  withSketch((dir, put) => {
    const overrides = '"anchor_cairn": ["res://assets/models/rubble/spire.glb"],';
    anchors(put, { recipe: recipes({ overrides }) });
    const found = messages(dir);
    assert.equal(found.length, 2);
    assert.match(found[0], /rubble\/spire\.glb: park posts draw this model, but their solid/);
  });
});

test("a solid made from the drawn model has its own sha in the table", () => {
  withSketch((dir, put) => {
    const overrides = '"anchor_cairn": ["res://assets/models/rubble/spire.glb"],';
    const recipe = recipes({ overrides, hulls: "[_anchor_visual_path(recipe, 0)]" });
    put("assets/models/rubble/spire.glb", "spire");
    anchors(put, {
      recipe,
      edit: (table) => {
        for (const key of Object.keys(table.glbs)) table.glbs[key] = sha("spire");
      },
    });
    assert.deepEqual(messages(dir), []);
    put("assets/models/rubble/spire.glb", "rebuilt");
    assert.equal(messages(dir).length, 2);
  });
});

test("a post at a height nobody measured is named with its park line", () => {
  withSketch((dir, put) => {
    anchors(put, { height: 16 });
    const [found, ...rest] = anchorFindings(dir);
    assert.deepEqual(rest, []);
    assert.equal(found.file, "src/world/park/park_x.json");
    assert.equal(found.line, 2);
    assert.match(found.message, /height 16 \(post_1\) have no row/);
  });
});

test("a measured height that needed no fit says nothing", () => {
  withSketch((dir, put) => {
    anchors(put, { height: 12 });
    assert.deepEqual(messages(dir), []);
  });
});

const ROCK = `${MODELS}/landmark_sky_island.glb`;
const TIP = `${MODELS}/landmark_sky_island_tip.glb`;
const SOLID_TEST = "tests/isle_tip_solid_test.gd";

function withIsle(body, { armed = true } = {}) {
  withSketch((dir, put) => {
    const git = (...args) =>
      gitExec(["-c", "user.name=t", "-c", "user.email=t@example.invalid", ...args], { cwd: dir });
    const commit = (files) => {
      for (const [rel, text] of Object.entries(files)) put(rel, text);
      git("add", "-A");
      git("commit", "-qm", "change", "--no-verify");
    };
    git("init", "-q");
    commit({ [ROCK]: "rock", [TIP]: "tip", ...(armed ? { [SOLID_TEST]: "test" } : {}) });
    body(dir, put, commit);
  });
}

test("the isle rock committed alone is named, and a later tip or test clears it", () => {
  withIsle((dir, _put, commit) => {
    assert.deepEqual(isleFindings(dir), []);
    commit({ [ROCK]: "rock 2" });
    assert.equal(isleFindings(dir).length, 1);
    commit({ [SOLID_TEST]: "test 2" });
    assert.deepEqual(isleFindings(dir), []);
  });
});

test("an uncommitted rock change needs an uncommitted tip or test", () => {
  withIsle((dir, put) => {
    put(ROCK, "rock 2");
    assert.equal(isleFindings(dir).length, 1);
    put(TIP, "tip 2");
    assert.deepEqual(isleFindings(dir), []);
  });
});

test("the isle rule waits for the tip test to exist", () => {
  withIsle(
    (dir, _put, commit) => {
      commit({ [ROCK]: "rock 2" });
      assert.deepEqual(isleFindings(dir), []);
    },
    { armed: false },
  );
});
