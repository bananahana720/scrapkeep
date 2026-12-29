import { isMatchInCommentOrString } from "./symbol-integrity-check.mjs";

const ENGINE_META_EXACT = new Set(["_import_path", "_editor_description_"]);
const ENGINE_META_PREFIX = /^_edit(?:or)?_/;
const LITERAL_KEY_RE = /^(?:&?["']([^"']+)["']|StringName\s*\(\s*&?["']([^"']+)["']\s*\))$/;
const IDENT_KEY_RE = /^([A-Za-z_]\w*)$/;
const QUALIFIED_KEY_RE = /^([A-Za-z_]\w*)\.([A-Za-z_]\w*)$/;
const RESOURCE_META_RE = /^metadata\/([^\s=]+)\s*=/gm;

function lineNumberAt(text, idx) {
  let line = 1;
  for (let i = text.indexOf("\n"); i >= 0 && i < idx; i = text.indexOf("\n", i + 1)) line++;
  return line;
}

function makeLazySymbols(files) {
  const byRel = new Map(files.map((f) => [f.rel, f.text]));
  let classToRel = null;
  const constsByRel = new Map();
  const preloadsByRel = new Map();

  const getConsts = (rel) => {
    if (constsByRel.has(rel)) return constsByRel.get(rel);
    const text = byRel.get(rel) ?? "";
    const map = new Map();
    if (text.includes("const ")) {
      for (const m of text.matchAll(
        /^\s*const\s+([A-Za-z_]\w*)\s*(?::\s*(?:String|StringName))?\s*:?=\s*&?["']([^"'\n]+)["']/gm,
      )) {
        map.set(m[1], m[2]);
      }
    }
    constsByRel.set(rel, map);
    return map;
  };

  const getPreloads = (rel) => {
    if (preloadsByRel.has(rel)) return preloadsByRel.get(rel);
    const text = byRel.get(rel) ?? "";
    const map = new Map();
    if (text.includes("preload(")) {
      for (const m of text.matchAll(
        /^\s*(?:static\s+)?(?:const|var)\s+([A-Za-z_]\w*)\b[^\n]*?preload\(\s*"res:\/\/([^"]+\.gd)"\s*\)/gm,
      )) {
        map.set(m[1], m[2]);
      }
    }
    preloadsByRel.set(rel, map);
    return map;
  };

  const getClassRel = (name) => {
    if (!classToRel) {
      classToRel = new Map();
      for (const [rel, text] of byRel) {
        if (!text.includes("class_name ")) continue;
        const cls = /^class_name\s+(\w+)/m.exec(text);
        if (cls) classToRel.set(cls[1], rel);
      }
    }
    return classToRel.get(name) ?? null;
  };

  return { getConsts, getPreloads, getClassRel };
}

function resolveMetaKey(expr, rel, symbols) {
  const trimmed = expr.trim();
  const lit = LITERAL_KEY_RE.exec(trimmed);
  if (lit) return lit[1] ?? lit[2];
  const ident = IDENT_KEY_RE.exec(trimmed);
  if (ident) {
    return symbols.getConsts(rel).get(ident[1]) ?? null;
  }
  const qual = QUALIFIED_KEY_RE.exec(trimmed);
  if (qual) {
    const [, owner, member] = qual;
    const targetRel =
      symbols.getPreloads(rel).get(owner) ??
      (/^[A-Z]/.test(owner) ? symbols.getClassRel(owner) : null);
    if (targetRel) {
      return symbols.getConsts(targetRel).get(member) ?? null;
    }
  }
  return null;
}

function isEngineMeta(key) {
  return ENGINE_META_EXACT.has(key) || ENGINE_META_PREFIX.test(key);
}

export function extractResourceMetaKeys(resourceTexts) {
  const keys = new Set();
  for (const resText of resourceTexts) {
    if (!resText.includes("metadata/")) continue;
    for (const m of resText.matchAll(RESOURCE_META_RE)) {
      keys.add(m[1]);
    }
  }
  return [...keys];
}

const META_ARG_RE =
  /^(?:\s*(?:#[^\n]*\n))*\s*(StringName\s*\(\s*&?["'][^"']+["']\s*\)|&?["'][^"'\n]+["']|[^,)\n#]+)/;

export function collectMetaSymmetryState({ srcFiles = [], toolFiles = [] }) {
  const allGd = [...srcFiles, ...toolFiles];
  let symbols = null;
  const getSymbols = () => (symbols ??= makeLazySymbols(allGd));
  const written = new Set();
  const candidateReads = [];

  for (const file of allGd) {
    const text = file.text;
    let pos = text.indexOf("_meta");
    if (pos < 0) continue;
    const isSrc = file.rel.startsWith("src/");
    while (pos >= 0) {
      let open = pos + 5;
      while (open < text.length && (text.charCodeAt(open) === 32 || text.charCodeAt(open) === 9)) {
        open++;
      }
      if (pos >= 3 && open < text.length && text.charCodeAt(open) === 40) {
        const c0 = text.charCodeAt(pos - 3);
        const c1 = text.charCodeAt(pos - 2);
        const c2 = text.charCodeAt(pos - 1);
        let method = "";
        if (c0 === 115 && c1 === 101 && c2 === 116) method = "set_meta";
        else if (c0 === 103 && c1 === 101 && c2 === 116) method = "get_meta";
        else if (c0 === 104 && c1 === 97 && c2 === 115) method = "has_meta";
        if (method) {
          const callStart = pos - 3;
          const prevCh = callStart > 0 ? text.charCodeAt(callStart - 1) : 0;
          const isWordPrev =
            (prevCh >= 65 && prevCh <= 90) ||
            (prevCh >= 97 && prevCh <= 122) ||
            (prevCh >= 48 && prevCh <= 57) ||
            prevCh === 95;
          if (!isWordPrev && !isMatchInCommentOrString(text, callStart)) {
            const argSlice = text.slice(open + 1, Math.min(text.length, open + 257));
            const am = META_ARG_RE.exec(argSlice);
            if (am) {
              const expr = am[1].trim();
              const lit = LITERAL_KEY_RE.exec(expr);
              const key = lit ? (lit[1] ?? lit[2]) : resolveMetaKey(expr, file.rel, getSymbols());
              if (key) {
                if (method === "set_meta") {
                  written.add(key);
                } else if (isSrc && !isEngineMeta(key)) {
                  candidateReads.push({ path: file.path, index: callStart, text, method, key });
                }
              }
            }
          }
        }
      }
      pos = text.indexOf("_meta", pos + 5);
    }
  }

  const unwrittenReads = [];
  for (const item of candidateReads) {
    if (written.has(item.key)) continue;
    unwrittenReads.push({
      path: item.path,
      line: lineNumberAt(item.text, item.index),
      method: item.method,
      key: item.key,
    });
  }
  return { unwrittenReads };
}

export function resolveMetaSymmetry(state, resourceMetaKeys = []) {
  const resSet = new Set(resourceMetaKeys);
  const findings = [];
  for (const item of state.unwrittenReads) {
    if (resSet.has(item.key)) continue;
    findings.push({
      rule: "L66",
      path: item.path,
      line: item.line,
      message: `meta key "${item.key}" is read via ${item.method}() in src/ but never written by set_meta() in src/, tools/, or .tscn/.tres`,
    });
  }
  return findings;
}

export function lintMetaSymmetry({ srcFiles = [], toolFiles = [], resourceTexts = [] }) {
  const state = collectMetaSymmetryState({ srcFiles, toolFiles });
  const resourceKeys = extractResourceMetaKeys(resourceTexts);
  return resolveMetaSymmetry(state, resourceKeys);
}
