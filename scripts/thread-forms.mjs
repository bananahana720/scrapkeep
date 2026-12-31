import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { sketchSources } from "./source-names.mjs";
import { stripGdLineComment } from "./sketch-lint-arch.mjs";

const HELP = `Lists the GDScript operators that crash when two threads run them for the first time at once.

  node scripts/thread-forms.mjs          one line per place; sketch-lint reports the same as L58 and L68

Godot 4.7.2 remembers, per operator in the source, which function to call. It writes the remembered
types first and the function last, without a lock, so a second thread can read "remembered" and call
address 0. The compiler leaves that path out only when it knows a built-in type on both sides, and a
release build also takes it for whole-number division and remainder. A debug run never shows those two.

The check follows the source from every start of a pool task or a Thread through the calls it can name.
It does not see:
  - calls through an untyped object when three or more scripts have a method of that name
  - in a.b.c(), the method c of another script when the calling script has a c of its own
  - callables handed over in a variable, only a script's function named in the call to whoever starts the task
  - sums, comparisons and in on an untyped variable, only on a field read straight from a Dictionary
  - a Thread that is not held in a script variable with that type
A call known only by name can also lead it to a script no thread runs.

The music keep-alive thread in audio.gd is left out: it works only while the main thread waits in the
draw, so the two never meet, and every line a pool task can reach is checked from that task's start.

What a function calls between lock() and unlock() of a "static var ... := Mutex.new()" runs on one
thread at a time and is not followed. A lock kept per object does not count: two objects have two locks.`;

