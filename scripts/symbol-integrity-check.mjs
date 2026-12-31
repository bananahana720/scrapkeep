import { gitLines } from "./lib/git.mjs";

export const GODOT_BUILTIN_UI_ACTIONS = new Set([
  "ui_accept",
  "ui_select",
  "ui_cancel",
  "ui_focus_next",
  "ui_focus_prev",
  "ui_left",
  "ui_right",
  "ui_up",
  "ui_down",
  "ui_page_up",
  "ui_page_down",
  "ui_home",
  "ui_end",
  "ui_cut",
  "ui_copy",
  "ui_paste",
  "ui_undo",
  "ui_redo",
  "ui_text_completion_query",
  "ui_text_completion_accept",
  "ui_text_completion_replace",
  "ui_text_newline",
  "ui_text_newline_blank",
  "ui_text_newline_above",
  "ui_text_indent",
  "ui_text_dedent",
  "ui_text_backspace",
  "ui_text_backspace_word",
  "ui_text_backspace_all_to_left",
  "ui_text_delete",
  "ui_text_delete_word",
  "ui_text_delete_all_to_right",
  "ui_text_caret_left",
  "ui_text_caret_word_left",
  "ui_text_caret_right",
  "ui_text_caret_word_right",
  "ui_text_caret_up",
  "ui_text_caret_down",
  "ui_text_caret_line_start",
  "ui_text_caret_line_end",
  "ui_text_caret_page_up",
  "ui_text_caret_page_down",
  "ui_text_caret_document_start",
  "ui_text_caret_document_end",
  "ui_text_caret_add_below",
  "ui_text_caret_add_above",
  "ui_text_scroll_up",
  "ui_text_scroll_down",
  "ui_text_select_all",
  "ui_text_select_word_under_caret",
  "ui_text_add_selection_for_next_occurrence",
  "ui_text_skip_selection_for_next_occurrence",
  "ui_text_clear_carets_and_selection",
  "ui_text_toggle_insert_mode",
  "ui_menu",
  "ui_text_submit",
  "ui_unicode_start",
  "ui_graph_duplicate",
  "ui_graph_delete",
  "ui_filedialog_up_one_level",
  "ui_filedialog_refresh",
  "ui_filedialog_show_hidden",
  "ui_swap_input_direction",
  "ui_colorpicker_delete_preset",
]);

