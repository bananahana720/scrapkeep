import { readFileSync } from "node:fs";
import path from "node:path";
import { globToRegExp, walkFiles } from "./lib/fs-walk.mjs";

export const WORD_RULES = ["W1", "W2", "W4", "W6", "W7", "W8", "W9", "S8"];

export const SOURCES = [
  {
    path: "src/ui/*.gd",
    read: "ui",
    exclude: ["src/ui/tuning_panel.gd", "src/ui/panel_drawer.gd"],
  },
  {
    path: "src/core/trees/*.gd",
    read: "rows",
    fields: ["name", "effect"],
    consts: ["SET_PIECE_LINES", "UNFITTED_ROWS"],
  },
  { path: "src/build/items.gd", read: "rows", fields: ["name", "verb", "text"] },
  {
    path: "src/build/parts.gd",
    read: "rows",
    fields: ["name", "verb", "pitch", "text", "label", "words", "stamp"],
  },
  {
    path: "src/build/synergies.gd",
    read: "rows",
    fields: ["name", "words", "text", "found", "hint", "clue"],
  },
  { path: "src/build/relics.gd", read: "rows", fields: ["name", "text"] },
  { path: "src/build/attachments.gd", read: "rows", fields: ["name", "text"] },
  { path: "src/build/maker_sets.gd", read: "rows", fields: ["name", "text", "bonus_name"] },
  { path: "src/build/panels.gd", read: "rows", fields: ["name", "words", "text"] },
  { path: "src/build/lanes.gd", read: "rows", fields: ["name", "text", "hint", "clue"] },
  { path: "src/build/consumables.gd", read: "rows", fields: ["name", "text", "does"] },
  { path: "src/build/elements.gd", read: "rows", fields: ["found"] },
  { path: "src/build/env_tags.gd", read: "rows", fields: ["name", "summary"] },
  { path: "src/build/item_gen.gd", read: "rows", fields: ["stamp"] },
  { path: "src/combat/actives/active_defs.gd", read: "rows", fields: ["name", "verb", "text"] },
  { path: "src/combat/codex_entries.gd", read: "rows", fields: ["name", "text", "hint", "clue"] },
  { path: "src/boss/codex_entries.gd", read: "rows", fields: ["name", "text", "hint", "clue"] },
  { path: "src/combat/elite_affixes.gd", read: "rows", fields: ["name", "caption"] },
  { path: "src/combat/pattern.gd", read: "rows", fields: ["label", "text"] },
  { path: "src/combat/rogue.gd", read: "rows", fields: ["name"] },
  { path: "src/combat/roster.gd", read: "rows", fields: ["name", "line"] },
  { path: "src/combat/roster_dig.gd", read: "rows", fields: ["line"] },
  { path: "src/combat/roster_highdraft.gd", read: "rows", fields: ["line"] },
  { path: "src/combat/roster_specials.gd", read: "rows", fields: ["name", "line"] },
  { path: "src/world/codex_world.gd", read: "rows", fields: ["name", "text", "hint", "clue"] },
  { path: "src/world/interactables.gd", read: "rows", fields: ["verb"] },
  { path: "src/world/stake_devices.gd", read: "rows", fields: ["verb"] },
  { path: "src/movement/augments.gd", read: "rows", fields: ["label", "hint"] },
  { path: "src/movement/aim_style.gd", read: "rows", fields: ["word"] },
  { path: "src/core/secrets.gd", read: "rows", fields: ["name", "text", "hint", "clue"] },
  { path: "src/core/secrets.gd", read: "rows", fields: ["log"], voice: true },
  { path: "src/core/achievements.gd", read: "rows", fields: ["name", "text"] },
  {
    path: "src/core/shift_board.gd",
    read: "rows",
    fields: ["name", "text", "stamp", "title", "summary"],
  },
  { path: "src/core/shift_variants.gd", read: "rows", fields: ["prompt", "word", "line"] },
  { path: "src/core/bindings.gd", read: "rows", fields: ["label"] },
  { path: "src/core/craft_turns.gd", read: "rows", fields: ["name", "effect"] },
  { path: "src/core/field_tools.gd", read: "rows", fields: ["name"] },
  { path: "src/core/line_rows.gd", read: "rows", fields: ["text"], voice: true },
  { path: "src/core/run_store.gd", read: "rows", fields: [], consts: ["SENTENCES"] },
  { path: "src/core/run_tier.gd", read: "rows", fields: ["text"] },
  { path: "src/core/slice_defs.gd", read: "rows", fields: ["name", "warden_hint"] },
  {
    path: "src/core/class_def.gd",
    read: "rows",
    fields: ["display_name", "role", "pitch", "label"],
  },
  { path: "src/core/companion.gd", read: "rows", fields: ["name", "effect"] },
  { path: "src/core/cosmetics.gd", read: "rows", fields: ["name"] },
  {
    path: "src/core/start_picks.gd",
    read: "rows",
    fields: [],
    consts: ["COGS_EFFECT", "CORE_EFFECT"],
  },
  { path: "src/core/meta_options.gd", read: "rows", fields: ["name", "text"] },
  { path: "src/core/event_kinds.gd", read: "rows", fields: ["hud", "objective", "label", "word"] },
  {
    path: "src/core/lore_rows.gd",
    read: "rows",
    fields: ["text", "line", "title", "subtitle", "stamp"],
    consts: ["SPEAKERS", "CALLS"],
    voice: true,
  },
  {
    path: "src/core/pilot_story.gd",
    read: "rows",
    fields: ["title", "note", "name", "hint", "clue", "codex_text", "margin_note"],
  },
  { path: "src/core/pilot_story.gd", read: "rows", fields: ["text", "log"], voice: true },
  { path: "src/core/work_orders.gd", read: "rows", fields: ["name", "text"] },
  { path: "src/core/prologue_rows.gd", read: "rows", fields: ["text"], voice: true },
  { path: "src/core/tune_rows.gd", read: "rows", fields: ["name", "where"] },
  { path: "src/core/tune_rows.gd", read: "rows", fields: ["sleeve"], voice: true },
  {
    path: "src/core/worlds.gd",
    read: "rows",
    fields: ["name", "title", "victory", "epitaph", "sign", "stamp"],
  },
  {
    path: "src/core/objectives.gd",
    read: "rows",
    fields: ["words"],
    consts: ["ACTIVITY_WORDS", "DONE_WORDS", "LOST_WORDS"],
  },
  {
    path: "src/core/death_tips.gd",
    read: "rows",
    fields: [],
    consts: ["HEAD", "GAP", "DRAWN", "ROWS"],
  },
  {
    path: "src/core/death_cause.gd",
    read: "rows",
    fields: [],
    consts: ["WORDS", "BOSSES", "LOSS_MEMOS"],
  },
  {
    path: "src/core/alpha_defs.gd",
    read: "rows",
    fields: ["name", "warden_hint"],
    consts: ["STATION_NAMES"],
  },
  {
    path: "src/core/park_defs.gd",
    read: "rows",
    fields: ["name", "warden_hint", "hint", "clue", "text"],
  },
  { path: "src/core/park_defs.gd", read: "rows", fields: ["log"], voice: true },
  { path: "src/presentation/codex_style.gd", read: "rows", fields: ["label", "blurb"] },
  { path: "src/presentation/flourish_rows.gd", read: "rows", fields: ["text"], voice: true },
  { path: "src/presentation/pilot_antics.gd", read: "rows", fields: ["word", "line"], voice: true },
  {
    path: "src/presentation/title_intros.gd",
    read: "rows",
    fields: [],
    consts: ["ROWS"],
    voice: true,
  },
  {
    path: "src/core/run_moments.gd",
    read: "rows",
    fields: ["won"],
    consts: ["CAPTIONS"],
    voice: true,
  },
  {
    path: "src/presentation/machine_fx.gd",
    read: "rows",
    fields: ["break_word", "fall_word", "eject_word"],
  },
  {
    path: "src/world/events/stage_modifier.gd",
    read: "rows",
    fields: ["line", "word"],
    consts: ["NOMINAL"],
  },
  {
    path: "src/world/activities.gd",
    read: "rows",
    fields: ["word", "won", "open", "lost"],
    voice: true,
  },
  { path: "src/world/trade_pockets.gd", read: "rows", fields: ["name", "line"] },
  {
    path: "src/presentation/music_credit.gd",
    read: "rows",
    fields: ["name"],
    consts: ["LINE", "ABOUT"],
  },
];

