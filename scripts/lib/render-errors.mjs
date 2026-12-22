import { readFileSync } from "node:fs";

// quirk: Godot 4.7 reports retained particle shaders during shutdown, after the last draw.
const shutdown = [
  /^ERROR: \d+ shaders of type ParticlesShaderRD were never freed$/,
  /^ERROR: \d+ RID allocations of type 'N10RendererRD15MaterialStorage6ShaderE' were leaked at exit\.$/,
];

export function renderErrors(log) {
  const lines = log.split(/\r?\n/);
  let errors = 0;
  let ignored = 0;
  let first;
  for (const [i, line] of lines.entries()) {
    if (!/^(?:SHADER )?ERROR:/.test(line)) continue;
    if (shutdown.some((pattern) => pattern.test(line))) {
      ignored++;
      continue;
    }
    const where = lines[i + 1] ?? "";
    if (
      !line.startsWith("SHADER ERROR:") &&
      !line.includes('Parameter "uniform_set" is null') &&
      !/\((?:servers\/rendering|drivers\/(?:metal|vulkan|gles3))\//.test(where)
    )
      continue;
    errors++;
    first ??= line;
  }
  return { errors, ignored, first };
}

export function checkRenderLog(file) {
  const { errors, ignored, first } = renderErrors(readFileSync(file, "utf8"));
  const summary = `render errors: ${errors}, shutdown diagnostics: ${ignored}`;
  if (errors) throw new Error(`${summary}. ${first} See ${file}`);
  console.log(summary);
}
