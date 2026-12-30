import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import test from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";
import { sketchSources } from "./source-names.mjs";
import { lintThreadForms, readFile, scanFile } from "./thread-forms.mjs";

const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
const realCache = new Map();
const real = (rel) => {
  if (!realCache.has(rel)) realCache.set(rel, readFileSync(path.join(sketch, rel), "utf8"));
  return realCache.get(rel);
};
let realSources = null;
const sources = () => (realSources ??= sketchSources(sketch));
let cleanRealFindings = null;
const cleanReal = () => (cleanRealFindings ??= lintThreadForms(sources(), real));

function found(scripts) {
  const texts = Object.fromEntries(
    Object.entries(scripts).map(([rel, lines]) => [rel, lines.join("\n")]),
  );
  return lintThreadForms(Object.keys(texts), (rel) => texts[rel]).map(
    ({ rel, line, message }) => `${rel}:${line} ${message.split(" on a thread")[0].split(";")[0]}`,
  );
}

const onThread = (...body) => ({
  "src/a.gd": [
    "var field: Object",
    "const SIDE := 8",
    "func go() -> void:",
    "\tWorkerThreadPool.add_group_task(_work, 4)",
    "func _work(i: int) -> void:",
    ...body.map((line) => `\t${line}`),
  ],
});
const forms = (...body) => found(onThread(...body)).map((item) => item.replace(/^\S+ /, ""));

test("a null test on an object is named, whatever type the object declares", () => {
  assert.deepEqual(forms("if field != null:", "\tpass"), ["compares with null"]);
  assert.deepEqual(forms("return null == field"), ["compares with null"]);
  assert.deepEqual(forms("if not field:", "\tpass"), ["negates an object"]);
  assert.deepEqual(
    forms(
      "if is_instance_valid(field) and not is_instance_valid(field):",
      "\tpass",
      "if field:",
      "\tpass",
      "return typeof(field) == TYPE_NIL",
      'print("field != null") # field != null',
    ),
    [],
  );
});

test("each whole-number division and remainder is named, and no other division", () => {
  assert.deepEqual(found(onThread("var x := i % SIDE", "var z := i / SIDE")), [
    "src/a.gd:6 takes a whole-number remainder",
    "src/a.gd:7 divides whole numbers",
  ]);
  assert.deepEqual(
    forms("var cells: PackedInt32Array", "var k := cells[i]", "return (k + 1) % cells.size()"),
    ["takes a whole-number remainder"],
  );
  assert.deepEqual(
    forms(
      "var x := posmod(i, SIDE)",
      "var z := floori(float(i) / SIDE)",
      "var half := i >> 1",
      "var odd := i & 1",
      "var part := i / 2.0",
      "const QUARTER := SIDE / 4",
      'var text := "%d of %d" % [i, SIDE]',
    ),
    [],
  );
});

test("a sum or comparison on a raw Dictionary field is named until the field gets a type", () => {
  assert.deepEqual(forms("var row := {}", 'if row["kind"] == "rock":', "\tpass"), [
    "computes with a raw Dictionary field",
  ]);
  assert.deepEqual(forms("var row := {}", 'var at: float = 2.0 * row["x"]'), [
    "computes with a raw Dictionary field",
  ]);
  assert.deepEqual(forms("var row := {}", 'match row["kind"]:', '\t"rock":', "\t\tpass"), [
    "matches on a raw Dictionary field",
  ]);
  assert.deepEqual(
    forms(
      "var row := {}",
      'if String(row["kind"]) == "rock":',
      "\tpass",
      'var at := 2.0 * float(row["x"])',
      'var here := (row["at"] as Vector2) + Vector2.ONE',
      'var kind: String = row["kind"]',
      'return [1] + ["text"]',
    ),
    [],
  );
});

test("the same line on the main thread is nobody's concern", () => {
  assert.deepEqual(
    found({
      "src/a.gd": ["var field: Object", "func go() -> void:", "\tif field != null:", "\t\tpass"],
    }),
    [],
  );
});

