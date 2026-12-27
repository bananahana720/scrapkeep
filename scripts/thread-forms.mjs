import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { REPO_ROOT, isMain, parseCliArgs } from "./lib/cli.mjs";
import { sketchSources } from "./source-names.mjs";
import { stripGdLineComment } from "./sketch-lint-arch.mjs";

const HELP = `Lists the GDScript operators that crash when two threads run them for the first time at once.

  node scripts/thread-forms.mjs          one line per place; sketch-lint reports the same as L58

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

function mask(text) {
  return text.split("\n").map((line) => hideStrings(stripGdLineComment(line)));
}

function hideStrings(line) {
  if (!line.includes('"') && !line.includes("'")) return line;
  return line.replace(
    /"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/g,
    (s) => s[0] + "_".repeat(Math.max(0, s.length - 2)) + s[0],
  );
}

const indentOf = (line) => /^\t*/.exec(line)[0].length;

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
    if (!lines[i].trim()) continue;
    if (indentOf(lines[i]) <= depth && !/^\t*[)\]}]/.test(lines[i])) break;
    last = i;
  }
  return last;
}

function declared(text, types) {
  if (text.includes("var") || text.includes("const"))
    for (const m of text.matchAll(
      /\b(?:var|const)\s+(\w+)\s*(?::\s*([\w.]+(?:\[\w+\])?))?\s*(:?=)?\s*(.*)/g,
    ))
      types.set(
        m[1],
        m[2] ?? (m[3] === ":=" || m[0].startsWith("const") ? guess(m[4], types) : ""),
      );
  if (!text.includes("for")) return;
  for (const m of text.matchAll(/\bfor\s+(\w+)\s*(?::\s*([\w.]+))?\s+in\s+(.+)/g))
    types.set(m[1], m[2] ?? (countsUp(m[3], types) ? "int" : ""));
}

function countsUp(source, types) {
  if (source.startsWith("range(")) return true;
  return typeOf(source.replace(/:\s*[^:]*$/, "").trim(), types) === "int";
}

function guess(value, types) {
  const either = /^(.+?)\sif\s.+\selse\s(.+)$/.exec(value);
  if (either) {
    const kinds = [guess(either[1], types), guess(either[2], types)];
    return kinds[0] === kinds[1] ? kinds[0] : "";
  }
  const made = /^(\w+)\.new\(/.exec(value);
  if (made) return made[1];
  const cast = /\bas\s+(\w+)\s*$/.exec(value);
  if (cast) return cast[1];
  return typeOf(value.trim(), types);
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
  if (
    !text ||
    /[=<>&|?]|\b(?:if|else|and|or|not|in|is|as)\b/.test(text.replace(/\(.*\)|\[.*\]/s, ""))
  )
    return "";
  const kinds = split(text).map((part) => atom(part.replace(/^[-+]\s*/, ""), types));
  if (kinds.includes("float")) return "float";
  return kinds.every((kind) => kind === "int") ? "int" : "";
}

function atom(text, types) {
  if (/^(?:\d[\d_]*|0x[\da-fA-F_]+)$/.test(text)) return "int";
  if (/^\d*\.?\d+(?:e-?\d+)?$/i.test(text) || /^(?:PI|TAU|INF)$/.test(text)) return "float";
  if (text.startsWith("(") && closing(text, 0) === text.length - 1)
    return guess(text.slice(1, -1), types);
  if (/^\w+$/.test(text)) return types.get(text) ?? "";
  const field = /^(\w+)\.([\w]+)$/.exec(text);
  if (field) {
    if (/^Vector[234]i$/.test(types.get(field[1])) && /^[xyzw]$/.test(field[2])) return "int";
    return types.elsewhere?.(field[1])?.get(field[2]) ?? "";
  }
  const item = /^(\w+)\[/.exec(text);
  if (item && closing(text, item[0].length - 1) === text.length - 1)
    return INT_LISTS.test(types.get(item[1])) ? "int" : "";
  const call = /(?:^|\.)(\w+)\(/g;
  let last = null;
  for (const m of text.matchAll(call))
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
  for (const _ of line.matchAll(NULL_TEST)) found.push("compares with null");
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
  const fields = new Set();
  for (const m of line.matchAll(FIELD_FIRST)) fields.add(m.index + m[0].trimEnd().length);
  for (const m of line.matchAll(FIELD_LAST))
    fields.add(m.index + /^\W+/.exec(m[0])[0].trimEnd().length);
  for (const _ of fields) found.push("computes with a raw Dictionary field");
  for (const form of [FIELD_IN, IN_FIELD])
    for (const _ of line.matchAll(form))
      found.push("looks something up with a raw Dictionary field");
  if (/^\t*match\s+(?:[\w.]+\["_*"\]|\w+\.\w+)\s*:/.test(line))
    found.push("matches on a raw Dictionary field");
  for (const m of line.matchAll(/\bnot\s+(\w+)\b(?!\s*(?:[.([]|in\b|is\b|[=!<>]))/g)) {
    const type = types.get(m[1]);
    if (type && !BUILTIN.test(type)) found.push("negates an object");
  }
  return found;
}

function afterArguments(lines, first, last) {
  const after = (to) => {
    const signature = lines.slice(first, to + 1).join(" ");
    return signature.slice(closing(signature, signature.indexOf("(")) + 1);
  };
  const near = after(Math.min(last, first + 8));
  return near.includes(":") ? near : after(last);
}

function readFile(rel, text) {
  const lines = mask(text);
  const file = {
    rel,
    text,
    lines,
    functions: [],
    consts: new Map(),
    types: new Map(),
  };
  file.className = /^class_name\s+(\w+)/m.exec(text)?.[1];
  for (const m of text.matchAll(
    /^\s*(?:static\s+)?(?:const|var)\s+(\w+)\b[^\n]*?preload\("([^"]+\.gd)"\)/gm,
  ))
    file.consts.set(m[1], m[2].replace("res://", ""));
  file.shared = new Set(
    [...text.matchAll(/^static\s+var\s+(\w+)\s*:?=\s*Mutex\.new\(\)/gm)].map((m) => m[1]),
  );
  const classes = [];
  for (let i = 0; i < lines.length; i++) {
    const inner = /^(\t*)class\s+(\w+)/.exec(lines[i]);
    if (inner) classes.push({ name: inner[2], end: blockEnd(lines, i) });
    const head = /^\t*(?:static\s+)?func\s+(\w+)\s*\(/.exec(lines[i]);
    if (!head) {
      if (indentOf(lines[i]) <= (classes.some((c) => i <= c.end) ? 1 : 0))
        declared(lines[i], file.types);
      continue;
    }
    const end = blockEnd(lines, i);
    const owner = classes.findLast((c) => i <= c.end)?.name ?? "";
    const returns = /^\s*->\s*([\w.]+)/.exec(afterArguments(lines, i, end))?.[1];
    file.functions.push({
      file,
      owner,
      name: head[1],
      first: i,
      last: end,
      returns,
    });
    i = end;
  }
  return file;
}

function typesIn(fn, project) {
  if (fn.types) return fn.types;
  fn.types = Object.assign(new Map(fn.file.types), project);
  fn.types.elsewhere = (name) => project.typesOf(name, fn.file);
  const { first, last } = fn.whole ?? fn;
  const text = fn.file.lines.slice(first, last + 1);
  text.forEach((line, i) => {
    for (const m of line.matchAll(/\bfunc\b[^(]*\(/g)) {
      const open = m.index + m[0].length - 1;
      const head = [line, ...text.slice(i + 1, i + 6)].join(" ");
      for (const part of head.slice(open + 1, closing(head, open)).split(",")) {
        const p = /^\s*(\w+)\s*(?::\s*(\w+(?:\[\w+\])?))?/.exec(part);
        if (p) fn.types.set(p[1], p[2] ?? "");
      }
    }
    declared(line, fn.types);
  });
  return fn.types;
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

  const scriptOf = (name, file) => byRel.get(file.consts.get(name)) ?? byClass.get(name);
  const project = {
    typesOf: (name, file) => scriptOf(name, file)?.types,
    returns: (name) => {
      const kinds = new Set((byName.get(name) ?? []).map((fn) => fn.returns ?? ""));
      return kinds.size === 1 ? [...kinds][0] : "";
    },
  };
  const inFile = (file, name, owner = "") => {
    const all = file.functions.filter((fn) => fn.name === name);
    const own = all.filter((fn) => fn.owner === owner);
    return own.length ? own : all;
  };

  function calls(fn) {
    if (fn.calls) return fn.calls;
    const out = new Set();
    const { file } = fn;
    const types = typesIn(fn, project);
    let alone = "";
    for (let i = fn.first; i <= fn.last; i++) {
      const text = i === fn.first ? file.lines[i].slice(fn.from ?? 0) : file.lines[i];
      const line = fn.only ? withoutBound(text) : text;
      const gate = /^\t*(\w+)\.(lock|unlock)\(\)/.exec(line);
      if (gate?.[2] === "lock" && file.shared.has(gate[1])) alone = gate[1];
      else if (gate?.[1] === alone) alone = "";
      if (alone || (fn.only && !fn.only.test(line))) continue;
      for (const m of line.matchAll(/(?:\b(\w+)\s*\.\s*|([)\]])\s*\.\s*)?\b([A-Za-z_]\w*)\b/g)) {
        const [, owner, chained, name] = m;
        const called = line[m.index + m[0].length] === "(";
        const bound = line.startsWith(".bind(", m.index + m[0].length);
        const made =
          chained && /\b(\w+)\.new\(\)\.$/.exec(line.slice(0, m.index + m[0].length - name.length));
        let targets = [];
        if (made && scriptOf(made[1], file)) targets = inFile(scriptOf(made[1], file), name);
        else if (!owner && !chained && line[m.index - 1] === ".") {
          if (called && !TOO_COMMON.has(name)) {
            const named = byName.get(name) ?? [];
            const here = named.filter((f) => f.file === file);
            targets = here.length ? here : named.length <= 2 ? named : [];
          }
        } else if (!owner && !chained) {
          if (/\bfunc\s+$/.test(line.slice(0, m.index))) continue;
          if (!types.has(name)) targets = inFile(file, name, fn.owner);
        } else if (owner === "self") targets = inFile(file, name, fn.owner);
        else if (owner && scriptOf(owner, file)) {
          const script = scriptOf(owner, file);
          targets = inFile(script, name === "new" ? "_init" : name);
        } else if (owner && file.functions.some((f) => f.owner === owner))
          targets = file.functions.filter(
            (f) => f.owner === owner && f.name === (name === "new" ? "_init" : name),
          );
        else if (bound) {
          targets = inFile(file, name);
        } else if (called) {
          const typed = owner && types.get(owner) && scriptOf(types.get(owner), file);
          if (typed) targets = inFile(typed, name);
          else if (!TOO_COMMON.has(name) && (byName.get(name)?.length ?? 9) <= 2)
            targets = byName.get(name);
        }
        for (const target of targets) if (target !== fn) out.add(target);
      }
    }
    return (fn.calls = [...out]);
  }

  const lambda = (file, whole, line, from) => {
    const text = file.lines[line].slice(from);
    const oneLine = !/:\s*$/.test(text);
    return {
      file,
      owner: whole?.owner ?? "",
      name: "",
      whole,
      first: line,
      last: oneLine ? line : blockEnd(file.lines, line),
      from,
    };
  };

  function rootsOf(file, line, at) {
    const whole = functionAt(file, line);
    const argument = file.lines[line].slice(at);
    if (/^func\b/.test(argument)) return [lambda(file, whole, line, at)];
    const name = /^(\w+)(?:\.(\w+))?/.exec(argument);
    if (!name) return [];
    const [, first, second] = name;
    const script = second && second !== "bind" ? scriptOf(first, file) : null;
    const direct = script
      ? inFile(script, second)
      : second && second !== "bind"
        ? (byName.get(second) ?? []).filter((fn) => fn.file === file)
        : inFile(file, first, whole?.owner);
    if (direct.length) {
      const handsOver = direct.some((fn) =>
        fn.file.lines.slice(fn.first, fn.last + 1).some((l) => /\]\.call\(/.test(l)),
      );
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
      const given = new RegExp(`\\bvar\\s+${first}\\b[^=]*=\\s*`).exec(file.lines[i]);
      if (!given) continue;
      const from = given.index + given[0].length;
      const value = file.lines[i].slice(from);
      return /^func\b/.test(value)
        ? [lambda(file, whole, i, from)]
        : inFile(file, /^\w+/.exec(value)?.[0], whole?.owner);
    }
    return [];
  }

  const functionAt = (file, line) =>
    file.functions.find((fn) => fn.first <= line && line <= fn.last);
  const sites = files
    .filter((file) => file.text.includes("_task(") || file.text.includes(".start("))
    .flatMap((file) =>
      file.lines.flatMap((text, line) =>
        [...text.matchAll(START)]
          .filter((m) => !m[1] || file.types.get(m[1]) === "Thread")
          .map((m) => ({ file, line, at: m.index + m[0].length })),
      ),
    );
  const handed = new Map();
  const callers = callersOf(
    new Set(sites.map(({ file, line }) => functionAt(file, line)?.name).filter(Boolean)),
  );

  function callersOf(names) {
    const found = new Map([...names].map((name) => [name, new Set()]));
    if (!names.size) return found;
    const call = new RegExp(`\\b(${[...names].join("|")})\\(`, "g");
    for (const file of files)
      for (const [, name] of file.text.matchAll(call)) found.get(name).add(file);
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
    const given = [];
    for (const other of callers.get(whole.name)) {
      for (const text of other.lines) {
        if (!text.includes(`${whole.name}(`)) continue;
        for (const m of text.matchAll(call)) {
          if (!rare && scriptOf(other.types.get(m[1]), other) !== file) continue;
          const open = m.index + m[0].length - 1;
          for (const part of text
            .slice(open, closing(text, open) + 1)
            .matchAll(/\b(\w+)\.(\w+)(?=\.bind\(|[,)])/g)) {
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
  for (const { file, line, at } of sites) {
    const start = { rel: file.rel, line: line + 1, roots: rootsOf(file, line, at) };
    if (start.roots.some((fn) => WHILE_MAIN_WAITS.has(`${file.rel}:${fn.name}`))) continue;
    starts.push(start);
    const queue = [...start.roots, ...handedTo(file, line)];
    const seen = new Set(queue);
    while (queue.length) {
      const fn = queue.pop();
      if (!reached.has(fn)) reached.set(fn, start);
      for (const next of calls(fn))
        if (!seen.has(next)) {
          seen.add(next);
          queue.push(next);
        }
    }
  }

  const places = new Map();
  for (const [fn, start] of reached) {
    if (fn.only) continue;
    for (let i = fn.first; i <= fn.last; i++) {
      const line = i === fn.first ? fn.file.lines[i].slice(fn.from ?? 0) : fn.file.lines[i];
      const key = `${fn.file.rel}:${i + 1}`;
      const forms = unsafeForms(line, typesIn(fn, project));
      if (forms.length && !places.has(key))
        places.set(key, { rel: fn.file.rel, line: i + 1, forms, start });
    }
  }
  return {
    starts,
    places: [...places.values()].sort((a, b) => a.rel.localeCompare(b.rel) || a.line - b.line),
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
    .map((rel) => readFile(rel, read(rel)));
  const { starts, places } = threadForms(files);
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