const SCHEMA_TYPE_LITERALS = new Set(["", "str", "s", "string"]);
const SHADER_UNIFORM_RE = /\buniform\s+(?:(?:lowp|mediump|highp)\s+)?\w+\s+(\w+)/g;
const WS_OR_COMMENT = "\\s*(?:#[^\\n]*\\n\\s*)*";
const STR_NAME_ARG = `(?:&|StringName\\s*\\(\\s*&?)?["']([^"']+)["']`;
const SHADER_PARAM_CALL_RE = new RegExp(
  `\\b(?:set|get)_shader_parameter\\s*\\(${WS_OR_COMMENT}${STR_NAME_ARG}`,
  "g",
);
const GLOBAL_SHADER_CALL_RE = new RegExp(
  `\\bglobal_shader_parameter_(?:set|get|add|remove)\\s*\\(${WS_OR_COMMENT}${STR_NAME_ARG}`,
  "g",
);
const ACTION_CALL_RE = new RegExp(
  `\\b(?:is_action(?:_just)?_(?:pressed|released)|is_action|get_action_(?:raw_)?strength)\\s*\\(${WS_OR_COMMENT}${STR_NAME_ARG}`,
  "g",
);
const INPUT_MULTI_ACTION_START_RE = /\bInput\.get_(?:axis|vector)\s*\(/g;
const STR_NAME_LITERAL_RE = /(?:&|StringName\s*\(\s*&?)?["']([^"']+)["']/g;
const LITERAL_LOAD_RE = /\b(?:pre)?load\s*\(\s*["'](res:\/\/[^"']+)["']\s*[,)]/g;
const BUS_INDEX_RE = new RegExp(
  `\\bAudioServer\\.get_bus_index\\s*\\(${WS_OR_COMMENT}${STR_NAME_ARG}`,
  "g",
);
const AUDIO_SET_VOLUME_LIT_RE = new RegExp(
  `\\b_?audio\\.set_volume\\s*\\(${WS_OR_COMMENT}${STR_NAME_ARG}`,
  "g",
);
const LEGACY_CONNECT_RE = new RegExp(`\\.connect\\s*\\(${WS_OR_COMMENT}${STR_NAME_ARG}`, "g");
const LEGACY_EMIT_SIGNAL_RE = new RegExp(
  `\\bemit_signal\\s*\\(${WS_OR_COMMENT}${STR_NAME_ARG}`,
  "g",
);
const PILOT_API_RE = new RegExp(
  `(?:\\bClassDef\\.(?:by_id|waits_for_body)|\\.has_pilot|\\bHeroAssets\\.shell_path|\\bPilotStory\\.(?:record_overtime|overtime_rung))\\s*\\(${WS_OR_COMMENT}${STR_NAME_ARG}`,
  "g",
);
const RELICS_FITS_RE = new RegExp(
  `\\bRelics\\.fits\\s*\\([^,\\n]+,${WS_OR_COMMENT}${STR_NAME_ARG}`,
  "g",
);
const PILOT_CMP_RE =
  /\b(?:class_id|pilot_id)\s*(?:==|!=)\s*(?:&|StringName\s*\(\s*&?)?["']([^"']+)["']/g;
const PILOT_YODA_ANCHOR_RE = /(?:==|!=)\s*(?:class_id|pilot_id)\b/g;
const PILOT_YODA_LHS_RE =
  /(?:^|[\s(,:=!<>+-])(?:&?["']([^"']+)["']|StringName\s*\(\s*&?["']([^"']+)["']\s*\))\s*$/;
const CLASS_ID_FIELD_RE = /"class_id"\s*:\s*"([^"]+)"/g;
const PILOTS_FIELD_RE = /"pilots"\s*:\s*\[([^\]]*)\]/g;

let lastTripleText = null;
let lastTripleSpans = null;

function getTripleSpans(text) {
  if (lastTripleText === text) return lastTripleSpans;
  lastTripleText = text;
  const dq3 = text.indexOf('"""');
  const sq3 = text.indexOf("'''");
  if (dq3 < 0 && sq3 < 0) {
    lastTripleSpans = null;
    return null;
  }
  const spans = [];
  const n = text.length;
  let i = 0;
  let inTriple = "";
  let tripleStart = -1;
  while (i < n) {
    const ch = text[i];
    if (inTriple) {
      const closeAt = text.indexOf(inTriple, i);
      if (closeAt < 0) {
        spans.push(tripleStart, n);
        inTriple = "";
        break;
      }
      spans.push(tripleStart, closeAt + 3);
      inTriple = "";
      i = closeAt + 3;
      continue;
    }
    if (ch === "#") {
      const nl = text.indexOf("\n", i);
      if (nl < 0) break;
      i = nl + 1;
      continue;
    }
    if ((ch === '"' || ch === "'") && text[i + 1] === ch && text[i + 2] === ch) {
      inTriple = ch + ch + ch;
      tripleStart = i;
      i += 3;
      continue;
    }
    if (ch === '"' || ch === "'") {
      i++;
      while (i < n && text[i] !== ch && text[i] !== "\n") {
        if (text[i] === "\\") i += 2;
        else i++;
      }
      i++;
      continue;
    }
    const nextHash = text.indexOf("#", i);
    const nextDq = text.indexOf('"', i);
    const nextSq = text.indexOf("'", i);
    let stop = n;
    if (nextHash >= 0 && nextHash < stop) stop = nextHash;
    if (nextDq >= 0 && nextDq < stop) stop = nextDq;
    if (nextSq >= 0 && nextSq < stop) stop = nextSq;
    i = stop;
  }
  lastTripleSpans = spans.length > 0 ? spans : null;
  return lastTripleSpans;
}

export function isMatchInCommentOrString(text, pos) {
  const lineStart = text.lastIndexOf("\n", pos - 1) + 1;
  let quote = "";
  for (let i = lineStart; i < pos; i++) {
    const ch = text[i];
    if (quote) {
      if (ch === "\\") {
        i++;
        continue;
      }
      if (ch === quote) quote = "";
    } else if (ch === '"' || ch === "'") {
      quote = ch;
    } else if (ch === "#") {
      return true;
    }
  }
  if (quote) return true;
  const spans = getTripleSpans(text);
  if (spans) {
    for (let k = 0; k < spans.length; k += 2) {
      if (pos < spans[k]) break;
      if (pos < spans[k + 1]) return true;
    }
  }
  return false;
}

function lineNumberAt(text, idx) {
  let line = 1;
  for (let i = text.indexOf("\n"); i >= 0 && i < idx; i = text.indexOf("\n", i + 1)) line++;
  return line;
}

function stripGdLineCommentsPreserveStrings(text) {
  if (!text.includes("#")) return text;
  const out = [];
  let i = 0;
  const n = text.length;
  while (i < n) {
    const ch = text[i];
    if (ch === "#") {
      const nl = text.indexOf("\n", i);
      i = nl < 0 ? n : nl;
      continue;
    }
    if (ch === '"' || ch === "'") {
      const start = i;
      const triple = text[i + 1] === ch && text[i + 2] === ch;
      const quote = triple ? ch + ch + ch : ch;
      i += quote.length;
      while (i < n) {
        if (text[i] === "\\" && i + 1 < n) {
          i += 2;
          continue;
        }
        if (triple ? text.startsWith(quote, i) : text[i] === ch) {
          i += quote.length;
          break;
        }
        if (!triple && text[i] === "\n") break;
        i++;
      }
      out.push(text.slice(start, i));
      continue;
    }
    const nextHash = text.indexOf("#", i);
    const nextDq = text.indexOf('"', i);
    const nextSq = text.indexOf("'", i);
    let stop = n;
    if (nextHash >= 0 && nextHash < stop) stop = nextHash;
    if (nextDq >= 0 && nextDq < stop) stop = nextDq;
    if (nextSq >= 0 && nextSq < stop) stop = nextSq;
    out.push(text.slice(i, stop));
    i = stop;
  }
  return out.join("");
}

function extractParenInner(text, openIdx) {
  let depth = 0;
  let quote = "";
  for (let i = openIdx; i < text.length; i++) {
    const ch = text[i];
    if (quote) {
      if (ch === "\\" && i + 1 < text.length) {
        i++;
        continue;
      }
      if (ch === quote) quote = "";
      continue;
    }
    if (ch === "#") {
      const nl = text.indexOf("\n", i);
      if (nl < 0) return text.slice(openIdx + 1);
      i = nl;
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      continue;
    }
    if (ch === "(") {
      depth++;
    } else if (ch === ")") {
      depth--;
      if (depth === 0) return text.slice(openIdx + 1, i);
    }
  }
  return text.slice(openIdx + 1);
}

export function discoverShaderUniforms(shaderTexts, gdTexts = []) {
  const uniforms = new Set();
  for (const raw of shaderTexts) {
    if (!raw.includes("uniform")) continue;
    const clean = raw.replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, "");
    for (const m of clean.matchAll(SHADER_UNIFORM_RE)) uniforms.add(m[1]);
  }
  for (const raw of gdTexts) {
    if (!raw.includes("uniform ")) continue;
    if (!raw.includes(".code") && !raw.includes("shader_type")) continue;
    const noGdComments = stripGdLineCommentsPreserveStrings(raw);
    const normalized = noGdComments
      .replace(/\\n/g, "\n")
      .replace(/\/\*[\s\S]*?\*\/|\/\/[^\n]*/g, "");
    for (const m of normalized.matchAll(SHADER_UNIFORM_RE)) uniforms.add(m[1]);
  }
  return uniforms;
}

