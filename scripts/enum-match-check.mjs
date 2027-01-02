const SCRIPT_CONST = /^const (\w+)(?:: \w+)? ?:?= ?(?:pre)?load\("res:\/\/([^"]+\.gd)"\)/gm;
const PARENT = /^extends "res:\/\/([^"]+\.gd)"/m;
const ENUM = /^enum\s*(\w*)\s*\{([^}]*)\}/gm;
const MATCH = /^(\t*)match\b.*:\s*(?:#.*)?$/;
const NO_ARM = /^\s*[)\]}]|^[^:]*\bwhen\b/;
const MEMBER = /^(?:(?:\w+\.)*[A-Z]\w*\.)?[A-Z][A-Z0-9_]*$/;

const withoutComments = (text) => text.replace(/#.*$/gm, "");

function readScript(text) {
  const scripts = new Map([...text.matchAll(SCRIPT_CONST)].map(([, name, rel]) => [name, rel]));
  const enums = [...withoutComments(text).matchAll(ENUM)].map(([, name, body]) => ({
    name,
    members: body.split(",").flatMap((one) => /^\s*(\w+)/.exec(one)?.[1] ?? []),
  }));
  return { scripts, enums, parent: PARENT.exec(text)?.[1] };
}

export function enumsOf(files) {
  const known = new Map(files.map(({ rel, text }) => [rel, readScript(text)]));
  const look = (rel, pick) => {
    for (let at = known.get(rel); at; at = known.get(at.parent)) {
      const found = pick(at);
      if (found) return found;
    }
    return null;
  };
  return (rel, pattern) => {
    const names = pattern.split(".");
    const member = names.pop();
    let kind = names.pop() ?? "";
    for (const name of names) rel = look(rel, (at) => at.scripts.get(name));
    const script = look(rel, (at) => at.scripts.get(kind));
    if (script) [rel, kind] = [script, ""];
    const isIt = ({ name, members }) => name === kind && members.includes(member);
    return look(rel, (at) => at.enums.find(isIt)?.members);
  };
}

function patternsBelow(lines, start, tabs) {
  const patterns = [];
  for (const line of lines.slice(start)) {
    if (line.trim() === "") continue;
    const depth = /^\t*/.exec(line)[0].length;
    if (depth <= tabs) break;
    if (depth === tabs + 1 && !NO_ARM.test(line))
      patterns.push(
        ...line
          .split(":")[0]
          .split(",")
          .map((one) => one.trim()),
      );
  }
  return patterns;
}

export function lintEnumMatches(file, rel, text, enumOf) {
  const findings = [];
  const lines = withoutComments(text).split("\n");
  for (const [index, line] of lines.entries()) {
    const tabs = MATCH.exec(line)?.[1].length;
    if (tabs === undefined) continue;
    const patterns = patternsBelow(lines, index + 1, tabs);
    if (patterns.length === 0 || !patterns.every((one) => MEMBER.test(one))) continue;
    const named = new Set(patterns.map((one) => one.split(".").at(-1)));
    const missing = (enumOf(rel, patterns[0]) ?? []).filter((member) => !named.has(member));
    if (missing.length === 0) continue;
    findings.push({
      rule: "L82",
      path: file,
      line: index + 1,
      message: `this match forgets ${missing.join(", ")}; name each kind, or say with "_:" what all others do`,
      unconditional: true,
    });
  }
  return findings;
}
