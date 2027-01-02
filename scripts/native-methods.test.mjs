import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./lib/cli.mjs";

const folder = path.join(REPO_ROOT, "sketches/core-loop/native/horde_stepper");

test("both built crowd libraries know every method of the source", () => {
  const methods = ["horde_stepper.cpp", "machine_poser.h"].flatMap((file) =>
    [
      ...readFileSync(path.join(folder, file), "utf8").matchAll(
        /\breg_method\(&\w+, "(\w+)"/g,
      ),
    ].map((match) => match[1]),
  );
  assert.ok(
    methods.includes("height_at") && methods.includes("tip_over"),
    "no methods found in the source",
  );
  for (const built of [
    "libhorde_stepper.linux.template_release.x86_64.so",
    "libhorde_stepper.macos.template_release.universal.dylib",
  ]) {
    const library = readFileSync(path.join(folder, "bin", built), "latin1");
    const missing = methods.filter((name) => !library.includes(`\0${name}\0`));
    assert.deepEqual(
      missing,
      [],
      `${built} is older than its source: build it again`,
    );
  }
});