export function discoverShaderGlobals(projectGodotText) {
  const globals = new Set();
  const block = /\[shader_globals\]([\s\S]*?)(?:\n\[|$)/.exec(projectGodotText);
  if (!block) return globals;
  for (const m of block[1].matchAll(/^(\w+)\s*=\s*\{/gm)) globals.add(m[1]);
  return globals;
}

export function discoverInputActions(bindingsText, projectGodotText = "") {
  const actions = new Set(GODOT_BUILTIN_UI_ACTIONS);
  for (const m of bindingsText.matchAll(/"(cl_\w+)"\s*:\s*\{/g)) actions.add(m[1]);
  const block = /\[input\]([\s\S]*?)(?:\n\[|$)/.exec(projectGodotText);
  if (block) {
    for (const m of block[1].matchAll(/^(\w+)\s*=\s*\{/gm)) actions.add(m[1]);
  }
  return actions;
}

function extractBraceBlock(text, startIdx) {
  const open = text.indexOf("{", startIdx);
  if (open < 0) return "";
  let depth = 0;
  for (let i = open; i < text.length; i++) {
    if (text[i] === "{") depth++;
    else if (text[i] === "}") {
      depth--;
      if (depth === 0) return text.slice(open, i + 1);
    }
  }
  return text.slice(open);
}

function extractBracketBlock(text, startIdx) {
  const open = text.indexOf("[", startIdx);
  if (open < 0) return "";
  let depth = 0;
  for (let i = open; i < text.length; i++) {
    if (text[i] === "[") depth++;
    else if (text[i] === "]") {
      depth--;
      if (depth === 0) return text.slice(open, i + 1);
    }
  }
  return text.slice(open);
}

export function discoverAudioBuses({ mixRowsText = "", audioText = "", musicDspText = "" }) {
  const audioServerBuses = new Set(["Master"]);
  const audioAppliedBuses = new Set(["Master", "Overall"]);
  const busDbIdx = mixRowsText.indexOf("const BUS_DB");
  if (busDbIdx >= 0) {
    const block = extractBraceBlock(mixRowsText, busDbIdx);
    for (const m of block.matchAll(/"([^"]+)"\s*:/g)) {
      audioServerBuses.add(m[1]);
      audioAppliedBuses.add(m[1]);
    }
  }
  const restMatch = /const\s+REST_BUS\s*:?=\s*"([^"]+)"/.exec(mixRowsText);
  if (restMatch) audioServerBuses.add(restMatch[1]);
  const lanesIdx = mixRowsText.indexOf("const LANES");
  if (lanesIdx >= 0) {
    const block = extractBraceBlock(mixRowsText, lanesIdx);
    for (const m of block.matchAll(/"bus"\s*:\s*"([^"]+)"/g)) audioServerBuses.add(m[1]);
  }
  const aceIdx = audioText.indexOf("const ACE_STEM_BUSES");
  if (aceIdx >= 0) {
    const block = extractBraceBlock(audioText, aceIdx);
    for (const m of block.matchAll(/:\s*"([^"]+)"/g)) audioServerBuses.add(m[1]);
  }
  const stingerMatch = /const\s+STINGER_BUS\s*:?=\s*"([^"]+)"/.exec(musicDspText);
  if (stingerMatch) audioServerBuses.add(stingerMatch[1]);

  const audioVolumeBuses = new Set();
  const volIdx = audioText.indexOf("var volumes");
  if (volIdx >= 0) {
    const block = extractBraceBlock(audioText, volIdx);
    for (const m of block.matchAll(/"([^"]+)"\s*:/g)) audioVolumeBuses.add(m[1]);
  }
  const setVolIdx = audioText.indexOf("func set_volume(");
  if (setVolIdx >= 0) {
    const nextFunc = audioText.indexOf("\nfunc ", setVolIdx + 1);
    const body = nextFunc >= 0 ? audioText.slice(setVolIdx, nextFunc) : audioText.slice(setVolIdx);
    for (const m of body.matchAll(/\bbus\s*==\s*"([^"]+)"/g)) audioVolumeBuses.add(m[1]);
  }
  for (const bus of audioVolumeBuses) audioAppliedBuses.add(bus);
  return { audioServerBuses, audioVolumeBuses, audioAppliedBuses };
}