test("the check follows calls into other scripts, bound functions, lambdas and lists of jobs", () => {
  const other = [
    "class_name Other",
    "static func shape(at: Object) -> bool:",
    "\treturn at != null",
  ];
  const named = ["src/b.gd:3 compares with null"];
  const start = (...lines) =>
    found({
      "src/a.gd": ['const B := preload("res://src/b.gd")', "func go() -> void:", ...lines],
      "src/b.gd": other,
    });
  assert.deepEqual(start("\tWorkerThreadPool.add_task(B.shape.bind(self))"), named);
  assert.deepEqual(start("\tWorkerThreadPool.add_task(func(): Other.shape(self), true)"), named);
  assert.deepEqual(
    start(
      "\tvar work := func() -> void:",
      "\t\tB.shape(self)",
      "\tWorkerThreadPool.add_task(work)",
    ),
    named,
  );
  assert.deepEqual(
    start(
      "\tvar jobs := []",
      "\tjobs.append(B.shape.bind(self))",
      "\tWorkerThreadPool.add_group_task(_one.bind(jobs), 1)",
      "func _one(i: int, jobs: Array) -> void:",
      "\tjobs[i].call()",
    ),
    named,
  );
  assert.deepEqual(start("\tvar job := pick()", "\tWorkerThreadPool.add_task(job)"), [
    "src/a.gd:4 starts a thread on something this check cannot follow",
  ]);
});

test("a call through two dots is followed, and stays in the calling script when that has such a method", () => {
  const scripts = {
    "src/a.gd": [
      "func go(state: State) -> void:",
      "\tWorkerThreadPool.add_task(_load.bind(state))",
      "static func _load(state: State) -> void:",
      "\tstate.surface.load_park(state.id)",
      "\tstate.ground.height_at(1.0)",
      "class Copy:",
      "\tfunc height_at(x: float) -> float:",
      "\t\treturn x",
    ],
    "src/b.gd": [
      "var works: Texture",
      "func load_park(id: String) -> void:",
      "\tif works != null:",
      "\t\tpass",
      "func height_at(x: float) -> float:",
      "\treturn x if works != null else 0.0",
    ],
  };
  assert.deepEqual(found(scripts), ["src/b.gd:3 compares with null"]);
});

test("a function handed to whoever starts the task is followed", () => {
  const handed = (call) =>
    found({
      "src/a.gd": [
        'const B := preload("res://src/b.gd")',
        "func go() -> void:",
        call,
        "func request_build(job) -> void:",
        "\tWorkerThreadPool.add_task(func(): _work(job))",
        "func _work(job) -> void:",
        "\t(job as Callable).call()",
      ],
      "src/b.gd": ["static func shape(at: Object) -> bool:", "\treturn at != null"],
    });
  assert.deepEqual(handed("\trequest_build(B.shape.bind(self))"), [
    "src/b.gd:2 compares with null",
  ]);
  assert.deepEqual(handed("\trequest_build(B.shape(self))"), []);
});

test("a lock all threads share covers what it calls, a lock per object does not", () => {
  const locked = (lock) =>
    found({
      "src/a.gd": [
        lock,
        "func go() -> void:",
        "\tWorkerThreadPool.add_group_task(_work, 4)",
        "func _work(i: int) -> void:",
        "\t_gate.lock()",
        "\t_check(i)",
        "\t_gate.unlock()",
        "func _check(i) -> bool:",
        "\treturn i != null",
      ],
    });
  assert.deepEqual(locked("static var _gate := Mutex.new()"), []);
  assert.deepEqual(locked("var _gate := Mutex.new()"), ["src/a.gd:9 compares with null"]);
});

test("a look-up with a raw Dictionary field is named, going through one is not", () => {
  assert.deepEqual(
    forms("var row := {}", "var list := [row]", 'if "tall" in row["tags"] or row["kind"] in list:'),
    ["looks something up with a raw Dictionary field"],
  );
  assert.deepEqual(
    forms(
      "var row := {}",
      'for tag: String in row["tags"]:',
      '\tif (row["tags"] as Array).has(tag) or String(row["kind"]) in ["a", "b"]:',
      "\t\tpass",
    ),
    [],
  );
});

