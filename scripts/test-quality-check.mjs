const ASSERT_CALL_RE = /\b((?:_t|t)\.check|check|assert|_report)\s*\(/;
const EMPTY_GUARD_RE =
  /^(\t*)if\s+(?:not\s+([\w.]+)\.is_empty\s*\(\s*\)|([\w.]+)\.size\s*\(\s*\)\s*(?:>\s*0|>=\s*1|!=\s*0))\s*:(.*)$/;
const ANY_ASSERT_RE = /\b(?:_t|t)\.(?:check|eq|near)\s*\(|\b(?:assert|_report)\s*\(/;
const FALSE_ASSERT_RE = /(?:check|_report)\s*\([^,\n]+,\s*false\b/;
const SENTINEL_NEG1_RE = /^\t*var\s+([A-Za-z_]\w*)\s*(?::[^=\n]*)?=\s*-1(?:\.0)?(?:\s|$)/;
const SENTINEL_FIND_RE = /^\t*var\s+([A-Za-z_]\w*)\s*(?::[^=\n]*)?=\s*[^\n]*\.r?find\s*\(/;
const DIRECT_FIND_LT_RE = /([A-Za-z_][\w.]*)\.r?find\s*\(([^)\n]+)\)\s*<=?\s*([^,)\n]+)/g;
const CONST_INT_GLOBAL_RE = /^const\s+([A-Z_][A-Z0-9_]*)\s*(?::\s*int)?\s*:?=\s*(\d+)\b/gm;
const FOR_SPIN_GLOBAL_RE =
  /^(\t*)for\s+\w+(?:\s*:\s*int)?\s+in\s+(?:range\s*\(\s*(?:0\s*,\s*)?(\d+|[A-Z_][A-Z0-9_]*)\s*\)|(\d+|[A-Z_][A-Z0-9_]*))\s*:(.*)$/gm;
const LARGE_INT_RE = /\b(?:[3-9]\d{2}|[1-9]\d{3,})\b/;
const FRAME_STEP_RE =
  /\bawait\s+(?:[\w().]+\.)?(?:physics_frame|process_frame)\b|\._physics_process\s*\(/;
const AND_KW_RE = /\band\b/;
const OR_KW_RE = /\bor\b/;
const OR_KW_GLOBAL_RE = /\bor\b/g;
const INDENT_RE = /^\t*/;
const ELSE_ELIF_RE = /^(?:else\s*:|elif\b)/;
const RETURN_KW_RE = /\breturn\b/;
const BREAK_RETURN_KW_RE = /\b(?:break|return)\b/;
const DIGITS_RE = /^\d+$/;
const IN_KW_RE = /\bin\b/;
const LOWER_BOUND_GUARD_RE = />=\s*0(?:\.0)?\b|>\s*-1\b|!=\s*-1\b|==\s*0\b/;
const ZERO_OR_NEG_ONE_RE = /^-?0(?:\.0+)?$|^-1(?:\.0+)?$/;
const SPLIT_BOOL_RE = /\s+(?:and|or)\b/;
const LT_OR_GT_RE = /<|(?<!-)>/;

function stripComment(line) {
  const hashIdx = line.indexOf("#");
  if (hashIdx < 0) return line;
  if (!line.includes('"') && !line.includes("'")) return line.slice(0, hashIdx);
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

function stripIfHash(line) {
  return line.includes("#") ? stripComment(line) : line;
}

function escapeRe(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function parenDelta(text) {
  let delta = 0;
  let quote = "";
  for (let k = 0; k < text.length; k++) {
    const ch = text[k];
    if (quote) {
      if (ch === "\\") {
        k++;
        continue;
      }
      if (ch === quote) quote = "";
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      continue;
    }
    if (ch === "(" || ch === "[" || ch === "{") delta++;
    else if (ch === ")" || ch === "]" || ch === "}") delta--;
  }
  return delta;
}

function joinStatement(rawLines, startIdx, firstCode) {
  let joined = firstCode ?? stripIfHash(rawLines[startIdx]);
  let depth = parenDelta(joined);
  let endIdx = startIdx;
  while (
    endIdx + 1 < rawLines.length &&
    endIdx - startIdx < 6 &&
    (depth > 0 || joined.trimEnd().endsWith("\\"))
  ) {
    if (joined.trimEnd().endsWith("\\")) {
      joined = joined.trimEnd().slice(0, -1) + " ";
    } else {
      joined += " ";
    }
    endIdx++;
    const nextCode = stripIfHash(rawLines[endIdx]);
    joined += nextCode.trim();
    depth += parenDelta(nextCode);
  }
  return { text: joined, endIdx };
}

function parseTopArgs(callText, openIdx) {
  const args = [];
  let cur = "";
  let depth = 0;
  let quote = "";
  for (let i = openIdx + 1; i < callText.length; i++) {
    const ch = callText[i];
    if (quote) {
      cur += ch;
      if (ch === "\\" && i + 1 < callText.length) {
        cur += callText[++i];
        continue;
      }
      if (ch === quote) quote = "";
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      cur += ch;
      continue;
    }
    if (ch === "(" || ch === "[" || ch === "{") {
      depth++;
      cur += ch;
      continue;
    }
    if (ch === ")" || ch === "]" || ch === "}") {
      if (depth === 0 && ch === ")") {
        args.push(cur.trim());
        return args;
      }
      depth--;
      cur += ch;
      continue;
    }
    if (ch === "," && depth === 0) {
      args.push(cur.trim());
      cur = "";
      continue;
    }
    cur += ch;
  }
  if (cur.trim()) args.push(cur.trim());
  return args;
}

function hasUnparenthesizedMixedAndOr(expr) {
  if (!expr.includes("and") || !expr.includes("or")) return false;
  const groups = [""];
  let quote = "";
  for (let i = 0; i < expr.length; i++) {
    const ch = expr[i];
    if (quote) {
      if (ch === "\\" && i + 1 < expr.length) {
        i++;
        continue;
      }
      if (ch === quote) quote = "";
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      groups[groups.length - 1] += " ";
      continue;
    }
    if (ch === "(" || ch === "[" || ch === "{") {
      groups[groups.length - 1] += " ";
      groups.push("");
      continue;
    }
    if (ch === ")" || ch === "]" || ch === "}") {
      const finished = groups.length > 1 ? groups.pop() : "";
      if (finished && AND_KW_RE.test(finished) && OR_KW_RE.test(finished)) return true;
      groups[groups.length - 1] += " ";
      continue;
    }
    if (ch === ",") {
      const seg = groups[groups.length - 1];
      if (seg && AND_KW_RE.test(seg) && OR_KW_RE.test(seg)) return true;
      groups[groups.length - 1] = "";
      continue;
    }
    groups[groups.length - 1] += ch;
  }
  for (let i = 0; i < groups.length; i++) {
    const seg = groups[i];
    if (seg && AND_KW_RE.test(seg) && OR_KW_RE.test(seg)) return true;
  }
  return false;
}

function isZeroOrNegOneRhs(rhs) {
  const head = rhs.trim().split(SPLIT_BOOL_RE)[0].trim();
  return ZERO_OR_NEG_ONE_RE.test(head);
}

function makeLineLocator(text) {
  let lastOffset = 0;
  let lastLine = 0;
  return (idx) => {
    if (idx < lastOffset) {
      lastOffset = 0;
      lastLine = 0;
    }
    let pos = text.indexOf("\n", lastOffset);
    while (pos >= 0 && pos < idx) {
      lastLine++;
      lastOffset = pos + 1;
      pos = text.indexOf("\n", lastOffset);
    }
    return lastLine;
  };
}

function parseAssertConditionAt(rawLines, lineIdx) {
  const raw = rawLines[lineIdx];
  if (!raw || raw[0] === "#") return null;
  if (!raw.includes("check(") && !raw.includes("assert(") && !raw.includes("_report(")) {
    return null;
  }
  const ln = stripIfHash(raw);
  const callM = ASSERT_CALL_RE.exec(ln);
  if (!callM) return null;
  const joined = joinStatement(rawLines, lineIdx, ln);
  const stmtCall = joined.endIdx > lineIdx ? ASSERT_CALL_RE.exec(joined.text) : callM;
  if (!stmtCall) return null;
  const callee = stmtCall[1];
  const openIdx = stmtCall.index + stmtCall[0].length - 1;
  const args = parseTopArgs(joined.text, openIdx);
  const condIdx = callee === "assert" ? 0 : 1;
  const cond = args[condIdx] ?? "";
  if (!cond) return null;
  return { cond, endIdx: joined.endIdx };
}

export function lintL73(file, text) {
  const hasAssertHint =
    text.includes("check(") || text.includes("assert(") || text.includes("_report(");
  const needAndOr = hasAssertHint && text.includes("and") && text.includes("or");
  const hasLt = text.includes("<");
  const needFindLt = hasAssertHint && hasLt && text.includes("find(");
  const needSentinelVar =
    hasAssertHint &&
    text.includes("var ") &&
    (text.includes("-1") || text.includes("find(")) &&
    (hasLt || LT_OR_GT_RE.test(text));
  const hasIsEmpty = text.includes(".is_empty(");
  const hasSize = text.includes(".size(");
  const needGuard = (hasIsEmpty || hasSize) && text.includes("if ");
  const needSpin =
    text.includes("for ") &&
    (text.includes("physics_frame") ||
      text.includes("process_frame") ||
      text.includes("_physics_process(")) &&
    LARGE_INT_RE.test(text) &&
    FRAME_STEP_RE.test(text);

  if (!needAndOr && !needFindLt && !needSentinelVar && !needGuard && !needSpin) return [];

  let rawLines = null;
  const getLines = () => (rawLines ??= text.split("\n"));
  const findings = [];

  if (
    needAndOr &&
    (text.includes(" or") ||
      text.includes("\tor") ||
      text.includes(")or") ||
      text.includes("\nor")) &&
    AND_KW_RE.test(text)
  ) {
    const locate = makeLineLocator(text);
    const checkedAssertLines = new Set();
    OR_KW_GLOBAL_RE.lastIndex = 0;
    let m;
    while ((m = OR_KW_GLOBAL_RE.exec(text)) !== null) {
      const lineStart = text.lastIndexOf("\n", m.index - 1) + 1;
      const lineEnd = text.indexOf("\n", m.index);
      const curRaw = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
      const curTrim = curRaw.trimStart();
      if (curTrim.startsWith("#")) continue;
      const curCode = curRaw.includes("#") ? stripComment(curRaw) : curRaw;
      if (curRaw.includes("#") && curCode.length <= m.index - lineStart) continue;
      const curHasAssert =
        curCode.includes("check(") || curCode.includes("assert(") || curCode.includes("_report(");
      if (
        !curHasAssert &&
        ((curTrim.startsWith("if ") && curCode.trimEnd().endsWith(":")) ||
          curTrim.startsWith("elif ") ||
          curTrim.startsWith("while ") ||
          curTrim.startsWith("return ") ||
          curTrim.startsWith("var "))
      ) {
        continue;
      }
      if (curHasAssert && !curCode.trimEnd().endsWith("\\") && parenDelta(curCode) === 0) {
        const orLine = locate(m.index);
        if (!checkedAssertLines.has(orLine)) {
          checkedAssertLines.add(orLine);
          if (curCode.includes("and")) {
            const callM = ASSERT_CALL_RE.exec(curCode);
            if (callM) {
              const args = parseTopArgs(curCode, callM.index + callM[0].length - 1);
              const cond = args[callM[1] === "assert" ? 0 : 1] ?? "";
              if (cond && hasUnparenthesizedMixedAndOr(cond)) {
                findings.push({
                  rule: "L73",
                  path: file,
                  line: orLine + 1,
                  message:
                    "unparenthesized mixed 'and'/'or' in test assertion can pass vacuously; add explicit parentheses",
                });
              }
            }
          }
        }
        continue;
      }
      let winStart = lineStart;
      let linesBefore = 0;
      for (let back = 0; back < 6 && winStart > 0; back++) {
        const prevNl = text.lastIndexOf("\n", winStart - 2);
        winStart = prevNl < 0 ? 0 : prevNl + 1;
        linesBefore++;
      }
      let winEnd = lineEnd < 0 ? text.length : lineEnd;
      for (let fwd = 0; fwd < 6 && winEnd < text.length; fwd++) {
        const nextNl = text.indexOf("\n", winEnd + 1);
        winEnd = nextNl < 0 ? text.length : nextNl;
      }
      const preSlice = text.slice(winStart, lineEnd < 0 ? text.length : lineEnd);
      if (
        !preSlice.includes("check(") &&
        !preSlice.includes("assert(") &&
        !preSlice.includes("_report(")
      ) {
        continue;
      }
      const localText = text.slice(winStart, winEnd);
      if (!localText.includes("and")) continue;
      const localLines = localText.split("\n");
      const orLine = locate(m.index);
      const baseLine = orLine - linesBefore;
      for (let localStart = linesBefore; localStart >= 0; localStart--) {
        const absStart = baseLine + localStart;
        if (checkedAssertLines.has(absStart)) continue;
        const r = localLines[localStart];
        if (!r || r[0] === "#") continue;
        if (!r.includes("check(") && !r.includes("assert(") && !r.includes("_report(")) continue;
        const parsed = parseAssertConditionAt(localLines, localStart);
        if (!parsed || parsed.endIdx < linesBefore) continue;
        checkedAssertLines.add(absStart);
        if (hasUnparenthesizedMixedAndOr(parsed.cond)) {
          findings.push({
            rule: "L73",
            path: file,
            line: absStart + 1,
            message:
              "unparenthesized mixed 'and'/'or' in test assertion can pass vacuously; add explicit parentheses",
          });
        }
        break;
      }
    }
  }

  if (needFindLt) {
    const locate = makeLineLocator(text);
    const checkedFindLines = new Set();
    let fPos = text.indexOf("find(");
    let lastFindLineStart = -1;
    while (fPos >= 0) {
      const lineStart = text.lastIndexOf("\n", fPos - 1) + 1;
      const lineEnd = text.indexOf("\n", fPos);
      if (lineStart !== lastFindLineStart) {
        lastFindLineStart = lineStart;
        const rawLine = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
        if (rawLine.includes("<") && DIRECT_FIND_LT_RE.test(rawLine)) {
          DIRECT_FIND_LT_RE.lastIndex = 0;
          const hitLine = locate(lineStart);
          const lines = getLines();
          const searchFrom = Math.max(0, hitLine - 6);
          for (let start = hitLine; start >= searchFrom; start--) {
            if (checkedFindLines.has(start)) continue;
            const parsed = parseAssertConditionAt(lines, start);
            if (!parsed || parsed.endIdx < hitLine) continue;
            checkedFindLines.add(start);
            const cond = parsed.cond;
            if (!cond.includes("find(") || !cond.includes("<")) break;
            const prevCtx = lines
              .slice(Math.max(0, start - 6), start)
              .map(stripIfHash)
              .join("\n");
            const fullCtx = prevCtx + "\n" + cond;
            const localRe = new RegExp(DIRECT_FIND_LT_RE.source, "g");
            let fm;
            while ((fm = localRe.exec(cond)) !== null) {
              if (isZeroOrNegOneRhs(fm[3])) continue;
              const guarded =
                fullCtx.includes(".has(") ||
                IN_KW_RE.test(cond) ||
                LOWER_BOUND_GUARD_RE.test(fullCtx);
              if (!guarded) {
                findings.push({
                  rule: "L73",
                  path: file,
                  line: start + 1,
                  message:
                    "find()/rfind() compared with '<' without checking >= 0 passes vacuously when -1 (not found)",
                });
              }
            }
            break;
          }
        }
      }
      fPos = lineEnd < 0 ? -1 : text.indexOf("find(", lineEnd + 1);
    }
  }

  if (needSentinelVar) {
    const decls = [];
    const seenDeclLine = new Set();
    const locate = makeLineLocator(text);
    const collectDeclsByNeedle = (needle, re) => {
      let pos = text.indexOf(needle);
      while (pos >= 0) {
        const lineStart = text.lastIndexOf("\n", pos - 1) + 1;
        const lineEnd = text.indexOf("\n", pos);
        if (!seenDeclLine.has(lineStart)) {
          const varPos = text.indexOf("var ", lineStart);
          if (varPos >= 0 && varPos < pos) {
            const rawLine = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
            const code = stripIfHash(rawLine);
            const sm = re.exec(code);
            if (sm) {
              seenDeclLine.add(lineStart);
              decls.push({ line: locate(lineStart), name: sm[1] });
            }
          }
        }
        pos = lineEnd < 0 ? -1 : text.indexOf(needle, lineEnd + 1);
      }
    };
    if (text.includes("-1")) collectDeclsByNeedle("-1", SENTINEL_NEG1_RE);
    if (text.includes("find(")) collectDeclsByNeedle("find(", SENTINEL_FIND_RE);
    if (decls.length > 0) {
      decls.sort((a, b) => a.line - b.line);
      const lines = getLines();
      const byFn = new Map();
      for (const d of decls) {
        let fnStart = 0;
        for (let p = d.line; p >= 0; p--) {
          if (lines[p].startsWith("func ") || lines[p].startsWith("static func ")) {
            fnStart = p;
            break;
          }
        }
        let group = byFn.get(fnStart);
        if (!group) {
          group = [];
          byFn.set(fnStart, group);
        }
        group.push(d);
      }
      for (const [fnStart, group] of byFn) {
        let fnEnd = lines.length;
        for (let p = fnStart + 1; p < lines.length; p++) {
          if (lines[p].startsWith("func ") || lines[p].startsWith("static func ")) {
            fnEnd = p;
            break;
          }
        }
        const active = new Map();
        let nextDecl = 0;
        for (let i = group[0].line; i < fnEnd; i++) {
          while (nextDecl < group.length && group[nextDecl].line <= i) {
            const name = group[nextDecl].name;
            if (!active.has(name)) {
              const esc = escapeRe(name);
              active.set(name, {
                name,
                cmpRe: new RegExp(`(?<![.\\w])${esc}\\s*<=?\\s*([^,\\)\\n]+)`),
                flippedCmpRe: new RegExp(
                  `(?:^|[^.\\w])(\\([^()\\n]+\\)|-?\\d+(?:\\.\\d+)?|[A-Za-z_][\\w.]*(?:\\([^()\\n]*\\))?)\\s*>=?\\s*${esc}(?![.\\w])`,
                ),
                lowerBoundRe: new RegExp(
                  `(?<![.\\w])${esc}\\s*(?:>=\\s*0|>\\s*-?\\d|!=\\s*-1)|(?<![.\\w])(?:0(?:\\.0)?\\s*<=?|-1\\s*(?:<|!=))\\s*${esc}\\b`,
                ),
              });
            }
            nextDecl++;
          }
          const raw = lines[i];
          if (!raw || raw[0] === "#") continue;
          if (!raw.includes("check(") && !raw.includes("assert(") && !raw.includes("_report(")) {
            continue;
          }
          const ln = stripIfHash(raw);
          const isMultiline = ln.trimEnd().endsWith("\\") || parenDelta(ln) > 0;
          if (!isMultiline) {
            if (!ln.includes("<") && !ln.includes(">")) continue;
            let mentionsActive = false;
            for (const name of active.keys()) {
              if (ln.includes(name)) {
                mentionsActive = true;
                break;
              }
            }
            if (!mentionsActive) continue;
          }
          const parsed = parseAssertConditionAt(lines, i);
          if (!parsed || (!parsed.cond.includes("<") && !parsed.cond.includes(">"))) continue;
          const cond = parsed.cond;
          let prevVarCtx = null;
          for (const entry of active.values()) {
            if (!cond.includes(entry.name)) continue;
            const cm = entry.cmpRe.exec(cond) ?? entry.flippedCmpRe.exec(cond);
            if (!cm || isZeroOrNegOneRhs(cm[1])) continue;
            prevVarCtx ??=
              lines
                .slice(Math.max(0, i - 8), i)
                .map(stripIfHash)
                .join("\n") +
              "\n" +
              cond;
            if (!entry.lowerBoundRe.test(prevVarCtx)) {
              findings.push({
                rule: "L73",
                path: file,
                line: i + 1,
                message: `sentinel variable "${entry.name}" initialized to -1/find() compared with '<' without lower bound (>= 0)`,
              });
            }
          }
        }
      }
    }
  }

  if (needGuard) {
    const candidateStarts = new Set();
    const scanNeedle = (needle) => {
      let pos = text.indexOf(needle);
      while (pos >= 0) {
        const lineStart = text.lastIndexOf("\n", pos - 1) + 1;
        if (!candidateStarts.has(lineStart)) {
          const lineEnd = text.indexOf("\n", pos);
          const rawLine = text.slice(lineStart, lineEnd < 0 ? text.length : lineEnd);
          if (rawLine.includes("if ")) {
            const ln = stripIfHash(rawLine);
            if (EMPTY_GUARD_RE.test(ln)) candidateStarts.add(lineStart);
          }
        }
        pos = text.indexOf(needle, pos + needle.length);
      }
    };
    if (hasIsEmpty) scanNeedle(".is_empty(");
    if (hasSize) scanNeedle(".size(");
    if (candidateStarts.size > 0) {
      const sortedStarts = [...candidateStarts].sort((a, b) => a - b);
      const locate = makeLineLocator(text);
      const lines = getLines();
      for (const lineStart of sortedStarts) {
        const i = locate(lineStart);
        const ln = stripIfHash(lines[i]);
        const guardM = EMPTY_GUARD_RE.exec(ln);
        if (!guardM) continue;
        const baseInd = guardM[1].length;
        const target = guardM[2] ?? guardM[3];
        const inlineBody = guardM[4].trim();
        let body = "";
        let nextSibling = "";
        if (inlineBody) {
          body = inlineBody;
          for (let j = i + 1; j < lines.length; j++) {
            const jCode = stripIfHash(lines[j]);
            if (!jCode.trim()) continue;
            const ind = INDENT_RE.exec(jCode)[0].length;
            if (ind === baseInd) nextSibling = jCode.trim();
            break;
          }
        } else {
          const bodyLines = [];
          for (let j = i + 1; j < lines.length; j++) {
            const jCode = stripIfHash(lines[j]);
            if (!jCode.trim()) continue;
            const ind = INDENT_RE.exec(jCode)[0].length;
            if (ind <= baseInd) {
              if (ind === baseInd) nextSibling = jCode.trim();
              break;
            }
            bodyLines.push(jCode);
          }
          body = bodyLines.join("\n");
        }
        if (
          ANY_ASSERT_RE.test(body) &&
          !FALSE_ASSERT_RE.test(body) &&
          !RETURN_KW_RE.test(body) &&
          !ELSE_ELIF_RE.test(nextSibling)
        ) {
          const lookFrom = Math.max(0, i - 15);
          const prevSlice = lines.slice(lookFrom, i).map(stripIfHash);
          const prev15 = prevSlice.join("\n");
          const targetEsc = escapeRe(target);
          const envInitRe = new RegExp(
            `\\bvar\\s+${targetEsc}\\b[^\\n]*OS\\.get_environment\\s*\\(`,
          );
          const targetRe = new RegExp(`\\b${targetEsc}\\b`);
          let priorAssertMentionsTarget = false;
          for (let p = lookFrom; p < i; p++) {
            const pCode = prevSlice[p - lookFrom];
            if (!pCode || !ANY_ASSERT_RE.test(pCode)) continue;
            const pStmt =
              pCode.trimEnd().endsWith("\\") || parenDelta(pCode) > 0
                ? joinStatement(lines, p, pCode).text
                : pCode;
            if (targetRe.test(pStmt)) {
              priorAssertMentionsTarget = true;
              break;
            }
          }
          if (!envInitRe.test(prev15) && !priorAssertMentionsTarget) {
            findings.push({
              rule: "L73",
              path: file,
              line: i + 1,
              message: `assertions wrapped in "if not ${target}.is_empty()" / "size() > 0" without a prior non-empty assertion or else branch pass vacuously when empty`,
            });
          }
        }
      }
    }
  }

  if (needSpin) {
    let constInts = null;
    const getConstInts = () => {
      if (constInts) return constInts;
      constInts = new Map();
      if (text.includes("const ")) {
        CONST_INT_GLOBAL_RE.lastIndex = 0;
        let cm;
        while ((cm = CONST_INT_GLOBAL_RE.exec(text)) !== null) {
          constInts.set(cm[1], Number(cm[2]));
        }
      }
      return constInts;
    };
    const locate = makeLineLocator(text);
    FOR_SPIN_GLOBAL_RE.lastIndex = 0;
    let sm;
    while ((sm = FOR_SPIN_GLOBAL_RE.exec(text)) !== null) {
      const rawCount = sm[2] ?? sm[3];
      const count = DIGITS_RE.test(rawCount)
        ? Number(rawCount)
        : (getConstInts().get(rawCount) ?? 0);
      if (count < 300) continue;
      const inlineBody = stripIfHash(sm[4] ?? "").trim();
      let body;
      if (inlineBody) {
        body = inlineBody;
      } else {
        const baseInd = sm[1].length;
        const headEnd = text.indexOf("\n", sm.index);
        if (headEnd < 0) continue;
        const bodyLines = [];
        let pos = headEnd + 1;
        while (pos < text.length) {
          const nl = text.indexOf("\n", pos);
          const rawLine = text.slice(pos, nl < 0 ? text.length : nl);
          const jCode = stripIfHash(rawLine);
          if (jCode.trim()) {
            const ind = INDENT_RE.exec(jCode)[0].length;
            if (ind <= baseInd) break;
            bodyLines.push(jCode);
          }
          if (nl < 0) break;
          pos = nl + 1;
        }
        body = bodyLines.join("\n");
      }
      if (FRAME_STEP_RE.test(body)) {
        const hasEarlyExit = BREAK_RETURN_KW_RE.test(body);
        if (count >= 600 || !hasEarlyExit) {
          findings.push({
            rule: "L73",
            path: file,
            line: locate(sm.index) + 1,
            message: `large fixed frame spin-loop (${count} frames${hasEarlyExit ? "" : " without break/return"}); bound waits tightly and break on condition`,
          });
        }
      }
    }
  }

  if (findings.length > 1) findings.sort((a, b) => a.line - b.line);
  return findings;
}