const START = /\b(?:WorkerThreadPool\.add_(?:group_)?task|(\w+)\.start)\(/g;
const WHILE_MAIN_WAITS = new Set(["src/presentation/audio.gd:_keepalive_loop"]);
const INT_CALLS = new Set(
  "int roundi floori ceili absi signi maxi mini clampi posmod wrapi hash size find rfind bsearch count randi randi_range get_width get_height ord".split(
    " ",
  ),
);
const TOO_COMMON = new Set(
  "new call callv get set has size append duplicate free clear erase keys values map filter bind emit connect is_empty min max build start finish reset row rows step height".split(
    " ",
  ),
);
const BUILTIN =
  /^(?:bool|int|float|String|StringName|NodePath|Vector[234]i?|Rect2i?|Transform[23]D|Basis|Quaternion|Plane|AABB|Projection|Color|RID|Callable|Signal|Dictionary|Array|Packed\w+Array|Variant|void)\b/;
const INT_LISTS = /^(?:Packed(?:Byte|Int32|Int64)Array|Array\[int\])$/;
const FIXED = /^[A-Z\d_\s().+*/%-]+$/;
const NULL_TEST = /(?:[!=]=\s*null\b|\bnull\s*[!=]=)/g;

const EMPTY = [];
const EMPTY_SET = new Set();
const CLASS_NAME_RE = /^class_name\s+(\w+)/m;
const CLASS_LINE_RE = /^\t*class\s+\w/m;
const PRELOAD_LINE_RE = /^\s*(?:static\s+)?(?:const|var)\s+(\w+)\b[^\n]*?preload\("([^"]+\.gd)"\)/;
const SHARED_RE = /^static\s+var\s+(\w+)\s*:?=\s*Mutex\.new\(\)/gm;
const FUNC_HEAD_RE = /^(?:static\s+)?func\s+(\w+)\s*\(/;
const INDENTED_FUNC_RE = /^\t+(?:static\s+)?func\s+\w+\s*\(/;
const RETURN_RE = /^\s*->\s*([\w.]+)/;
const CALL_TOKEN_RE = /(?:\b(\w+)\s*\.\s*|([)\]])\s*\.\s*)?\b([A-Za-z_]\w*)\b/g;
const VAR_CONST_RE = /\b(?:var|const)\s+(\w+)\s*(?::\s*([\w.]+(?:\[\w+\])?))?\s*(:?=)?\s*(.*)/g;
const FOR_IN_RE = /\bfor\s+(\w+)\s*(?::\s*([\w.]+))?\s+in\s+(.+)/g;
const EITHER_RE = /^(.+?)\sif\s.+\selse\s(.+)$/;
const MADE_RE = /^(\w+)\.new\(/;
const CAST_RE = /\bas\s+(\w+)\s*$/;
const PARENS_RE = /\(.*\)|\[.*\]/s;
const NON_ARITH_RE = /[=<>&|?]|\b(?:if|else|and|or|not|in|is|as)\b/;
const INT_LIT_RE = /^(?:\d[\d_]*|0x[\da-fA-F_]+)$/;
const FLOAT_LIT_RE = /^\d*\.?\d+(?:e-?\d+)?$/i;
const FLOAT_CONST_RE = /^(?:PI|TAU|INF)$/;
const WORD_RE = /^\w+$/;
const FIELD_RE = /^(\w+)\.([\w]+)$/;
const ITEM_RE = /^(\w+)\[/;
const ATOM_CALL_RE = /(?:^|\.)(\w+)\(/g;
const HANDED_ARG_RE = /\b\w+\.\w+(?=\.bind\(|[,)])/;
const HANDED_PART_RE = /\b(\w+)\.(\w+)(?=\.bind\(|[,)])/g;
const IS_WORD = new Uint8Array(128);
for (let c = 48; c <= 57; c++) IS_WORD[c] = 1;
for (let c = 65; c <= 90; c++) IS_WORD[c] = 1;
for (let c = 97; c <= 122; c++) IS_WORD[c] = 1;
IS_WORD[95] = 1;

function maskLine(line) {
  if (!line.includes("#") && !line.includes('"') && !line.includes("'")) return line;
  return hideStrings(stripGdLineComment(line));
}

function lineAt(file, index) {
  let line = file.lines[index];
  if (line === undefined) {
    line = maskLine(file.rawLines[index]);
    file.lines[index] = line;
  }
  return line;
}

function hideStrings(line) {
  if (!line.includes('"') && !line.includes("'")) return line;
  return line.replace(
    /"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/g,
    (s) => s[0] + "_".repeat(Math.max(0, s.length - 2)) + s[0],
  );
}

function indentOf(line) {
  let i = 0;
  const len = line.length;
  while (i < len && line.charCodeAt(i) === 9) i++;
  return i;
}

function closing(text, open) {
  let depth = 0;
  for (let i = open; i < text.length; i++) {
    if ("([{".includes(text[i])) depth++;
    else if (")]}".includes(text[i]) && --depth === 0) return i;
  }
  return text.length;
}

function withoutBound(line) {
  let out = line;
  for (let at = out.indexOf(".bind("); at >= 0; at = out.indexOf(".bind(", at + 6))
    out = `${out.slice(0, at + 6)}${out.slice(closing(out, at + 5))}`;
  return out;
}

function blockEnd(lines, first) {
  const depth = indentOf(lines[first]);
  let last = first;
  for (let i = first + 1; i < lines.length; i++) {
    const raw = lines[i];
    if (!raw) continue;
    let j = 0;
    const len = raw.length;
    while (j < len && raw.charCodeAt(j) === 9) j++;
    const indent = j;
    while (
      j < len &&
      (raw.charCodeAt(j) === 32 || raw.charCodeAt(j) === 9 || raw.charCodeAt(j) === 13)
    )
      j++;
    if (j === len || raw.charCodeAt(j) === 35) continue;
    const ch = raw.charCodeAt(j);
    const closer = j === indent && (ch === 41 || ch === 93 || ch === 125);
    if (indent <= depth && !closer) break;
    last = i;
  }
  return last;
}

function declared(text, types) {
  if (text.includes("var") || text.includes("const")) {
    VAR_CONST_RE.lastIndex = 0;
    for (let m = VAR_CONST_RE.exec(text); m; m = VAR_CONST_RE.exec(text))
      types.set(
        m[1],
        m[2] ?? (m[3] === ":=" || m[0].startsWith("const") ? guess(m[4], types) : ""),
      );
  }
  if (!text.includes("for")) return;
  FOR_IN_RE.lastIndex = 0;
  for (let m = FOR_IN_RE.exec(text); m; m = FOR_IN_RE.exec(text))
    types.set(m[1], m[2] ?? (countsUp(m[3], types) ? "int" : ""));
}

function countsUp(source, types) {
  if (source.startsWith("range(")) return true;
  return typeOf(source.replace(/:\s*[^:]*$/, "").trim(), types) === "int";
}

function guess(value, types) {
  if (!value) return "";
  if (value.includes(" if ")) {
    const either = EITHER_RE.exec(value);
    if (either) {
      const kinds = [guess(either[1], types), guess(either[2], types)];
      return kinds[0] === kinds[1] ? kinds[0] : "";
    }
  }
  if (value.includes(".new(")) {
    const made = MADE_RE.exec(value);
    if (made) return made[1];
  }
  if (value.includes(" as ")) {
    const cast = CAST_RE.exec(value);
    if (cast) return cast[1];
  }
  const trimmed = value.trim();
  if (trimmed === "{" || trimmed === "[" || trimmed === "{}" || trimmed === "[]") return "";
  return typeOf(trimmed, types);
}

function split(text) {
  const parts = [];
  let depth = 0;
  let from = 0;
  for (let i = 0; i < text.length; i++) {
    if ("([{".includes(text[i])) depth++;
    else if (")]}".includes(text[i])) depth--;
    else if (!depth && "+-*/%".includes(text[i]) && text.slice(from, i).trim()) {
      parts.push(text.slice(from, i).trim());
      from = i + 1;
    }
  }
  parts.push(text.slice(from).trim());
  return parts;
}

function typeOf(text, types) {
  if (!text) return "";
  const stripped = text.includes("(") || text.includes("[") ? text.replace(PARENS_RE, "") : text;
  if (NON_ARITH_RE.test(stripped)) return "";
  if (
    !text.includes("+") &&
    !text.includes("-") &&
    !text.includes("*") &&
    !text.includes("/") &&
    !text.includes("%")
  ) {
    const kind = atom(text, types);
    return kind === "float" || kind === "int" ? kind : "";
  }
  const kinds = split(text).map((part) => atom(part.replace(/^[-+]\s*/, ""), types));
  if (kinds.includes("float")) return "float";
  return kinds.every((kind) => kind === "int") ? "int" : "";
}

function atom(text, types) {
  if (!text) return "";
  const first = text.charCodeAt(0);
  if (first === 34 || first === 39 || first === 123 || first === 91) return "";
  if (INT_LIT_RE.test(text)) return "int";
  if (FLOAT_LIT_RE.test(text) || FLOAT_CONST_RE.test(text)) return "float";
  if (first === 40 && closing(text, 0) === text.length - 1) return guess(text.slice(1, -1), types);
  if (WORD_RE.test(text)) return types.get(text) ?? "";
  if (text.includes(".")) {
    const field = FIELD_RE.exec(text);
    if (field) {
      if (/^Vector[234]i$/.test(types.get(field[1])) && /^[xyzw]$/.test(field[2])) return "int";
      return types.elsewhere?.(field[1])?.get(field[2]) ?? "";
    }
  }
  if (text.includes("[")) {
    const item = ITEM_RE.exec(text);
    if (item && closing(text, item[0].length - 1) === text.length - 1)
      return INT_LISTS.test(types.get(item[1])) ? "int" : "";
  }
  if (!text.includes("(")) return "";
  let last = null;
  ATOM_CALL_RE.lastIndex = 0;
  for (let m = ATOM_CALL_RE.exec(text); m; m = ATOM_CALL_RE.exec(text))
    if (closing(text, m.index + m[0].length - 1) === text.length - 1) last ??= m[1];
  if (last === "float") return "float";
  if (last && (INT_CALLS.has(last) || last.startsWith("decode_u") || last.startsWith("decode_s")))
    return "int";
  return (last && types.returns?.(last)) || "";
}

function operandBefore(line, at) {
  let i = at - 1;
  let depth = 0;
  for (; i >= 0; i--) {
    if (")]}".includes(line[i])) depth++;
    else if ("([{".includes(line[i]) && --depth < 0) break;
    else if (!depth && /[=<>,:+\-&|!]/.test(line[i])) break;
    else if (
      !depth &&
      /\b(?:return|and|or|not|if|elif|else|in|while|match)\s$/.test(line.slice(0, i + 1))
    )
      break;
  }
  return line.slice(i + 1, at).trim();
}

function operandAfter(line, at) {
  let i = at;
  let depth = 0;
  while (line[i] === " " || line[i] === "-") i++;
  const from = i;
  for (; i < line.length; i++) {
    if ("([{".includes(line[i])) depth++;
    else if (")]}".includes(line[i]) && --depth < 0) break;
    else if (!depth && /[\s,:+\-*/%<>=]/.test(line[i])) break;
  }
  return line.slice(from, i).trim();
}

const FIELD = String.raw`[\w.\])]*[\w\])]\["_*"\]`;
const OPERATOR = String.raw`(?:==|!=|<=|>=|<|>|\+|-(?!>)|\*|/)`;
const FIELD_FIRST = new RegExp(String.raw`(?:^|[\s(\[!-])${FIELD}\s*${OPERATOR}=?\s`, "g");
const FIELD_IN = new RegExp(String.raw`(?:^|[\s(\[!-])${FIELD}\s+(?:not\s+)?in\s`, "g");
const WHOLE_FIELD = String.raw`\w[\w.]*(?:\[[^\[\]]*\])*\["_*"\](?![\w.\[(])(?!\s+as\b)`;
const FIELD_LAST = new RegExp(String.raw`${OPERATOR}=?\s+${WHOLE_FIELD}`, "g");
const IN_FIELD = new RegExp(
  String.raw`(?<!\bfor\s+\w+(?:\s*:\s*[\w.]+)?\s+)\bin\s+${WHOLE_FIELD}`,
  "g",
);

export function unsafeForms(line, types) {
  const found = [];
  if (line.includes("null"))
    for (const _ of line.matchAll(NULL_TEST)) found.push("compares with null");
  if (line.includes("/") || line.includes("%")) {
    for (const m of line.matchAll(/(?<![/%])([/%])=?/g)) {
      const before = operandBefore(line, m.index);
      if (!before || /["']$/.test(before)) continue;
      const after = operandAfter(line, m.index + m[0].length);
      if (
        typeOf(before, types) === "int" &&
        typeOf(after, types) === "int" &&
        !(FIXED.test(before) && FIXED.test(after))
      )
        found.push(m[1] === "/" ? "divides whole numbers" : "takes a whole-number remainder");
    }
  }
  if (line.includes('["')) {
    const fields = new Set();
    for (const m of line.matchAll(FIELD_FIRST)) fields.add(m.index + m[0].trimEnd().length);
    for (const m of line.matchAll(FIELD_LAST))
      fields.add(m.index + /^\W+/.exec(m[0])[0].trimEnd().length);
    for (const _ of fields) found.push("computes with a raw Dictionary field");
    for (const form of [FIELD_IN, IN_FIELD])
      for (const _ of line.matchAll(form))
        found.push("looks something up with a raw Dictionary field");
  }
  if (line.includes("match") && /^\t*match\s+(?:[\w.]+\["_*"\]|\w+\.\w+)\s*:/.test(line))
    found.push("matches on a raw Dictionary field");
  if (line.includes("not")) {
    for (const m of line.matchAll(/\bnot\s+(\w+)\b(?!\s*(?:[.([]|in\b|is\b|[=!<>]))/g)) {
      const type = types.get(m[1]);
      if (type && !BUILTIN.test(type)) found.push("negates an object");
    }
  }
  return found;
}

const MAIN_THREAD_SERVERS =
  /\b(RenderingServer|DisplayServer|PhysicsServer3D|NavigationServer3D)\b/;
const MAIN_THREAD_SERVER_DEFERRED =
  /\b(?:RenderingServer|DisplayServer|PhysicsServer3D|NavigationServer3D)(?:\.\w+)?\.call_deferred(?:_thread_group)?\s*\(/g;
const SAFE_DISPLAY_QUERY = /\bDisplayServer\.get_name\s*\(\s*\)/g;
const MAIN_THREAD_INPUT = /\bInput\./;
const MAIN_THREAD_GPU_TYPES = /\b(ImmediateMesh|MeshInstance3D|MultiMeshInstance3D)\b/;
const MAIN_THREAD_NEW_NODES =
  /\b(MultiMesh|StandardMaterial3D|ShaderMaterial|Node|Node3D|Node2D|Control|CanvasLayer|SubViewport|Camera3D|Light3D|OmniLight3D|SpotLight3D|DirectionalLight3D|StaticBody3D|RigidBody3D|CharacterBody3D|Area3D|CollisionShape3D|AudioStreamPlayer|AudioStreamPlayer3D|GPUParticles3D|CPUParticles3D|Decal|Label|Label3D)\.new\s*\(/;
const MAIN_THREAD_TREE_CALLS =
  /(?<![A-Za-z0-9_])(add_child|add_sibling|remove_child|move_child|reparent|queue_free|add_to_group|remove_from_group|get_tree|get_viewport|get_node|get_node_or_null|find_child|set_surface_override_material)\s*\(/;
const SURFACE_TOOL_COMMIT = /\.commit\s*\(/;
const ARRAY_MESH_NEW = /\bArrayMesh\.new\s*\(/;
const ADD_SURFACE_ARRAYS = /\.add_surface_from_arrays\s*\(/;
const MAIN_THREAD_FILE_HINT =
  /Server|Input\.|Mesh|SurfaceTool|add_surface_from_arrays|(?:MultiMesh|StandardMaterial3D|ShaderMaterial|Node|Node3D|Node2D|Control|CanvasLayer|SubViewport|Camera3D|Light3D|OmniLight3D|SpotLight3D|DirectionalLight3D|StaticBody3D|RigidBody3D|CharacterBody3D|Area3D|CollisionShape3D|AudioStreamPlayer|AudioStreamPlayer3D|GPUParticles3D|CPUParticles3D|Decal|Label|Label3D)\.new\s*\(|add_child|add_sibling|remove_child|move_child|reparent|queue_free|add_to_group|remove_from_group|get_tree|get_viewport|get_node|find_child|set_surface_override_material/;

export function mainThreadApis(line, { headlessGuarded = false, hasSurfaceTool = false } = {}) {
  const found = [];
  if (line.includes("Server")) {
    const srvLine = line.replace(MAIN_THREAD_SERVER_DEFERRED, "(").replace(SAFE_DISPLAY_QUERY, "");
    const srv = MAIN_THREAD_SERVERS.exec(srvLine);
    if (srv) found.push(`calls ${srv[1]}`);
  }
  if (line.includes("Input.") && MAIN_THREAD_INPUT.test(line)) found.push("reads Input");
  if (line.includes("Mesh")) {
    const gpu = MAIN_THREAD_GPU_TYPES.exec(line);
    if (gpu) found.push(`uses ${gpu[1]}`);
  }
  if (line.includes(".new")) {
    const nodeNew = MAIN_THREAD_NEW_NODES.exec(line);
    if (nodeNew) found.push(`constructs ${nodeNew[1]}.new()`);
  }
  if (hasSurfaceTool && line.includes(".commit") && SURFACE_TOOL_COMMIT.test(line)) {
    found.push("calls SurfaceTool.commit()");
  }
  if (line.includes("(")) {
    const tree = MAIN_THREAD_TREE_CALLS.exec(line);
    if (tree) found.push(`touches scene tree via ${tree[1]}()`);
    if (!headlessGuarded) {
      if (line.includes("ArrayMesh.new") && ARRAY_MESH_NEW.test(line)) {
        found.push("constructs ArrayMesh.new()");
      }
      if (line.includes("add_surface_from_arrays") && ADD_SURFACE_ARRAYS.test(line)) {
        found.push("calls add_surface_from_arrays()");
      }
    }
  }
  return found;
}

const HEADLESS_COND_RE = /^(if|elif)\s+(.+):$/;
const HEADLESS_INLINE_RET_RE = /^if\s+(.+?)\s*:\s*return\b/;
const HEADLESS_RETURN_RE =
  /^return\s+DisplayServer\.get_name\(\s*\)\s*==\s*(?:"headless"|'headless')$/;
const DISPLAY_IS_HEADLESS_RE = /^DisplayServer\.get_name\(\s*\)\s*==\s*(?:"headless"|'headless')$/;
const DISPLAY_NOT_HEADLESS_RE = /^DisplayServer\.get_name\(\s*\)\s*!=\s*(?:"headless"|'headless')$/;
const CALL_NO_ARGS_RE = /^(?:(\w+)\.)?(\w+)\(\s*\)$/;

function normCond(s) {
  return s.replace(/\s+/g, " ").trim();
}

function splitTopLevelAnd(cond) {
  if (/\bor\b/.test(cond)) return null;
  const parts = [];
  let depth = 0;
  let from = 0;
  for (let i = 0; i <= cond.length; i++) {
    const ch = cond[i];
    if (ch === "(" || ch === "[" || ch === "{") depth++;
    else if (ch === ")" || ch === "]" || ch === "}") depth--;
    else if (i === cond.length || (depth === 0 && cond.startsWith(" and ", i))) {
      parts.push(normCond(cond.slice(from, i)));
      from = i + 5;
      i += 4;
    }
  }
  return parts;
}

function rawCodeLine(file, index) {
  return stripGdLineComment((file.rawLines ?? file.lines)[index]);
}

function siblingHeadlessGuards(file, fromLine, ind, cond, isHeadless) {
  const c = cond ? normCond(cond) : "";
  for (let k = fromLine - 1; k >= 0; k--) {
    const raw = rawCodeLine(file, k);
    const t = raw.trim();
    if (!t) continue;
    const kInd = indentOf(raw);
    if (kInd > ind) continue;
    if (kInd < ind) break;
    const h = HEADLESS_COND_RE.exec(t);
    if (!h) break;
    const prev = normCond(h[2]);
    if (isHeadless(prev, file)) return true;
    if (c) {
      const parts = splitTopLevelAnd(prev);
      if (
        parts?.length === 2 &&
        ((parts[0] === c && isHeadless(parts[1], file)) ||
          (parts[1] === c && isHeadless(parts[0], file)))
      )
        return true;
    }
    if (h[1] === "if") break;
  }
  return false;
}

function isHeadlessGuarded(file, whole, startLine, isHeadless, isNotHeadless) {
  if (!whole) return false;
  let curIndent = indentOf(rawCodeLine(file, startLine));
  for (let i = startLine - 1; i >= whole.first; i--) {
    const raw = rawCodeLine(file, i);
    const t = raw.trim();
    if (!t) continue;
    const ind = indentOf(raw);
    if (ind > curIndent) continue;
    if (ind === curIndent) {
      const inlineRet = HEADLESS_INLINE_RET_RE.exec(t);
      if (inlineRet && isHeadless(inlineRet[1], file)) return true;
      const head = HEADLESS_COND_RE.exec(t);
      if (head?.[1] === "if" && isHeadless(head[2], file)) {
        let bodyIndent = -1;
        for (let j = i + 1; j < startLine; j++) {
          const body = rawCodeLine(file, j);
          if (!body.trim()) continue;
          const bInd = indentOf(body);
          if (bInd <= ind) break;
          if (bodyIndent < 0) bodyIndent = bInd;
          if (bInd === bodyIndent && /^return\b/.test(body.trim())) return true;
        }
      }
      continue;
    }
    curIndent = ind;
    if (t === "else:") {
      if (siblingHeadlessGuards(file, i, ind, "", isHeadless)) return true;
      continue;
    }
    const h = HEADLESS_COND_RE.exec(t);
    if (!h) continue;
    const parts = splitTopLevelAnd(h[2]);
    if (parts?.some((p) => isNotHeadless(p, file))) return true;
    if (h[1] === "elif" && siblingHeadlessGuards(file, i, ind, h[2], isHeadless)) return true;
  }
  return false;
}

function isDeferredCallable(line, after) {
  let pos = after;
  while (line.startsWith(".bind(", pos)) pos = closing(line, pos + 5) + 1;
  return (
    line.startsWith(".call_deferred(", pos) || line.startsWith(".call_deferred_thread_group(", pos)
  );
}

function fastClosing(sig, open) {
  const close = sig.indexOf(")", open + 1);
  if (close >= 0) {
    const p = sig.indexOf("(", open + 1);
    if (p < 0 || p > close) {
      const b = sig.indexOf("[", open + 1);
      if (b < 0 || b > close) {
        const c = sig.indexOf("{", open + 1);
        if (c < 0 || c > close) return close;
      }
    }
  }
  return closing(sig, open);
}

function endsBlockLine(raw, depth) {
  let j = 0;
  const len = raw.length;
  while (j < len && raw.charCodeAt(j) === 9) j++;
  const indent = j;
  while (
    j < len &&
    (raw.charCodeAt(j) === 32 || raw.charCodeAt(j) === 9 || raw.charCodeAt(j) === 13)
  )
    j++;
  if (j === len || raw.charCodeAt(j) === 35) return false;
  const ch = raw.charCodeAt(j);
  const closer = j === indent && (ch === 41 || ch === 93 || ch === 125);
  return indent <= depth && !closer;
}

function readReturnsFromText(text, rawLine, lineEnd, indent) {
  let sig = maskLine(rawLine);
  const open = sig.indexOf("(");
  let endIdx = fastClosing(sig, open);
  if (endIdx < sig.length && sig.indexOf(":", endIdx + 1) >= 0) {
    if (sig.indexOf("->", endIdx + 1) < 0) return undefined;
    return RETURN_RE.exec(sig.slice(endIdx + 1))?.[1];
  }
  let after = endIdx < sig.length ? sig.slice(endIdx + 1) : "";
  let pos = lineEnd;
  while ((endIdx === sig.length || !after.includes(":")) && pos < text.length) {
    const nextStart = pos + 1;
    let nextEnd = text.indexOf("\n", nextStart);
    if (nextEnd < 0) nextEnd = text.length;
    const nextRaw = text.slice(nextStart, nextEnd);
    if (endsBlockLine(nextRaw, indent)) break;
    sig += ` ${maskLine(nextRaw)}`;
    endIdx = closing(sig, open);
    after = endIdx < sig.length ? sig.slice(endIdx + 1) : "";
    pos = nextEnd;
  }
  return RETURN_RE.exec(after)?.[1];
}

function readReturnsFromLines(rawLines, first, indent) {
  let sig = maskLine(rawLines[first]);
  const open = sig.indexOf("(");
  let endIdx = fastClosing(sig, open);
  if (endIdx < sig.length && sig.indexOf(":", endIdx + 1) >= 0) {
    if (sig.indexOf("->", endIdx + 1) < 0) return undefined;
    return RETURN_RE.exec(sig.slice(endIdx + 1))?.[1];
  }
  let after = endIdx < sig.length ? sig.slice(endIdx + 1) : "";
  for (
    let k = first + 1;
    (endIdx === sig.length || !after.includes(":")) && k < rawLines.length;
    k++
  ) {
    const nextRaw = rawLines[k];
    if (endsBlockLine(nextRaw, indent)) break;
    sig += ` ${maskLine(nextRaw)}`;
    endIdx = closing(sig, open);
    after = endIdx < sig.length ? sig.slice(endIdx + 1) : "";
  }
  return RETURN_RE.exec(after)?.[1];
}

function scanWithBlocks(file) {
  const rawLines = file.text.split("\n");
  const classes = [];
  let funcDepth = -1;
  for (let i = 0; i < rawLines.length; i++) {
    const raw = rawLines[i];
    if (!raw) continue;
    let j = 0;
    const len = raw.length;
    while (j < len && raw.charCodeAt(j) === 9) j++;
    const indent = j;
    while (
      j < len &&
      (raw.charCodeAt(j) === 32 || raw.charCodeAt(j) === 9 || raw.charCodeAt(j) === 13)
    )
      j++;
    if (j === len || raw.charCodeAt(j) === 35) continue;
    const ch = raw.charCodeAt(j);
    const closer = j === indent && (ch === 41 || ch === 93 || ch === 125);
    if (!closer) {
      if (funcDepth >= 0) {
        if (indent > funcDepth) continue;
        funcDepth = -1;
      }
      while (classes.length && classes[classes.length - 1].depth >= indent) classes.pop();
    } else if (funcDepth >= 0) {
      continue;
    }
    if (j !== indent) continue;
    if (ch === 99 && raw.startsWith("class", indent)) {
      const inner = /^class\s+(\w+)/.exec(raw.slice(indent));
      if (inner) classes.push({ name: inner[1], depth: indent });
      continue;
    }
    if (
      (ch === 102 && raw.startsWith("func", indent)) ||
      (ch === 115 && raw.startsWith("static", indent))
    ) {
      const head = FUNC_HEAD_RE.exec(raw.slice(indent));
      if (!head) continue;
      const owner = classes.length ? classes[classes.length - 1].name : "";
      const returns = readReturnsFromLines(rawLines, i, indent);
      file.functions.push({
        file,
        owner,
        name: head[1],
        first: -1,
        last: -1,
        returns,
      });
      funcDepth = indent;
    }
  }
}

export function scanFile(rel, text) {
  const hasClassWord = text.includes("class");
  const file = {
    rel,
    text,
    rawLines: null,
    lines: null,
    functions: [],
    byName: null,
    owners: null,
    preloadRels: null,
    consts: null,
    types: null,
    shared: null,
    className: hasClassWord ? CLASS_NAME_RE.exec(text)?.[1] : undefined,
  };
  if (hasClassWord && CLASS_LINE_RE.test(text)) {
    scanWithBlocks(file);
    return file;
  }
  let pos = text.indexOf("func");
  while (pos >= 0) {
    const chAfter = text.charCodeAt(pos + 4);
    if (chAfter === 32 || chAfter === 9) {
      const lineStart = pos === 0 ? 0 : text.lastIndexOf("\n", pos - 1) + 1;
      const first = text.charCodeAt(lineStart);
      if (pos === lineStart || (first === 115 && text.startsWith("static", lineStart))) {
        let lineEnd = text.indexOf("\n", pos);
        if (lineEnd < 0) lineEnd = text.length;
        const rawLine = text.slice(lineStart, lineEnd);
        const head = FUNC_HEAD_RE.exec(rawLine);
        if (head) {
          const returns = readReturnsFromText(text, rawLine, lineEnd, 0);
          file.functions.push({
            file,
            owner: "",
            name: head[1],
            first: -1,
            last: -1,
            returns,
          });
        }
        pos = text.indexOf("func", lineEnd);
        continue;
      }
      if (first === 9) {
        let lineEnd = text.indexOf("\n", pos);
        if (lineEnd < 0) lineEnd = text.length;
        if (INDENTED_FUNC_RE.test(text.slice(lineStart, lineEnd))) {
          file.functions.length = 0;
          scanWithBlocks(file);
          return file;
        }
      }
    }
    pos = text.indexOf("func", pos + 4);
  }
  return file;
}

function preloadRelsOf(file) {
  if (file.preloadRels) return file.preloadRels;
  const { text } = file;
  let at = text.indexOf('preload("');
  if (at < 0) return (file.preloadRels = EMPTY_SET);
  const rels = new Set();
  while (at >= 0) {
    const start = at + 9;
    const end = text.indexOf('"', start);
    if (end > start && text.endsWith(".gd", end))
      rels.add(text.slice(start, end).replace("res://", ""));
    at = text.indexOf('preload("', end < 0 ? text.length : end + 1);
  }
  return (file.preloadRels = rels);
}

function parseFile(file) {
  if (file.lines) return file;
  const { text } = file;
  const rawLines = text.split("\n");
  file.rawLines = rawLines;
  file.lines = new Array(rawLines.length);
  file.consts = new Map();
  let at = text.indexOf('preload("');
  while (at >= 0) {
    const lineStart = at === 0 ? 0 : text.lastIndexOf("\n", at - 1) + 1;
    let lineEnd = text.indexOf("\n", at);
    if (lineEnd < 0) lineEnd = text.length;
    const m = PRELOAD_LINE_RE.exec(text.slice(lineStart, lineEnd));
    if (m) file.consts.set(m[1], m[2].replace("res://", ""));
    at = text.indexOf('preload("', lineEnd);
  }
  file.shared = text.includes("Mutex.new()")
    ? new Set([...text.matchAll(SHARED_RE)].map((m) => m[1]))
    : EMPTY_SET;
  file.types = new Map();
  const classes = [];
  let fnIndex = 0;
  for (let i = 0; i < rawLines.length; i++) {
    const raw = rawLines[i];
    if (!raw) continue;
    const indent = indentOf(raw);
    const ch = raw.charCodeAt(indent);
    if (ch === 99 && raw.startsWith("class", indent)) {
      const inner = /^class\s+(\w+)/.exec(raw.slice(indent));
      if (inner) classes.push({ name: inner[1], end: blockEnd(rawLines, i) });
    }
    let isFunc = false;
    if (
      (ch === 102 && raw.startsWith("func", indent)) ||
      (ch === 115 && raw.startsWith("static", indent))
    ) {
      isFunc = FUNC_HEAD_RE.test(raw.slice(indent));
    }
    if (!isFunc) {
      if (
        ch !== 35 &&
        indent <= (classes.some((c) => i <= c.end) ? 1 : 0) &&
        (raw.includes("var") || raw.includes("const") || raw.includes("for"))
      )
        declared(lineAt(file, i), file.types);
      continue;
    }
    const end = blockEnd(rawLines, i);
    const fn = file.functions[fnIndex++];
    fn.first = i;
    fn.last = end;
    i = end;
  }
  return file;
}

export function readFile(rel, text) {
  const file = parseFile(scanFile(rel, text));
  for (let i = 0; i < file.rawLines.length; i++) lineAt(file, i);
  return file;
}

function typesIn(fn, project) {
  if (fn.types) return fn.types;
  const file = parseFile(fn.file);
  const locals = new Map();
  const fileTypes = file.types;
  const scope = {
    get: (k) => (locals.has(k) ? locals.get(k) : fileTypes.get(k)),
    has: (k) => locals.has(k) || fileTypes.has(k),
    set: (k, v) => locals.set(k, v),
    elsewhere: (name) => project.typesOf(name, file),
    returns: project.returns,
  };
  const { first, last } = fn.whole ?? fn;
  for (let i = first; i <= last; i++) {
    const line = lineAt(file, i);
    if (line.includes("func")) {
      for (const m of line.matchAll(/\bfunc\b[^(]*\(/g)) {
        const open = m.index + m[0].length - 1;
        let head = line;
        const limit = Math.min(last, i + 5);
        for (let j = i + 1; j <= limit; j++) head += ` ${lineAt(file, j)}`;
        for (const part of head.slice(open + 1, closing(head, open)).split(",")) {
          const p = /^\s*(\w+)\s*(?::\s*(\w+(?:\[\w+\])?))?/.exec(part);
          if (p) locals.set(p[1], p[2] ?? "");
        }
      }
    }
    declared(line, scope);
  }
  return (fn.types = scope);
}

export function threadForms(files) {
  const byRel = new Map(files.map((file) => [file.rel, file]));
  const byClass = new Map(files.filter((f) => f.className).map((file) => [file.className, file]));
  const byName = new Map();
  for (const file of files)
    for (const fn of file.functions) {
      if (byName.has(fn.name)) byName.get(fn.name).push(fn);
      else byName.set(fn.name, [fn]);
    }

  const scriptOf = (name, file) =>
    name ? (byRel.get(parseFile(file).consts.get(name)) ?? byClass.get(name)) : undefined;
  const returnTypes = new Map();
  const project = {
    typesOf: (name, file) => {
      const script = scriptOf(name, file);
      return script ? parseFile(script).types : undefined;
    },
    returns: (name) => {
      if (returnTypes.has(name)) return returnTypes.get(name);
      const fns = byName.get(name);
      let kind = "";
      if (fns?.length) {
        kind = fns[0].returns ?? "";
        for (let i = 1; i < fns.length; i++) {
          if ((fns[i].returns ?? "") !== kind) {
            kind = "";
            break;
          }
        }
      }
      returnTypes.set(name, kind);
      return kind;
    },
  };
  const byNameOf = (file) => {
    let map = file.byName;
    if (!map) {
      map = new Map();
      for (const fn of file.functions) {
        const list = map.get(fn.name);
        if (list) list.push(fn);
        else map.set(fn.name, [fn]);
      }
      file.byName = map;
    }
    return map;
  };
  const inFile = (file, name, owner = "") => {
    const all = byNameOf(file).get(name);
    if (!all) return EMPTY;
    if (all.length === 1) return all;
    const own = all.filter((fn) => fn.owner === owner);
    return own.length ? own : all;
  };
  const fileOwners = (file) => {
    if (file.owners) return file.owners;
    let owners = null;
    for (const fn of file.functions) {
      if (fn.owner) {
        if (!owners) owners = new Set();
        owners.add(fn.owner);
      }
    }
    return (file.owners = owners ?? EMPTY_SET);
  };

  const headlessWrappers = new Map();
  for (const file of files) {
    if (!file.text.includes("DisplayServer.get_name")) continue;
    parseFile(file);
    for (const fn of file.functions) {
      const body = [];
      for (let i = fn.first + 1; i <= fn.last; i++) {
        const t = rawCodeLine(file, i).trim();
        if (t) body.push(t);
      }
      if (body.length === 1 && HEADLESS_RETURN_RE.test(body[0])) {
        let names = headlessWrappers.get(file);
        if (!names) headlessWrappers.set(file, (names = new Set()));
        names.add(fn.name);
      }
    }
  }
  const isHeadlessExpr = (expr, file) => {
    const s = normCond(expr);
    if (DISPLAY_IS_HEADLESS_RE.test(s)) return true;
    const m = CALL_NO_ARGS_RE.exec(s);
    if (!m) return false;
    const target = m[1] ? scriptOf(m[1], file) : file;
    return Boolean(target && headlessWrappers.get(target)?.has(m[2]));
  };
  const isNotHeadlessExpr = (expr, file) => {
    const s = normCond(expr);
    if (DISPLAY_NOT_HEADLESS_RE.test(s)) return true;
    return s.startsWith("not ") && isHeadlessExpr(s.slice(4), file);
  };

  const typeOfVar = (file, name, whole) =>
    (whole ? typesIn(whole, project).get(name) : parseFile(file).types.get(name)) ?? "";
  const ownerOf = (file, name, whole) => {
    const owners = fileOwners(file);
    if (owners.has(name)) return name;
    const type = typeOfVar(file, name, whole);
    return type && owners.has(type) ? type : "";
  };

  function analyzeCalls(fn) {
    if (fn.calls) return;
    const l58Out = new Set();
    const mtOut = new Set();
    const file = parseFile(fn.file);
    const types = typesIn(fn, project);
    const fileByName = byNameOf(file);
    const hasShared = file.shared.size > 0;
    let alone = "";
    for (let i = fn.first; i <= fn.last; i++) {
      const text = i === fn.first ? lineAt(file, i).slice(fn.from ?? 0) : lineAt(file, i);
      const line = fn.only ? withoutBound(text) : text;
      if (hasShared) {
        const gate = /^\t*(\w+)\.(lock|unlock)\(\)/.exec(line);
        if (gate?.[2] === "lock" && file.shared.has(gate[1])) alone = gate[1];
        else if (gate?.[1] === alone) alone = "";
      }
      if (fn.only && !fn.only.test(line)) continue;
      if (!line.trim()) continue;
      const hasBind = line.includes(".bind(");
      const hasNewCall = line.includes(".new().");
      const hasDeferred = line.includes(".call_deferred");
      CALL_TOKEN_RE.lastIndex = 0;
      for (let m = CALL_TOKEN_RE.exec(line); m; m = CALL_TOKEN_RE.exec(line)) {
        const owner = m[1];
        const chained = m[2];
        const name = m[3];
        const after = m.index + m[0].length;
        const deferred = hasDeferred && isDeferredCallable(line, after);
        const called = line.charCodeAt(after) === 40;
        const bound = hasBind && line.startsWith(".bind(", after);
        const madeScript =
          chained && hasNewCall
            ? scriptOf(/\b(\w+)\.new\(\)\.$/.exec(line.slice(0, after - name.length))?.[1], file)
            : undefined;
        let l58Targets = EMPTY;
        let mtTargets = EMPTY;
        if (madeScript) {
          l58Targets = mtTargets = inFile(madeScript, name);
        } else if (!owner && !chained && line.charCodeAt(m.index - 1) === 46) {
          if (called && !TOO_COMMON.has(name)) {
            const named = byName.get(name) ?? EMPTY;
            const here = named.filter((f) => f.file === file);
            l58Targets = here.length ? here : named.length <= 2 ? named : EMPTY;
          }
        } else if (!owner && !chained) {
          const all = fileByName.get(name);
          if (all && !types.has(name) && !/\bfunc\s+$/.test(line.slice(0, m.index))) {
            if (all.length === 1) l58Targets = mtTargets = all;
            else {
              const own = all.filter((f) => f.owner === fn.owner);
              l58Targets = mtTargets = own.length ? own : all;
            }
          }
        } else if (owner === "self") {
          l58Targets = mtTargets = inFile(file, name, fn.owner);
        } else if (owner) {
          const script = scriptOf(owner, file);
          if (script) {
            l58Targets = mtTargets = inFile(script, name === "new" ? "_init" : name);
          } else if (fileOwners(file).has(owner)) {
            l58Targets = mtTargets = file.functions.filter(
              (f) => f.owner === owner && f.name === (name === "new" ? "_init" : name),
            );
          } else if (bound) {
            l58Targets = inFile(file, name);
            const ownerType = types.get(owner);
            const typed = ownerType && scriptOf(ownerType, file);
            mtTargets = typed
              ? inFile(typed, name)
              : ownerType && fileOwners(file).has(ownerType)
                ? inFile(file, name, ownerType)
                : l58Targets;
          } else if (called) {
            const ownerType = types.get(owner);
            const typed = ownerType && scriptOf(ownerType, file);
            if (typed) {
              l58Targets = mtTargets = inFile(typed, name);
            } else {
              if (ownerType && fileOwners(file).has(ownerType))
                mtTargets = inFile(file, name, ownerType);
              if (!TOO_COMMON.has(name) && (byName.get(name)?.length ?? 9) <= 2)
                l58Targets = byName.get(name);
            }
          }
        } else if (bound) {
          l58Targets = mtTargets = inFile(file, name);
        } else if (called) {
          if (!TOO_COMMON.has(name) && (byName.get(name)?.length ?? 9) <= 2)
            l58Targets = byName.get(name);
        }
        if (!alone) {
          for (const target of l58Targets) if (target !== fn) l58Out.add(target);
        }
        if (!deferred) {
          for (const target of mtTargets) if (target !== fn) mtOut.add(target);
        }
      }
    }
    fn.calls = [...l58Out];
    fn.mtCalls = [...mtOut];
  }

  function calls(fn, mt = false) {
    analyzeCalls(fn);
    return mt ? fn.mtCalls : fn.calls;
  }

  const lambda = (file, whole, line, from) => {
    const text = lineAt(file, line).slice(from);
    const oneLine = !/:\s*$/.test(text);
    return {
      file,
      owner: whole?.owner ?? "",
      name: "",
      whole,
      first: line,
      last: oneLine ? line : blockEnd(file.rawLines ?? file.lines, line),
      from,
    };
  };

  function rootsOf(file, line, at) {
    const whole = functionAt(file, line);
    const argument = lineAt(file, line).slice(at);
    if (/^func\b/.test(argument)) return [lambda(file, whole, line, at)];
    if (argument.startsWith("Callable(")) {
      const rawArg = rawCodeLine(file, line).slice(at);
      const callable = /^Callable\(\s*(self|\w+)\s*,\s*(?:"(\w+)"|'(\w+)')\s*\)/.exec(rawArg);
      if (callable) {
        const [, recv, dName, sName] = callable;
        const targetName = dName || sName;
        if (recv === "self") return inFile(file, targetName, whole?.owner);
        const recvType = typeOfVar(file, recv, whole);
        const targetScript = scriptOf(recv, file) ?? scriptOf(recvType, file);
        if (targetScript) return inFile(targetScript, targetName);
        const recvOwner = ownerOf(file, recv, whole);
        return recvOwner ? inFile(file, targetName, recvOwner) : [];
      }
    }
    const name = /^(\w+)(?:\.(\w+))?/.exec(argument);
    if (!name) return [];
    const [, first, second] = name;
    const firstType = second && second !== "bind" ? typeOfVar(file, first, whole) : "";
    const script =
      second && second !== "bind" ? (scriptOf(first, file) ?? scriptOf(firstType, file)) : null;
    const memberOwner = !script && second && second !== "bind" ? ownerOf(file, first, whole) : "";
    const direct = script
      ? inFile(script, second)
      : memberOwner
        ? inFile(file, second, memberOwner)
        : second && second !== "bind"
          ? (byName.get(second) ?? EMPTY).filter((fn) => fn.file === file)
          : inFile(file, first, whole?.owner);
    if (direct.length) {
      const handsOver = direct.some((fn) => {
        const target = parseFile(fn.file);
        const rawLines = target.rawLines ?? target.lines;
        for (let i = fn.first; i <= fn.last; i++)
          if (rawLines[i].includes("].call(") && /\]\.call\(/.test(lineAt(target, i))) return true;
        return false;
      });
      if (!handsOver) return direct;
      const list = /^\w+\.bind\((\w+)/.exec(argument)?.[1];
      const listed = {
        file,
        owner: whole.owner,
        name: "",
        whole,
        first: whole.first,
        last: whole.last,
      };
      return [...direct, { ...listed, only: new RegExp(`\\b${list}\\b`) }];
    }
    for (let i = line; i >= (whole?.first ?? 0); i--) {
      const given = new RegExp(`\\bvar\\s+${first}\\b[^=]*=\\s*`).exec(lineAt(file, i));
      if (!given) continue;
      const from = given.index + given[0].length;
      const value = lineAt(file, i).slice(from);
      return /^func\b/.test(value)
        ? [lambda(file, whole, i, from)]
        : inFile(file, /^\w+/.exec(value)?.[0], whole?.owner);
    }
    return [];
  }

  const functionAt = (file, line) =>
    parseFile(file).functions.find((fn) => fn.first <= line && line <= fn.last);
  const sites = [];
  for (const file of files) {
    if (!file.text.includes("Thread")) continue;
    if (!file.text.includes("_task(") && !file.text.includes(".start(")) continue;
    parseFile(file);
    const rawLines = file.rawLines ?? file.lines;
    for (let line = 0; line < rawLines.length; line++) {
      const raw = rawLines[line];
      if (!raw.includes("_task(") && !raw.includes(".start(")) continue;
      const text = lineAt(file, line);
      if (!text.includes("_task(") && !text.includes(".start(")) continue;
      for (const m of text.matchAll(START)) {
        if (!m[1] || file.types.get(m[1]) === "Thread")
          sites.push({ file, line, at: m.index + m[0].length });
      }
    }
  }
  const handed = new Map();
  const callers = callersOf(
    new Set(sites.map(({ file, line }) => functionAt(file, line)?.name).filter(Boolean)),
  );

  function callersOf(names) {
    const found = new Map([...names].map((name) => [name, new Map()]));
    if (!names.size) return found;
    const suffixes = new Uint8Array(128 * 128);
    let minLen = Infinity;
    let maxLen = 0;
    for (const name of names) {
      const n = name.length;
      if (n < minLen) minLen = n;
      if (n > maxLen) maxLen = n;
      const c1 = name.charCodeAt(n - 1);
      const c2 = n >= 2 ? name.charCodeAt(n - 2) : 0;
      if (c1 < 128 && c2 < 128) suffixes[(c2 << 7) | c1] = 1;
    }
    const twoChar = minLen >= 2;
    for (const file of files) {
      const { text } = file;
      let pos = text.indexOf("(");
      while (pos >= 0) {
        if (pos >= minLen) {
          const c1 = text.charCodeAt(pos - 1);
          const c2 = twoChar ? text.charCodeAt(pos - 2) : 0;
          if (c1 < 128 && c2 < 128 && (!twoChar || suffixes[(c2 << 7) | c1])) {
            let start = pos - 1;
            while (start > 0) {
              const ch = text.charCodeAt(start - 1);
              if (ch < 128 && IS_WORD[ch]) start--;
              else break;
            }
            const len = pos - start;
            if (len >= minLen && len <= maxLen) {
              const bucket = found.get(text.slice(start, pos));
              if (bucket) {
                const nl = text.indexOf("\n", pos);
                const argSlice = nl < 0 ? text.slice(pos) : text.slice(pos, nl);
                if (argSlice.includes(".") && HANDED_ARG_RE.test(argSlice)) {
                  const lineStart = start === 0 ? 0 : text.lastIndexOf("\n", start - 1) + 1;
                  const rawLine = nl < 0 ? text.slice(lineStart) : text.slice(lineStart, nl);
                  let lines = bucket.get(file);
                  if (!lines) {
                    lines = new Map();
                    bucket.set(file, lines);
                  }
                  lines.set(lineStart, rawLine);
                }
              }
            }
          }
        }
        pos = text.indexOf("(", pos + 1);
      }
    }
    return found;
  }

  function handedTo(file, line) {
    const whole = functionAt(file, line);
    if (!whole) return [];
    if (!handed.has(whole)) handed.set(whole, functionsHandedTo(file, whole));
    return handed.get(whole);
  }

  function functionsHandedTo(file, whole) {
    const rare = !TOO_COMMON.has(whole.name) && byName.get(whole.name).length <= 2;
    const call = new RegExp(`(?:\\b(\\w+)\\.)?\\b${whole.name}\\(`, "g");
    const needle = `${whole.name}(`;
    const given = [];
    for (const [other, rawLines] of callers.get(whole.name)) {
      if (
        !rare &&
        !preloadRelsOf(other).has(file.rel) &&
        !(file.className && other.text.includes(file.className))
      )
        continue;
      parseFile(other);
      for (const rawLine of rawLines.values()) {
        const text = maskLine(rawLine);
        if (!text.includes(needle)) continue;
        for (const m of text.matchAll(call)) {
          if (!rare && scriptOf(other.types.get(m[1]), other) !== file) continue;
          const open = m.index + m[0].length - 1;
          for (const part of text.slice(open, closing(text, open) + 1).matchAll(HANDED_PART_RE)) {
            const script = scriptOf(part[1], other);
            if (script) given.push(...inFile(script, part[2]));
          }
        }
      }
    }
    return given;
  }

  const starts = [];
  const reached = new Map();
  const mtReached = new Map();
  for (const { file, line, at } of sites) {
    const start = {
      rel: file.rel,
      line: line + 1,
      roots: rootsOf(file, line, at),
      headlessGuarded: isHeadlessGuarded(
        file,
        functionAt(file, line),
        line,
        isHeadlessExpr,
        isNotHeadlessExpr,
      ),
    };
    if (start.roots.some((fn) => WHILE_MAIN_WAITS.has(`${file.rel}:${fn.name}`))) continue;
    starts.push(start);
    const initial = [...start.roots, ...handedTo(file, line)];
    const queue = [...initial];
    const seen = new Set(queue);
    while (queue.length) {
      const fn = queue.pop();
      if (!reached.has(fn)) reached.set(fn, start);
      for (const next of calls(fn, false))
        if (!seen.has(next)) {
          seen.add(next);
          queue.push(next);
        }
    }
    const mtQueue = [];
    const enqueueMt = (fn, nextStart, nextGuarded) => {
      const prev = mtReached.get(fn);
      if (!prev) {
        mtReached.set(fn, { start: nextStart, headlessGuarded: nextGuarded });
        mtQueue.push(fn);
      } else if (prev.headlessGuarded && !nextGuarded) {
        mtReached.set(fn, { start: nextStart, headlessGuarded: false });
        mtQueue.push(fn);
      }
    };
    for (const rootFn of initial) enqueueMt(rootFn, start, start.headlessGuarded);
    while (mtQueue.length) {
      const fn = mtQueue.pop();
      const info = mtReached.get(fn);
      for (const next of calls(fn, true)) enqueueMt(next, info.start, info.headlessGuarded);
    }
  }

  const places = new Map();
  for (const [fn, start] of reached) {
    if (fn.only) continue;
    const file = parseFile(fn.file);
    const types = typesIn(fn, project);
    for (let i = fn.first; i <= fn.last; i++) {
      const line = i === fn.first ? lineAt(file, i).slice(fn.from ?? 0) : lineAt(file, i);
      const key = `${file.rel}:${i + 1}`;
      const forms = unsafeForms(line, types);
      if (forms.length && !places.has(key))
        places.set(key, { rel: file.rel, line: i + 1, forms, start });
    }
  }

  const mainThreadPlaces = new Map();
  for (const [fn, info] of mtReached) {
    if (fn.only) continue;
    const file = parseFile(fn.file);
    if (!(file.hasMainThread ??= MAIN_THREAD_FILE_HINT.test(file.text))) continue;
    const hasSurfaceTool = file.text.includes("SurfaceTool");
    for (let i = fn.first; i <= fn.last; i++) {
      const line = i === fn.first ? lineAt(file, i).slice(fn.from ?? 0) : lineAt(file, i);
      const apis = mainThreadApis(line, {
        headlessGuarded: info.headlessGuarded,
        hasSurfaceTool,
      });
      if (apis.length) {
        const key = `${file.rel}:${i + 1}`;
        if (!mainThreadPlaces.has(key))
          mainThreadPlaces.set(key, { rel: file.rel, line: i + 1, apis, start: info.start });
      }
    }
  }

  return {
    starts,
    places: [...places.values()].sort((a, b) => a.rel.localeCompare(b.rel) || a.line - b.line),
    mainThreadPlaces: [...mainThreadPlaces.values()].sort(
      (a, b) => a.rel.localeCompare(b.rel) || a.line - b.line,
    ),
  };
}

const CURE = {
  "compares with null":
    "write is_instance_valid(x) for an object, typeof(x) == TYPE_NIL for a value",
  "negates an object": "write not is_instance_valid(x)",
  "divides whole numbers": "write floori(float(a) / b), or >> for a power of two",
  "takes a whole-number remainder": "write posmod(a, b), or & for a power of two",
  "computes with a raw Dictionary field":
    "give the field a type first: float(row[...]), String(row[...])",
  "looks something up with a raw Dictionary field":
    "write (row[...] as Array).has(x), or String(row[...]) in LIST",
  "matches on a raw Dictionary field": "match on String(row[...])",
};

export function lintThreadForms(rels, read) {
  const files = rels
    .filter((rel) => rel.startsWith("src/") && rel.endsWith(".gd"))
    .map((rel) => scanFile(rel, read(rel)));
  const { starts, places, mainThreadPlaces } = threadForms(files);
  return [
    ...starts
      .filter((start) => !start.roots.length)
      .map(({ rel, line }) => ({
        rule: "L58",
        rel,
        line,
        message:
          "starts a thread on something this check cannot follow; name the function or write the lambda here",
      })),
    ...places.flatMap(({ rel, line, forms, start }) =>
      [...new Set(forms)].map((form) => ({
        rule: "L58",
        rel,
        line,
        message: `${form} on a thread (started at ${start.rel}:${start.line}); two threads in the first run of it crash the game: ${CURE[form]}`,
      })),
    ),
    ...mainThreadPlaces.flatMap(({ rel, line, apis, start }) =>
      [...new Set(apis)].map((api) => ({
        rule: "L68",
        rel,
        line,
        message: `main-thread-only API (${api}) reached from worker thread (started at ${start.rel}:${start.line}); build CPU arrays on the worker and upload on the main thread`,
        unconditional: true,
      })),
    ),
  ];
}

if (isMain(import.meta.url)) {
  const { values } = parseCliArgs(process.argv.slice(2), { flags: ["help"] });
  const sketch = path.join(REPO_ROOT, "sketches", "core-loop");
  if (values.help) console.log(HELP);
  else if (existsSync(sketch))
    for (const item of lintThreadForms(sketchSources(sketch), (rel) =>
      readFileSync(path.join(sketch, rel), "utf8"),
    ))
      console.log(`${item.rel}:${item.line} ${item.message}`);
}
