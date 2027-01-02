const MAX_CHARS = 1000;
const escapeText = (text) =>
  text.replaceAll("%", "%25").replaceAll("\r", "%0D").replaceAll("\n", "%0A");

// quirk: GitHub shows such a line on the commit when the job ends; the log itself opens only after the whole run.
export function sayRed(title, text, { env = process.env, log = console.log } = {}) {
  if (env.GITHUB_ACTIONS !== "true") return;
  const name = escapeText(title).replaceAll(":", "%3A").replaceAll(",", "%2C");
  log(`::error title=${name}::${escapeText(text.slice(0, MAX_CHARS)) || "red"}`);
}
