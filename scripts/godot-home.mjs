// quirk: Godot on macOS (platform/macos/os_macos.mm) ignores XDG_DATA_HOME and resolves user:// under $HOME/Library/Application Support.
// quirk: glibc opens heap arenas for every thread, which costs a game about 1 GB on a 32-thread PC. The AppImage caps them too.
export function userDataEnv(dir, platform = process.platform) {
  if (platform === "darwin") return { XDG_DATA_HOME: dir, HOME: dir };
  if (platform !== "linux") return { XDG_DATA_HOME: dir };
  return { XDG_DATA_HOME: dir, MALLOC_ARENA_MAX: "4" };
}

export function scratchHomeEnv(makeDir, platform = process.platform) {
  return platform === "darwin" ? { HOME: makeDir() } : {};
}