test("the check follows a call on a new object and a Thread of its own", () => {
  const made = (start) =>
    found({
      "src/a.gd": [
        'const B := preload("res://src/b.gd")',
        "var reader: Thread",
        "func go() -> void:",
        start,
        "func _work() -> void:",
        "\tB.new().carve(self)",
        ...["c", "d", "e"].flatMap((name) => [
          `class ${name}:`,
          "\tfunc carve() -> void:",
          "\t\tpass",
        ]),
      ],
      "src/b.gd": ["func carve(at: Object) -> bool:", "\treturn at != null"],
    });
  const named = ["src/b.gd:2 compares with null"];
  assert.deepEqual(made("\tWorkerThreadPool.add_task(_work)"), named);
  assert.deepEqual(made("\treader.start(_work)"), named);
  assert.deepEqual(made("\tother.start(_work)"), []);
});

test("lightweight pass 1 matches full parse on multiline func signatures and nested class owners", () => {
  const withClasses = [
    "class_name DemoSheet",
    "const SIDE := 8",
    'func single(s: String = ") -> Fake:") -> int: # ) -> Wrong:',
    "\treturn 1",
    "static func multiline(",
    "\ta: Array = [1, 2], # comment with ) and -> Fake",
    '\tb: Dictionary = { "k": ") -> Nope:" },',
    ") -> Custom.Result:",
    "\tpass",
    "func arrow_next_line(x: int)",
    "\t-> float:",
    "\treturn float(x)",
    "func untyped(a: int):",
    "\tpass",
    "class Inner:",
    "\tstatic func step(",
    "\t\tdt: float,",
    "\t) -> void:",
    "\t\tpass",
    "# column-zero comment inside Inner must not terminate class ownership",
    "\tclass Deep:",
    "\t\tfunc leaf() -> bool:",
    "\t\t\treturn true",
    "\tfunc after_deep() -> String:",
    '\t\treturn ""',
    "func top_after_class() -> Vector2:",
    "\treturn Vector2.ZERO",
  ].join("\n");
  const withoutClasses = [
    "func plain(",
    "\tx: int = 1,",
    ") -> int:",
    "\treturn x",
    'func tricky(s: String = ") -> Fake:"):',
    "\tpass",
    "static func helper() -> float:",
    "\treturn 1.0",
  ].join("\n");
  const summary = (file) => ({
    className: file.className,
    functions: file.functions.map(({ owner, name, returns }) => ({ owner, name, returns })),
  });
  assert.deepEqual(
    summary(scanFile("src/demo.gd", withClasses)),
    summary(readFile("src/demo.gd", withClasses)),
  );
  assert.deepEqual(
    summary(scanFile("src/plain.gd", withoutClasses)),
    summary(readFile("src/plain.gd", withoutClasses)),
  );
  assert.deepEqual(summary(scanFile("src/demo.gd", withClasses)), {
    className: "DemoSheet",
    functions: [
      { owner: "", name: "single", returns: "int" },
      { owner: "", name: "multiline", returns: "Custom.Result" },
      { owner: "", name: "arrow_next_line", returns: "float" },
      { owner: "", name: "untyped", returns: undefined },
      { owner: "Inner", name: "step", returns: "void" },
      { owner: "Deep", name: "leaf", returns: "bool" },
      { owner: "Inner", name: "after_deep", returns: "String" },
      { owner: "", name: "top_after_class", returns: "Vector2" },
    ],
  });
});

test("untyped chained calls follow global byName counts up to 2 and stop at 3 under lazy parsing", () => {
  const chainedBase = {
    "src/a.gd": [
      "func go(x) -> void:",
      "\tWorkerThreadPool.add_task(_work.bind(x))",
      "func _work(x) -> void:",
      "\tx.inner.rare_op()",
    ],
    "src/b.gd": ["var obj: Object", "func rare_op() -> void:", "\tif obj != null:", "\t\tpass"],
    "src/c.gd": ["func rare_op() -> void:", "\tpass"],
  };
  assert.deepEqual(found(chainedBase), ["src/b.gd:3 compares with null"]);
  assert.deepEqual(
    found({ ...chainedBase, "src/d.gd": ["func rare_op() -> void:", "\tpass"] }),
    [],
  );
});

