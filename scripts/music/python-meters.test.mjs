import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const SKETCH_DIR = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "..",
  "..",
  "sketches",
  "core-loop",
);

const HARNESS = [
  "import subprocess, sys, types",
  "from pathlib import Path",
  'sys.modules["numpy"] = types.ModuleType("numpy")',
  'sys.modules["soundfile"] = types.ModuleType("soundfile")',
  "sketch = Path(sys.argv[1])",
  'sys.path.insert(0, str(sketch / "tools" / "ace"))',
  'sys.path.insert(0, str(sketch / "design-v3" / "score"))',
  "import check_mix, package_core_packs, package_phase_tracks",
  "real_run = subprocess.run",
  "def wrapped_run(*args, **kwargs):",
  '    assert kwargs.get("timeout") == 60, f"expected timeout=60, got {kwargs.get(\'timeout\')!r}"',
  '    kwargs["timeout"] = kwargs["timeout"] / float(sys.argv[2])',
  "    return real_run(*args, **kwargs)",
  "subprocess.run = wrapped_run",
  "class FakePcm:",
  "    def __radd__(self, other):",
  "        return self",
  "    def astype(self, _dtype):",
  "        return self",
  "    def tobytes(self):",
  '        return b"\\x00" * 8',
  'pcm = {"drums": FakePcm()}',
  "calls = [",
  '    ("check_mix.load", lambda: check_mix.load("fake.wav")),',
  '    ("check_mix.meter", lambda: check_mix.meter("fake.wav")),',
  '    ("package_core_packs.lufs_tp", lambda: package_core_packs.lufs_tp(pcm)),',
  '    ("package_phase_tracks.lufs_tp", lambda: package_phase_tracks.lufs_tp(pcm)),',
  "]",
  "for name, fn in calls:",
  "    try:",
  "        fn()",
  "    except Exception as exc:",
  '        print(type(exc).__name__, getattr(exc, "cmd", ["?"])[0])',
  "    else:",
  '        raise AssertionError(f"{name} returned without raising")',
].join("\n");

