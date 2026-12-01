// quirk: Godot on macOS (platform/macos/os_macos.mm) ignores XDG_DATA_HOME and resolves user:// under $HOME/Library/Application Support.
export function userDataEnv(dir, platform = process.platform) {
  return platform === "darwin" ? { XDG_DATA_HOME: dir, HOME: dir } : { XDG_DATA_HOME: dir };
}

export function scratchHomeEnv(makeDir, platform = process.platform) {
  return platform === "darwin" ? { HOME: makeDir() } : {};
}