export function discoverPilotIds(classDefText) {
  const ids = new Set();
  for (const m of classDefText.matchAll(/\bmake\s*\(\s*\{[^}]*"id"\s*:\s*"([^"]+)"/g)) {
    ids.add(m[1]);
  }
  return ids;
}

export function trackedSketchFiles(root, relative) {
  const marked = gitLines(
    ["-c", "core.quotePath=false", "ls-files", "-t", "--cached", "--deleted", "--", relative],
    { cwd: root },
  );
  const gone = new Set(marked.filter((line) => line.startsWith("R ")).map((line) => line.slice(2)));
  return new Set(
    marked
      .filter((line) => !line.startsWith("R "))
      .map((line) => line.slice(2))
      .filter((file) => !gone.has(file)),
  );
}

export function collectShaderParamCalls(file, text) {
  if (!text.includes("_shader_parameter")) return [];
  const calls = [];
  SHADER_PARAM_CALL_RE.lastIndex = 0;
  let m;
  while ((m = SHADER_PARAM_CALL_RE.exec(text)) !== null) {
    if (isMatchInCommentOrString(text, m.index)) continue;
    calls.push({ path: file, line: lineNumberAt(text, m.index), name: m[1] });
  }
  return calls;
}

export function checkCollectedShaderParams(calls, uniforms) {
  const out = [];
  for (const item of calls) {
    if (!uniforms.has(item.name)) {
      out.push({
        rule: "L64",
        path: item.path,
        line: item.line,
        message: `shader parameter "${item.name}" does not match any uniform in .gdshader/.gdshaderinc or inline shader.code`,
        unconditional: true,
      });
    }
  }
  return out;
}

export function lintShaderParams(file, text, uniforms) {
  if (!text.includes("_shader_parameter")) return [];
  const out = [];
  SHADER_PARAM_CALL_RE.lastIndex = 0;
  let m;
  while ((m = SHADER_PARAM_CALL_RE.exec(text)) !== null) {
    const name = m[1];
    if (uniforms.has(name)) continue;
    if (isMatchInCommentOrString(text, m.index)) continue;
    out.push({
      rule: "L64",
      path: file,
      line: lineNumberAt(text, m.index),
      message: `shader parameter "${name}" does not match any uniform in .gdshader/.gdshaderinc or inline shader.code`,
      unconditional: true,
    });
  }
  return out;
}

