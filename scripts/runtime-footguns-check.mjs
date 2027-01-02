const SIM_PROC_DISABLE_DIR = /^src\/(?:combat|boss|movement)\//;
const BODY_RECEIVER_RE =
  /\b(?:enemy|enemies|body|bodies|warden|boss|actor|unit|rig|machine|chaser|lobber|brute|drone)\b/i;
const WARM_CONTAINER_RE = /(?:holder|view|warm)$/i;
const DISABLE_ASSIGN_RE =
  /(?:([A-Za-z_][\w.]*)\.)?process_mode\s*(?<![!=])=\s*[^=\n]*\bPROCESS_MODE_DISABLED\b/;
const DISABLE_ASSIGN_GLOBAL_RE =
  /(?:([A-Za-z_][\w.]*)\.)?process_mode\s*(?<![!=])=\s*[^=\n]*\bPROCESS_MODE_DISABLED\b/g;
const DISABLE_GUARD_RE =
  /\bDISABLE_MODE_KEEP_ACTIVE\b|\bqueue_free\s*\(|\bcollision_layer\s*=\s*0\b/;
const SURFACE_BEGIN_RE = /^(\t*)([A-Za-z_][\w.]*)\.surface_begin\s*\(/;
const SURFACE_BEGIN_GLOBAL_RE = /^(\t*)([A-Za-z_][\w.]*)\.surface_begin\s*\(/gm;
const LAZY_OPEN_RE = /\bif\s+not\s+(?:_?\w*open\b|drew\b)/;
const TAKE_OFF_VAR_GLOBAL_RE =
  /^\t*var\s+([A-Za-z_]\w*)\b[^=\n]*=\s*[^\n]*\.take_off\s*\(/gm;
const NOT_INSIDE_TREE_RE =
  /^(\t*)if\b[^\n]*\bnot\s+([A-Za-z_]\w*)\.is_inside_tree\s*\(\s*\)\s*:(.*)$/;
const NOT_INSIDE_TREE_GLOBAL_RE =
  /^(\t*)if\b[^\n]*\bnot\s+([A-Za-z_]\w*)\.is_inside_tree\s*\(\s*\)\s*:(.*)$/gm;
const REMOVE_CHILD_RE =
  /^(\t*)[^\n]*(?<![A-Za-z0-9_])remove_child\s*\(\s*([A-Za-z_]\w*)\s*\)/;
const REMOVE_CHILD_GLOBAL_RE =
  /^(\t*)[^\n]*(?<![A-Za-z0-9_])remove_child\s*\(\s*([A-Za-z_]\w*)\s*\)/gm;
const FUNC_HEAD_RE = /^(?:static\s+)?func\s+/;
const INDENT_RE = /^\t*/;
const FOR_LOOP_RE = /^\t*for\s+\w+(?:\s*:\s*[\w.]+)?\s+in\s+(.+?)\s*:/;
const CONTINUE_RE = /\bcontinue\b/;
const ELSE_ELIF_RE = /^\t*(?:else|elif)\b/;
const FIXED_POS_RANGE_RE = /^range\s*\(\s*[1-9]\d*\s*\)$/;
const FIXED_POS_SIMPLE_RE = /^(?:[1-9]\d*|[A-Z][A-Z0-9_]*|\w+\s*\+\s*1)$/;
const COL_RANGE_RE =
  /^range\s*\(\s*(?:\d+\s*,\s*)?([A-Za-z_][\w.]*)\.size\s*\(\s*\)/;
const COL_SIZE_RE = /^([A-Za-z_][\w.]*)\.size\s*\(\s*\)$/;
const COL_IDENT_RE = /^([A-Za-z_][\w.]*)$/;

const HOLD_FILE = "src/movement/exception_hold.gd";
const BALL_EXCEPTION_RE =
  /\b(?:\w*ball|body\(\))\.(?:add|remove)_collision_exception_with\s*\(/g;
const CARD_RE =
  /\.(?:texture_get_rd_texture|texture_get_format|texture_get_data|texture_get_data_async)\s*\(/g;
// quirk: what only tools and tests look at may wait for the drawing.
const READ_BACK_RE = /\.get_instance_shader_parameter\s*\(/g;
const MAY_READ_BACK = /^src\/(?:dev\/|combat\/threat_grammar\.gd$)/;
const HAS_NULL_RE = /\.(?:has|find|count)\s*\(\s*null\s*\)/g;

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

function makeLazyLines(text) {
  let rawLines = null;
  let codeCache = null;
  let lastOffset = 0;
  let lastLine = 0;
  const ensure = () => {
    if (!rawLines) {
      rawLines = text.split("\n");
      codeCache = new Array(rawLines.length);
    }
    return rawLines;
  };
  const codeAt = (i) => {
    const lines = ensure();
    let v = codeCache[i];
    if (v === undefined) {
      const raw = lines[i];
      v = raw.includes("#") ? stripComment(raw) : raw;
      codeCache[i] = v;
    }
    return v;
  };
  const locate = (idx) => {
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
  return { ensure, codeAt, locate };
}

function escapeRe(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function lintImmediateMesh(file, text, view) {
  const findings = [];
  SURFACE_BEGIN_GLOBAL_RE.lastIndex = 0;
  let gm;
  while ((gm = SURFACE_BEGIN_GLOBAL_RE.exec(text)) !== null) {
    const i = view.locate(gm.index);
    const rawLines = view.ensure();
    const m = SURFACE_BEGIN_RE.exec(view.codeAt(i));
    if (!m) continue;
    const baseIndent = m[1].length;
    const meshVar = m[2];
    let lazyOpen = false;
    for (let p = Math.max(0, i - 2); p < i; p++) {
      if (LAZY_OPEN_RE.test(view.codeAt(p))) {
        lazyOpen = true;
        break;
      }
    }
    if (lazyOpen) continue;

    const escMesh = escapeRe(meshVar);
    const endRe = new RegExp(`\\b${escMesh}\\.surface_end\\s*\\(`);
    let endIdx = -1;
    const endLim = Math.min(rawLines.length, i + 80);
    for (let j = i + 1; j < endLim; j++) {
      const ln = view.codeAt(j);
      if (FUNC_HEAD_RE.test(ln)) break;
      if (ln.includes("surface_end") && endRe.test(ln)) {
        endIdx = j;
        break;
      }
    }
    if (endIdx < 0) continue;

    const directVertRe = new RegExp(
      `\\b${escMesh}\\.surface_add_vertex\\s*\\(`,
    );
    const helperRe = new RegExp(`\\b\\w+\\s*\\(\\s*${escMesh}\\b`);
    let unconditionallyDraws = false;
    const dynamicLoops = [];

    for (let j = i + 1; j < endIdx; j++) {
      const ln = view.codeAt(j);
      if (!ln.trim()) continue;
      const ind = INDENT_RE.exec(ln)[0].length;
      if (ind === baseIndent && (directVertRe.test(ln) || helperRe.test(ln))) {
        unconditionallyDraws = true;
        break;
      }
      if (ind >= baseIndent && ln.includes("for ")) {
        const loopM = FOR_LOOP_RE.exec(ln);
        if (loopM) {
          const iterExpr = loopM[1].trim();
          let loopHasContinue = false;
          for (let k = j + 1; k < endIdx; k++) {
            const kLn = view.codeAt(k);
            if (!kLn.trim()) continue;
            const kind = INDENT_RE.exec(kLn)[0].length;
            if (kind <= ind) break;
            if (kLn.includes("continue") && CONTINUE_RE.test(kLn))
              loopHasContinue = true;
          }
          const fixedPositive =
            iterExpr.startsWith("[") ||
            FIXED_POS_RANGE_RE.test(iterExpr) ||
            FIXED_POS_SIMPLE_RE.test(iterExpr);
          if (ind === baseIndent && fixedPositive && !loopHasContinue) {
            unconditionallyDraws = true;
            break;
          }
          if (!fixedPositive || loopHasContinue) {
            const colMatch =
              COL_RANGE_RE.exec(iterExpr) ??
              COL_SIZE_RE.exec(iterExpr) ??
              COL_IDENT_RE.exec(iterExpr);
            dynamicLoops.push({
              col: colMatch ? colMatch[1] : null,
              iterExpr,
              loopHasContinue,
            });
          }
        }
      }
    }

    if (unconditionallyDraws || dynamicLoops.length === 0) continue;

    let fnStart = 0;
    for (let p = i - 1; p >= 0; p--) {
      if (FUNC_HEAD_RE.test(view.codeAt(p))) {
        fnStart = p;
        break;
      }
    }
    const lookbackFrom = Math.max(fnStart, i - 30);
    const precedingParts = [];
    for (let p = lookbackFrom; p < i; p++) precedingParts.push(view.codeAt(p));
    const preceding = precedingParts.join("\n");

    let safe = false;
    for (const loop of dynamicLoops) {
      if (loop.loopHasContinue) continue;
      if (loop.col) {
        const esc = escapeRe(loop.col);
        const guardRe = new RegExp(
          `(?:^|\\n)\\s*(?:if|elif|assert|return)\\b[^\\n]*\\b${esc}\\.(?:is_empty|size)\\s*\\(|\\b${esc}\\.size\\s*\\(\\s*\\)\\s*(?:<=\\s*0|<\\s*[1-9]\\d*|==\\s*0|!=\\s*0|>\\s*0|>=\\s*[1-9]\\d*)|\\b${esc}\\s*(?:<=\\s*0|<\\s*[12]|==\\s*0|!=\\s*0|>\\s*0|>=\\s*[12])`,
        );
        if (guardRe.test(preceding)) {
          safe = true;
          break;
        }
      }
    }
    if (!safe) {
      findings.push({
        rule: "L71",
        path: file,
        line: i + 1,
        message:
          "ImmediateMesh.surface_begin() loops dynamically without a preceding empty/size guard (or skips with continue); open lazily or guard before surface_begin()",
      });
    }
  }
  return findings;
}

function lintProcessModeDisabled(file, rel, text, view) {
  const findings = [];
  const inSimDir = SIM_PROC_DISABLE_DIR.test(rel);
  DISABLE_ASSIGN_GLOBAL_RE.lastIndex = 0;
  let gm;
  while ((gm = DISABLE_ASSIGN_GLOBAL_RE.exec(text)) !== null) {
    const i = view.locate(gm.index);
    const rawLines = view.ensure();
    const ln = view.codeAt(i);
    if (!ln.includes("PROCESS_MODE_DISABLED")) continue;
    const m = DISABLE_ASSIGN_RE.exec(ln);
    if (!m) continue;
    const receiver = m[1] ?? "self";
    const lastPart = receiver.split(".").pop();
    const isBodyReceiver = BODY_RECEIVER_RE.test(receiver);
    if (!inSimDir && !isBodyReceiver) continue;
    if (inSimDir && !isBodyReceiver && WARM_CONTAINER_RE.test(lastPart))
      continue;
    let guarded = false;
    for (
      let j = Math.max(0, i - 5);
      j <= Math.min(rawLines.length - 1, i + 3);
      j++
    ) {
      if (DISABLE_GUARD_RE.test(view.codeAt(j))) {
        guarded = true;
        break;
      }
    }
    if (!guarded) {
      findings.push({
        rule: "L71",
        path: file,
        line: i + 1,
        message:
          "PROCESS_MODE_DISABLED on a physics/combat body removes its Jolt collision shape; set disable_mode = DISABLE_MODE_KEEP_ACTIVE, collision_layer = 0, or queue_free()",
        unconditional: true,
      });
    }
  }
  return findings;
}

function lintUnparentedQueueFree(file, text, view) {
  const findings = [];

  if (text.includes("take_off")) {
    TAKE_OFF_VAR_GLOBAL_RE.lastIndex = 0;
    let tm;
    while ((tm = TAKE_OFF_VAR_GLOBAL_RE.exec(text)) !== null) {
      const i = view.locate(tm.index);
      const rawLines = view.ensure();
      const ln = view.codeAt(i);
      if (!ln.includes("take_off")) continue;
      const varName = tm[1];
      const esc = escapeRe(varName);
      const addRe = new RegExp(
        `(?<![A-Za-z0-9_])add_child\\s*\\(\\s*${esc}\\b`,
      );
      const qfRe = new RegExp(`\\b${esc}\\.queue_free\\s*\\(`);
      for (let j = i + 1; j < rawLines.length; j++) {
        const jRaw = rawLines[j];
        if (jRaw.startsWith("func ") || jRaw.startsWith("static func ")) break;
        const jLn = view.codeAt(j);
        if (FUNC_HEAD_RE.test(jLn)) break;
        if (jLn.includes("add_child") && addRe.test(jLn)) break;
        if (jLn.includes("queue_free") && qfRe.test(jLn)) {
          findings.push({
            rule: "L71",
            path: file,
            line: j + 1,
            message: `queue_free() on unparented node "${varName}" returned by take_off() leaks as an orphan in Godot 4; call ${varName}.free() instead`,
            unconditional: true,
          });
        }
      }
    }
  }

  if (text.includes("is_inside_tree")) {
    NOT_INSIDE_TREE_GLOBAL_RE.lastIndex = 0;
    let nm;
    while ((nm = NOT_INSIDE_TREE_GLOBAL_RE.exec(text)) !== null) {
      const i = view.locate(nm.index);
      const rawLines = view.ensure();
      const notInTree = NOT_INSIDE_TREE_RE.exec(view.codeAt(i));
      if (!notInTree) continue;
      const baseInd = notInTree[1].length;
      const target = notInTree[2];
      const inlineBody = notInTree[3].trim();
      const qfRe = new RegExp(`\\b${escapeRe(target)}\\.queue_free\\s*\\(`);
      if (inlineBody) {
        if (inlineBody.includes("queue_free") && qfRe.test(inlineBody)) {
          findings.push({
            rule: "L71",
            path: file,
            line: i + 1,
            message: `${target}.queue_free() inside "not ${target}.is_inside_tree()" leaks in Godot 4; call ${target}.free() instead`,
            unconditional: true,
          });
        }
      } else {
        for (let j = i + 1; j < rawLines.length; j++) {
          const jLn = view.codeAt(j);
          if (!jLn.trim()) continue;
          const ind = INDENT_RE.exec(jLn)[0].length;
          if (ind <= baseInd) break;
          if (jLn.includes("queue_free") && qfRe.test(jLn)) {
            findings.push({
              rule: "L71",
              path: file,
              line: j + 1,
              message: `${target}.queue_free() inside "not ${target}.is_inside_tree()" leaks in Godot 4; call ${target}.free() instead`,
              unconditional: true,
            });
          }
        }
      }
    }
  }

  if (text.includes("remove_child")) {
    REMOVE_CHILD_GLOBAL_RE.lastIndex = 0;
    let rm;
    while ((rm = REMOVE_CHILD_GLOBAL_RE.exec(text)) !== null) {
      const i = view.locate(rm.index);
      const rawLines = view.ensure();
      const ln = view.codeAt(i);
      const remM = REMOVE_CHILD_RE.exec(ln);
      if (!remM) continue;
      const baseInd = remM[1].length;
      const target = remM[2];
      const qfRe = new RegExp(`\\b${escapeRe(target)}\\.queue_free\\s*\\(`);
      const afterRem = ln.slice(remM.index + remM[0].length);
      if (
        afterRem.includes(";") &&
        afterRem.includes("queue_free") &&
        qfRe.test(afterRem)
      ) {
        findings.push({
          rule: "L71",
          path: file,
          line: i + 1,
          message: `${target}.queue_free() right after remove_child(${target}) operates on a detached node; call ${target}.queue_free() before removal or ${target}.free() after`,
        });
        continue;
      }
      const remLim = Math.min(rawLines.length - 1, i + 4);
      for (let j = i + 1; j <= remLim; j++) {
        const jLn = view.codeAt(j);
        if (!jLn.trim()) continue;
        const ind = INDENT_RE.exec(jLn)[0].length;
        if (ind < baseInd) break;
        if (ind === baseInd && ELSE_ELIF_RE.test(jLn)) break;
        if (jLn.includes("queue_free") && qfRe.test(jLn)) {
          findings.push({
            rule: "L71",
            path: file,
            line: j + 1,
            message: `${target}.queue_free() right after remove_child(${target}) operates on a detached node; call ${target}.queue_free() before removal or ${target}.free() after`,
          });
          break;
        }
      }
    }
  }

  if (findings.length > 1) findings.sort((a, b) => a.line - b.line);
  return findings;
}

// quirk: the ball keeps the exception of a body that is freed, and every reading of its list is then an engine error.
// quirk: a failed load or find_child leaves an empty object, which equals null but which Array.has(null) passes over.
function lintCalls(file, text, view, re, message) {
  return [...text.matchAll(re)]
    .map((match) => [view.locate(match.index), match[0]])
    .filter(([i, call]) => view.ensure() && view.codeAt(i).includes(call))
    .map(([i]) => ({ rule: "L71", path: file, line: i + 1, message }));
}

export function lintFailedLoads(file, text, view = makeLazyLines(text)) {
  return lintCalls(
    file,
    text,
    view,
    HAS_NULL_RE,
    "a failed load or find_child is an empty object, which this passes over; ask list.all(is_instance_valid)",
  );
}

// quirk: with --render-thread separate the engine refuses these calls anywhere but on the drawing thread, and the picture stays empty.
function lintCardReads(file, text, view) {
  const findings = [];
  for (const hit of text.matchAll(CARD_RE)) {
    const i = view.locate(hit.index);
    view.ensure();
    if (!view.codeAt(i).includes(hit[0])) continue;
    let head = i;
    while (head > 0 && !FUNC_HEAD_RE.test(view.codeAt(head))) head--;
    const name = /func\s+(\w+)/.exec(view.codeAt(head))?.[1];
    if (
      name &&
      new RegExp(`call_on_render_thread\\s*\\(\\s*${name}\\b`).test(text)
    )
      continue;
    findings.push({
      rule: "L71",
      path: file,
      line: i + 1,
      message: `only the drawing thread may ask the graphics card; move this into a static function and start it with RenderingServer.call_on_render_thread()`,
    });
  }
  return findings;
}

export function lintL71(file, rel, text) {
  const hasException =
    text.includes("_collision_exception_with") &&
    rel.startsWith("src/") &&
    rel !== HOLD_FILE;
  const hasSurface = text.includes("surface_begin");
  const hasDisable = text.includes("PROCESS_MODE_DISABLED");
  const hasQueueFree =
    text.includes("queue_free") &&
    (text.includes("take_off") ||
      text.includes("is_inside_tree") ||
      text.includes("remove_child"));
  const hasNull = text.includes("null)");
  const hasCard = rel.startsWith("src/") && text.includes(".texture_get_");
  const hasReadBack =
    text.includes(".get_instance_shader_parameter") &&
    rel.startsWith("src/") &&
    !MAY_READ_BACK.test(rel);
  if (
    !hasReadBack &&
    !hasCard &&
    !hasSurface &&
    !hasDisable &&
    !hasQueueFree &&
    !hasException &&
    !hasNull
  )
    return [];
  const view = makeLazyLines(text);
  const out = [];
  if (hasException)
    out.push(
      ...lintCalls(
        file,
        text,
        view,
        BALL_EXCEPTION_RE,
        "the ball would remember this body after it is freed; use the ball's exceptions.hold(body) and .let_go(body) instead",
      ),
    );
  if (hasReadBack)
    out.push(
      ...lintCalls(
        file,
        text,
        view,
        READ_BACK_RE,
        "this makes the game wait for the drawing; keep the value where it is set, in a field or with set_meta()",
      ),
    );
  if (hasCard) out.push(...lintCardReads(file, text, view));
  if (hasNull) out.push(...lintFailedLoads(file, text, view));
  if (hasSurface) out.push(...lintImmediateMesh(file, text, view));
  if (hasDisable) out.push(...lintProcessModeDisabled(file, rel, text, view));
  if (hasQueueFree) out.push(...lintUnparentedQueueFree(file, text, view));
  return out;
}