function runHarness(fakeBody, scale) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "python-meters-"));
  try {
    const fake = path.join(dir, "ffmpeg");
    writeFileSync(fake, fakeBody, { mode: 0o755 });
    chmodSync(fake, 0o755);
    const res = spawnSync("python3", ["-I", "-c", HARNESS, SKETCH_DIR, String(scale)], {
      encoding: "utf8",
      timeout: 30_000,
      killSignal: "SIGKILL",
      env: { ...process.env, PATH: `${dir}:${process.env.PATH}` },
    });
    assert.equal(res.error, undefined, res.error?.message);
    assert.equal(res.status, 0, res.stderr);
    return res.stdout.trim().split("\n").filter(Boolean);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("Python ffmpeg meters enforce a 60 s timeout and stop a hung ffmpeg", () => {
  const lines = runHarness("#!/bin/sh\nexec sleep 30\n", 200);
  assert.deepEqual(lines, [
    "TimeoutExpired ffmpeg",
    "TimeoutExpired ffmpeg",
    "TimeoutExpired ffmpeg",
    "TimeoutExpired ffmpeg",
  ]);
});

test("Python ffmpeg meters raise CalledProcessError naming ffmpeg on non-zero exit", () => {
  const lines = runHarness("#!/bin/sh\ncat >/dev/null\nexit 1\n", 1);
  assert.deepEqual(lines, [
    "CalledProcessError ffmpeg",
    "CalledProcessError ffmpeg",
    "CalledProcessError ffmpeg",
    "CalledProcessError ffmpeg",
  ]);
});

const SCAN = [
  "import ast, sys",
  "from pathlib import Path",
  "sketch = Path(sys.argv[1])",
  "dirs = [",
  '    (sketch / "tools" / "ace", lambda p: not p.name.endswith("_test.py")),',
  '    (sketch / "design-v3" / "score", lambda _p: True),',
  '    (sketch / "design-v3" / "sound", lambda _p: True),',
  "]",
  "files = []",
  "for d, keep in dirs:",
  "    if not d.is_dir():",
  '        raise SystemExit(f"missing dir: {d}")',
  '    found = [p for p in sorted(d.glob("*.py")) if keep(p)]',
  "    if not found:",
  '        raise SystemExit(f"no py files in: {d}")',
  "    files.extend(found)",
  'for name in ("anim_pilot_drop.py", "anim_rivet_drop.py", "render_pilot_trio.py"):',
  '    p = sketch / "tools" / "blender" / name',
  "    if not p.is_file():",
  '        raise SystemExit(f"missing file: {p}")',
  "    files.append(p)",
  "for p in files:",
  "    rel = p.relative_to(sketch).as_posix()",
  '    tree = ast.parse(p.read_text(encoding="utf-8"), filename=str(p))',
  "    for node in ast.walk(tree):",
  "        if not isinstance(node, ast.Call):",
  "            continue",
  "        func = node.func",
  "        callee = func.attr if isinstance(func, ast.Attribute) else func.id if isinstance(func, ast.Name) else None",
  '        if callee not in ("run", "check_output", "Popen"):',
  "            continue",
  "        if not node.args or not isinstance(node.args[0], ast.List) or not node.args[0].elts:",
  "            continue",
  "        first = node.args[0].elts[0]",
  '        if not isinstance(first, ast.Constant) or first.value not in ("ffmpeg", "ffprobe", "rubberband"):',
  "            continue",
  "        timeout = None",
  "        for kw in node.keywords:",
  '            if kw.arg == "timeout" and isinstance(kw.value, ast.Constant):',
  "                timeout = kw.value.value",
  '        print(f"{rel}\\t{first.value}\\t{timeout}")',
].join("\n");

const EXPECTED_COUNTS = {
  "design-v3/score/check_mix.py": 2,
  "design-v3/score/check_score.py": 1,
  "design-v3/sound/evolve.py": 3,
  "design-v3/sound/gapfill.py": 2,
  "design-v3/sound/gate_cue.py": 1,
  "design-v3/sound/grid_stretch.py": 1,
  "design-v3/sound/overnight.py": 2,
  "design-v3/sound/radio_takes.py": 2,
  "tools/ace/package_core_packs.py": 2,
  "tools/ace/package_music.py": 1,
  "tools/ace/package_phase_tracks.py": 2,
  "tools/ace/package_render_music.py": 2,
  "tools/ace/repage.py": 2,
  "tools/blender/anim_pilot_drop.py": 1,
  "tools/blender/anim_rivet_drop.py": 1,
  "tools/blender/render_pilot_trio.py": 1,
};

test("Every music and Blender ffmpeg, ffprobe and rubberband call carries its time limit", () => {
  const res = spawnSync("python3", ["-I", "-c", SCAN, SKETCH_DIR], {
    encoding: "utf8",
    timeout: 30_000,
    killSignal: "SIGKILL",
  });
  assert.equal(res.error, undefined, res.error?.message);
  assert.equal(res.status, 0, res.stderr);
  const rows = res.stdout
    .trim()
    .split("\n")
    .filter(Boolean)
    .map((line) => {
      const [file, tool, timeout] = line.split("\t");
      return { file, tool, timeout };
    });
  const counts = {};
  for (const { file } of rows) {
    counts[file] = (counts[file] ?? 0) + 1;
  }
  assert.deepEqual(counts, EXPECTED_COUNTS);
  assert.equal(rows.length, 26);
  for (const { file, tool, timeout } of rows) {
    const expected =
      tool === "rubberband" ? "600" : file.startsWith("tools/blender/") ? "300" : "60";
    assert.equal(
      timeout,
      expected,
      `${file} ${tool}: expected timeout=${expected}, got ${timeout}`,
    );
  }
});
