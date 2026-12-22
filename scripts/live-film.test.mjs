import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { checkRenderLog, renderErrors } from "./lib/render-errors.mjs";

const bind =
  'ERROR: Parameter "uniform_set" is null.\n   at: draw_list_bind_uniform_set (servers/rendering/rendering_device.cpp:5787)\n';

test("a successful movie with a planted draw error fails and reports every occurrence", () => {
  const out = mkdtempSync(path.join(tmpdir(), "film-log-"));
  try {
    const log = path.join(out, "play.log");
    writeFileSync(log, bind.repeat(6) + "self-play: run won at 300.00 s\n");
    assert.throws(() => checkRenderLog(log), /render errors: 6.*uniform_set/);
  } finally {
    rmSync(out, { recursive: true, force: true });
  }
});

test("count shader and driver errors but leave warnings and non-render errors alone", () => {
  const log = [
    "WARNING: fallback",
    "   at: foo (servers/rendering/foo.cpp:1)",
    "ERROR: sound",
    "   at: bar (servers/audio/bar.cpp:2)",
    "SHADER ERROR: compilation failed",
    "ERROR: failed to bind",
    "   at: foo (drivers/metal/rendering_device_driver_metal.mm:3)",
    "ERROR: failed to draw",
    "   at: foo (drivers/vulkan/rendering_device_driver_vulkan.cpp:4)",
    "ERROR: unrelated material failure",
    "   at: material_get (servers/rendering/renderer_rd/storage_rd/material_storage.cpp:1)",
  ];
  assert.equal(renderErrors(log.join("\r\n")).errors, 4);
});

test("only the two known particle shutdown messages are exempt", () => {
  const log = [
    "ERROR: 13 shaders of type ParticlesShaderRD were never freed",
    "   at: ~ShaderRD (servers/rendering/renderer_rd/shader_rd.cpp:1236)",
    "ERROR: 13 RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit.",
  ].join("\n");
  assert.deepEqual(renderErrors(log), { errors: 0, ignored: 2, first: undefined });
  assert.equal(renderErrors(log.replace("ParticlesShaderRD", "OtherShaderRD")).errors, 1);
  assert.equal(renderErrors(log + "\n" + bind).errors, 1);
});