export function lintGlobalShaderParams(file, text, globals) {
  if (!text.includes("global_shader_parameter_")) return [];
  const out = [];
  GLOBAL_SHADER_CALL_RE.lastIndex = 0;
  let m;
  while ((m = GLOBAL_SHADER_CALL_RE.exec(text)) !== null) {
    const name = m[1];
    if (globals.has(name)) continue;
    if (isMatchInCommentOrString(text, m.index)) continue;
    out.push({
      rule: "L64",
      path: file,
      line: lineNumberAt(text, m.index),
      message: `global shader parameter "${name}" is not declared under [shader_globals] in project.godot`,
      unconditional: true,
    });
  }
  return out;
}

export function lintInputActions(file, text, actions) {
  const hasActionCall = text.includes("is_action") || text.includes("get_action_");
  const hasMulti = text.includes("Input.get_");
  if (!hasActionCall && !hasMulti) return [];
  const out = [];
  let m;
  if (hasActionCall) {
    ACTION_CALL_RE.lastIndex = 0;
    while ((m = ACTION_CALL_RE.exec(text)) !== null) {
      const action = m[1];
      if (actions.has(action)) continue;
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `input action "${action}" is not registered in bindings.gd, project.godot [input], or Godot ui_* builtins`,
        unconditional: true,
      });
    }
  }
  if (hasMulti) {
    INPUT_MULTI_ACTION_START_RE.lastIndex = 0;
    while ((m = INPUT_MULTI_ACTION_START_RE.exec(text)) !== null) {
      if (isMatchInCommentOrString(text, m.index)) continue;
      const openIdx = m.index + m[0].length - 1;
      const inner = stripGdLineCommentsPreserveStrings(extractParenInner(text, openIdx));
      let line = 0;
      STR_NAME_LITERAL_RE.lastIndex = 0;
      let argMatch;
      while ((argMatch = STR_NAME_LITERAL_RE.exec(inner)) !== null) {
        const action = argMatch[1];
        if (!actions.has(action)) {
          line ||= lineNumberAt(text, m.index);
          out.push({
            rule: "L64",
            path: file,
            line,
            message: `input action "${action}" in Input.get_axis/get_vector is not registered`,
            unconditional: true,
          });
        }
      }
    }
  }
  return out;
}

export function lintLiteralLoads(file, text, existsTarget) {
  if (!text.includes("load(") || !text.includes("res://")) return [];
  const out = [];
  LITERAL_LOAD_RE.lastIndex = 0;
  let m;
  while ((m = LITERAL_LOAD_RE.exec(text)) !== null) {
    const resPath = m[1];
    const targetRel = resPath.slice("res://".length);
    if (existsTarget(targetRel)) continue;
    if (isMatchInCommentOrString(text, m.index)) continue;
    out.push({
      rule: "L64",
      path: file,
      line: lineNumberAt(text, m.index),
      message: `literal preload/load targets missing resource "${resPath}"`,
      unconditional: true,
    });
  }
  return out;
}

function indentWidth(line) {
  let width = 0;
  for (let i = 0; i < line.length; i++) {
    const ch = line.charCodeAt(i);
    if (ch === 9) width += 4;
    else if (ch === 32) width += 1;
    else break;
  }
  return width;
}

