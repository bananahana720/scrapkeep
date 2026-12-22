export const BINDINGS = "src/core/bindings.gd";
const RECORD = "scripts/key-defaults.json";

export function defaultKeys(text) {
  const found = {};
  for (const [, action, body] of text.matchAll(/"(cl_\w+)"\s*:\s*\{([^{}]*)\}/g))
    if (/"(?:keys|pad|axis|button|stick)"/.test(body))
      found[action] = body.replaceAll(/\b(?:KEY|JOY_BUTTON|JOY_AXIS|MOUSE_BUTTON)_|"/g, "").trim();
  return found;
}

export function lintKeyDefaults(text, record) {
  const now = defaultKeys(text);
  const out = [];
  const say = (action, message) => {
    const at = text.indexOf(`"${action}"`);
    out.push({
      rule: "L51",
      rel: BINDINGS,
      line: at < 0 ? 1 : text.slice(0, at).split("\n").length,
      unconditional: true,
      message,
    });
  };
  for (const action of new Set([...Object.keys(now), ...Object.keys(record)])) {
    const last = record[action]?.at(-1);
    if (last?.keys === now[action] && last?.why) continue;
    say(
      action,
      `${action} is bound to "${now[action] ?? "nothing"}" by default, and ${RECORD} last says "${last?.keys ?? "nothing"}". A moved key takes the move away from every player who knew it. If somebody asked for this, add a line there with the new keys and, in "why", who asked`,
    );
  }
  return out;
}