test("uniform returns() uses multiline signatures across unreached scripts and rejects mixed types", () => {
  const returnsBase = {
    "src/a.gd": [
      "func go() -> void:",
      "\tWorkerThreadPool.add_task(_work)",
      "func _work() -> void:",
      "\tvar q := ext_count(1) / 2",
    ],
    "src/b.gd": ["func ext_count(", "\tx: int,", ") -> int:", "\treturn x"],
  };
  assert.deepEqual(found(returnsBase), ["src/a.gd:4 divides whole numbers"]);
  assert.deepEqual(
    found({ ...returnsBase, "src/c.gd": ["func ext_count() -> float:", "\treturn 1.0"] }),
    [],
  );
});

test("cross-file constant lookup lazily parses unreached scripts via typesOf()", () => {
  assert.deepEqual(
    found({
      "src/a.gd": [
        'const Defs := preload("res://src/defs.gd")',
        "func go() -> void:",
        "\tWorkerThreadPool.add_group_task(_work, 2)",
        "func _work(i: int) -> void:",
        "\tvar q := i / Defs.SIDE",
      ],
      "src/defs.gd": ["const SIDE := 8"],
    }),
    ["src/a.gd:5 divides whole numbers"],
  );
});

test("non-rare functionsHandedTo() matches callers via preload() or class_name and ignores others", () => {
  const commonSetup = {
    "src/a.gd": [
      "func setup(job) -> void:",
      "\tWorkerThreadPool.add_task(func(): _run(job))",
      "func _run(job) -> void:",
      "\t(job as Callable).call()",
    ],
    "src/a2.gd": [
      "class_name RunnerA2",
      "func setup(job) -> void:",
      "\tWorkerThreadPool.add_task(func(): _run(job))",
      "func _run(job) -> void:",
      "\t(job as Callable).call()",
    ],
    "src/noise.gd": ["func setup(job) -> void:", "\tpass"],
    "src/b.gd": ["static func bad(x: Object) -> bool:", "\treturn x != null"],
    "src/b2.gd": ["static func bad2(x: Object) -> bool:", "\treturn x != null"],
    "src/b3.gd": ["static func bad3(x: Object) -> bool:", "\treturn x != null"],
    "src/c1.gd": [
      'const A := preload("res://src/a.gd")',
      'const B := preload("res://src/b.gd")',
      "var runner: A",
      "func go() -> void:",
      "\trunner.setup(B.bad.bind(self))",
    ],
    "src/c2.gd": [
      'const B2 := preload("res://src/b2.gd")',
      "var runner: RunnerA2",
      "func go() -> void:",
      "\trunner.setup(B2.bad2.bind(self))",
    ],
    "src/c3.gd": [
      'const B3 := preload("res://src/b3.gd")',
      "var unrelated: Object",
      "func go() -> void:",
      "\tunrelated.setup(B3.bad3.bind(self))",
    ],
  };
  assert.deepEqual(found(commonSetup), [
    "src/b.gd:2 compares with null",
    "src/b2.gd:2 compares with null",
  ]);
});

for (const [rel, safe, unsafe] of [
  ["src/world/scatter.gd", "if not is_instance_valid(field):", "if field == null:"],
  ["src/combat/sector_carver.gd", "if typeof(faces) != TYPE_NIL:", "if faces != null:"],
  [
    "src/presentation/park_props.gd",
    '(inst["tags"] as Array).has("tall")',
    '"tall" in inst["tags"]',
  ],
  ["src/world/terrain.gd", "if is_instance_valid(read[n])", "if read[n] != null"],
])
  test(`${unsafe} is named when it comes back to the real ${path.basename(rel)}`, () => {
    const text = real(rel);
    assert.equal(text.split(safe).length, 2);
    const line = text.slice(0, text.indexOf(safe)).split("\n").length;
    const matchAt = (items) => items.filter((item) => item.rel === rel && item.line === line);
    assert.deepEqual(matchAt(cleanReal()), []);
    const planted = lintThreadForms(sources(), (name) =>
      name === rel ? text.replace(safe, unsafe) : real(name),
    );
    assert.equal(matchAt(planted).length, 1);
  });

