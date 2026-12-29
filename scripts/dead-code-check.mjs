const VIRTUALS = new Set([
  "_init",
  "_ready",
  "_enter_tree",
  "_exit_tree",
  "_process",
  "_physics_process",
  "_input",
  "_unhandled_input",
  "_unhandled_key_input",
  "_shortcut_input",
  "_gui_input",
  "_draw",
  "_notification",
  "_to_string",
  "_get",
  "_set",
  "_get_property_list",
  "_property_can_revert",
  "_property_get_revert",
  "_validate_property",
  "_integrate_forces",
  "_has_point",
  "_get_minimum_size",
  "_make_custom_tooltip",
  "_get_drag_data",
  "_can_drop_data",
  "_drop_data",
  "_reset",
  "reset_for_tests",
  "setup_for_tests",
]);

const IS_ID_START = new Uint8Array(128);
const IS_ID_CONT = new Uint8Array(128);
const CHAR_CLASS = new Uint8Array(128);
for (let c = 65; c <= 90; c++) {
  IS_ID_START[c] = 1;
  IS_ID_CONT[c] = 1;
  CHAR_CLASS[c] = 1;
}
for (let c = 97; c <= 122; c++) {
  IS_ID_START[c] = 1;
  IS_ID_CONT[c] = 1;
  CHAR_CLASS[c] = 1;
}
IS_ID_START[95] = 1;
IS_ID_CONT[95] = 1;
CHAR_CLASS[95] = 1;
for (let c = 48; c <= 57; c++) {
  IS_ID_CONT[c] = 1;
}
CHAR_CLASS[10] = 2;
CHAR_CLASS[35] = 3;
CHAR_CLASS[34] = 4;
CHAR_CLASS[39] = 4;
CHAR_CLASS[92] = 5;

