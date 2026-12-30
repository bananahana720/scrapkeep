// quirk: only a call that is plainly a read passes; whatever cannot be read for certain counts as a change.
const GH_CALL = /\bgh\s+(repo|api)\b/g;
const TOKEN = /(?:"(?:\\[\s\S]|[^"\\])*"?|'[^']*'?|\\[\s\S]|[^\s"'\\])+/g;

// quirk: A write method anywhere counts, also behind quotes, variables and aliases that the reader below cannot follow.
const WRITE_VERB = /\b(?:delete|patch|post|put)\b/i;
const CALL_IN_VARIABLE = /\w=["']\s*gh\s/;
const OPTION_IN_VARIABLE = /\w=\$?(?:"[^"]*\s-|'[^']*\s-|["']?-)/;

const API_SWITCHES = new Set([
  "--include",
  "--paginate",
  "--silent",
  "--slurp",
  "--verbose",
  "--help",
]);
const API_VALUES = new Set(["--cache", "--header", "--jq", "--preview", "--template"]);
const API_FIELDS = new Set(["--field", "--raw-field", "--input"]);
const REPO_READS = new Set(["view", "list"]);

function callWords(text) {
  let quote = "";
  let end = 0;
  for (; end < text.length; end += 1) {
    const ch = text[end];
    if (!quote && (ch === "<" || ch === ">") && text[end + 1] === "(") return null;
    if (ch === "\\" && /["']/.test(text[end + 1] ?? "")) return null;
    if (quote !== "'" && (ch === "`" || (ch === "$" && text[end + 1] === "("))) return null;
    if (ch === "\\" && quote !== "'") {
      end += 1;
    } else if (quote) {
      if (ch === quote) quote = "";
    } else if (ch === '"' || ch === "'") {
      quote = ch;
    } else if (";|()\n".includes(ch)) {
      break;
    } else if (ch === "&" && text[end - 1] !== ">" && text[end + 1] !== ">") {
      break;
    }
  }
  return (text.slice(0, end).match(TOKEN) ?? []).map((word) => word.replace(/["'\\]/g, ""));
}

function apiOnlyReads(words) {
  let method = "";
  let sendsFields = false;
  for (let i = 0; i < words.length; i += 1) {
    const word = words[i];
    if (word.startsWith("$") || /\{[^}]*,/.test(word)) return false;
    if (word.startsWith("--")) {
      const at = word.indexOf("=");
      const name = at < 0 ? word : word.slice(0, at);
      if (API_SWITCHES.has(name)) continue;
      const value = at < 0 ? words[(i += 1)] : word.slice(at + 1);
      if (name === "--method") method = value ?? "?";
      else if (API_FIELDS.has(name)) sendsFields = true;
      else if (!API_VALUES.has(name)) return false;
      if (name === "--header" && /method-override/i.test(value ?? "")) return false;
      continue;
    }
    if (word.startsWith("-") && word.length > 1) {
      let at = 1;
      while (word[at] === "i") at += 1;
      const flag = word[at];
      if (!flag) continue;
      if (!"XfFHqtp".includes(flag)) return false;
      const value = (word.slice(at + 1) || words[(i += 1)] || "").replace(/^=/, "");
      if (flag === "X") method = value || "?";
      if (flag === "f" || flag === "F") sendsFields = true;
      if (flag === "H" && /method-override/i.test(value)) return false;
      continue;
    }
    if (/^\/?graphql\b/.test(word) || word.includes("://")) return false;
  }
  return method ? method.toUpperCase() === "GET" : !sendsFields;
}

function repoOnlyReads(words) {
  return REPO_READS.has(words[0]) && !words.some((word) => word === "--web" || /^-\w*w/.test(word));
}

export function mayChangeGitHub(cmd) {
  const text = String(cmd).replace(/\\\r?\n/g, " ");
  const calls = [...text.matchAll(GH_CALL)];
  if (!calls.length) return false;
  if (/\b(?:xargs|parallel|eval)\b/.test(text)) return true;
  if ([WRITE_VERB, CALL_IN_VARIABLE, OPTION_IN_VARIABLE].some((sign) => sign.test(text)))
    return true;
  return calls.some((call) => {
    const rest = text.slice(call.index + call[0].length);
    const words = /^["']/.test(rest) ? null : callWords(rest);
    if (!words?.length) return true;
    return !(call[1] === "api" ? apiOnlyReads(words) : repoOnlyReads(words));
  });
}
