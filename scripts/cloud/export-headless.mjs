import { copyFile, mkdir, readFile, writeFile } from "node:fs/promises";
import { existsSync, readdirSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain } from "../lib/cli.ts";
import { execSyncTyped } from "../lib/exec.ts";
import { gitExec } from "../lib/git.ts";
import { withGodotRun, withGodotRunSync } from "../lib/godot-runner.ts";
import { configuredGodotBin } from "../lib/godot-runtime.ts";
import {
  checkImportStamp,
  godotIdentity,
  hasValidUidCache,
  writeImportStamp,
} from "../import-stamp.mjs";
import {
  WIN_PROOFS,
  playProofTries,
  proofLibraries,
  releaseGateFailures,
  winProofBotArgs,
  winProofFailures,
  winProofLine,
  winProofTimeoutMs,
} from "../sketch-export.mjs";

const root = REPO_ROOT;
const sketch = "sketches/core-loop";
const project = path.join(root, sketch);
const errorLine = /^(SCRIPT ERROR|ERROR)\b/m;
const MAX_BUF = 256 * 1024 * 1024;

function toLegacyRun(result) {
  if (result.ok) return { status: 0, text: result.stdout + result.stderr };
  if (result.kind === "spawn_error") return { status: null, text: result.message };
  return {
    status: result.kind === "exit" ? result.code : null,
    text: result.stdout + result.stderr,
  };
}

function step(label, result, extra = []) {
  const problems = [...extra];
  if (result.status !== 0) problems.push("exit " + result.status);
  if (errorLine.test(result.text)) problems.push("SCRIPT ERROR or ERROR line in the output");
  if (problems.length > 0) {
    throw new Error(label + ": " + problems.join("; ") + "\n" + result.text.slice(-2000));
  }
  console.log("PASS " + label);
}

function runInState(binary, stateDir, args, opts = {}) {
  return withGodotRunSync(
    { label: "cloud-export", godotBin: binary, stateDir, cleanup: "on_clean" },
    (ctx) => toLegacyRun(ctx.runSync(args, { maxBufferBytes: MAX_BUF, ...opts })),
  );
}

function runExportedExe(exe, stateDir, args, cwd) {
  return withGodotRunSync(
    { label: "cloud-export-exe", godotBin: exe, stateDir, cleanup: "on_clean" },
    (ctx) =>
      toLegacyRun(
        execSyncTyped({
          command: exe,
          args,
          cwd,
          env: ctx.env,
          maxBufferBytes: MAX_BUF,
        }),
      ),
  );
}