const RES_GD_RE = /res:\/\/([^\s"'`<>)}\]]+\.gd)\b/g;
const DYN_GD_TEMPLATE_RE = /["']res:\/\/([^"'\n]*%[sd][^"'\n]*\.gd)["']/g;
const FUNC_DECL_GLOBAL_RE = /^\t*(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(/gm;
const CLASS_NAME_RE = /^class_name\s+([A-Za-z_]\w*)/m;

function templateToPattern(tpl) {
  const escaped = tpl.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return `^${escaped.replace(/%s/g, "[^/]+").replace(/%d/g, "\\d+")}$`;
}

function lineNumberAt(text, idx) {
  let line = 1;
  for (let i = text.indexOf("\n"); i >= 0 && i < idx; i = text.indexOf("\n", i + 1)) line++;
  return line;
}

const FILTER_MASK = 0x3ffff;

function hashWord4(c0, c1, cMid, cLast, len) {
  return (((((c0 * 131 + c1) * 31 + cMid) * 17 + cLast) * 7 + len) & FILTER_MASK) >>> 0;
}

function hashWord4b(c0, c1, cMid, cLast, len) {
  return (((((cLast * 137 + cMid) * 53 + c0) * 29 + c1) * 13 + len) & FILTER_MASK) >>> 0;
}

function buildBitFilter(words) {
  const bits = new Uint32Array((FILTER_MASK + 1) >>> 5);
  const bits2 = new Uint32Array((FILTER_MASK + 1) >>> 5);
  let minLen = Infinity;
  let maxLen = 0;
  for (const name of words) {
    const len = name.length;
    if (len < 1) continue;
    if (len < minLen) minLen = len;
    if (len > maxLen) maxLen = len;
    const c0 = name.charCodeAt(0);
    const c1 = len > 1 ? name.charCodeAt(1) : 0;
    const cMid = name.charCodeAt(len >> 1);
    const cLast = name.charCodeAt(len - 1);
    const h = hashWord4(c0, c1, cMid, cLast, len);
    const h2 = hashWord4b(c0, c1, cMid, cLast, len);
    bits[h >>> 5] |= 1 << (h & 31);
    bits2[h2 >>> 5] |= 1 << (h2 & 31);
  }
  return { bits, bits2, minLen, maxLen };
}

export function collectProdDeadState({ srcFiles = [], toolFiles = [], sceneFiles = [] }) {
  const defsByName = new Map();
  const classToRel = new Map();
  const relToClass = new Map();
  const srcRelToPath = new Map();
  const srcTextByRel = new Map();

  for (const file of srcFiles) {
    const text = file.text;
    srcRelToPath.set(file.rel, file.path);
    srcTextByRel.set(file.rel, text);
    if (text.includes("class_name ")) {
      const cls = CLASS_NAME_RE.exec(text);
      if (cls) {
        classToRel.set(cls[1], file.rel);
        relToClass.set(file.rel, cls[1]);
      }
    }
    if (text.includes("func ")) {
      FUNC_DECL_GLOBAL_RE.lastIndex = 0;
      let m;
      while ((m = FUNC_DECL_GLOBAL_RE.exec(text)) !== null) {
        const name = m[1];
        if (VIRTUALS.has(name)) continue;
        let list = defsByName.get(name);
        if (!list) {
          list = [];
          defsByName.set(name, list);
        }
        list.push({ rel: file.rel, path: file.path, index: m.index });
      }
    }
  }

  const remainingDefs = new Set(defsByName.keys());
  const remainingClasses = new Map(classToRel);
  const referencedSrcScripts = new Set();
  const dynamicTemplates = [];
  const allProd = [
    ...srcFiles.map((file) => ({ file, isSrcGd: true })),
    ...toolFiles.map((file) => ({ file, isSrcGd: false })),
    ...sceneFiles.map((file) => ({ file, isSrcGd: false })),
  ];

  for (const { file } of allProd) {
    const text = file.text;
    if (text.includes("res://")) {
      RES_GD_RE.lastIndex = 0;
      let m;
      while ((m = RES_GD_RE.exec(text)) !== null) {
        const target = m[1];
        if (target !== file.rel) referencedSrcScripts.add(target);
      }
      if (text.includes("%s") || text.includes("%d")) {
        DYN_GD_TEMPLATE_RE.lastIndex = 0;
        while ((m = DYN_GD_TEMPLATE_RE.exec(text)) !== null) {
          dynamicTemplates.push(templateToPattern(m[1]));
        }
      }
    }
  }

  for (const [clsName, ownerRel] of [...remainingClasses.entries()]) {
    if (referencedSrcScripts.has(ownerRel)) remainingClasses.delete(clsName);
  }

  if (remainingDefs.size > 0 || remainingClasses.size > 0) {
    let defFilter = buildBitFilter(remainingDefs);
    const clsFilter = buildBitFilter(remainingClasses.keys());
    let defBits = defFilter.bits;
    let defBits2 = defFilter.bits2;
    let minDefLen = defFilter.minLen;
    let maxDefLen = defFilter.maxLen;
    const clsBits = clsFilter.bits;
    const clsBits2 = clsFilter.bits2;
    const minClsLen = clsFilter.minLen;
    const maxClsLen = clsFilter.maxLen;
    let nextRebuild = remainingDefs.size >>> 1;

    for (const { file, isSrcGd } of allProd) {
      if (remainingDefs.size === 0 && remainingClasses.size === 0) break;
      if (remainingDefs.size > 0 && remainingDefs.size <= nextRebuild) {
        defFilter = buildBitFilter(remainingDefs);
        defBits = defFilter.bits;
        defBits2 = defFilter.bits2;
        minDefLen = defFilter.minLen;
        maxDefLen = defFilter.maxLen;
        nextRebuild = remainingDefs.size >>> 1;
      }
      const text = file.text;
      const n = text.length;
      let i = 0;
      let quote = 0;
      while (i < n) {
        const ch = text.charCodeAt(i);
        const cls = ch < 128 ? CHAR_CLASS[ch] : 0;
        if (cls === 0) {
          i++;
          continue;
        }
        if (cls === 1) {
          const start = i;
          i++;
          while (i < n) {
            const c = text.charCodeAt(i);
            if (c < 128 && IS_ID_CONT[c]) i++;
            else break;
          }
          const len = i - start;
          if (
            isSrcGd &&
            quote === 0 &&
            len === 4 &&
            ch === 102 &&
            text.charCodeAt(start + 1) === 117 &&
            text.charCodeAt(start + 2) === 110 &&
            text.charCodeAt(start + 3) === 99
          ) {
            let j = i;
            while (j < n && (text.charCodeAt(j) === 32 || text.charCodeAt(j) === 9)) j++;
            if (j < n && text.charCodeAt(j) < 128 && IS_ID_START[text.charCodeAt(j)]) {
              j++;
              while (j < n) {
                const c = text.charCodeAt(j);
                if (c < 128 && IS_ID_CONT[c]) j++;
                else break;
              }
              let k = j;
              while (k < n && text.charCodeAt(k) === 32) k++;
              if (k < n && text.charCodeAt(k) === 40) {
                i = j;
                continue;
              }
            }
          }
          const c1 = len > 1 ? text.charCodeAt(start + 1) : 0;
          const cMid = text.charCodeAt(start + (len >> 1));
          const cLast = text.charCodeAt(i - 1);
          const h = hashWord4(ch, c1, cMid, cLast, len);
          const wordIdx = h >>> 5;
          const bit = 1 << (h & 31);
          let sliced = null;
          let h2 = -1;
          if (len >= minDefLen && len <= maxDefLen && defBits[wordIdx] & bit) {
            h2 = hashWord4b(ch, c1, cMid, cLast, len);
            if (defBits2[h2 >>> 5] & (1 << (h2 & 31))) {
              sliced = text.slice(start, i);
              if (remainingDefs.has(sliced)) {
                remainingDefs.delete(sliced);
              }
            }
          }
          if (
            ch <= 90 &&
            remainingClasses.size > 0 &&
            len >= minClsLen &&
            len <= maxClsLen &&
            clsBits[wordIdx] & bit
          ) {
            if (h2 < 0) h2 = hashWord4b(ch, c1, cMid, cLast, len);
            if (clsBits2[h2 >>> 5] & (1 << (h2 & 31))) {
              sliced ??= text.slice(start, i);
              const ownerRel = remainingClasses.get(sliced);
              if (ownerRel && ownerRel !== file.rel) {
                referencedSrcScripts.add(ownerRel);
                remainingClasses.delete(sliced);
              }
            }
          }
          continue;
        }
        if (cls === 2) {
          quote = 0;
          i++;
          continue;
        }
        if (cls === 3) {
          if (quote === 0) {
            const nl = text.indexOf("\n", i);
            if (nl < 0) break;
            i = nl + 1;
          } else {
            i++;
          }
          continue;
        }
        if (cls === 4) {
          if (quote === 0) quote = ch;
          else if (quote === ch) quote = 0;
          i++;
          continue;
        }
        i += quote !== 0 && i + 1 < n ? 2 : 1;
      }
    }
  }

  const templateRes = [...new Set(dynamicTemplates)].map((pat) => new RegExp(pat));
  const unreferencedSrcScripts = [];
  for (const [rel, filePath] of srcRelToPath) {
    if (referencedSrcScripts.has(rel)) continue;
    if (templateRes.some((re) => re.test(rel))) continue;
    unreferencedSrcScripts.push({ rel, path: filePath, className: relToClass.get(rel) ?? "" });
  }

  const prodUnseenDefs = [];
  for (const name of remainingDefs) {
    const sites = defsByName.get(name).map((site) => ({
      rel: site.rel,
      path: site.path,
      line: lineNumberAt(srcTextByRel.get(site.rel), site.index),
    }));
    prodUnseenDefs.push([name, sites]);
  }

  return { unreferencedSrcScripts, prodUnseenDefs };
}

export function collectTestRefs({ testFiles = [], prodState = null }) {
  const testCalled = new Set();
  const testRes = new Set();
  const testCapIdents = new Set();

  if (prodState) {
    const remainingDefs = new Set(prodState.prodUnseenDefs.map(([name]) => name));
    const remainingRes = new Set(prodState.unreferencedSrcScripts.map((s) => s.rel));
    const remainingClasses = new Map();
    for (const s of prodState.unreferencedSrcScripts) {
      if (s.className) {
        remainingClasses.set(s.className, new RegExp(`\\b${s.className}\\b`));
      }
    }
    const defFilter = buildBitFilter(remainingDefs);
    const { bits, minLen, maxLen } = defFilter;

    for (const file of testFiles) {
      if (remainingDefs.size === 0 && remainingRes.size === 0 && remainingClasses.size === 0) {
        break;
      }
      const text = file.text;
      if (remainingRes.size > 0 && text.includes("res://")) {
        RES_GD_RE.lastIndex = 0;
        let m;
        while ((m = RES_GD_RE.exec(text)) !== null) {
          if (remainingRes.has(m[1])) {
            testRes.add(m[1]);
            remainingRes.delete(m[1]);
          }
        }
      }
      if (remainingClasses.size > 0) {
        for (const [cls, re] of [...remainingClasses.entries()]) {
          if (text.includes(cls) && re.test(text)) {
            testCapIdents.add(cls);
            remainingClasses.delete(cls);
          }
        }
      }
      if (remainingDefs.size > 0) {
        let pos = text.indexOf("(");
        while (pos >= 0) {
          let end = pos;
          while (end > 0 && text.charCodeAt(end - 1) === 32) end--;
          let start = end;
          while (start > 0) {
            const c = text.charCodeAt(start - 1);
            if (c < 128 && IS_ID_CONT[c]) start--;
            else break;
          }
          const len = end - start;
          if (len >= minLen && len <= maxLen) {
            const c0 = text.charCodeAt(start);
            if (c0 < 128 && IS_ID_START[c0]) {
              const c1 = len > 1 ? text.charCodeAt(start + 1) : 0;
              const cMid = text.charCodeAt(start + (len >> 1));
              const cLast = text.charCodeAt(end - 1);
              const h = hashWord4(c0, c1, cMid, cLast, len);
              if (bits[h >>> 5] & (1 << (h & 31))) {
                const lineStart = text.lastIndexOf("\n", start - 1) + 1;
                const hashAt = text.indexOf("#", lineStart);
                if (hashAt < 0 || hashAt > start) {
                  const word = text.slice(start, end);
                  if (remainingDefs.has(word)) {
                    testCalled.add(word);
                    remainingDefs.delete(word);
                  }
                }
              }
            }
          }
          pos = text.indexOf("(", pos + 1);
        }
      }
    }

    return {
      testCalledNames: [...testCalled],
      testReferencedRes: [...testRes],
      testCapIdents: [...testCapIdents],
    };
  }

  const calledCache = new Array(4096);
  const capCache = new Array(4096);
  for (const file of testFiles) {
    const text = file.text;
    const len = text.length;
    if (text.includes("res://")) {
      RES_GD_RE.lastIndex = 0;
      let m;
      while ((m = RES_GD_RE.exec(text)) !== null) testRes.add(m[1]);
    }
    let pos = text.indexOf("(");
    while (pos >= 0) {
      let end = pos;
      while (end > 0 && text.charCodeAt(end - 1) === 32) end--;
      let start = end;
      while (start > 0) {
        const c = text.charCodeAt(start - 1);
        if (c < 128 && IS_ID_CONT[c]) start--;
        else break;
      }
      const wLen = end - start;
      if (wLen > 0) {
        const c0 = text.charCodeAt(start);
        if (c0 < 128 && IS_ID_START[c0]) {
          const c1 = wLen > 1 ? text.charCodeAt(start + 1) : 0;
          const cLast = text.charCodeAt(end - 1);
          const slot = (((c0 * 131 + c1) * 31 + cLast) * 7 + wLen) & 4095;
          const cached = calledCache[slot];
          if (cached === undefined || cached.length !== wLen || !text.startsWith(cached, start)) {
            const word = text.slice(start, end);
            if (testCalled.has(word)) {
              calledCache[slot] = word;
            } else {
              const lineStart = text.lastIndexOf("\n", start - 1) + 1;
              const hashAt = text.indexOf("#", lineStart);
              if (hashAt < 0 || hashAt > start) {
                testCalled.add(word);
                calledCache[slot] = word;
              }
            }
          }
        }
      }
      pos = text.indexOf("(", pos + 1);
    }
    let i = 0;
    while (i < len) {
      const c = text.charCodeAt(i);
      if (c >= 65 && c <= 90) {
        if (i === 0 || text.charCodeAt(i - 1) >= 128 || !IS_ID_CONT[text.charCodeAt(i - 1)]) {
          const start = i;
          i++;
          while (i < len) {
            const ch = text.charCodeAt(i);
            if (ch >= 65 && ch <= 90) i++;
            else break;
          }
          if (i < len) {
            const lc = text.charCodeAt(i);
            if (lc >= 97 && lc <= 122) {
              i++;
              while (i < len) {
                const ch = text.charCodeAt(i);
                if (ch < 128 && IS_ID_CONT[ch]) i++;
                else break;
              }
              const wLen = i - start;
              const c1 = text.charCodeAt(start + 1);
              const cLast = text.charCodeAt(i - 1);
              const slot = (((c * 131 + c1) * 31 + cLast) * 7 + wLen) & 4095;
              const cached = capCache[slot];
              if (
                cached === undefined ||
                cached.length !== wLen ||
                !text.startsWith(cached, start)
              ) {
                const word = text.slice(start, i);
                testCapIdents.add(word);
                capCache[slot] = word;
              }
              continue;
            }
          }
          while (i < len) {
            const ch = text.charCodeAt(i);
            if (ch < 128 && IS_ID_CONT[ch]) i++;
            else break;
          }
          continue;
        }
      }
      i++;
    }
  }

  return {
    testCalledNames: [...testCalled],
    testReferencedRes: [...testRes],
    testCapIdents: [...testCapIdents],
  };
}

export function lintL69({ prodState, testRefs, resourceReferencedScripts = [] }) {
  const testCalledSet = new Set(testRefs.testCalledNames);
  const testResSet = new Set(testRefs.testReferencedRes);
  const testCapSet = new Set(testRefs.testCapIdents);
  const resourceResSet = new Set(resourceReferencedScripts);
  const findings = [];

  for (const { rel, path: filePath, className } of prodState.unreferencedSrcScripts) {
    if (resourceResSet.has(rel)) continue;
    const usedInTests = testResSet.has(rel) || (Boolean(className) && testCapSet.has(className));
    if (!usedInTests) {
      findings.push({
        rule: "L69",
        path: filePath,
        line: 1,
        message: "unreferenced dead src/ script (0 references in src/, tools/, scenes, or tests/)",
        unconditional: true,
      });
    } else {
      findings.push({
        rule: "L69",
        path: filePath,
        line: 1,
        message:
          "test-only src/ script (referenced only from tests/, never from src/, tools/, or scenes)",
      });
    }
  }

  for (const [name, sites] of prodState.prodUnseenDefs) {
    if (!testCalledSet.has(name)) continue;
    for (const site of sites) {
      findings.push({
        rule: "L69",
        path: site.path,
        line: site.line,
        message: `function "${name}()" is called only by tests/ and never referenced in src/, tools/, or scenes`,
      });
    }
  }

  return findings;
}