export function lintAudioBuses(
  file,
  rel,
  text,
  { audioServerBuses, audioVolumeBuses, audioAppliedBuses = audioVolumeBuses },
) {
  if (
    !text.includes("get_bus_index") &&
    !text.includes("set_volume") &&
    rel !== "src/ui/settings_pages.gd"
  ) {
    return [];
  }
  const out = [];
  if (text.includes("get_bus_index")) {
    BUS_INDEX_RE.lastIndex = 0;
    let m;
    while ((m = BUS_INDEX_RE.exec(text)) !== null) {
      const bus = m[1];
      if (audioServerBuses.has(bus)) continue;
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `AudioServer.get_bus_index("${bus}") does not match any registered audio bus`,
        unconditional: true,
      });
    }
  }
  if (text.includes("set_volume")) {
    AUDIO_SET_VOLUME_LIT_RE.lastIndex = 0;
    let m;
    while ((m = AUDIO_SET_VOLUME_LIT_RE.exec(text)) !== null) {
      const bus = m[1];
      if (audioVolumeBuses.has(bus)) continue;
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `audio.set_volume("${bus}", ...) is silently dropped; valid volume buses are ${[...audioVolumeBuses].sort().join(", ")}`,
        unconditional: true,
      });
    }
    if (text.includes("for ") && text.includes("audio.set_volume")) {
      const lines = text.split("\n");
      for (let i = 0; i < lines.length; i++) {
        const raw = lines[i];
        if (!raw.includes("for ")) continue;
        const code = stripGdLineCommentsPreserveStrings(raw);
        const loop = /^([ \t]*)for\s+(\w+)(?:\s*:\s*[\w.]+)?\s+in\s+\[([^\]]+)\]\s*:(.*)$/.exec(
          code,
        );
        if (!loop) continue;
        const baseIndent = indentWidth(loop[1]);
        const iterVar = loop[2];
        const candidates = [...loop[3].matchAll(/["']([^"']+)["']/g)].map((hit) => hit[1]);
        if (candidates.length === 0) continue;
        const callRe = new RegExp(
          `\\b((?:\\w+\\.)*_?audio)\\.set_volume\\s*\\(\\s*${iterVar}\\b`,
          "g",
        );
        const seedRe = new RegExp(
          `(?:^|;)\\s*((?:\\w+\\.)*_?audio)\\.volumes\\s*\\[\\s*${iterVar}\\s*\\]\\s*=(?!=)`,
          "g",
        );
        const clearRe =
          /\b((?:\w+\.)*_?audio)\.volumes(?:\.(?:erase|clear|assign)\s*\(|\s*=(?!=))/g;
        const inlineBody = loop[4].trim();
        if (inlineBody) {
          let hasInlineCall = false;
          for (const hit of inlineBody.matchAll(callRe)) {
            if (!isMatchInCommentOrString(inlineBody, hit.index)) {
              hasInlineCall = true;
              break;
            }
          }
          if (hasInlineCall) {
            for (const bus of candidates) {
              if (!audioVolumeBuses.has(bus)) {
                out.push({
                  rule: "L64",
                  path: file,
                  line: i + 1,
                  message: `audio.set_volume("${bus}", ...) via loop is silently dropped; valid volume buses are ${[...audioVolumeBuses].sort().join(", ")}`,
                  unconditional: true,
                });
              }
            }
          }
          continue;
        }
        let bodyIndent = -1;
        const seededReceivers = new Set();
        for (let j = i + 1; j < lines.length; j++) {
          const ln = stripGdLineCommentsPreserveStrings(lines[j]);
          const trimmed = ln.trim();
          if (!trimmed) continue;
          const ind = indentWidth(ln);
          if (ind <= baseIndent) break;
          if (bodyIndent < 0) bodyIndent = ind;
          const events = [];
          for (const hit of ln.matchAll(clearRe)) {
            if (!isMatchInCommentOrString(ln, hit.index)) {
              events.push({ pos: hit.index, kind: "clear", rx: hit[1] });
            }
          }
          for (const hit of ln.matchAll(callRe)) {
            if (!isMatchInCommentOrString(ln, hit.index)) {
              events.push({ pos: hit.index, kind: "call", rx: hit[1] });
            }
          }
          if (ind === bodyIndent && !/^(?:if|elif|else|match|while|for)\b/.test(trimmed)) {
            for (const hit of ln.matchAll(seedRe)) {
              const rxPos = hit.index + hit[0].indexOf(hit[1]);
              if (!isMatchInCommentOrString(ln, rxPos)) {
                events.push({ pos: rxPos, kind: "seed", rx: hit[1] });
              }
            }
          }
          events.sort((a, b) => a.pos - b.pos);
          for (const ev of events) {
            if (ev.kind === "clear") {
              seededReceivers.delete(ev.rx);
            } else if (ev.kind === "seed") {
              seededReceivers.add(ev.rx);
            } else {
              const seeded = seededReceivers.has(ev.rx);
              const allowed = seeded ? audioAppliedBuses : audioVolumeBuses;
              for (const bus of candidates) {
                if (!allowed.has(bus)) {
                  out.push({
                    rule: "L64",
                    path: file,
                    line: j + 1,
                    message: seeded
                      ? `audio.set_volume("${bus}", ...) via loop targets a bus not applied by _apply_volumes(); valid buses are ${[...allowed].sort().join(", ")}`
                      : `audio.set_volume("${bus}", ...) via loop is silently dropped; valid volume buses are ${[...audioVolumeBuses].sort().join(", ")}`,
                    unconditional: true,
                  });
                }
              }
            }
          }
        }
      }
    }
  }
  if (rel === "src/ui/settings_pages.gd") {
    const soundIdx = text.indexOf("const SOUND");
    if (soundIdx >= 0) {
      const openIdx = text.indexOf("[", soundIdx);
      const block = openIdx >= 0 ? extractBracketBlock(text, openIdx) : "";
      for (const m of block.matchAll(/"bus"\s*:\s*"([^"]+)"/g)) {
        if (!audioVolumeBuses.has(m[1])) {
          out.push({
            rule: "L64",
            path: file,
            line: lineNumberAt(text, openIdx + m.index),
            message: `SettingsPages.SOUND bus "${m[1]}" is not accepted by audio.set_volume()`,
            unconditional: true,
          });
        }
      }
    }
  }
  return out.sort((a, b) => a.line - b.line);
}

