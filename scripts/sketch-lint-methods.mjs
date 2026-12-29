export const METHODS_FILE = "scripts/sketch-lint-methods.mjs";

// quirk: has_method on a name nobody defines is false for ever, so what stands behind it never runs and nothing goes red.
export const ENGINE_METHODS = new Set(["get_faces", "set_camera", "set_physics_process"]);

export const ASKED_ON_PURPOSE = {
  extend_cloak: "an item held back by its needs field",
  set_vault_charges: "an item held back by its needs field",
  set_vault_cooldown_scale: "an item held back by its needs field",
  _batch_process: "an optional hook of a batched test",
  _batch_physics_process: "an optional hook of a batched test",
  chaser_hp: "a test asserts that it is gone",
  lobber_hp: "a test asserts that it is gone",
  hotwire_fit: "a test asserts that it is gone",
  hotwire_screen: "a test asserts that it is gone",
  reroll_offer: "a test asserts that it is gone",
};

// quirk: dead branches that wait for their owner as file, name, how often the file asks. A row only ever goes down.
export const WAITING = [];

export const SIGNALS_ASKED_ON_PURPOSE = {
  hotwire_offered: "a test asserts that it is gone",
};

const SIGNAL = /^[ \t]*(?:@\w+(?:\([^)]*\))?\s+)*signal\s+(\w+)|\badd_user_signal\(\s*&?"(\w+)"/gm;
const ASKED_SIGNAL = /\bhas_(?:user_)?signal\(/g;
const DEFINITION = /^[ \t]*(?:@\w+(?:\([^)]*\))?\s+)*(?:static\s+)?func\s+(\w+)/gm;
const ASKED = /\bhas_method\(/g;
const LITERAL = /^\s*&?"(\w+)"/;

function isWhitespaceCode(code) {
  return code === 32 || code === 9 || code === 10 || code === 13 || code === 12 || code === 11;
}

function isWordCode(code) {
  return (
    (code >= 97 && code <= 122) ||
    (code >= 65 && code <= 90) ||
    (code >= 48 && code <= 57) ||
    code === 95
  );
}

function prefixNeedsFallback(text, from, to) {
  for (let i = from; i < to; i += 1) {
    const code = text.charCodeAt(i);
    if (code === 64 || code === 41 || code === 13 || code > 127) return true;
  }
  return false;
}

function collectMethods(text, out) {
  const len = text.length;
  let pos = 0;
  while ((pos = text.indexOf("func", pos)) !== -1) {
    const after = pos + 4;
    if (after < len) {
      const nextCode = text.charCodeAt(after);
      if (nextCode > 127) {
        for (const match of text.matchAll(DEFINITION)) out.add(match[1]);
        return;
      }
      if (isWhitespaceCode(nextCode)) {
        let ok = false;
        if (pos === 0 || text.charCodeAt(pos - 1) === 10) {
          ok = true;
        } else {
          const lineStart = text.lastIndexOf("\n", pos - 1) + 1;
          let k = lineStart;
          while (k < pos && (text.charCodeAt(k) === 32 || text.charCodeAt(k) === 9)) k += 1;
          if (k === pos) {
            ok = true;
          } else if (pos - k >= 7 && text.startsWith("static", k)) {
            let s = k + 6;
            while (s < pos && isWhitespaceCode(text.charCodeAt(s))) s += 1;
            if (s === pos) ok = true;
            else if (prefixNeedsFallback(text, k, pos)) {
              for (const match of text.matchAll(DEFINITION)) out.add(match[1]);
              return;
            }
          } else if (prefixNeedsFallback(text, k, pos)) {
            for (const match of text.matchAll(DEFINITION)) out.add(match[1]);
            return;
          }
        }
        if (ok) {
          let start = after + 1;
          while (start < len && isWhitespaceCode(text.charCodeAt(start))) start += 1;
          if (start < len && text.charCodeAt(start) > 127) {
            for (const match of text.matchAll(DEFINITION)) out.add(match[1]);
            return;
          }
          let end = start;
          while (end < len && isWordCode(text.charCodeAt(end))) end += 1;
          if (end > start) {
            out.add(text.slice(start, end));
            pos = end;
            continue;
          }
        }
      }
    }
    pos = after;
  }
}

function collectSignals(text, out) {
  const len = text.length;
  let pos = 0;
  while ((pos = text.indexOf("signal", pos)) !== -1) {
    const after = pos + 6;
    if (after < len) {
      const nextCode = text.charCodeAt(after);
      if (
        nextCode === 40 &&
        pos >= 9 &&
        text.startsWith("add_user_", pos - 9) &&
        (pos === 9 || !isWordCode(text.charCodeAt(pos - 10)))
      ) {
        let s = after + 1;
        while (s < len && isWhitespaceCode(text.charCodeAt(s))) s += 1;
        if (s < len && text.charCodeAt(s) > 127) {
          for (const match of text.matchAll(SIGNAL)) out.add(match[1] ?? match[2]);
          return;
        }
        if (s < len && text.charCodeAt(s) === 38) s += 1;
        if (s < len && text.charCodeAt(s) === 34) {
          s += 1;
          let end = s;
          while (end < len && isWordCode(text.charCodeAt(end))) end += 1;
          if (end > s && end < len && text.charCodeAt(end) === 34) out.add(text.slice(s, end));
        }
        pos = after + 1;
        continue;
      }
      if (nextCode > 127) {
        for (const match of text.matchAll(SIGNAL)) out.add(match[1] ?? match[2]);
        return;
      }
      if (isWhitespaceCode(nextCode)) {
        let ok = false;
        if (pos === 0 || text.charCodeAt(pos - 1) === 10) {
          ok = true;
        } else {
          const lineStart = text.lastIndexOf("\n", pos - 1) + 1;
          let k = lineStart;
          while (k < pos && (text.charCodeAt(k) === 32 || text.charCodeAt(k) === 9)) k += 1;
          if (k === pos) ok = true;
          else if (prefixNeedsFallback(text, k, pos)) {
            for (const match of text.matchAll(SIGNAL)) out.add(match[1] ?? match[2]);
            return;
          }
        }
        if (ok) {
          let start = after + 1;
          while (start < len && isWhitespaceCode(text.charCodeAt(start))) start += 1;
          if (start < len && text.charCodeAt(start) > 127) {
            for (const match of text.matchAll(SIGNAL)) out.add(match[1] ?? match[2]);
            return;
          }
          let end = start;
          while (end < len && isWordCode(text.charCodeAt(end))) end += 1;
          if (end > start) {
            out.add(text.slice(start, end));
            pos = end;
            continue;
          }
        }
      }
    }
    pos = after;
  }
}

export function definedMethods(files) {
  const methods = new Set();
  for (const file of files) collectMethods(file.text, methods);
  return methods;
}

export function definedSignals(files) {
  const signals = new Set();
  for (const file of files) collectSignals(file.text, signals);
  return signals;
}

export function definedMethodsAndSignals(files) {
  const methods = new Set();
  const signals = new Set();
  for (const file of files) {
    collectMethods(file.text, methods);
    collectSignals(file.text, signals);
  }
  return { methods, signals };
}

// quirk: `mask` blanks strings and drops comments of one line, so a call that is only written about is not one.
export function askedMethods(text, mask, asked = ASKED) {
  const isMethodAsk = asked === ASKED;
  const isSignalAsk = asked === ASKED_SIGNAL;
  if (!isMethodAsk && !isSignalAsk) {
    const found = [];
    const lines = text.split("\n");
    for (let index = 0; index < lines.length; index += 1) {
      const raw = lines[index];
      for (const match of mask(raw).matchAll(asked)) {
        const literal = LITERAL.exec(raw.slice(match.index + match[0].length));
        if (literal) found.push({ name: literal[1], line: index + 1 });
      }
    }
    return found;
  }
  const needle = isMethodAsk ? "has_method(" : "signal(";
  let pos = text.indexOf(needle);
  if (pos === -1) return [];
  const found = [];
  let lineNo = 1;
  let lastScan = 0;
  while (pos !== -1) {
    if (
      isSignalAsk &&
      !(pos >= 4 && text.startsWith("has_", pos - 4)) &&
      !(pos >= 9 && text.startsWith("has_user_", pos - 9))
    ) {
      pos = text.indexOf(needle, pos + 7);
      continue;
    }
    let nl = text.indexOf("\n", lastScan);
    while (nl !== -1 && nl < pos) {
      lineNo += 1;
      lastScan = nl + 1;
      nl = text.indexOf("\n", lastScan);
    }
    const lineStart = lastScan;
    const nextNl = text.indexOf("\n", pos);
    const lineEnd = nextNl === -1 ? text.length : nextNl;
    const raw = text.slice(lineStart, lineEnd);
    for (const match of mask(raw).matchAll(asked)) {
      const literal = LITERAL.exec(raw.slice(match.index + match[0].length));
      if (literal) found.push({ name: literal[1], line: lineNo });
    }
    pos = nextNl === -1 ? -1 : text.indexOf(needle, lineEnd + 1);
  }
  return found;
}

export function methodFindings(
  files,
  defined,
  mask,
  { engine = ENGINE_METHODS, onPurpose = ASKED_ON_PURPOSE, waiting = WAITING } = {},
) {
  const askedNames = new Set();
  const unknown = new Map();
  for (const file of files) {
    for (const { name, line } of askedMethods(file.text, mask)) {
      askedNames.add(name);
      if (defined.has(name) || engine.has(name) || Object.hasOwn(onPurpose, name)) continue;
      const key = `${file.rel} ${name}`;
      if (!unknown.has(key)) unknown.set(key, []);
      unknown.get(key).push({ file: file.path, name, line });
    }
  }
  const findings = [];
  const listed = new Set();
  for (const [rel, name, sites, owner] of waiting) {
    const key = `${rel} ${name}`;
    listed.add(key);
    const now = unknown.get(key)?.length ?? 0;
    if (now < sites)
      findings.push({
        file: METHODS_FILE,
        line: 1,
        message: `WAITING lists has_method("${name}") ${sites} times in ${rel} (${owner}) and ${now} are left: ${now === 0 ? "take the row out" : `lower it to ${now}`}`,
      });
  }
  for (const [key, sites] of unknown) {
    const allowed = waiting.find((row) => `${row[0]} ${row[1]}` === key)?.[2] ?? 0;
    if (sites.length <= allowed) continue;
    for (const { file, name, line } of sites)
      findings.push({
        file,
        line,
        message: `no func "${name}" anywhere in the sketch, so has_method is false for ever and this branch never runs. Call what the object has, or take the branch out (an engine method goes into ENGINE_METHODS in ${METHODS_FILE})${listed.has(key) ? ` (${sites.length} here, ${allowed} listed)` : ""}`,
      });
  }
  for (const name of Object.keys(onPurpose)) {
    if (askedNames.has(name) && !defined.has(name)) continue;
    findings.push({
      file: METHODS_FILE,
      line: 1,
      message: `ASKED_ON_PURPOSE lists "${name}", which ${defined.has(name) ? "is defined now" : "nothing asks for any more"}: take the row out`,
    });
  }
  return findings;
}

export function signalFindings(files, defined, mask, onPurpose = SIGNALS_ASKED_ON_PURPOSE) {
  const names = new Set();
  const findings = [];
  for (const file of files) {
    for (const { name, line } of askedMethods(file.text, mask, ASKED_SIGNAL)) {
      names.add(name);
      if (!defined.has(name) && !Object.hasOwn(onPurpose, name)) {
        findings.push({
          file: file.path,
          line,
          message: `no signal "${name}" anywhere in the sketch, so has_signal is false for ever and this branch never runs. Use a signal the object has, or take the branch out`,
        });
      }
    }
  }
  for (const name of Object.keys(onPurpose)) {
    if (!defined.has(name) && names.has(name)) continue;
    findings.push({
      file: METHODS_FILE,
      line: 1,
      message: `SIGNALS_ASKED_ON_PURPOSE lists "${name}", which ${defined.has(name) ? "is declared now" : "nothing asks for any more"}: take the row out`,
    });
  }
  return findings;
}

export function collectMethodSignalState(files, mask, { includeAsked = true } = {}) {
  const methods = new Set();
  const signals = new Set();
  const askedM = [];
  const askedS = [];
  for (const file of files) {
    collectMethods(file.text, methods);
    collectSignals(file.text, signals);
    if (includeAsked) {
      for (const hit of askedMethods(file.text, mask)) {
        askedM.push({ file: file.path, rel: file.rel, name: hit.name, line: hit.line });
      }
      for (const hit of askedMethods(file.text, mask, ASKED_SIGNAL)) {
        askedS.push({ file: file.path, rel: file.rel, name: hit.name, line: hit.line });
      }
    }
  }
  return {
    methods: [...methods],
    signals: [...signals],
    askedMethods: askedM,
    askedSignals: askedS,
  };
}

export function resolveMethodSignalFindings(
  states,
  {
    engine = ENGINE_METHODS,
    onPurpose = ASKED_ON_PURPOSE,
    waiting = WAITING,
    signalsOnPurpose = SIGNALS_ASKED_ON_PURPOSE,
  } = {},
) {
  const definedM = new Set();
  const definedS = new Set();
  for (const state of states) {
    for (const m of state.methods) definedM.add(m);
    for (const s of state.signals) definedS.add(s);
  }
  const askedNames = new Set();
  const unknown = new Map();
  for (const state of states) {
    for (const { file, rel, name, line } of state.askedMethods) {
      askedNames.add(name);
      if (definedM.has(name) || engine.has(name) || Object.hasOwn(onPurpose, name)) continue;
      const key = `${rel} ${name}`;
      if (!unknown.has(key)) unknown.set(key, []);
      unknown.get(key).push({ file, name, line });
    }
  }
  const findings = [];
  const listed = new Set();
  for (const [rel, name, sites, owner] of waiting) {
    const key = `${rel} ${name}`;
    listed.add(key);
    const now = unknown.get(key)?.length ?? 0;
    if (now < sites) {
      findings.push({
        file: METHODS_FILE,
        line: 1,
        message: `WAITING lists has_method("${name}") ${sites} times in ${rel} (${owner}) and ${now} are left: ${now === 0 ? "take the row out" : `lower it to ${now}`}`,
      });
    }
  }
  for (const [key, sites] of unknown) {
    const allowed = waiting.find((row) => `${row[0]} ${row[1]}` === key)?.[2] ?? 0;
    if (sites.length <= allowed) continue;
    for (const { file, name, line } of sites) {
      findings.push({
        file,
        line,
        message: `no func "${name}" anywhere in the sketch, so has_method is false for ever and this branch never runs. Call what the object has, or take the branch out (an engine method goes into ENGINE_METHODS in ${METHODS_FILE})${listed.has(key) ? ` (${sites.length} here, ${allowed} listed)` : ""}`,
      });
    }
  }
  for (const name of Object.keys(onPurpose)) {
    if (askedNames.has(name) && !definedM.has(name)) continue;
    findings.push({
      file: METHODS_FILE,
      line: 1,
      message: `ASKED_ON_PURPOSE lists "${name}", which ${definedM.has(name) ? "is defined now" : "nothing asks for any more"}: take the row out`,
    });
  }

  const signalNames = new Set();
  for (const state of states) {
    for (const { file, name, line } of state.askedSignals) {
      signalNames.add(name);
      if (!definedS.has(name) && !Object.hasOwn(signalsOnPurpose, name)) {
        findings.push({
          file,
          line,
          message: `no signal "${name}" anywhere in the sketch, so has_signal is false for ever and this branch never runs. Use a signal the object has, or take the branch out`,
        });
      }
    }
  }
  for (const name of Object.keys(signalsOnPurpose)) {
    if (!definedS.has(name) && signalNames.has(name)) continue;
    findings.push({
      file: METHODS_FILE,
      line: 1,
      message: `SIGNALS_ASKED_ON_PURPOSE lists "${name}", which ${definedS.has(name) ? "is declared now" : "nothing asks for any more"}: take the row out`,
    });
  }
  return findings;
}
