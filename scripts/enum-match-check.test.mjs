import assert from "node:assert/strict";
import { test } from "node:test";
import { enumsOf, lintEnumMatches } from "./enum-match-check.mjs";

const ware = "extends RefCounted\nenum Kind { PART, # a part\n\tREPAIR = 4, GIFT }\n";
const words = 'const Ware := preload("res://src/ware.gd")\n';

function forgotten(rel, text, others = []) {
  const files = [{ rel, text }, { rel: "src/ware.gd", text: ware }, ...others];
  return lintEnumMatches(rel, rel, text, enumsOf(files)).map(({ line, message }) => [
    line,
    /forgets ([^;]*)/.exec(message)[1],
  ]);
}

const matching = (arms) =>
  `func f(kind):\n\tmatch kind:\n${arms.map((one) => `\t\t${one}\n\t\t\tpass\n`).join("")}`;

test("L82 names the kind that a match forgets", () => {
  const own = (arms) =>
    forgotten("src/a.gd", `enum Kind { PART, REPAIR, GIFT }\n${matching(arms)}`);
  assert.deepEqual(own(["Kind.PART:", "Kind.GIFT:"]), [[3, "REPAIR"]]);
  assert.deepEqual(own(["Kind.PART, Kind.REPAIR:", "Kind.GIFT:"]), []);
  assert.deepEqual(own(["Kind.PART:", "_:"]), [], "the rest is named on purpose");
  assert.deepEqual(own(['"part":']), [], "no enum");
});

test("L82 reads an enum without a name, a guard, and a member with a value of its own", () => {
  const bare = (arms, more = "") =>
    forgotten("src/a.gd", `enum { PART, REPAIR = Other.LIMIT, GIFT }${more}\n${matching(arms)}`);
  assert.deepEqual(bare(["PART:", "GIFT:"]), [[3, "REPAIR"]]);
  assert.deepEqual(bare(["PART, REPAIR, GIFT:"]), []);
  assert.deepEqual(bare(["PART:", "REPAIR when sold:", "GIFT:"]), [[3, "REPAIR"]]);
  assert.deepEqual(bare(["ONE:"], "\nconst ONE := 1"), [], "a constant is no enum");
  const closing = bare(["PART:\n\t\t\tgo(\n\t\t)", "GIFT:"]);
  assert.deepEqual(closing, [[3, "REPAIR"]], "a closing bracket is no arm");
});

test("L82 finds the enum of another script, through a second one and in a parent", () => {
  const far = (kind, text, others) =>
    forgotten("src/a.gd", text + matching([`${kind}.PART:`, `${kind}.REPAIR:`]), others);
  assert.deepEqual(far("Ware.Kind", words), [[3, "GIFT"]]);
  const other = { rel: "src/words.gd", text: words };
  assert.deepEqual(
    far("Words.Ware.Kind", 'const Words := preload("res://src/words.gd")\n', [other]),
    [[3, "GIFT"]],
  );
  assert.deepEqual(far("Kind", 'extends "res://src/ware.gd"\n'), [[3, "GIFT"]]);
  const cycle = { rel: "src/cycle.gd", text: "enum { PART, REPAIR, DRY }\n" };
  assert.deepEqual(far("Cycle", 'const Cycle := preload("res://src/cycle.gd")\n', [cycle]), [
    [3, "DRY"],
  ]);
  assert.deepEqual(far("Engine.Kind", ""), [], "an enum nobody here declares");
});