export function lintPilotIds(file, rel, text, pilotIds) {
  if (!rel.startsWith("src/")) return [];
  const hasApi =
    text.includes("ClassDef.") ||
    text.includes("has_pilot") ||
    text.includes("HeroAssets.shell_path") ||
    text.includes("PilotStory.");
  const hasRelicsFits = text.includes("Relics.fits");
  const hasIdCmp = text.includes("class_id") || text.includes("pilot_id");
  const hasClassField = text.includes('"class_id"');
  const hasPilotsField = text.includes('"pilots"');
  const isPilotStory = rel === "src/core/pilot_story.gd";
  if (
    !hasApi &&
    !hasRelicsFits &&
    !hasIdCmp &&
    !hasClassField &&
    !hasPilotsField &&
    !isPilotStory
  ) {
    return [];
  }
  const out = [];
  let m;

  if (hasApi) {
    PILOT_API_RE.lastIndex = 0;
    while ((m = PILOT_API_RE.exec(text)) !== null) {
      const id = m[1];
      if (pilotIds.has(id)) continue;
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `unknown pilot ID "${id}"; use a canonical ClassDef ID`,
        unconditional: true,
      });
    }
  }

  if (hasRelicsFits) {
    RELICS_FITS_RE.lastIndex = 0;
    while ((m = RELICS_FITS_RE.exec(text)) !== null) {
      const id = m[1];
      if (pilotIds.has(id)) continue;
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `unknown pilot ID "${id}"; use a canonical ClassDef ID`,
        unconditional: true,
      });
    }
  }

  if (hasIdCmp && (text.includes("==") || text.includes("!="))) {
    PILOT_CMP_RE.lastIndex = 0;
    while ((m = PILOT_CMP_RE.exec(text)) !== null) {
      const id = m[1];
      if (!id || pilotIds.has(id)) continue;
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `comparison against non-canonical pilot ID "${id}"`,
        unconditional: true,
      });
    }
    PILOT_YODA_ANCHOR_RE.lastIndex = 0;
    while ((m = PILOT_YODA_ANCHOR_RE.exec(text)) !== null) {
      const lineStart = text.lastIndexOf("\n", m.index - 1) + 1;
      const lhs = PILOT_YODA_LHS_RE.exec(text.slice(lineStart, m.index));
      if (!lhs) continue;
      const id = lhs[1] ?? lhs[2];
      if (!id || pilotIds.has(id)) continue;
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `comparison against non-canonical pilot ID "${id}"`,
        unconditional: true,
      });
    }
  }

  if (text.includes('"class_id"')) {
    CLASS_ID_FIELD_RE.lastIndex = 0;
    while ((m = CLASS_ID_FIELD_RE.exec(text)) !== null) {
      const id = m[1];
      if (SCHEMA_TYPE_LITERALS.has(id) || pilotIds.has(id)) continue;
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `"class_id" field uses unknown pilot ID "${id}"`,
        unconditional: true,
      });
    }
  }

  if (text.includes('"pilots"')) {
    PILOTS_FIELD_RE.lastIndex = 0;
    while ((m = PILOTS_FIELD_RE.exec(text)) !== null) {
      if (isMatchInCommentOrString(text, m.index)) continue;
      let line = 0;
      for (const item of m[1].matchAll(/"([^"]+)"/g)) {
        if (!pilotIds.has(item[1])) {
          line ||= lineNumberAt(text, m.index);
          out.push({
            rule: "L64",
            path: file,
            line,
            message: `"pilots" list contains unknown pilot ID "${item[1]}"`,
            unconditional: true,
          });
        }
      }
    }
  }

  if (rel === "src/core/pilot_story.gd") {
    const pilotCastIdx = text.indexOf("const PILOT_CAST");
    if (pilotCastIdx >= 0) {
      const eqIdx = text.indexOf("=", pilotCastIdx);
      const openIdx = eqIdx >= 0 ? text.indexOf("[", eqIdx) : -1;
      const block = openIdx >= 0 ? extractBracketBlock(text, openIdx) : "";
      const seen = new Set();
      for (const hit of block.matchAll(/"([^"]+)"/g)) {
        seen.add(hit[1]);
        if (!pilotIds.has(hit[1])) {
          out.push({
            rule: "L64",
            path: file,
            line: lineNumberAt(text, openIdx + hit.index),
            message: `PilotStory.PILOT_CAST contains unknown pilot ID "${hit[1]}"`,
            unconditional: true,
          });
        }
      }
      for (const id of pilotIds) {
        if (!seen.has(id)) {
          out.push({
            rule: "L64",
            path: file,
            line: lineNumberAt(text, pilotCastIdx),
            message: `PilotStory.PILOT_CAST is missing canonical pilot ID "${id}"`,
            unconditional: true,
          });
        }
      }
    }
    const shortIdx = text.indexOf("const SHORT_TOKENS");
    if (shortIdx >= 0) {
      const openIdx = text.indexOf("{", shortIdx);
      const block = openIdx >= 0 ? extractBraceBlock(text, openIdx) : "";
      const seen = new Set();
      for (const hit of block.matchAll(/"([^"]+)"\s*:/g)) {
        seen.add(hit[1]);
        if (!pilotIds.has(hit[1])) {
          out.push({
            rule: "L64",
            path: file,
            line: lineNumberAt(text, openIdx + hit.index),
            message: `PilotStory.SHORT_TOKENS key "${hit[1]}" is not a canonical ClassDef ID`,
            unconditional: true,
          });
        }
      }
      for (const id of pilotIds) {
        if (!seen.has(id)) {
          out.push({
            rule: "L64",
            path: file,
            line: lineNumberAt(text, shortIdx),
            message: `PilotStory.SHORT_TOKENS is missing canonical pilot ID "${id}"`,
            unconditional: true,
          });
        }
      }
    }
    const lines = text.split("\n");
    let currentFn = "";
    let fnHasPilotIdParam = false;
    for (let i = 0; i < lines.length; i++) {
      const fnHead = /^(?:static\s+)?func\s+(\w+)\s*\(([^)]*)\)/.exec(lines[i]);
      if (fnHead) {
        currentFn = fnHead[1];
        fnHasPilotIdParam = /\bpilot_id\b/.test(fnHead[2]);
        continue;
      }
      if (
        fnHasPilotIdParam &&
        currentFn !== "_cast_of" &&
        /\bpilot_id\s+(?:not\s+)?in\s+CAST_ORDER\b/.test(lines[i])
      ) {
        out.push({
          rule: "L64",
          path: file,
          line: i + 1,
          message: `${currentFn}() tests raw pilot_id against CAST_ORDER without normalizing via _cast_of(pilot_id)`,
          unconditional: true,
        });
      }
    }
  }
  return out.sort((a, b) => a.line - b.line);
}

