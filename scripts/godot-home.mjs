import path from "node:path";

// quirk: Godot on macOS (platform/macos/os_macos.mm) ignores XDG_DATA_HOME and resolves user:// under $HOME/Library/Application Support.
// quirk: glibc opens heap arenas for every thread, which costs a game about 1 GB on a 32-thread PC. The AppImage caps them too.
export function userDataEnv(dir, platform = process.platform, env = process.env) {
  // quirk: Godot ignores a relative XDG folder and takes the real one under the home folder, saves included.
  const relative = [
    ["XDG_DATA_HOME", dir],
    ["XDG_CONFIG_HOME", env.XDG_CONFIG_HOME],
    ["XDG_CACHE_HOME", env.XDG_CACHE_HOME],
  ].find(([, value]) => value && !path.isAbsolute(value));
  if (relative)
    throw new Error(
      `${relative[0]}=${relative[1]} is not a full path, so the game would not use it`,
    );
  if (platform === "darwin") return { XDG_DATA_HOME: dir, HOME: dir };
  if (platform !== "linux") return { XDG_DATA_HOME: dir };
  return { XDG_DATA_HOME: dir, MALLOC_ARENA_MAX: "4" };
}

export function scratchHomeEnv(makeDir, platform = process.platform) {
  return platform === "darwin" ? { HOME: makeDir() } : {};
}