function l68Findings(scripts) {
  const texts = Object.fromEntries(
    Object.entries(scripts).map(([rel, lines]) => [rel, lines.join("\n")]),
  );
  return lintThreadForms(Object.keys(texts), (rel) => texts[rel]).filter((f) => f.rule === "L68");
}

function l68Tags(scripts) {
  return l68Findings(scripts).map((f) => {
    const api = /^main-thread-only API \((.+)\) reached from worker thread/.exec(f.message)?.[1];
    return `${f.rel}:${f.line} ${api ?? f.message}`;
  });
}

test("L68 catches direct, transitive, mutex-locked, lambda, Thread.start and Callable worker APIs", () => {
  const apiCases = [
    ["var m := ArrayMesh.new()", "constructs ArrayMesh.new()"],
    [
      "mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)",
      "calls add_surface_from_arrays()",
    ],
    ["RenderingServer.mesh_create()", "calls RenderingServer"],
    ['DisplayServer.window_set_title("bad")', "calls DisplayServer"],
    ["PhysicsServer3D.body_create()", "calls PhysicsServer3D"],
    ["NavigationServer3D.map_create()", "calls NavigationServer3D"],
    ['Input.is_action_pressed("jump")', "reads Input"],
    ["var im := ImmediateMesh.new()", "uses ImmediateMesh"],
    ["var mi := MeshInstance3D.new()", "uses MeshInstance3D"],
    ["var mmi := MultiMeshInstance3D.new()", "uses MultiMeshInstance3D"],
    ["var mm := MultiMesh.new()", "constructs MultiMesh.new()"],
    ["var mat := StandardMaterial3D.new()", "constructs StandardMaterial3D.new()"],
    ["var sm := ShaderMaterial.new()", "constructs ShaderMaterial.new()"],
    ["var n := Node3D.new()", "constructs Node3D.new()"],
    ["add_child(n)", "touches scene tree via add_child()"],
    ["remove_child(n)", "touches scene tree via remove_child()"],
    ["n.queue_free()", "touches scene tree via queue_free()"],
    ["get_tree().quit()", "touches scene tree via get_tree()"],
    ["get_viewport().get_camera_3d()", "touches scene tree via get_viewport()"],
    [
      "mi.set_surface_override_material(0, mat)",
      "touches scene tree via set_surface_override_material()",
    ],
  ];
  for (const [stmt, expectedApi] of apiCases) {
    const items = l68Findings({
      "src/a.gd": [
        "func go() -> void:",
        "\tWorkerThreadPool.add_task(_work)",
        "func _work() -> void:",
        `\t${stmt}`,
      ],
    });
    assert.ok(items.length >= 1, `expected L68 for ${stmt}`);
    assert.ok(items.every((f) => f.rule === "L68" && f.unconditional === true));
    assert.ok(
      items.some((f) => f.line === 4 && f.message.includes(expectedApi)),
      `expected ${expectedApi} for ${stmt}, got ${items.map((f) => f.message).join("; ")}`,
    );
  }

  assert.deepEqual(
    l68Tags({
      "src/a.gd": [
        "func go() -> void:",
        "\tWorkerThreadPool.add_task(_work)",
        "func _work() -> void:",
        "\tvar st := SurfaceTool.new()",
        "\tst.commit()",
      ],
    }),
    ["src/a.gd:5 calls SurfaceTool.commit()"],
  );

  assert.deepEqual(
    l68Tags({
      "src/a.gd": [
        "static var _gate := Mutex.new()",
        'const B := preload("res://src/b.gd")',
        "func go() -> void:",
        "\tWorkerThreadPool.add_group_task(_work, 2)",
        "func _work(i: int) -> void:",
        "\t_gate.lock()",
        "\tB.upload()",
        "\t_gate.unlock()",
      ],
      "src/b.gd": ["static func upload() -> void:", "\tvar m := ArrayMesh.new()"],
    }),
    ["src/b.gd:2 constructs ArrayMesh.new()"],
  );

  assert.deepEqual(
    l68Tags({
      "src/a.gd": [
        "func go() -> void:",
        "\tWorkerThreadPool.add_task(func(): RenderingServer.mesh_create())",
      ],
    }),
    ["src/a.gd:2 calls RenderingServer"],
  );

  assert.deepEqual(
    l68Tags({
      "src/a.gd": [
        "var _t: Thread",
        'const B := preload("res://src/b.gd")',
        "func go() -> void:",
        '\tWorkerThreadPool.add_task(Callable(self, "_worker"))',
        '\t_t.start(Callable(B, "upload"))',
        "func _worker() -> void:",
        "\tadd_child(self)",
      ],
      "src/b.gd": ["static func upload() -> void:", "\tvar mi := MeshInstance3D.new()"],
    }),
    ["src/a.gd:7 touches scene tree via add_child()", "src/b.gd:2 uses MeshInstance3D"],
  );

  assert.deepEqual(
    l68Tags({
      "src/a.gd": [
        "func main_only() -> void:",
        "\tvar m := ArrayMesh.new()",
        "\tvar mi := MeshInstance3D.new()",
        "\tadd_child(mi)",
        "func go() -> void:",
        "\tWorkerThreadPool.add_task(_cpu_only)",
        "func _cpu_only() -> PackedVector3Array:",
        "\tvar img := Image.create_empty(4, 4, false, Image.FORMAT_RGB8)",
        "\tvar n := FastNoiseLite.new()",
        "\tvar st := SurfaceTool.new()",
        "\tst.begin(Mesh.PRIMITIVE_TRIANGLES)",
        "\treturn PackedVector3Array([Vector3.ZERO, Vector3.UP])",
      ],
    }),
    [],
  );
});

