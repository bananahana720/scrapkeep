export const SERVER_ENV_KEYS = Object.freeze([
  "APP_ORIGIN",
  "BRAND_NAME",
  "CAPTURE_ENABLED",
  "HOST",
  "LEADS_DATA_DIR",
  "PORT",
  "PRIVACY_URL",
  "STORE_URL",
]);

export const TOOLING_ENV_KEYS = Object.freeze([
  "ARTIFACT_DIR",
  "BRIEF_CHECK_MUSIC_DIR",
  "CHROMIUM_PATH",
  "CI",
  "CLAUDE_OPEN_WAIT",
  "CODEX_HOME",
  "DISPLAY",
  "FRAMETIME_NO_QUIET",
  "GAME_URL",
  "GITHUB_OUTPUT",
  "GITHUB_STEP_SUMMARY",
  "GODOT_BIN",
  "HOME",
  "JAVA",
  "MANGOHUD",
  "MANGOHUD_CONFIG",
  "PATH",
  "SCRAPKEEP_GEMINI_BIN",
  "SCRAPKEEP_LOCK_DIR",
  "SCRAPKEEP_QUIET_DIR",
  "SCRAPKEEP_TEST_BATCH",
  "SCRAPKEEP_WHOLE_TESTS",
  "SMOKE_BATCH_SIZE",
  "SMOKE_DEBUG_ARGS",
  "SMOKE_FLAGS",
  "SMOKE_FORCE_IMPORT",
  "SMOKE_FULL",
  "SMOKE_JOBS",
  "SMOKE_LOG_DIR",
  "SMOKE_SLOTS",
  "SMOKE_TIME_SCALE",
  "TLA2TOOLS",
  "VERIFY_WEB_KIT_PORT",
  "VERIFY_WEB_VITE_PORT",
  "WAYLAND_DISPLAY",
  "XDG_CACHE_HOME",
  "XDG_CONFIG_HOME",
  "XDG_DATA_HOME",
  "XDG_RUNTIME_DIR",
  "npm_execpath",
]);

export const ALL_ENV_KEYS = new Set([...SERVER_ENV_KEYS, ...TOOLING_ENV_KEYS]);

export function parseDotEnvKeys(text) {
  const keys = [];
  for (const rawLine of String(text ?? "")
    .replace(/\r\n?/g, "\n")
    .split("\n")) {
    const line = rawLine.trim();
    if (!line || line.startsWith("#")) continue;
    const match = /^([A-Za-z_][A-Za-z0-9_]*)\s*=/.exec(line);
    if (match) keys.push(match[1]);
  }
  return [...new Set(keys)].sort();
}