async function main() {
  const binary = configuredGodotBin();
  if (!binary || !existsSync(binary)) {
    throw new Error("set GODOT_BIN to the Godot 4.7.2 editor (the cloud SessionStart hook does)");
  }
  const winProof = process.argv.includes("--win-proof");
  const stamp = new Date().toISOString().replace(/[-:]/g, "").replace(/\..*/, "");
  const outDir = path.join(root, "artifacts/local/cloud-export", stamp);
  await mkdir(outDir, { recursive: true });

  const exe = path.join(outDir, "core-loop.x86_64");
  const lines = [];

  await withGodotRun(
    {
      label: "cloud-export-build",
      godotBin: binary,
      stateDir: path.join(outDir, "state-build"),
      linkTemplates: true,
      cleanup: "on_clean",
    },
    async (buildCtx) => {
      const godotId = godotIdentity(binary);
      const stampOk =
        process.env.SMOKE_FORCE_IMPORT !== "1" &&
        checkImportStamp(root, sketch, { godot: godotId }).ok;
      if (stampOk) {
        console.log("PASS editor import (cached)");
      } else {
        step(
          "editor import",
          toLegacyRun(
            buildCtx.runSync(["--headless", "--path", project, "--editor", "--import"], {
              maxBufferBytes: MAX_BUF,
            }),
          ),
        );
        if (hasValidUidCache(root, sketch)) {
          writeImportStamp(root, sketch, { godot: godotId });
        }
      }
      const gate = runInState(
        binary,
        path.join(outDir, "state-gate"),
        [
          "--headless",
          "--path",
          project,
          "--script",
          "res://tests/release_gate_placeholder_test.gd",
        ],
        { env: { SCRAPKEEP_RELEASE_GATE: "1" } },
      );
      const gateFailures = releaseGateFailures(gate.text, gate.status);
      if (gateFailures.length > 0) throw new Error("release gate\n" + gateFailures.join("\n"));
      console.log("PASS release gate");

      step(
        "export Linux x64",
        toLegacyRun(
          buildCtx.runSync(
            ["--headless", "--path", project, "--export-release", "Linux x64", exe],
            {
              maxBufferBytes: MAX_BUF,
            },
          ),
        ),
        existsSync(exe) ? [] : ["no executable"],
      );
      step(
        "boot 300 frames",
        runExportedExe(
          exe,
          path.join(outDir, "state-boot300"),
          ["--headless", "--quit-after", "300"],
          outDir,
        ),
      );
      step(
        "park table boot 600 frames",
        runExportedExe(
          exe,
          path.join(outDir, "state-boot600"),
          ["--headless", "--table=park", "--quit-after", "600"],
          outDir,
        ),
      );

      if (!winProof) return;
      const proofDir = outDir + "-win-proof";
      await mkdir(proofDir, { recursive: true });
      const pack = path.join(proofDir, "proof.pck");
      step(
        "export Linux x64 proof pack",
        toLegacyRun(
          buildCtx.runSync(
            ["--headless", "--path", project, "--export-pack", "Linux x64 proof", pack],
            {
              maxBufferBytes: MAX_BUF,
            },
          ),
        ),
      );
      const addons = path.join(project, "addons");
      const addonFiles = existsSync(addons)
        ? readdirSync(addons, { recursive: true }).map((rel) =>
            path.join("addons", String(rel)).split(path.sep).join("/"),
          )
        : [];
      for (const rel of proofLibraries(addonFiles)) {
        await mkdir(path.join(proofDir, path.dirname(rel)), { recursive: true });
        await copyFile(path.join(project, rel), path.join(proofDir, rel));
      }
      for (const proof of WIN_PROOFS) {
        const proofRoot = path.join(proofDir, proof.dir);
        const result = await playProofTries(proof, (attempt) =>
          playOnce(
            (proof.tries ?? 1) > 1 ? path.join(proofRoot, "try-" + attempt) : proofRoot,
            proof,
          ),
        );
        if (!result.ok) throw new Error(proof.label + "\n" + result.failure);
        console.log("PASS " + result.line);
        lines.push(result.line);
      }

      async function playOnce(base, proof) {
        const out = path.join(base, "run");
        const bot = runInState(
          binary,
          path.join(base, "state"),
          [
            "--headless",
            "--fixed-fps",
            "90",
            "--main-pack",
            pack,
            "--script",
            "res://tools/bot_run.gd",
            "--",
            ...winProofBotArgs(proof, out),
          ],
          { cwd: proofDir, timeoutMs: winProofTimeoutMs(proof) },
        );
        const rowsPath = path.join(out, "bots.ndjson");
        const rowsText = existsSync(rowsPath) ? await readFile(rowsPath, "utf8") : "";
        const failures = winProofFailures(bot.text, bot.status, rowsText);
        if (failures.length > 0) {
          return {
            ok: false,
            failure: failures.join("\n") + "\n" + bot.text.slice(-2000),
            summary: failures[0],
          };
        }
        return { ok: true, line: winProofLine(JSON.parse(rowsText.trim()), pack, proof) };
      }
    },
  );

  const head = gitExec(["rev-parse", "HEAD"]);
  await writeFile(
    path.join(outDir, "BUILD.txt"),
    [
      "commit: " + head,
      "built: " + stamp + " in a cloud container (scripts/cloud/export-headless.mjs)",
      "godot: 4.7.2.stable",
      "stems: none (ACE stems live on Andrew's machine)",
      "boss smoke: not run (needs a Vulkan GPU)",
      winProof ? lines.join("\n") : "win proof: not run",
      "",
    ].join("\n"),
  );
  console.log("executable: " + exe);
}

if (isMain(import.meta.url)) {
  main().catch((error) => {
    console.error("cloud export: " + error.message);
    process.exit(1);
  });
}