test("L68 allows safe deferrals, DisplayServer.get_name(), headless guards, comments and strings", () => {
  assert.deepEqual(
    l68Tags({
      "src/a.gd": [
        'const B := preload("res://src/b.gd")',
        "func go() -> void:",
        "\tWorkerThreadPool.add_task(_work)",
        "func _work() -> void:",
        "\tvar drv := DisplayServer.get_name()",
        '\tvar note := "ArrayMesh.new() MeshInstance3D.new() add_child(n) RenderingServer.mesh_create()"',
        "\t# ArrayMesh.new() RenderingServer.mesh_create() queue_free()",
        '\tcall_deferred("add_child", self)',
        '\tcall_deferred_thread_group("queue_free")',
        "\tadd_child.call_deferred(self)",
        "\tqueue_free.call_deferred()",
        "\tRenderingServer.mesh_clear.call_deferred(RID())",
        "\tRenderingServer.mesh_clear.call_deferred_thread_group(RID())",
        "\tself._upload.call_deferred()",
        "\t_upload.call_deferred()",
        "\tB.upload.bind(drv).call_deferred()",
        "\tB.upload.call_deferred_thread_group()",
        "func _upload() -> void:",
        "\tadd_child(Node3D.new())",
      ],
      "src/b.gd": [
        "static func upload(_d = null) -> void:",
        "\tvar m := ArrayMesh.new()",
        "\tRenderingServer.mesh_create()",
      ],
    }),
    [],
  );

  assert.deepEqual(
    l68Tags({
      "src/a.gd": [
        "func go() -> void:",
        "\tWorkerThreadPool.add_task(_work)",
        "func _work() -> void:",
        "\tself._upload.call_deferred(ArrayMesh.new())",
        "\tRenderingServer.mesh_clear.call_deferred(MeshInstance3D.new())",
        "func _upload(_x) -> void:",
        "\tpass",
      ],
    }),
    ["src/a.gd:4 constructs ArrayMesh.new()", "src/a.gd:5 uses MeshInstance3D"],
  );

  const envScript = [
    "static func is_headless() -> bool:",
    '\treturn DisplayServer.get_name() == "headless"',
  ];

  assert.deepEqual(
    l68Tags({
      "src/env.gd": envScript,
      "src/a.gd": [
        'const Env := preload("res://src/env.gd")',
        "func go_elif(threaded: bool) -> void:",
        "\tif threaded and Env.is_headless():",
        "\t\t_bake()",
        "\telif threaded:",
        "\t\tWorkerThreadPool.add_task(_bake)",
        "func go_direct() -> void:",
        '\tif DisplayServer.get_name() != "headless":',
        "\t\tWorkerThreadPool.add_task(_bake)",
        "func go_early() -> void:",
        "\tif Env.is_headless():",
        "\t\treturn",
        "\tWorkerThreadPool.add_task(_bake)",
        "func _bake() -> void:",
        "\tvar m := ArrayMesh.new()",
        "\tm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, [])",
      ],
    }),
    [],
  );

  assert.deepEqual(
    l68Tags({
      "src/env.gd": envScript,
      "src/a.gd": [
        'const Env := preload("res://src/env.gd")',
        "func bad_or(force: bool) -> void:",
        "\tif not Env.is_headless() or force:",
        "\t\tWorkerThreadPool.add_task(_bake_or)",
        "func bad_mismatch(other: bool, threaded: bool) -> void:",
        "\tif other and Env.is_headless():",
        "\t\tpass",
        "\telif threaded:",
        "\t\tWorkerThreadPool.add_task(_bake_mismatch)",
        "func bad_gpu() -> void:",
        "\tif not Env.is_headless():",
        "\t\tWorkerThreadPool.add_task(_bake_gpu)",
        "func bad_mixed() -> void:",
        "\tif not Env.is_headless():",
        "\t\tWorkerThreadPool.add_task(_bake_mixed)",
        "\tWorkerThreadPool.add_task(_bake_mixed)",
        "func _bake_or() -> void:",
        "\tvar m := ArrayMesh.new()",
        "func _bake_mismatch() -> void:",
        "\tvar m := ArrayMesh.new()",
        "func _bake_gpu() -> void:",
        "\tvar mi := MeshInstance3D.new()",
        "func _bake_mixed() -> void:",
        "\tvar m := ArrayMesh.new()",
      ],
    }),
    [
      "src/a.gd:18 constructs ArrayMesh.new()",
      "src/a.gd:20 constructs ArrayMesh.new()",
      "src/a.gd:22 uses MeshInstance3D",
      "src/a.gd:24 constructs ArrayMesh.new()",
    ],
  );
});