export const COVERAGE_FLOOR = 5800;

const finding = (rule, file, line, string, fix) => ({
  rule,
  path: file,
  line,
  string,
  fix,
  message: `"${clip(string)}": ${fix}`,
});
const clip = (text) => (text.length > 70 ? `${text.slice(0, 67)}...` : text).replaceAll("\n", " ");

let lastTokens = { text: null };

// quirk: a page is read for its words and for its rows, one after the other.
export function tokenize(text) {
  if (lastTokens.text !== text) lastTokens = { text, ...readTokens(text) };
  return lastTokens;
}

function readTokens(text) {
  const opens = /["'#\n]/g;
  const stops = /["'\\\n]/g;
  const tokens = [];
  const maskedParts = [];
  let i = 0;
  let line = 1;
  for (;;) {
    opens.lastIndex = i;
    const at = opens.exec(text)?.index ?? text.length;
    if (at > i) maskedParts.push(text.slice(i, at));
    i = at;
    if (i >= text.length) break;
    const c = text[i];
    if (c === "\n") {
      line++;
      maskedParts.push(c);
      i++;
      continue;
    }
    if (c === "#") {
      const end = text.indexOf("\n", i);
      const to = end < 0 ? text.length : end;
      maskedParts.push(" ".repeat(to - i));
      i = to;
      continue;
    }
    const quote = text.startsWith(c.repeat(3), i) ? c.repeat(3) : c;
    const start = i;
    const startLine = line;
    let value = "";
    maskedParts.push(quote);
    i += quote.length;
    while (i < text.length) {
      stops.lastIndex = i;
      const stop = stops.exec(text)?.index ?? text.length;
      if (stop > i) {
        value += text.slice(i, stop);
        maskedParts.push("_".repeat(stop - i));
      }
      i = stop;
      if (i >= text.length || text.startsWith(quote, i)) break;
      if (text[i] === "\\" && i + 1 < text.length) {
        const e = text[i + 1];
        const letter = e === "u" && /^[0-9a-fA-F]{4}$/.test(text.slice(i + 2, i + 6));
        const length = letter ? 6 : 2;
        if (letter) value += String.fromCharCode(parseInt(text.slice(i + 2, i + 6), 16));
        else value += e === "n" ? "\n" : e === "t" ? "\t" : e;
        maskedParts.push(text.slice(i, i + length));
        i += length;
        continue;
      }
      if (text[i] === "\n") {
        line++;
        if (quote.length === 1) break;
        maskedParts.push("\n");
      } else maskedParts.push("_");
      value += text[i];
      i++;
    }
    maskedParts.push(text.slice(i, i + quote.length));
    i += quote.length;
    const prefix = text[start - 1];
    tokens.push({
      value,
      line: startLine,
      start,
      end: Math.min(i, text.length),
      kind: prefix === "&" ? "name" : prefix === "^" ? "path" : "string",
    });
  }
  return { tokens, masked: maskedParts.join("") };
}

const isKey = (masked, token) => /^\s*:(?!=)/.test(masked.slice(token.end, token.end + 40));
const idLike = /^[a-z0-9_.\-:]*$/;
const pathLike =
  /:\/\/|^[%^$]?[A-Za-z0-9_]+(?:\/[A-Za-z0-9_.%]+)+$|^%[A-Z][A-Za-z0-9]*$|^\S+\.(?:gd|tscn|tres|png|ogg|wav|json|res)$|^[A-Z][a-z0-9]+(?:[A-Z][a-z0-9]+)+$|^[A-Z_][A-Z0-9]*_[A-Z0-9_]+$/;
const hasLetters = /[A-Za-z]{2}/;

export function isPlayerText(value) {
  return hasLetters.test(value) && !idLike.test(value) && !pathLike.test(value);
}

export function readRows(text, { fields = [], consts = [] } = {}) {
  const { tokens, masked } = tokenize(text);
  const wanted = new Set(fields);
  const out = [];
  const taken = new Set();
  tokens.forEach((token, index) => {
    if (token.kind !== "string" || !wanted.has(token.value) || !isKey(masked, token)) return;
    const next = tokens[index + 1];
    if (!next || next.kind !== "string") return;
    if (!/^\s*:\s*$/.test(masked.slice(token.end, next.start))) return;
    if (hasLetters.test(next.value)) {
      out.push({ line: next.line, value: next.value });
      taken.add(next.start);
    }
  });
  if (consts.length > 0) {
    const lines = masked.split("\n");
    for (const name of consts) {
      const constRe = new RegExp(`^const ${name}\\b`);
      const startLine = lines.findIndex((row) => constRe.test(row));
      if (startLine < 0) continue;
      let endLine = lines.length;
      for (let i = startLine + 1; i < lines.length; i++) {
        if (/^(?:const|var|func|static|class|enum|signal|@)\b/.test(lines[i])) {
          endLine = i;
          break;
        }
      }
      for (const token of tokens) {
        if (
          token.line <= startLine ||
          token.line > endLine ||
          token.kind !== "string" ||
          taken.has(token.start)
        )
          continue;
        if (isKey(masked, token) || !isPlayerText(token.value)) continue;
        out.push({ line: token.line, value: token.value });
        taken.add(token.start);
      }
    }
  }
  return out.sort((a, b) => a.line - b.line);
}

const shows =
  /\.text\s*\+?=|\b(?:tooltip_text|placeholder_text|title|heading|caption|line|words)\s*\+?=\s*["(]|\btoast\(|\bUiDraw\.label\(|\bChoiceButton\.new\(|\bdraw_string\(|\b_(?:show|say|label|line|text|heading|title|caption|row|note|stamp|plate)\(|\bset_text\(|\badd_item\(|\b(?:lines|out|rows|words|parts|bits)\.append\(|\bLabel\b/;
const debug =
  /\b(?:print|printerr|print_debug|push_warning|push_error|assert|_warn_once|errors\.append|emit_signal|connect|has_method|call_deferred|get_node|find_child|set_meta|get_meta|is_action\w*|has_action)\s*\(/;
const accessBefore =
  /(?:\bget|\bhas|\berase|\bfind|\bbegins_with|\bends_with|\bcontains|\breplace|\bsplit|\bmatch|\bplay|\bglyph|\bdraw|\bicon|\bcolor|\bsound)\s*\(\s*$|\[\s*$|\bin\s*$|==\s*$|!=\s*$/;

export const UI_FIELDS = [
  "words",
  "text",
  "label",
  "title",
  "say",
  "caption",
  "hint",
  "line",
  "note",
  "heading",
];
const keyCap = /^key_[a-z0-9_]+$/;

export function readUi(text) {
  const { tokens, masked } = tokenize(text);
  const lines = masked.split("\n");
  const capLines = new Set(
    tokens.filter((token) => keyCap.test(token.value)).map((token) => token.line),
  );
  const seen = new Set();
  const out = [];
  const add = (line, value) => {
    if (seen.has(`${line}\u0000${value}`)) return;
    seen.add(`${line}\u0000${value}`);
    out.push({ line, value });
  };
  for (const token of tokens) {
    if (token.kind !== "string") continue;
    const row = lines[token.line - 1] ?? "";
    if (!(shows.test(row) || capLines.has(token.line)) || debug.test(row)) continue;
    if (isKey(masked, token) || !isPlayerText(token.value)) continue;
    const lineStart = masked.lastIndexOf("\n", token.start - 1) + 1;
    if (accessBefore.test(masked.slice(lineStart, token.start))) continue;
    add(token.line, token.value);
  }
  const consts = [...masked.matchAll(/^const ([A-Z][A-Z0-9_]*)\s*:?=\s*(?!preload|load)/gm)].map(
    (match) => match[1],
  );
  for (const item of readRows(text, { fields: UI_FIELDS, consts })) add(item.line, item.value);
  return out.sort((a, b) => a.line - b.line);
}

export function parseNames(text) {
  if (Array.isArray(text)) return text;
  if (text && typeof text === "object" && Array.isArray(text.bans)) return text.bans;
  const raw = String(text ?? "");
  const trimmed = raw.trim();
  if (trimmed.startsWith("{") || trimmed.startsWith("[")) {
    const parsed = JSON.parse(trimmed);
    if (Array.isArray(parsed)) return parsed;
    if (parsed && typeof parsed === "object" && Array.isArray(parsed.bans)) return parsed.bans;
  }
  const bans = [];
  for (const row of raw.split("\n")) {
    const cells = row.split("|").map((cell) => cell.trim());
    if (cells.length < 6 || cells[1] === "Thing" || /^-+$/.test(cells[1])) continue;
    for (const match of cells[4].matchAll(/`([^`]+)`/g))
      bans.push({ ban: match[1], thing: cells[1], use: cells[2] });
  }
  return bans;
}

export function parseBoundKeys(text) {
  const letters = new Set([...text.matchAll(/\bKEY_([A-Z])\b/g)].map((match) => match[1]));
  if (letters.size === 0)
    throw new Error(
      "sketch-lint: parsed no KEY_ letters from bindings.gd; W4 cannot check typed keys",
    );
  return letters;
}

const W1_WORDS = ["epic", "powerful", "unleash", "unleashes", "master", "legendary"];
const W2_FILLER = /(?:^|[.!?]\s+)(?:welcome|get ready|good luck|are you sure)\b/i;
const escape = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const wordRes = new Map();
const wordRe = (word) => {
  let re = wordRes.get(word);
  if (!re) {
    re = new RegExp(`(?<![\\w'-])${escape(word).replace(/\\? /g, "\\s+")}(?![\\w'-])`, "i");
    wordRes.set(word, re);
  }
  return re;
};

const plain = (value) =>
  value
    .replace(/%[-+ 0-9.]*[dfxX]/g, "0")
    .replace(/%[-+ 0-9.]*[sc%]/g, "N")
    .replace(/\{[a-z_]+\}/g, "N");

export const CAPS_WORDS = 3;

export function checkW6(value, { voice = false } = {}) {
  const text = plain(value);
  const hits = [];
  if (/[\u2014\u2013]/.test(text)) hits.push("a dash; split into two sentences or use a comma");
  if (/\u00b7/.test(text)) hits.push("a middle-dot chain; one fact per line, or a mark");
  if (/\u2026|\.\.\./.test(text)) hits.push("an ellipsis; end the sentence");
  if (/!/.test(text)) hits.push("an exclamation mark; let the line or the stamp carry it");
  if (/[\u2018\u2019\u201c\u201d]/.test(text)) hits.push("curly quotes; use straight quotes");
  if (voice) return hits;
  if (/:/.test(text.replace(/\d:\d/g, "0")))
    hits.push("a colon after a label or mid-sentence; say it as one sentence");
  const caps = text.match(/(?:\b[A-Z][A-Z'-]*[A-Z]\b[ ]+)+[A-Z][A-Z'-]*[A-Z]\b/g) ?? [];
  const long = caps.find((run) => run.split(/ +/).length > CAPS_WORDS);
  if (long)
    hits.push(
      `capitals past a short mark ("${long}"); ${CAPS_WORDS} words at most, or sentence case`,
    );
  return hits;
}

const W9_CLI_FLAG = /--[a-z][a-z0-9-]*=\S+/;
const W9_GD_FILE = /\b[A-Za-z0-9_/-]+\.gd\b/;
const W9_INTERNAL_SYM = /\b(?:Palette|WorldLook)\.[A-Za-z_][A-Za-z0-9_]*\b|\bpark_[a-z0-9_]+\b/;

export function checkW9(value) {
  const hits = [];
  const flag = value.match(W9_CLI_FLAG);
  if (flag) hits.push(`CLI flag "${flag[0]}" reaches the player; use plain player copy`);
  const gd = value.match(W9_GD_FILE);
  if (gd) hits.push(`internal script "${gd[0]}" reaches the player; use plain player copy`);
  const sym = value.match(W9_INTERNAL_SYM);
  if (sym) hits.push(`internal symbol/ID "${sym[0]}" reaches the player; use plain player copy`);
  return hits;
}

const typedKey = (letters) =>
  new RegExp(
    `(?:^|(?<=\\b(?:hold|press|tap|use|hit)\\s)|(?<=[\\s(]))([${[...letters].join("")}])(?=:|\\s+(?:to|fires|leaves|empties|becomes|opens|closes|turns|winches)\\b|\\s*$|\\s*[,.)])`,
    "g",
  );

export function lintString(file, line, value, { bans, keys, voice = false }) {
  const out = [];
  const text = plain(value);
  for (const word of W1_WORDS)
    if (wordRe(word).test(text))
      out.push(finding("W1", file, line, value, `"${word}" is puffery; name what it does`));
  if (!voice && W2_FILLER.test(text.trim()))
    out.push(finding("W2", file, line, value, "generic filler; cut it, or say what happens"));
  if (wordRe("class").test(text) || wordRe("classes").test(text))
    out.push(finding("W4", file, line, value, '"class" reaches the player; say "pilot" or "tier"'));
  const sentence = /\b[a-z]{2,}\b/.test(text);
  if (sentence) {
    for (const key of text.matchAll(typedKey(keys))) {
      const afterKey = text.slice(key.index + key[0].length);
      const beforeKey = text.slice(0, key.index);
      const isAiPronoun = /^[AI]$/.test(key[1]) && !afterKey.startsWith(":");
      const isDialogueInitial =
        voice && /^\s*[,.)]/.test(afterKey) && !/\b(?:hold|press|tap|use|hit)\s+$/i.test(beforeKey);
      if (!isAiPronoun && !isDialogueInitial) {
        out.push(
          finding(
            "W4",
            file,
            line,
            value,
            `the key "${key[1]}" typed in a sentence; draw its keycap (keys can be rebound)`,
          ),
        );
        break;
      }
    }
  }
  if (
    sentence &&
    /\[[^\]\sA-Za-z]{1,2}\]|\[(?:Esc|Tab|Space|Enter)\]|\b(?:Esc|LMB|RMB|MMB)\b/.test(text)
  )
    out.push(finding("W4", file, line, value, "a key typed as text; draw its keycap"));
  for (const hit of checkW6(value, { voice })) out.push(finding("W6", file, line, value, hit));
  for (const hit of checkW9(value)) out.push(finding("W9", file, line, value, hit));
  for (const { ban, use } of bans)
    if (wordRe(ban).test(text))
      out.push(
        finding(
          "W7",
          file,
          line,
          value,
          `"${ban}" is retired; say "${use.replace(/\s*\(.*$/, "").split(/[.,;]/)[0]}"`,
        ),
      );
  return out;
}

const backButton = /\bChoiceButton\.new\(\s*"([^"]*)"\s*,\s*"([^"]*)"\s*,\s*"([^"]*)"/;
const backIds = new Set(["back", "close", "return"]);

export function lintS8(file, text) {
  if (!text.includes("ChoiceButton.new(")) return [];
  const { masked } = tokenize(text);
  const raw = text.split("\n");
  const out = [];
  masked.split("\n").forEach((row, index) => {
    if (!/ChoiceButton\.new\(/.test(row)) return;
    const match = raw[index].match(backButton);
    if (!match) return;
    const [, id, key, label] = match;
    const isBack = backIds.has(id) || /^(?:Back|Return|Close)\b/.test(label);
    if (isBack && (label !== "Back" || key !== "key_esc")) {
      out.push(
        finding(
          "S8",
          file,
          index + 1,
          label,
          `a Back action is "Back" with the Esc keycap (key_esc), not "${label}" on ${key}`,
        ),
      );
    }
  });
  return out;
}

export function lintS8Text(file, line, value) {
  return /\bEsc to (?:close|leave)\b|^(?:Return|Close)$/i.test(value)
    ? [finding("S8", file, line, value, 'Back is one action: a "Back" button with the Esc keycap')]
    : [];
}

const overtimeWord = /\bovertime\b/i;

export function lintW8(file, text) {
  const { tokens, masked } = tokenize(text);
  const findings = [];
  const blockRe = /^const\s+(?:SEEDS|WORLD_SEEDS)\b[^\n]*\{/gm;
  for (const blockMatch of masked.matchAll(blockRe)) {
    const outerOpen = blockMatch.index + blockMatch[0].lastIndexOf("{");
    let depth = 0;
    let outerClose = masked.length;
    for (let i = outerOpen; i < masked.length; i++) {
      if (masked[i] === "{") depth++;
      else if (masked[i] === "}") {
        depth--;
        if (depth === 0) {
          outerClose = i;
          break;
        }
      }
    }
    let pos = outerOpen + 1;
    while (pos < outerClose) {
      const rowOpen = masked.indexOf("{", pos);
      if (rowOpen < 0 || rowOpen >= outerClose) break;
      let rowDepth = 0;
      let rowClose = outerClose;
      for (let i = rowOpen; i < outerClose; i++) {
        if (masked[i] === "{") rowDepth++;
        else if (masked[i] === "}") {
          rowDepth--;
          if (rowDepth === 0) {
            rowClose = i;
            break;
          }
        }
      }
      const rowTokens = tokens.filter((t) => t.start > rowOpen && t.end <= rowClose);
      let kind = "";
      const copyFields = [];
      for (let j = 0; j < rowTokens.length - 1; j++) {
        const keyTok = rowTokens[j];
        const valTok = rowTokens[j + 1];
        if (keyTok.kind !== "string" || valTok.kind !== "string") continue;
        if (!/^\s*:\s*$/.test(masked.slice(keyTok.end, valTok.start))) continue;
        if (keyTok.value === "kind") kind = valTok.value;
        else if (keyTok.value === "name" || keyTok.value === "text") {
          copyFields.push({ field: keyTok.value, token: valTok });
        }
      }
      if (kind === "run_modifier") {
        for (const { field, token } of copyFields) {
          if (overtimeWord.test(token.value)) {
            findings.push(
              finding(
                "W8",
                file,
                token.line,
                token.value,
                `run_modifier ${field} collides with "Overtime" copy; pick a distinct player-facing modifier name/line`,
              ),
            );
          }
        }
      }
      pos = rowClose + 1;
    }
  }
  return findings;
}

export function lintFile(file, text, source, { bans, keys }) {
  const strings = source.read === "ui" ? readUi(text) : readRows(text, source);
  const findings = [];
  for (const item of strings) {
    findings.push(
      ...lintString(file, item.line, item.value, { bans, keys, voice: source.voice === true }),
    );
    if (source.read === "ui") findings.push(...lintS8Text(file, item.line, item.value));
  }
  if (source.read === "ui") findings.push(...lintS8(file, text));
  return { read: strings.length, findings };
}

export function lintWords({
  sketchDir,
  prefix,
  names,
  bindings,
  sources = SOURCES,
  floor = COVERAGE_FLOOR,
}) {
  const bans = parseNames(names);
  const keys = parseBoundKeys(bindings);
  const all = walkFiles(path.join(sketchDir, "src"), { baseDir: sketchDir }).map((e) => e.rel);
  const findings = [];
  const read = [];
  let total = 0;
  const fileCache = new Map();
  const readCached = (rel) => {
    let text = fileCache.get(rel);
    if (text === undefined) {
      text = readFileSync(path.join(sketchDir, rel), "utf8");
      fileCache.set(rel, text);
    }
    return text;
  };
  for (const source of sources) {
    const matcher = globToRegExp(source.path, { globstar: true });
    const matched = all
      .filter((rel) => matcher.test(rel) && !(source.exclude ?? []).includes(rel))
      .sort();
    if (matched.length === 0) {
      findings.push(
        finding(
          "COVERAGE",
          `${prefix}/${source.path}`,
          1,
          source.path,
          "a source in SOURCES matches no file; fix the path or drop the row",
        ),
      );
    }
    let count = 0;
    for (const rel of matched) {
      const fileText = readCached(rel);
      const result = lintFile(`${prefix}/${rel}`, fileText, source, { bans, keys });
      count += result.read;
      findings.push(...result.findings);
      if (rel === "src/core/shift_board.gd") {
        findings.push(...lintW8(`${prefix}/${rel}`, fileText));
      }
    }
    read.push({
      source: `${source.path} ${source.read}${source.voice ? " voice" : ""}${source.fields?.length ? ` ${source.fields.join(",")}` : ""}`,
      count,
    });
    total += count;
  }
  if (total < floor)
    findings.push(
      finding(
        "COVERAGE",
        `${prefix}/src`,
        1,
        String(total),
        `read ${total} player strings, under the floor of ${floor}; a reader or a source has gone quiet`,
      ),
    );
  return { findings, read, total };
}