export function lintLegacySignals(file, rel, text) {
  if (!rel.startsWith("src/")) return [];
  if (!text.includes(".connect(") && !text.includes("emit_signal(")) return [];
  const out = [];
  if (text.includes(".connect(")) {
    LEGACY_CONNECT_RE.lastIndex = 0;
    let m;
    while ((m = LEGACY_CONNECT_RE.exec(text)) !== null) {
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64s",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `legacy string signal .connect("${m[1]}", ...); connect via typed Signal object instead`,
      });
    }
  }
  if (text.includes("emit_signal(")) {
    LEGACY_EMIT_SIGNAL_RE.lastIndex = 0;
    let m;
    while ((m = LEGACY_EMIT_SIGNAL_RE.exec(text)) !== null) {
      if (isMatchInCommentOrString(text, m.index)) continue;
      out.push({
        rule: "L64s",
        path: file,
        line: lineNumberAt(text, m.index),
        message: `legacy string emit_signal("${m[1]}", ...); emit via typed Signal object instead`,
      });
    }
  }
  return out;
}

export function lintSymbolIntegrityFile({
  file,
  rel,
  text,
  uniforms,
  shaderGlobals,
  inputActions,
  existsTarget,
  audioBuses,
  pilotIds,
  checkShaderParams = true,
  checkLegacySignals = true,
}) {
  const out = [];
  if (checkShaderParams && uniforms && text.includes("_shader_parameter")) {
    out.push(...lintShaderParams(file, text, uniforms));
  }
  if (shaderGlobals && text.includes("global_shader_parameter_")) {
    out.push(...lintGlobalShaderParams(file, text, shaderGlobals));
  }
  if (
    inputActions &&
    (text.includes("is_action") ||
      text.includes("get_action_") ||
      text.includes("Input.get_axis") ||
      text.includes("Input.get_vector"))
  ) {
    out.push(...lintInputActions(file, text, inputActions));
  }
  if (existsTarget && text.includes("load(") && text.includes("res://")) {
    out.push(...lintLiteralLoads(file, text, existsTarget));
  }
  if (
    audioBuses &&
    (text.includes("get_bus_index") ||
      text.includes("set_volume") ||
      rel === "src/ui/settings_pages.gd")
  ) {
    out.push(...lintAudioBuses(file, rel, text, audioBuses));
  }
  if (pilotIds && rel.startsWith("src/")) {
    out.push(...lintPilotIds(file, rel, text, pilotIds));
  }
  if (checkLegacySignals && rel.startsWith("src/")) {
    out.push(...lintLegacySignals(file, rel, text));
  }
  return out;
}
