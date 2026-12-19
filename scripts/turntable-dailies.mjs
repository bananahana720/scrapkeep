#!/usr/bin/env node

import { spawn, spawnSync } from "node:child_process";
import {
  closeSync,
  copyFileSync,
  existsSync,
  mkdirSync,
  openSync,
  readFileSync,
  realpathSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { makeRunId, REPO_ROOT, whichTool } from "./dev-console.mjs";
import { PERF_LOCK, queuedReadings, sharedLockCommand } from "./gauntlet/eyes.mjs";
import { decodePng, encodeRgbPng, toRec709GreyscaleRgb } from "./visual-qa-pack.mjs";

export const CRUSHED_LUMA_THRESHOLD = 0.04;
export const BLOWN_LUMA_THRESHOLD = 0.96;
export const CRUSHED_SHARE_FLAG = 0.05;
export const BLOWN_SHARE_FLAG = 0.05;
export const FLAT_SPREAD_FLAG = 0.25;
export const LOW_SEPARATION_FLAG = 0.12;
export const SUBJECT_BG_DIST = 12;
export const STUDIO_BORDER_FRAC = 0.06;
export const FLOOR_CHROMA_MAX = 10;
export const FLOOR_MASK_DIST = 8;
export const FLOOR_MIN_LUMA_GAP = 0.015;
export const FLOOR_MAX_LUMA_GAP = 0.24;
export const FLOOR_HORIZON_FRAC = 0.33;
export const FLOOR_UPPER_CHECK_FRAC = 0.25;
export const FLOOR_FLAT_NEIGHBOR_DIFF = 4;
export const FLOOR_MIN_WIDTH_SPAN_FRAC = 0.55;
export const FLOOR_MAX_UPPER_SHARE = 0.01;
export const DEFAULT_JOBS = 3;
export const MAX_JOBS = 6;
export const TURNTABLE_YAWS = [0, 45, 90, 135, 180, 225, 270, 315];
export const ACTOR_TILE_W = 426;
export const ACTOR_TILE_H = 240;
export const SPACE_TILE_W = 480;
export const SPACE_TILE_H = 270;
export const UI_SIZE = "1920x1080";
export const ACTOR_SIZE = "1280x720";

export const FLAG_REASONS = {
  flat: `Value spread (p98 - p2) is narrower than ${FLAT_SPREAD_FLAG.toFixed(2)}`,
  crushed: `More than ${(CRUSHED_SHARE_FLAG * 100).toFixed(0)}% of pixels sit below ${CRUSHED_LUMA_THRESHOLD.toFixed(2)} luma`,
  blown: `More than ${(BLOWN_SHARE_FLAG * 100).toFixed(0)}% of pixels sit above ${BLOWN_LUMA_THRESHOLD.toFixed(2)} luma`,
  low_separation: `Subject median luma separates from backdrop median by less than ${LOW_SEPARATION_FLAG.toFixed(2)}`,
};

const KIND_ORDER = [
  "spaces",
  "pilots",
  "enemies",
  "affixes",
  "wardens",
  "bosses",
  "actives",
  "ui_screens",
];

const KIND_ALIASES = {
  space: "spaces",
  spaces: "spaces",
  pilot: "pilots",
  pilots: "pilots",
  enemy: "enemies",
  enemies: "enemies",
  affix: "affixes",
  affixes: "affixes",
  warden: "wardens",
  wardens: "wardens",
  boss: "bosses",
  bosses: "bosses",
  active: "actives",
  actives: "actives",
  ui: "ui_screens",
  ui_screen: "ui_screens",
  ui_screens: "ui_screens",
};

const SRGB_TO_LINEAR_LUT = (() => {
  const lut = new Float64Array(256);
  for (let i = 0; i < 256; i++) {
    const c = i / 255;
    lut[i] = c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
  }
  return lut;
})();

export function srgbByteToLinear(byte) {
  const idx = Math.max(0, Math.min(255, Math.round(byte)));
  return SRGB_TO_LINEAR_LUT[idx];
}

export function linearToSrgb(v) {
  const clamped = v <= 0 ? 0 : v >= 1 ? 1 : v;
  return clamped <= 0.0031308 ? clamped * 12.92 : 1.055 * clamped ** (1 / 2.4) - 0.055;
}

export function rec709LinearY(rByte, gByte, bByte) {
  return (
    0.2126 * srgbByteToLinear(rByte) +
    0.7152 * srgbByteToLinear(gByte) +
    0.0722 * srgbByteToLinear(bByte)
  );
}

export function rec709DisplayLuma(rByte, gByte, bByte) {
  return linearToSrgb(rec709LinearY(rByte, gByte, bByte));
}

function round4(n) {
  return Number(n.toFixed(4));
}

function quantileFromHist(hist, total, q) {
  if (total <= 0) return 0;
  const target = q * (total - 1);
  const lo = Math.floor(target);
  const hi = Math.ceil(target);
  let acc = 0;
  let loBin = 0;
  let hiBin = 0;
  let gotLo = false;
  for (let i = 0; i < hist.length; i++) {
    acc += hist[i];
    if (!gotLo && acc > lo) {
      loBin = i;
      gotLo = true;
    }
    if (acc > hi) {
      hiBin = i;
      break;
    }
  }
  const frac = target - lo;
  return (loBin + (hiBin - loBin) * frac) / (hist.length - 1);
}

export function evaluateLumaFlags({ spread, crushed, blown, separation }) {
  const flags = [];
  const flag_reasons = {};
  if (spread < FLAT_SPREAD_FLAG) {
    flags.push("flat");
    flag_reasons.flat = `${FLAG_REASONS.flat} (got ${round4(spread)})`;
  }
  if (crushed > CRUSHED_SHARE_FLAG) {
    flags.push("crushed");
    flag_reasons.crushed = `${FLAG_REASONS.crushed} (got ${round4(crushed)})`;
  }
  if (blown > BLOWN_SHARE_FLAG) {
    flags.push("blown");
    flag_reasons.blown = `${FLAG_REASONS.blown} (got ${round4(blown)})`;
  }
  if (separation !== null && separation !== undefined && separation < LOW_SEPARATION_FLAG) {
    flags.push("low_separation");
    flag_reasons.low_separation = `${FLAG_REASONS.low_separation} (got ${round4(separation)})`;
  }
  return { flags, flag_reasons };
}

function estimateStudioWallRgb(width, height, rgb) {
  const rHist = new Uint32Array(256);
  const gHist = new Uint32Array(256);
  const bHist = new Uint32Array(256);
  const bw = Math.max(1, Math.floor(width * STUDIO_BORDER_FRAC));
  const bh = Math.max(1, Math.floor(height * STUDIO_BORDER_FRAC));
  const upperBandH = Math.max(bh, Math.floor(height * FLOOR_UPPER_CHECK_FRAC));
  let count = 0;
  for (let y = 0; y < upperBandH; y++) {
    const inTop = y < bh;
    for (let x = 0; x < width; x++) {
      if (!inTop && x >= bw && x < width - bw) continue;
      const p = (y * width + x) * 3;
      rHist[rgb[p]]++;
      gHist[rgb[p + 1]]++;
      bHist[rgb[p + 2]]++;
      count++;
    }
  }
  return [
    Math.round(quantileFromHist(rHist, count, 0.5) * 255),
    Math.round(quantileFromHist(gHist, count, 0.5) * 255),
    Math.round(quantileFromHist(bHist, count, 0.5) * 255),
  ];
}

export function estimateStudioFloorMask(width, height, rgb, wallBg) {
  const wallChroma =
    Math.max(wallBg[0], wallBg[1], wallBg[2]) - Math.min(wallBg[0], wallBg[1], wallBg[2]);
  if (wallChroma > FLOOR_CHROMA_MAX) return null;

  const wallLuma = rec709DisplayLuma(wallBg[0], wallBg[1], wallBg[2]);
  const lowerStartY = Math.floor(height * FLOOR_HORIZON_FRAC);
  const upperEndY = Math.max(1, Math.floor(height * FLOOR_UPPER_CHECK_FRAC));
  const binCount = new Uint32Array(64);
  const sumR = new Float64Array(64);
  const sumG = new Float64Array(64);
  const sumB = new Float64Array(64);
  const minX = new Int32Array(64).fill(width);
  const maxX = new Int32Array(64).fill(-1);
  const minY = new Int32Array(64).fill(height);

  for (let y = lowerStartY; y < height - 1; y++) {
    for (let x = 0; x < width - 1; x++) {
      const p = (y * width + x) * 3;
      const r = rgb[p];
      const g = rgb[p + 1];
      const b = rgb[p + 2];
      if (Math.max(r, g, b) - Math.min(r, g, b) > FLOOR_CHROMA_MAX) continue;
      if (Math.hypot(r - wallBg[0], g - wallBg[1], b - wallBg[2]) <= SUBJECT_BG_DIST) continue;
      const gap = wallLuma - rec709DisplayLuma(r, g, b);
      if (gap < FLOOR_MIN_LUMA_GAP || gap > FLOOR_MAX_LUMA_GAP) continue;

      const pr = p + 3;
      const pd = p + width * 3;
      if (
        Math.abs(r - rgb[pr]) > FLOOR_FLAT_NEIGHBOR_DIFF ||
        Math.abs(g - rgb[pr + 1]) > FLOOR_FLAT_NEIGHBOR_DIFF ||
        Math.abs(b - rgb[pr + 2]) > FLOOR_FLAT_NEIGHBOR_DIFF ||
        Math.abs(r - rgb[pd]) > FLOOR_FLAT_NEIGHBOR_DIFF ||
        Math.abs(g - rgb[pd + 1]) > FLOOR_FLAT_NEIGHBOR_DIFF ||
        Math.abs(b - rgb[pd + 2]) > FLOOR_FLAT_NEIGHBOR_DIFF
      ) {
        continue;
      }

      const bin = Math.min(63, Math.floor((r + g + b) / 12));
      binCount[bin]++;
      sumR[bin] += r;
      sumG[bin] += g;
      sumB[bin] += b;
      if (x < minX[bin]) minX[bin] = x;
      if (x > maxX[bin]) maxX[bin] = x;
      if (y < minY[bin]) minY[bin] = y;
    }
  }

  let bestBin = -1;
  let bestCount = 0;
  for (let i = 0; i < 64; i++) {
    if (binCount[i] > bestCount) {
      bestCount = binCount[i];
      bestBin = i;
    }
  }
  const minPixels = Math.max(16, Math.floor(width * height * 0.02));
  if (bestBin < 0 || bestCount < minPixels) return null;
  const spanFrac = (maxX[bestBin] - minX[bestBin] + 1) / Math.max(1, width);
  if (spanFrac < FLOOR_MIN_WIDTH_SPAN_FRAC) return null;

  const floorRgb = [
    Math.round(sumR[bestBin] / bestCount),
    Math.round(sumG[bestBin] / bestCount),
    Math.round(sumB[bestBin] / bestCount),
  ];

  let upperMatches = 0;
  for (let y = 0; y < upperEndY; y++) {
    for (let x = 0; x < width; x++) {
      const p = (y * width + x) * 3;
      const r = rgb[p];
      const g = rgb[p + 1];
      const b = rgb[p + 2];
      if (Math.max(r, g, b) - Math.min(r, g, b) > FLOOR_CHROMA_MAX) continue;
      if (Math.hypot(r - floorRgb[0], g - floorRgb[1], b - floorRgb[2]) <= FLOOR_MASK_DIST) {
        upperMatches++;
      }
    }
  }
  if (upperMatches / (width * upperEndY) > FLOOR_MAX_UPPER_SHARE) return null;

  return {
    rgb: floorRgb,
    minY: Math.max(lowerStartY, minY[bestBin] - 2),
  };
}

function isStudioFloorPixel(r, g, b, y, wallBg, floorMask) {
  if (!floorMask || y < floorMask.minY) return false;
  if (Math.max(r, g, b) - Math.min(r, g, b) > FLOOR_CHROMA_MAX) return false;
  const fr = floorMask.rgb;
  if (Math.hypot(r - fr[0], g - fr[1], b - fr[2]) <= FLOOR_MASK_DIST) return true;
  const tol = 6;
  return (
    r >= fr[0] - tol &&
    r <= wallBg[0] + tol &&
    g >= fr[1] - tol &&
    g <= wallBg[1] + tol &&
    b >= fr[2] - tol &&
    b <= wallBg[2] + tol
  );
}

export function computeFramesLuma(decodedFrames, { studioFrameCount = 0 } = {}) {
  const bins = 1024;
  const hist = new Uint32Array(bins);
  const bgHist = new Uint32Array(bins);
  const fgHist = new Uint32Array(bins);
  let total = 0;
  let crushedCount = 0;
  let blownCount = 0;
  let bgCount = 0;
  let fgCount = 0;

  for (let f = 0; f < decodedFrames.length; f++) {
    const frame = decodedFrames[f];
    const { width, height, rgb } = frame;
    const isStudio = f < studioFrameCount;
    const bg = isStudio ? estimateStudioWallRgb(width, height, rgb) : null;
    const floorMask = isStudio && bg ? estimateStudioFloorMask(width, height, rgb, bg) : null;
    for (let y = 0; y < height; y++) {
      for (let x = 0; x < width; x++) {
        const i = (y * width + x) * 3;
        const r = rgb[i];
        const g = rgb[i + 1];
        const b = rgb[i + 2];
        const luma = rec709DisplayLuma(r, g, b);
        const bin = Math.max(0, Math.min(bins - 1, Math.round(luma * (bins - 1))));
        hist[bin]++;
        total++;
        if (luma < CRUSHED_LUMA_THRESHOLD) crushedCount++;
        if (luma > BLOWN_LUMA_THRESHOLD) blownCount++;
        if (isStudio && bg) {
          const dist = Math.hypot(r - bg[0], g - bg[1], b - bg[2]);
          if (dist <= SUBJECT_BG_DIST) {
            bgHist[bin]++;
            bgCount++;
          } else if (!isStudioFloorPixel(r, g, b, y, bg, floorMask)) {
            fgHist[bin]++;
            fgCount++;
          }
        }
      }
    }
  }

  const p2 = round4(quantileFromHist(hist, total, 0.02));
  const p50 = round4(quantileFromHist(hist, total, 0.5));
  const p98 = round4(quantileFromHist(hist, total, 0.98));
  const spread = round4(p98 - p2);
  const crushed = total > 0 ? round4(crushedCount / total) : 0;
  const blown = total > 0 ? round4(blownCount / total) : 0;

  let separation = null;
  if (studioFrameCount > 0 && bgCount > 0) {
    if (fgCount === 0) {
      separation = 0;
    } else {
      const bgMed = quantileFromHist(bgHist, bgCount, 0.5);
      const fgMed = quantileFromHist(fgHist, fgCount, 0.5);
      separation = round4(Math.abs(fgMed - bgMed));
    }
  }

  const { flags, flag_reasons } = evaluateLumaFlags({ spread, crushed, blown, separation });
  return { p2, p50, p98, spread, crushed, blown, separation, flags, flag_reasons };
}

export function computeBufferLuma(width, height, rgb, { isStudio = false } = {}) {
  return computeFramesLuma([{ width, height, rgb }], { studioFrameCount: isStudio ? 1 : 0 });
}

export function writeGreyscaleCompanion(srcPngPath, outGreyPath) {
  const decoded = decodePng(readFileSync(srcPngPath));
  const greyRgb = toRec709GreyscaleRgb(decoded.rgb);
  mkdirSync(path.dirname(outGreyPath), { recursive: true });
  writeFileSync(outGreyPath, encodeRgbPng(decoded.width, decoded.height, greyRgb));
  return { width: decoded.width, height: decoded.height };
}

export function sanitizeId(id) {
  return String(id).replace(/[^a-zA-Z0-9._-]+/g, "_");
}

export function assertHeadlessGamescope({
  platform = process.platform,
  findTool = whichTool,
} = {}) {
  if (platform !== "linux") return null;
  const gamescope = findTool("gamescope");
  if (!gamescope) {
    throw new Error(
      "turntable-dailies requires headless 'gamescope' on PATH on Linux (refusing xvfb-run or --windowed fallback).",
    );
  }
  return gamescope;
}

export function makeScratchHomeRoot(repoRoot = REPO_ROOT, runId = makeRunId("dailies")) {
  return path.join(repoRoot, "artifacts", "local", "turntable-dailies-work", runId);
}

export function parseOnlySpec(onlyValues) {
  const filters = [];
  for (const raw of onlyValues) {
    for (const piece of String(raw).split(",")) {
      const trimmed = piece.trim();
      if (!trimmed) continue;
      const idx = trimmed.indexOf(":");
      if (idx === -1) {
        const normKind = KIND_ALIASES[trimmed.toLowerCase()] ?? trimmed.toLowerCase();
        filters.push({ kind: normKind, id: null, raw: trimmed });
      } else {
        const rawKind = trimmed.slice(0, idx).trim().toLowerCase();
        const id = trimmed.slice(idx + 1).trim();
        const normKind = KIND_ALIASES[rawKind] ?? rawKind;
        filters.push({ kind: normKind, id, raw: trimmed });
      }
    }
  }
  return filters;
}

export function resolveSelectedSubjects(catalog, onlyFilters = []) {
  const all = [];
  for (const kind of KIND_ORDER) {
    const rows = Array.isArray(catalog[kind]) ? catalog[kind] : [];
    for (const row of rows) {
      all.push({ kind, ...row });
    }
  }
  if (onlyFilters.length === 0) {
    return { selected: all, missing: [] };
  }
  const byKey = new Map();
  for (const item of all) {
    byKey.set(`${item.kind}:${item.id}`, item);
  }
  const picked = [];
  const pickedKeys = new Set();
  const missing = [];
  for (const filter of onlyFilters) {
    if (!KIND_ORDER.includes(filter.kind)) {
      missing.push({
        kind: filter.kind,
        id: filter.id ?? "*",
        error: `Unknown subject kind "${filter.kind}"`,
      });
      continue;
    }
    if (filter.id === null) {
      const matching = all.filter((s) => s.kind === filter.kind);
      if (matching.length === 0) {
        missing.push({
          kind: filter.kind,
          id: "*",
          error: `No subjects found for kind "${filter.kind}"`,
        });
      }
      for (const s of matching) {
        const key = `${s.kind}:${s.id}`;
        if (!pickedKeys.has(key)) {
          pickedKeys.add(key);
          picked.push(s);
        }
      }
    } else {
      const key = `${filter.kind}:${filter.id}`;
      const found = byKey.get(key);
      if (!found) {
        missing.push({
          kind: filter.kind,
          id: filter.id,
          error: `Unknown subject "${filter.kind}:${filter.id}" (not present in game catalog)`,
        });
      } else if (!pickedKeys.has(key)) {
        pickedKeys.add(key);
        picked.push(found);
      }
    }
  }
  return { selected: picked, missing };
}

function escapeHtml(text) {
  return String(text ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

export function summarizeManifest(manifest) {
  const byKind = {};
  const flagCounts = { flat: 0, crushed: 0, blown: 0, low_separation: 0 };
  for (const s of manifest.subjects) {
    if (!byKind[s.kind]) {
      byKind[s.kind] = { ok: 0, total: 0, failed: [] };
    }
    byKind[s.kind].total++;
    if (s.ok) byKind[s.kind].ok++;
    else byKind[s.kind].failed.push({ id: s.id, error: s.error });
    for (const flag of s.luma?.flags ?? []) {
      flagCounts[flag] = (flagCounts[flag] ?? 0) + 1;
    }
  }
  return { byKind, flagCounts };
}

export function buildIndexHtml(manifest) {
  const { byKind, flagCounts } = summarizeManifest(manifest);
  const kinds = KIND_ORDER.filter((k) => byKind[k]).concat(
    Object.keys(byKind).filter((k) => !KIND_ORDER.includes(k)),
  );
  const summaryRows = kinds
    .map(
      (k) =>
        `<tr><td>${escapeHtml(k)}</td><td>${byKind[k].ok} / ${byKind[k].total}</td><td>${byKind[k].failed.length}</td></tr>`,
    )
    .join("");
  const flagSummary = Object.entries(flagCounts)
    .map(([k, v]) => `<span class="chip">${escapeHtml(k)}: ${v}</span>`)
    .join(" ");

  const sections = kinds
    .map((kind) => {
      const cards = manifest.subjects
        .filter((s) => s.kind === kind)
        .map((s) => {
          if (!s.ok) {
            return `<article class="card failed"><h3>${escapeHtml(s.id)} <span class="badge err">FAIL</span></h3><p class="err-msg">${escapeHtml(s.error)}</p></article>`;
          }
          const l = s.luma ?? {};
          const flags = (l.flags ?? [])
            .map((f) => {
              const reason = l.flag_reasons?.[f] ?? f;
              return `<span class="badge warn" title="${escapeHtml(reason)}">${escapeHtml(f)}</span>`;
            })
            .join(" ");
          const stats = [
            `p2 ${l.p2 ?? "-"}`,
            `p50 ${l.p50 ?? "-"}`,
            `p98 ${l.p98 ?? "-"}`,
            `spread ${l.spread ?? "-"}`,
            `crushed ${l.crushed ?? "-"}`,
            `blown ${l.blown ?? "-"}`,
            l.separation !== null && l.separation !== undefined ? `sep ${l.separation}` : null,
          ]
            .filter(Boolean)
            .join(" | ");
          const relSheet = escapeHtml(s.sheet);
          const relGrey = escapeHtml(s.grey);
          return `<article class="card">
  <h3>${escapeHtml(s.id)} ${flags || '<span class="badge ok">OK</span>'}</h3>
  <div class="pair">
    <a href="${relSheet}"><img loading="lazy" src="${relSheet}" alt="${escapeHtml(s.kind)}:${escapeHtml(s.id)} color"/></a>
    <a href="${relGrey}"><img loading="lazy" src="${relGrey}" alt="${escapeHtml(s.kind)}:${escapeHtml(s.id)} rec709 grey"/></a>
  </div>
  <p class="meta">${escapeHtml(stats)}</p>
</article>`;
        })
        .join("\n");
      return `<section id="${escapeHtml(kind)}"><h2>${escapeHtml(kind)} (${byKind[kind].ok}/${byKind[kind].total})</h2><div class="grid">${cards}</div></section>`;
    })
    .join("\n");

  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"/>
<title>Scrapkeep Dailies — ${escapeHtml(manifest.sha)}</title>
<style>
  body { font-family: system-ui, sans-serif; background: #14171a; color: #e6eaee; margin: 24px; }
  header { margin-bottom: 20px; border-bottom: 1px solid #2d333b; padding-bottom: 14px; }
  nav { display: flex; gap: 12px; flex-wrap: wrap; margin: 12px 0; }
  nav a { color: #8ec5ff; text-decoration: none; }
  table { border-collapse: collapse; margin-top: 8px; }
  th, td { border: 1px solid #2d333b; padding: 4px 10px; text-align: left; }
  .chip { display: inline-block; background: #22272e; border: 1px solid #373e47; padding: 2px 8px; border-radius: 4px; margin-right: 6px; font-size: 13px; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(560px, 1fr)); gap: 14px; }
  .card { background: #1c2128; border: 1px solid #2d333b; border-radius: 6px; padding: 10px; }
  .card.failed { border-color: #d9534f; }
  .pair { display: grid; grid-template-columns: 1fr 1fr; gap: 6px; }
  .pair img { width: 100%; height: auto; display: block; border-radius: 3px; background: #0d1117; }
  h3 { margin: 0 0 8px; font-size: 15px; display: flex; align-items: center; gap: 6px; flex-wrap: wrap; }
  .meta { margin: 6px 0 0; font-family: ui-monospace, monospace; font-size: 12px; color: #9aa5b1; }
  .badge { font-size: 11px; padding: 1px 6px; border-radius: 3px; font-weight: 600; }
  .badge.ok { background: #238636; color: #fff; }
  .badge.warn { background: #9e6a03; color: #fff; }
  .badge.err { background: #da3633; color: #fff; }
  .err-msg { color: #ff8b88; font-family: ui-monospace, monospace; font-size: 12px; white-space: pre-wrap; }
</style>
</head>
<body>
<header>
  <h1>Scrapkeep Turntable Dailies</h1>
  <p>SHA: <code>${escapeHtml(manifest.sha)}</code> | Generated: <code>${escapeHtml(manifest.generated)}</code></p>
  <div>${flagSummary}</div>
  <table><thead><tr><th>Kind</th><th>Captured</th><th>Failed</th></tr></thead><tbody>${summaryRows}</tbody></table>
  <nav>${kinds.map((k) => `<a href="#${escapeHtml(k)}">${escapeHtml(k)}</a>`).join("")}</nav>
</header>
${sections}
</body>
</html>
`;
}

function currentGitSha(root = REPO_ROOT) {
  const res = spawnSync("git", ["rev-parse", "--short=9", "HEAD"], {
    cwd: root,
    encoding: "utf8",
  });
  return res.status === 0 ? res.stdout.trim() : "unknown";
}

function sleepAsync(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export async function waitForQueuedReadingsAsync(
  lock,
  {
    waitS = 3600,
    table = () => (existsSync("/proc/locks") ? readFileSync("/proc/locks", "utf8") : ""),
    now = Date.now,
    pauseMs = 1500,
    ahead = null,
  } = {},
) {
  closeSync(openSync(lock, "a"));
  const file = statSync(lock);
  const deadline = now() + waitS * 1000;
  const target = ahead ?? queuedReadings(table(), file);
  for (;;) {
    const queued = queuedReadings(table(), file);
    if (![...target].some((pid) => queued.has(pid))) break;
    if (now() >= deadline) throw new Error(`a perf reading stayed queued on ${lock} for ${waitS}s`);
    await sleepAsync(pauseMs);
  }
  return Math.max(1, Math.ceil((deadline - now()) / 1000));
}

async function runDevConsole(args, { lock = false, nice = true, timeoutMs = 600_000 } = {}) {
  const devConsole = path.join(REPO_ROOT, "scripts", "dev-console.mjs");
  let command = process.execPath;
  let cmdArgs = [devConsole, ...args];
  if (nice) {
    cmdArgs = ["-n", "10", command, ...cmdArgs];
    command = "nice";
  }
  if (lock) {
    const waitS = await waitForQueuedReadingsAsync(PERF_LOCK, { waitS: 3600 });
    const wrapped = sharedLockCommand(command, cmdArgs, { lock: PERF_LOCK, waitS });
    command = wrapped.command;
    cmdArgs = wrapped.args;
  }
  return new Promise((resolve) => {
    const child = spawn(command, cmdArgs, {
      cwd: REPO_ROOT,
      stdio: ["ignore", "pipe", "pipe"],
    });
    let stdout = "";
    let stderr = "";
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      try {
        child.kill("SIGTERM");
      } catch {}
      setTimeout(() => {
        try {
          child.kill("SIGKILL");
        } catch {}
      }, 2000).unref();
    }, timeoutMs);
    child.stdout.on("data", (d) => {
      stdout += d;
    });
    child.stderr.on("data", (d) => {
      stderr += d;
    });
    child.on("close", (code) => {
      clearTimeout(timer);
      resolve({ status: timedOut ? 124 : (code ?? 1), stdout, stderr, timedOut });
    });
  });
}

async function fetchCatalog(workRoot, homeRoot, { lock = false } = {}) {
  const catDir = path.join(workRoot, "catalog");
  const catHome = path.join(homeRoot, "catalog", "home");
  mkdirSync(catDir, { recursive: true });
  const res = await runDevConsole(
    [
      "run",
      "catalog; quit",
      "--headless",
      "--home",
      catHome,
      "--out",
      catDir,
      "--timeout",
      "120000",
    ],
    { lock, nice: true, timeoutMs: 150_000 },
  );
  const receiptPath = path.join(catDir, "receipt.json");
  let receipt = null;
  if (existsSync(receiptPath)) {
    try {
      receipt = JSON.parse(readFileSync(receiptPath, "utf8"));
    } catch {
      receipt = null;
    }
  }
  const catStep = receipt?.steps?.find((s) => s && s.cmd === "catalog" && s.ok);
  if (!catStep?.data) {
    throw new Error(
      `Failed to read catalog from dev-console (exit ${res.status}): ${(res.stderr || res.stdout).slice(-600)}`,
    );
  }
  return catStep.data;
}

function shotStem(subject, tag) {
  return `${subject.kind}_${sanitizeId(subject.id)}_${tag}`;
}

function composeContactSheet({ title, tilePaths, tileLabels, outPath, cols, tileW, tileH }) {
  mkdirSync(path.dirname(outPath), { recursive: true });
  const args = ["montage"];
  for (let i = 0; i < tilePaths.length; i++) {
    args.push("-label", tileLabels[i], tilePaths[i]);
  }
  args.push(
    "-tile",
    `${cols}x`,
    "-geometry",
    `${tileW}x${tileH}+4+4`,
    "-background",
    "#181b1f",
    "-fill",
    "#e6eaee",
    "-pointsize",
    "15",
    "-title",
    title,
    "-depth",
    "8",
    `PNG24:${outPath}`,
  );
  const res = spawnSync("magick", args, { encoding: "utf8" });
  if (res.status !== 0) {
    throw new Error(`magick montage failed (${res.status}): ${(res.stderr || res.stdout).trim()}`);
  }
}

export function subjectCommands(subject) {
  const shots = [];
  const cmds = [];
  if (subject.kind === "spaces") {
    const compass = [
      ["north", 0, -28],
      ["east", 90, -28],
      ["south", 180, -28],
      ["west", 270, -28],
      ["overhead", 0, -82],
    ];
    let target = "landmark";
    let dist = subject.radius ?? 90;
    let eyeSetup = ["vantage player 25 -8 8 55", "wait 2"];
    if (subject.space_type === "park") {
      cmds.push(
        `stage ${subject.stage}`,
        "wait 12",
        "calm on",
        "warp spawn",
        "time 0",
        "hud off",
        "look shipped",
      );
      target = "landmark";
      dist = 120;
      eyeSetup = ["vantage ball_eye 58", "wait 2"];
    } else if (subject.space_type === "arena") {
      cmds.push(
        `stage ${subject.stage}`,
        "wait 8",
        "calm on",
        "boss",
        "wait 16",
        "hud off",
        "look shipped",
      );
      target = "arena";
      dist = 76;
      eyeSetup = ["vantage arena 25 -8 12 58", "wait 2"];
    } else if (subject.space_type === "camp") {
      cmds.push(
        "vantage off",
        "crater off",
        "ui off",
        "camp on",
        "wait 14",
        "hud off",
        "look shipped",
      );
      target = "camp";
      dist = 72;
      eyeSetup = ["vantage camp 0 -6 14 58", "wait 2"];
    } else if (subject.space_type === "crater") {
      cmds.push("vantage off", "camp off", "crater on", "wait 8", "hud off", "look shipped");
      target = "crater";
      dist = 260;
      eyeSetup = ["vantage crater_eye 58", "wait 2"];
    }
    for (const [label, yaw, pitch] of compass) {
      const stem = shotStem(subject, label);
      cmds.push(`vantage ${target} ${yaw} ${pitch} ${dist} 55`, "wait 1", `shot ${stem}`);
      shots.push({ tag: label, stem, isStudio: false });
    }
    const eyeStem = shotStem(subject, "ball_eye");
    cmds.push(...eyeSetup, `shot ${eyeStem}`, "vantage off");
    if (subject.space_type === "park") cmds.push("time 1");
    if (subject.space_type === "crater") cmds.push("crater off");
    if (subject.space_type === "camp") cmds.push("camp off");
    shots.push({ tag: "ball_eye", stem: eyeStem, isStudio: false });
    return { cmds, shots, isActor: false, size: ACTOR_SIZE };
  }

  if (subject.kind === "ui_screens") {
    const stem = shotStem(subject, "screen");
    cmds.push(`ui ${subject.id}`, "wait 14", `shot ${stem}`);
    shots.push({ tag: subject.id, stem, isStudio: false });
    return { cmds, shots, isActor: false, size: UI_SIZE };
  }

  if (subject.kind === "pilots") {
    cmds.push(
      "studio off",
      "vantage off",
      "time 1",
      "ui title",
      "wait 3",
      `pilot ${subject.id}`,
      "until play 180",
      "wait 4",
      "kit take",
      "wait 4",
      "calm on",
      "god on",
      "time 0",
      "hud off",
      "look shipped",
    );
    const worldStem = shotStem(subject, "world");
    cmds.push("vantage player 25 -14 6.5 48", "wait 2", `shot ${worldStem}`);
    cmds.push("vantage off", "studio on player", "wait 2");
    for (const yaw of TURNTABLE_YAWS) {
      const stem = shotStem(subject, `y${String(yaw).padStart(3, "0")}`);
      cmds.push(`studio yaw ${yaw}`, "wait 1", `shot ${stem}`);
      shots.push({ tag: `${yaw}deg`, stem, isStudio: true });
    }
    cmds.push("studio off", "time 1");
    shots.push({ tag: "in_world", stem: worldStem, isStudio: false });
    return { cmds, shots, isActor: true, size: ACTOR_SIZE };
  }

  if (subject.kind === "enemies") {
    cmds.push(
      "studio off",
      "vantage off",
      "time 1",
      "clear hard",
      "wait 2",
      `spawn ${subject.id} 1`,
      "wait 3",
      "time 0",
      "hud off",
      "look shipped",
    );
    const worldStem = shotStem(subject, "world");
    cmds.push("vantage enemy 35 -16 14 48", "wait 2", `shot ${worldStem}`);
    cmds.push("vantage off", `studio on enemy ${subject.id}`, "wait 2");
    for (const yaw of TURNTABLE_YAWS) {
      const stem = shotStem(subject, `y${String(yaw).padStart(3, "0")}`);
      cmds.push(`studio yaw ${yaw}`, "wait 1", `shot ${stem}`);
      shots.push({ tag: `${yaw}deg`, stem, isStudio: true });
    }
    cmds.push("studio off", "time 1", "clear hard", "wait 1");
    shots.push({ tag: "in_world", stem: worldStem, isStudio: false });
    return { cmds, shots, isActor: true, size: ACTOR_SIZE };
  }

  if (subject.kind === "affixes") {
    const host = "plated_brute";
    cmds.push(
      "studio off",
      "vantage off",
      "time 1",
      "clear hard",
      "wait 2",
      `spawn ${host} 1 ${subject.id}`,
      "wait 3",
      "time 0",
      "hud off",
      "look shipped",
    );
    const worldStem = shotStem(subject, "world");
    cmds.push("vantage enemy 35 -16 14 48", "wait 2", `shot ${worldStem}`);
    cmds.push("vantage off", `studio on enemy ${host}`, "wait 2");
    for (const yaw of TURNTABLE_YAWS) {
      const stem = shotStem(subject, `y${String(yaw).padStart(3, "0")}`);
      cmds.push(`studio yaw ${yaw}`, "wait 1", `shot ${stem}`);
      shots.push({ tag: `${yaw}deg`, stem, isStudio: true });
    }
    cmds.push("studio off", "time 1", "clear hard", "wait 1");
    shots.push({ tag: "in_world", stem: worldStem, isStudio: false });
    return { cmds, shots, isActor: true, size: ACTOR_SIZE };
  }

  if (subject.kind === "wardens") {
    cmds.push(
      "studio off",
      "vantage off",
      "time 1",
      "clear hard",
      `stage ${subject.stage}`,
      "wait 10",
      "calm on",
      "spawn warden 1",
      "wait 4",
      "time 0",
      "hud off",
      "look shipped",
    );
    const worldStem = shotStem(subject, "world");
    cmds.push("vantage enemy 35 -16 22 48", "wait 2", `shot ${worldStem}`);
    cmds.push("vantage off", "studio on enemy warden", "wait 2");
    for (const yaw of TURNTABLE_YAWS) {
      const stem = shotStem(subject, `y${String(yaw).padStart(3, "0")}`);
      cmds.push(`studio yaw ${yaw}`, "wait 1", `shot ${stem}`);
      shots.push({ tag: `${yaw}deg`, stem, isStudio: true });
    }
    cmds.push("studio off", "time 1", "clear hard", "wait 1");
    shots.push({ tag: "in_world", stem: worldStem, isStudio: false });
    return { cmds, shots, isActor: true, size: ACTOR_SIZE };
  }

  if (subject.kind === "bosses") {
    cmds.push(
      "studio off",
      "vantage off",
      "time 1",
      `boss ${subject.phase}`,
      "wait 8",
      "time 0",
      "hud off",
      "look shipped",
    );
    const worldStem = shotStem(subject, "world");
    cmds.push("vantage boss 25 -22 36 52", "wait 2", `shot ${worldStem}`);
    cmds.push("vantage off", "studio on boss", "wait 2");
    for (const yaw of TURNTABLE_YAWS) {
      const stem = shotStem(subject, `y${String(yaw).padStart(3, "0")}`);
      cmds.push(`studio yaw ${yaw}`, "wait 1", `shot ${stem}`);
      shots.push({ tag: `${yaw}deg`, stem, isStudio: true });
    }
    cmds.push("studio off", "time 1");
    shots.push({ tag: "in_world", stem: worldStem, isStudio: false });
    return { cmds, shots, isActor: true, size: ACTOR_SIZE };
  }

  if (subject.kind === "actives") {
    cmds.push(
      "studio off",
      "vantage off",
      "time 1",
      "active clear",
      `active fire ${subject.id}`,
      "wait 4",
      "hud off",
      "look shipped",
    );
    const worldStem = shotStem(subject, "world");
    cmds.push("vantage player 25 -18 14 52", "wait 2", `shot ${worldStem}`);
    cmds.push("vantage off", `studio on active ${subject.id}`, "wait 2");
    for (const yaw of TURNTABLE_YAWS) {
      const stem = shotStem(subject, `y${String(yaw).padStart(3, "0")}`);
      cmds.push(`studio yaw ${yaw}`, "wait 1", `shot ${stem}`);
      shots.push({ tag: `${yaw}deg`, stem, isStudio: true });
    }
    cmds.push("studio off", "active clear", "wait 1");
    shots.push({ tag: "in_world", stem: worldStem, isStudio: false });
    return { cmds, shots, isActor: true, size: ACTOR_SIZE };
  }

  throw new Error(`Unsupported subject kind "${subject.kind}"`);
}

function chunk(arr, parts) {
  const buckets = Array.from({ length: Math.min(parts, arr.length) }, () => []);
  arr.forEach((item, idx) => buckets[idx % buckets.length].push(item));
  return buckets.filter((b) => b.length > 0);
}

export function buildBatches(selected) {
  const batches = [];
  const byKind = {};
  for (const s of selected) {
    if (!byKind[s.kind]) byKind[s.kind] = [];
    byKind[s.kind].push(s);
  }

  const playPrelude = [
    "seed 7",
    "calm on",
    "god on",
    "run 1",
    "until play 180",
    "wait 4",
    "kit take",
    "wait 4",
    "hud off",
    "look shipped",
  ];
  if (byKind.spaces?.length) {
    const parks = byKind.spaces.filter((s) => s.space_type === "park");
    const arenas = byKind.spaces.filter((s) => s.space_type === "arena");
    const other = byKind.spaces
      .filter((s) => s.space_type !== "park" && s.space_type !== "arena")
      .sort((a, b) => (a.space_type === "crater" ? -1 : b.space_type === "crater" ? 1 : 0));
    for (const [idx, group] of chunk(parks, 2).entries()) {
      batches.push({
        id: `spaces_parks_${idx + 1}`,
        size: ACTOR_SIZE,
        prelude: playPrelude,
        subjects: group,
      });
    }
    if (arenas.length) {
      batches.push({
        id: "spaces_arenas",
        size: ACTOR_SIZE,
        prelude: playPrelude,
        subjects: arenas,
      });
    }
    if (other.length) {
      batches.push({
        id: "spaces_special",
        size: ACTOR_SIZE,
        prelude: playPrelude,
        subjects: other,
      });
    }
  }

  if (byKind.pilots?.length) {
    batches.push({
      id: "pilots_1",
      size: ACTOR_SIZE,
      prelude: ["seed 7"],
      subjects: byKind.pilots,
    });
  }

  if (byKind.enemies?.length) {
    for (const [idx, group] of chunk(byKind.enemies, 2).entries()) {
      batches.push({
        id: `enemies_${idx + 1}`,
        size: ACTOR_SIZE,
        prelude: playPrelude,
        subjects: group,
      });
    }
  }

  if (byKind.affixes?.length) {
    batches.push({
      id: "affixes_1",
      size: ACTOR_SIZE,
      prelude: playPrelude,
      subjects: byKind.affixes,
    });
  }

  if (byKind.wardens?.length) {
    batches.push({
      id: "wardens_1",
      size: ACTOR_SIZE,
      prelude: playPrelude,
      subjects: byKind.wardens,
    });
  }

  if (byKind.bosses?.length) {
    const byBoss = {};
    for (const s of byKind.bosses) {
      if (!byBoss[s.boss]) byBoss[s.boss] = [];
      byBoss[s.boss].push(s);
    }
    for (const [bossId, group] of Object.entries(byBoss)) {
      const stage = group[0].stage;
      batches.push({
        id: `boss_${sanitizeId(bossId)}`,
        size: ACTOR_SIZE,
        prelude: [...playPrelude, `stage ${stage}`, "wait 10", "calm on", "boss", "wait 16"],
        subjects: group,
      });
    }
  }

  if (byKind.actives?.length) {
    batches.push({
      id: "actives_1",
      size: ACTOR_SIZE,
      prelude: playPrelude,
      subjects: byKind.actives,
    });
  }

  if (byKind.ui_screens?.length) {
    batches.push({
      id: "ui_screens_1",
      size: UI_SIZE,
      prelude: ["seed 7", "calm on", "god on", "ui title", "wait 14"],
      subjects: byKind.ui_screens,
    });
  }

  return batches;
}

export function collectRangeStepErrors(receipt, startIdx, endIdx, preludeEndIdx = 0) {
  const steps = Array.isArray(receipt?.steps) ? receipt.steps : null;
  if (!steps) return ["missing receipt steps"];
  const errors = [];
  const check = (idx, prefix) => {
    const step = steps[idx];
    if (!step) {
      errors.push(`${prefix}step ${idx} missing from receipt`);
      return;
    }
    if (step.ok === false) {
      errors.push(`${prefix}${step.cmd || `step ${idx}`}: ${step.text || "step failed"}`);
    } else if (step.data && step.data.dead_frame === true) {
      errors.push(`${prefix}${step.cmd || `step ${idx}`}: ${step.text || "dead frame"}`);
    }
  };
  for (let i = 0; i < preludeEndIdx; i++) check(i, "prelude ");
  for (let i = startIdx; i < endIdx; i++) check(i, "");
  return errors;
}

async function runBatch(batch, outDir, workRoot, homeRoot, { lock = false } = {}) {
  const batchWork = path.join(workRoot, batch.id);
  const batchHome = path.join(homeRoot, batch.id, "home");
  mkdirSync(batchWork, { recursive: true });
  const scriptLines = [...batch.prelude];
  const preludeEndIdx = scriptLines.length;
  const plans = [];
  for (const subject of batch.subjects) {
    const plan = subjectCommands(subject);
    const startIdx = scriptLines.length;
    scriptLines.push(...plan.cmds);
    const endIdx = scriptLines.length;
    plans.push({ subject, startIdx, endIdx, ...plan });
  }
  scriptLines.push("quit");
  const scriptPath = path.join(batchWork, "script.dev");
  writeFileSync(scriptPath, scriptLines.join("\n") + "\n", "utf8");

  const res = await runDevConsole(
    [
      "run",
      `@${scriptPath}`,
      "--drawn",
      "--size",
      batch.size,
      "--home",
      batchHome,
      "--out",
      batchWork,
      "--timeout",
      "480000",
    ],
    { lock, nice: true, timeoutMs: 520_000 },
  );

  let receipt = null;
  const receiptPath = path.join(batchWork, "receipt.json");
  if (existsSync(receiptPath)) {
    try {
      receipt = JSON.parse(readFileSync(receiptPath, "utf8"));
    } catch {
      receipt = null;
    }
  }

  const results = [];
  for (const plan of plans) {
    const { subject, shots, isActor, startIdx, endIdx } = plan;
    const framePaths = [];
    const frameLabels = [];
    const decodedFrames = [];
    const errors = collectRangeStepErrors(receipt, startIdx, endIdx, preludeEndIdx);

    if (errors.length === 0) {
      for (const s of shots) {
        const pngPath = path.join(batchWork, `${s.stem}.png`);
        if (!existsSync(pngPath)) {
          errors.push(`${s.tag}: missing capture ${s.stem}.png`);
          continue;
        }
        const decoded = decodePng(readFileSync(pngPath));
        framePaths.push(pngPath);
        frameLabels.push(s.tag);
        decodedFrames.push({ ...decoded, isStudio: s.isStudio });
      }
    }

    if (errors.length > 0 || framePaths.length < shots.length) {
      const tail =
        errors.join("; ") ||
        (res.stderr || res.stdout).trim().split("\n").slice(-3).join(" | ") ||
        `batch exited ${res.status}`;
      results.push({
        kind: subject.kind,
        id: subject.id,
        sheet: null,
        grey: null,
        frames: framePaths.map((p) => path.basename(p)),
        luma: null,
        ok: false,
        error: tail,
      });
      continue;
    }

    const relDir = path.join("sheets", subject.kind);
    const stem = sanitizeId(subject.id);
    const relSheet = path.join(relDir, `${stem}.png`).replaceAll("\\", "/");
    const relGrey = path.join(relDir, `${stem}.grey.png`).replaceAll("\\", "/");
    const absSheet = path.join(outDir, relSheet);
    const absGrey = path.join(outDir, relGrey);
    mkdirSync(path.dirname(absSheet), { recursive: true });

    const orderedFrames = isActor
      ? decodedFrames.filter((f) => f.isStudio).concat(decodedFrames.filter((f) => !f.isStudio))
      : decodedFrames;
    const studioCount = isActor ? orderedFrames.filter((f) => f.isStudio).length : 0;
    const luma = computeFramesLuma(orderedFrames, { studioFrameCount: studioCount });
    if (luma.spread < 0.01 && luma.separation === 0) {
      results.push({
        kind: subject.kind,
        id: subject.id,
        sheet: null,
        grey: null,
        frames: frameLabels,
        luma,
        ok: false,
        error: "Blank studio frame (no subject separated from backdrop)",
      });
      continue;
    }

    if (subject.kind === "ui_screens") {
      copyFileSync(framePaths[0], absSheet);
    } else if (subject.kind === "spaces") {
      composeContactSheet({
        title: `${subject.kind}: ${subject.id}`,
        tilePaths: framePaths,
        tileLabels: frameLabels,
        outPath: absSheet,
        cols: 3,
        tileW: SPACE_TILE_W,
        tileH: SPACE_TILE_H,
      });
    } else {
      composeContactSheet({
        title: `${subject.kind}: ${subject.id}`,
        tilePaths: framePaths,
        tileLabels: frameLabels,
        outPath: absSheet,
        cols: 3,
        tileW: ACTOR_TILE_W,
        tileH: ACTOR_TILE_H,
      });
    }
    writeGreyscaleCompanion(absSheet, absGrey);

    results.push({
      kind: subject.kind,
      id: subject.id,
      sheet: relSheet,
      grey: relGrey,
      frames: frameLabels,
      luma,
      ok: true,
      error: null,
    });
  }
  return results;
}

async function runPool(items, concurrency, fn) {
  const results = new Array(items.length);
  let cursor = 0;
  const workers = Array.from({ length: Math.min(concurrency, items.length) }, async () => {
    for (;;) {
      const idx = cursor++;
      if (idx >= items.length) return;
      results[idx] = await fn(items[idx], idx);
    }
  });
  await Promise.all(workers);
  return results;
}

export function parseCli(argv) {
  const flags = {
    out: null,
    only: [],
    jobs: DEFAULT_JOBS,
    lock: true,
    keepFrames: false,
    help: false,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "-h" || arg === "--help") flags.help = true;
    else if (arg === "--out") flags.out = argv[++i];
    else if (arg === "--only") flags.only.push(argv[++i]);
    else if (arg === "--jobs") flags.jobs = Number(argv[++i]);
    else if (arg === "--no-perf-lock") flags.lock = false;
    else if (arg === "--keep-frames") flags.keepFrames = true;
    else throw new Error(`Unknown argument "${arg}"`);
  }
  if (!Number.isInteger(flags.jobs) || flags.jobs < 1 || flags.jobs > MAX_JOBS) {
    throw new Error(`--jobs must be an integer between 1 and ${MAX_JOBS}`);
  }
  return flags;
}

export async function main(argv = process.argv.slice(2)) {
  const flags = parseCli(argv);
  if (flags.help) {
    console.log(
      "Usage: node scripts/turntable-dailies.mjs --out <dir> [--only <kind>[:<id>]] [--jobs 1..6] [--no-perf-lock] [--keep-frames]",
    );
    return 0;
  }
  if (!flags.out) {
    throw new Error("--out <dir> is required");
  }
  assertHeadlessGamescope();

  const started = Date.now();
  const outDir = path.resolve(flags.out);
  const workRoot = path.join(outDir, ".work");
  const homeRoot = makeScratchHomeRoot(REPO_ROOT);
  mkdirSync(outDir, { recursive: true });
  mkdirSync(workRoot, { recursive: true });
  mkdirSync(homeRoot, { recursive: true });

  try {
    const catalog = await fetchCatalog(workRoot, homeRoot, { lock: false });
    const onlyFilters = parseOnlySpec(flags.only);
    const { selected, missing } = resolveSelectedSubjects(catalog, onlyFilters);
    const batches = buildBatches(selected);

    const batchResults = await runPool(batches, flags.jobs, async (batch) => {
      console.log(`[dailies] starting batch ${batch.id} (${batch.subjects.length} subject(s))`);
      const rows = await runBatch(batch, outDir, workRoot, homeRoot, { lock: flags.lock });
      const okCount = rows.filter((r) => r.ok).length;
      console.log(`[dailies] finished batch ${batch.id}: ${okCount}/${rows.length} ok`);
      return rows;
    });

    const subjects = [];
    for (const rows of batchResults) subjects.push(...rows);
    for (const m of missing) {
      subjects.push({
        kind: m.kind,
        id: m.id,
        sheet: null,
        grey: null,
        frames: [],
        luma: null,
        ok: false,
        error: m.error,
      });
    }

    const sha = currentGitSha();
    const manifest = {
      sha,
      generated: new Date().toISOString(),
      wall_ms: Date.now() - started,
      ui_screen_rule: catalog.ui_screen_rule ?? null,
      subjects,
    };
    writeFileSync(
      path.join(outDir, "manifest.json"),
      JSON.stringify(manifest, null, 2) + "\n",
      "utf8",
    );
    writeFileSync(path.join(outDir, "index.html"), buildIndexHtml(manifest), "utf8");

    const { byKind, flagCounts } = summarizeManifest(manifest);
    console.log(
      `[dailies] done in ${((Date.now() - started) / 1000).toFixed(1)}s -> ${outDir}/manifest.json`,
    );
    for (const [k, v] of Object.entries(byKind)) {
      console.log(
        `  ${k}: ${v.ok}/${v.total}${v.failed.length ? ` (failed: ${v.failed.map((f) => f.id).join(", ")})` : ""}`,
      );
    }
    console.log(`  flags: ${JSON.stringify(flagCounts)}`);
    const anyFailed = subjects.some((s) => !s.ok);
    return anyFailed ? 1 : 0;
  } finally {
    if (!flags.keepFrames) {
      rmSync(workRoot, { recursive: true, force: true });
      rmSync(homeRoot, { recursive: true, force: true });
    }
  }
}

function isMain() {
  if (!process.argv[1]) return false;
  try {
    return realpathSync(fileURLToPath(import.meta.url)) === realpathSync(process.argv[1]);
  } catch {
    return fileURLToPath(import.meta.url) === path.resolve(process.argv[1]);
  }
}

if (isMain()) {
  main()
    .then((code) => {
      process.exitCode = code;
    })
    .catch((err) => {
      console.error(`turntable-dailies: ${err?.message ?? err}`);
      process.exitCode = 1;
    });
}
