const NON_NODE_BASES = new Set(["RefCounted", "Resource", "Object"]);
const BUS_CONNECT_OPEN =
  /(?:^|[\s(])(?:(?:[\w.]+\.)?(?:_?events|events\(\)|_?bus|ev|_ev|game_events|GameEvents)|ctx\.(?:events|run|player|spawner|deep_beat|flow|combat))\.\w+\.connect\s*\(/;
const FUNC_START_RE = /^\s*func\b/;

function stripComment(line) {
  if (!line.includes("#")) return line;
  let quote = "";
  for (let i = 0; i < line.length; i++) {
    const c = line[i];
    if (quote) {
      if (c === "\\") {
        i++;
        continue;
      }
      if (c === quote) quote = "";
    } else if (c === '"' || c === "'") {
      quote = c;
    } else if (c === "#") {
      return line.slice(0, i);
    }
  }
  return line;
}

function isNodeSubclass(text) {
  const m = /^extends\s+("[^"]+"|[A-Za-z_]\w*)/m.exec(text);
  if (!m) return false;
  const base = m[1];
  if (base.startsWith('"')) return true;
  return !NON_NODE_BASES.has(base);
}

function hasOneShotInConnectCall(lines, startLineIdx, connectParenCol) {
  let depth = 0;
  let bracketDepth = 0;
  let braceDepth = 0;
  let started = false;
  const maxLine = Math.min(lines.length, startLineIdx + 40);
  let topArgSpan = "";
  for (let i = startLineIdx; i < maxLine; i++) {
    const code = stripComment(lines[i]);
    const from = i === startLineIdx ? connectParenCol : 0;
    let quote = "";
    for (let j = from; j < code.length; j++) {
      const ch = code[j];
      if (quote) {
        if (ch === "\\") {
          j++;
          continue;
        }
        if (ch === quote) quote = "";
        continue;
      }
      if (ch === '"' || ch === "'") {
        quote = ch;
        continue;
      }
      if (ch === "(") {
        depth++;
        started = true;
        if (depth > 1 && bracketDepth === 0 && braceDepth === 0) topArgSpan += " ";
      } else if (ch === ")") {
        depth--;
        if (started && depth === 0) {
          const commaAt = topArgSpan.lastIndexOf(",");
          return commaAt >= 0 && /\bCONNECT_ONE_SHOT\b/.test(topArgSpan.slice(commaAt + 1));
        }
      } else if (ch === "[") {
        bracketDepth++;
        if (depth === 1 && bracketDepth === 1 && braceDepth === 0) topArgSpan += " ";
      } else if (ch === "]") {
        if (bracketDepth > 0) bracketDepth--;
      } else if (ch === "{") {
        braceDepth++;
        if (depth === 1 && bracketDepth === 0 && braceDepth === 1) topArgSpan += " ";
      } else if (ch === "}") {
        if (braceDepth > 0) braceDepth--;
      } else if (depth === 1 && bracketDepth === 0 && braceDepth === 0) {
        topArgSpan += ch;
      }
    }
    if (depth === 1 && bracketDepth === 0 && braceDepth === 0) topArgSpan += "\n";
  }
  const commaAt = topArgSpan.lastIndexOf(",");
  return commaAt >= 0 && /\bCONNECT_ONE_SHOT\b/.test(topArgSpan.slice(commaAt + 1));
}

export function lintL67(file, rel, text) {
  if (rel === "src/core/signal_lifetime.gd" || !text.includes(".connect(")) return [];
  if (!text.includes("func") || !isNodeSubclass(text)) return [];
  const lines = text.split("\n");
  const findings = [];
  for (let i = 0; i < lines.length; i++) {
    const raw = lines[i];
    if (!raw.includes(".connect(")) continue;
    const code = stripComment(raw);
    const m = BUS_CONNECT_OPEN.exec(code);
    if (!m) continue;
    const openCol = m.index + m[0].length - 1;
    const afterOpen = code.slice(openCol + 1).trim();
    let isLambda = FUNC_START_RE.test(afterOpen);
    if (!isLambda && afterOpen === "") {
      const peekLim = Math.min(lines.length, i + 6);
      for (let k = i + 1; k < peekLim; k++) {
        const nextCode = stripComment(lines[k]).trim();
        if (!nextCode) continue;
        isLambda = FUNC_START_RE.test(nextCode);
        break;
      }
    }
    if (!isLambda) continue;
    if (hasOneShotInConnectCall(lines, i, openCol)) continue;
    findings.push({
      rule: "L67",
      path: file,
      line: i + 1,
      message:
        "cross-node event bus .connect(func(...)) on a Node subclass without CONNECT_ONE_SHOT; use SignalLifetime.listen(self, bus, callback)",
    });
  }
  return findings;
}
