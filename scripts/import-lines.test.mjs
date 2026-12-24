import assert from "node:assert/strict";
import test from "node:test";
import { readSheets, render } from "./import-lines.mjs";

const known = {
  speakers: new Set(["moss", "sable"]),
  moments: new Set(["near_miss", "same_hole"]),
  facts: new Set(["count", "bell_rung"]),
  stands: new Map([
    ["pylon", ["park_flume"]],
    ["hen", []],
    ["net", null],
  ]),
};
const sheet = (...rows) => [
  {
    name: "s.tsv",
    text: ["id\tspeaker\tmoment\tline\tact\tneeds\tstar\trests\tfollows", ...rows].join("\n"),
  },
];

test("a row keeps what it needs and counts its own words", () => {
  const { rows, problems } = readSheets(
    sheet(
      "b\tsable\tsame_hole\tThat hole knows me.\t1,2\tcount>=3; bell_rung\t*\t0",
      "a\tmoss\tnear_miss\tTea.",
    ),
    known,
  );
  assert.deepEqual(problems, []);
  assert.deepEqual(rows, [
    { id: "a", speaker: "moss", moment: "near_miss", text: "Tea.", words: 1 },
    {
      id: "b",
      speaker: "sable",
      moment: "same_hole",
      text: "That hole knows me.",
      words: 4,
      act: [1, 2],
      needs: ["count>=3", "bell_rung"],
      rests: 0,
    },
  ]);
  assert.match(render(rows), /"needs": \["count>=3", "bell_rung"\], "rests": 0\},/);
});

test("a bad row is reported and a speaker the game lacks is left out", () => {
  const { rows, problems, skipped } = readSheets(
    sheet(
      "a\tmoss\tnear_miss\tNo!",
      "b\tmoss\tnot_a_moment\tYes.",
      `c\tmoss\tnear_miss\t${"word ".repeat(13)}`,
      "d\tmoss\tnear_miss\tYes.\t\tcount more than 3",
      "e\tmoss\tnear_miss\tYes.\t\t\t\t\tnowhere",
      "f\tmoss\tnear_miss\tYes.",
      "f\tmoss\tnear_miss\tAgain.",
      "g\tstranger\tnear_miss\tHello.",
    ),
    known,
  );
  assert.equal(problems.length, 6, problems.join("\n"));
  assert.equal(skipped.length, 1);
  assert.deepEqual(
    rows.map((row) => row.id),
    ["e", "f"],
  );
});

test("--starred takes the starred rows only", () => {
  const { rows } = readSheets(
    sheet("a\tmoss\tnear_miss\tOne.", "b\tmoss\tnear_miss\tTwo.\t\t\t*"),
    { ...known, starred: true },
  );
  assert.deepEqual(
    rows.map((row) => row.id),
    ["b"],
  );
});

test("a line may point only at a thing that stands, and ask only for a fact somebody sets", () => {
  const head = "id\tspeaker\tmoment\tline\tneeds\tplace\tthing\tfamily";
  const read = (...rows) =>
    readSheets([{ name: "s.tsv", text: [head, ...rows].join("\n") }], {
      ...known,
      without: new Set(["d"]),
    });
  const good = read(
    "a\tmoss\tnear_miss\tThat pylon.\tlast_bell_rung\tpark_flume\tpylon\tposts",
    "b\tmoss\tnear_miss\tThis net.\t\t\tnet",
    head,
    "d\tmoss\tnear_miss\tMy hen.\t\t\then",
  );
  assert.deepEqual(good.problems, []);
  assert.deepEqual(
    good.rows.map((row) => [row.id, row.thing, row.family]),
    [
      ["a", "pylon", "posts"],
      ["b", "net", undefined],
    ],
  );
  const bad = read(
    "e\tmoss\tnear_miss\tMy hen.\t\t\then",
    "f\tmoss\tnear_miss\tThat pylon.\t\tpark_dam\tpylon",
    "g\tmoss\tnear_miss\tThat kite.\t\t\tkite",
    "h\tmoss\tnear_miss\tWell.\tbell_rang",
  );
  assert.equal(bad.problems.length, 2, bad.problems.join("\n"));
  assert.equal(bad.skipped.length, 2, "a thing that is not there keeps its line out");
  assert.equal(bad.rows.length, 0);
});
