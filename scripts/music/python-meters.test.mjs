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
  '    kwargs["timeout"] = kwargs["timeout"] / 200',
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

function runHarness(fakeBody) {
  const dir = mkdtempSync(path.join(os.tmpdir(), "python-meters-"));
  try {
    const fake = path.join(dir, "ffmpeg");
    writeFileSync(fake, fakeBody, { mode: 0o755 });
    chmodSync(fake, 0o755);
    const res = spawnSync("python3", ["-I", "-c", HARNESS, SKETCH_DIR], {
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
  const lines = runHarness("#!/bin/sh\nexec sleep 30\n");
  assert.deepEqual(lines, [
    "TimeoutExpired ffmpeg",
    "TimeoutExpired ffmpeg",
    "TimeoutExpired ffmpeg",
    "TimeoutExpired ffmpeg",
  ]);
});

test("Python ffmpeg meters raise CalledProcessError naming ffmpeg on non-zero exit", () => {
  const lines = runHarness("#!/bin/sh\ncat >/dev/null\nexit 1\n");
  assert.deepEqual(lines, [
    "CalledProcessError ffmpeg",
    "CalledProcessError ffmpeg",
    "CalledProcessError ffmpeg",
    "CalledProcessError ffmpeg",
  ]);
});