test("L68 resolves inner-class member and local dispatch without matching unrelated methods", () => {
  const base = (innerBody) => ({
    "src/a.gd": [
      "static func build() -> Node3D:",
      "\tvar mm := MultiMesh.new()",
      "\treturn Node3D.new()",
      "class Placement:",
      "\tfunc build(c: int) -> void:",
      `\t\t${innerBody}`,
      "class Runner:",
      "\tvar _p: Placement",
      "\tfunc start() -> void:",
      "\t\tWorkerThreadPool.add_group_task(_p.build, 4)",
      "func start_local() -> void:",
      "\tvar local_p := Placement.new()",
      "\tWorkerThreadPool.add_group_task(local_p.build, 4)",
    ],
  });
  assert.deepEqual(l68Tags(base("var x := c + 1")), []);
  assert.deepEqual(l68Tags(base("var m := ArrayMesh.new()")), [
    "src/a.gd:6 constructs ArrayMesh.new()",
  ]);

  assert.deepEqual(
    l68Tags({
      "src/a.gd": [
        "static func helper() -> void:",
        "\tvar n := Node3D.new()",
        "class Worker:",
        "\tfunc helper() -> void:",
        "\t\tvar m := ArrayMesh.new()",
        "func go() -> void:",
        "\tWorkerThreadPool.add_task(_run)",
        "func _run() -> void:",
        "\tvar w: Worker = Worker.new()",
        "\tw.helper()",
        "\tvar st := SurfaceTool.new()",
        "\tst.index()",
      ],
      "src/unrelated.gd": ["func index() -> void:", "\tvar mmi := MultiMeshInstance3D.new()"],
    }),
    ["src/a.gd:5 constructs ArrayMesh.new()"],
  );
});

