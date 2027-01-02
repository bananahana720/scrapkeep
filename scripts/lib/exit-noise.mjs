// quirk: headless Godot on macOS frees its stand-in shaders too late and says so as its last act; Linux never does.
const SHADERS_LEFT =
  /^ERROR: \d+ RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit\.\r?$/;

// quirk: wider than the rule above, for short tests that end in the middle of a game.
const TEARDOWN_NOISE =
  /^ERROR: \d+ (?:RID allocations of type '\w*RendererDummy\w*' were leaked|resources still in use) at exit\b.*\r?\n?/gm;

export const withoutTeardownNoise = (output, platform = process.platform) =>
  platform === "darwin" ? output.replace(TEARDOWN_NOISE, "") : output;

export const firstError = (log, platform = process.platform) =>
  log
    .split("\n")
    .find(
      (line) =>
        /^(?:SCRIPT ERROR|SHADER ERROR|ERROR): /.test(line) &&
        !(platform === "darwin" && SHADERS_LEFT.test(line)),
    )
    ?.trimEnd();