test("L68 is clean on live core-loop and catches planted ArrayMesh.new() in real worker targets", () => {
  const clean = cleanReal();
  assert.deepEqual(
    clean.filter((f) => f.rule === "L58"),
    [],
  );
  assert.deepEqual(
    clean.filter((f) => f.rule === "L68"),
    [],
  );

  for (const [rel, anchor] of [
    ["src/world/events/natural.gd", "static func plan(world, park: Dictionary) -> Dictionary:"],
    ["src/world/events/event_ground.gd", "static func overlay_surface_arrays("],
    ["src/world/scatter.gd", "func build(c: int) -> void:"],
    ["src/core/palette.gd", "static func _paint_workshop_sky() -> Image:"],
  ]) {
    const text = real(rel);
    const idx = text.indexOf(anchor);
    assert.ok(idx >= 0, `anchor missing in ${rel}`);
    const nl = text.indexOf("\n", idx);
    const indent = text.slice(nl + 1).match(/^(\t+)/)?.[1] ?? "\t";
    const line = text.slice(0, nl + 1).split("\n").length;
    const mutated =
      text.slice(0, nl + 1) + `${indent}var _planted := ArrayMesh.new()\n` + text.slice(nl + 1);
    const hits = lintThreadForms(sources(), (name) => (name === rel ? mutated : real(name))).filter(
      (f) => f.rule === "L68" && f.rel === rel && f.line === line,
    );
    assert.equal(hits.length, 1, `expected planted L68 in ${rel}:${line}`);
    assert.equal(hits[0].unconditional, true);
  }

  const pal = real("src/core/palette.gd");
  const deferAnchor = "static func _fill_waiting_skies() -> void:\n";
  assert.ok(pal.includes(deferAnchor));
  const deferMutated = pal.replace(deferAnchor, `${deferAnchor}\tvar _main := Node3D.new()\n`);
  const deferHits = lintThreadForms(sources(), (name) =>
    name === "src/core/palette.gd" ? deferMutated : real(name),
  ).filter((f) => f.rule === "L68");
  assert.deepEqual(deferHits, []);
});

test("lazy scanFile and eager readFile reach identical starts, L58 and L68 findings on live core-loop", async () => {
  const { threadForms } = await import("./thread-forms.mjs");
  const rels = sources().filter((rel) => rel.startsWith("src/") && rel.endsWith(".gd"));
  assert.ok(rels.length >= 1200, `expected >= 1200 src scripts, got ${rels.length}`);
  const lazyFiles = rels.map((rel) => scanFile(rel, real(rel)));
  const lazy = threadForms(lazyFiles);
  const parsedLazy = lazyFiles.filter((file) => file.lines !== null).length;
  const eagerFiles = rels.map((rel) => readFile(rel, real(rel)));
  const eager = threadForms(eagerFiles);

  const normStart = (s) => ({
    rel: s.rel,
    line: s.line,
    headlessGuarded: s.headlessGuarded,
    roots: s.roots.map((f) => `${f.file.rel}:${f.owner}:${f.name}:${f.first}`),
  });
  const normPlace = (p) => ({
    rel: p.rel,
    line: p.line,
    forms: p.forms,
    apis: p.apis,
    start: `${p.start.rel}:${p.start.line}`,
  });

  assert.equal(lazy.starts.length, eager.starts.length);
  assert.ok(lazy.starts.length >= 60);
  assert.ok(parsedLazy <= 145, `expected parsedLazy <= 145, got ${parsedLazy}`);
  assert.deepEqual(lazy.starts.map(normStart), eager.starts.map(normStart));
  assert.deepEqual(lazy.places.map(normPlace), eager.places.map(normPlace));
  assert.deepEqual(lazy.mainThreadPlaces.map(normPlace), eager.mainThreadPlaces.map(normPlace));
  assert.equal(lazy.places.length, 0);
  assert.equal(lazy.mainThreadPlaces.length, 0);
});
