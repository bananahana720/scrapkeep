import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";

import {
  BLOWN_LUMA_THRESHOLD,
  CRUSHED_LUMA_THRESHOLD,
  LOW_SEPARATION_FLAG,
  MIN_STUDIO_ACTOR_SHARE,
  TURNTABLE_YAWS,
  assertHeadlessGamescope,
  buildIndexHtml,
  collectRangeStepErrors,
  computeBufferLuma,
  computeFramesLuma,
  linearToSrgb,
  makeScratchHomeRoot,
  parseOnlySpec,
  rec709DisplayLuma,
  rec709LinearY,
  resolveSelectedSubjects,
  srgbByteToLinear,
  validateStudioFrames,
  waitForQueuedReadingsAsync,
  writeGreyscaleCompanion,
} from "./turntable-dailies.mjs";
import { decodePng, encodeRgbPng } from "./visual-qa-pack.mjs";

function solidRgb(width, height, r, g, b) {
  const buf = new Uint8Array(width * height * 3);
  for (let i = 0; i < buf.length; i += 3) {
    buf[i] = r;
    buf[i + 1] = g;
    buf[i + 2] = b;
  }
  return buf;
}

function twoToneRgb(width, height, leftRgb, rightRgb) {
  const buf = new Uint8Array(width * height * 3);
  const half = Math.floor(width / 2);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const c = x < half ? leftRgb : rightRgb;
      const p = (y * width + x) * 3;
      buf[p] = c[0];
      buf[p + 1] = c[1];
      buf[p + 2] = c[2];
    }
  }
  return buf;
}

function drawStudioFrame({
  width = 100,
  height = 100,
  wallRgb = [127, 127, 127],
  floorRgb = [104, 104, 104],
  floorRect = [4, 52, 96, 98],
  actorRgb = [48, 48, 48],
  actorRect = [38, 32, 62, 68],
} = {}) {
  const rgb = solidRgb(width, height, wallRgb[0], wallRgb[1], wallRgb[2]);
  if (floorRgb) {
    const [fx0, fy0, fx1, fy1] = floorRect;
    for (let y = fy0; y < fy1; y++) {
      for (let x = fx0; x < fx1; x++) {
        const p = (y * width + x) * 3;
        rgb[p] = floorRgb[0];
        rgb[p + 1] = floorRgb[1];
        rgb[p + 2] = floorRgb[2];
      }
    }
  }
  if (actorRgb) {
    const [ax0, ay0, ax1, ay1] = actorRect;
    for (let y = ay0; y < ay1; y++) {
      for (let x = ax0; x < ax1; x++) {
        const p = (y * width + x) * 3;
        rgb[p] = actorRgb[0];
        rgb[p + 1] = actorRgb[1];
        rgb[p + 2] = actorRgb[2];
      }
    }
  }
  return rgb;
}

function paintRect(rgb, width, [x0, y0, x1, y1], color) {
  for (let y = y0; y < y1; y++) {
    for (let x = x0; x < x1; x++) {
      const p = (y * width + x) * 3;
      rgb[p] = color[0];
      rgb[p + 1] = color[1];
      rgb[p + 2] = color[2];
    }
  }
}

test("all-black image flags crushed and flat", () => {
  const res = computeBufferLuma(16, 16, solidRgb(16, 16, 0, 0, 0));
  assert.equal(res.p2, 0);
  assert.equal(res.p50, 0);
  assert.equal(res.p98, 0);
  assert.equal(res.spread, 0);
  assert.equal(res.crushed, 1);
  assert.equal(res.blown, 0);
  assert.equal(res.separation, null);
  assert.ok(res.flags.includes("crushed"));
  assert.ok(res.flags.includes("flat"));
  assert.ok(typeof res.flag_reasons.crushed === "string" && res.flag_reasons.crushed.length > 0);
});

test("all-white image flags blown and flat", () => {
  const res = computeBufferLuma(16, 16, solidRgb(16, 16, 255, 255, 255));
  assert.equal(res.blown, 1);
  assert.equal(res.crushed, 0);
  assert.ok(res.flags.includes("blown"));
  assert.ok(res.flags.includes("flat"));
  assert.ok(res.p50 > BLOWN_LUMA_THRESHOLD);
});

test("two-tone image matches hand-computed Rec.709 spread", () => {
  const left = [51, 51, 51];
  const right = [204, 204, 204];
  const lumaLeft = linearToSrgb(
    0.2126 * srgbByteToLinear(51) + 0.7152 * srgbByteToLinear(51) + 0.0722 * srgbByteToLinear(51),
  );
  const lumaRight = linearToSrgb(
    0.2126 * srgbByteToLinear(204) +
      0.7152 * srgbByteToLinear(204) +
      0.0722 * srgbByteToLinear(204),
  );
  const expectedSpread = lumaRight - lumaLeft;

  const res = computeBufferLuma(20, 20, twoToneRgb(20, 20, left, right));
  assert.ok(Math.abs(res.p2 - lumaLeft) < 0.005, `p2=${res.p2} expected~${lumaLeft}`);
  assert.ok(Math.abs(res.p98 - lumaRight) < 0.005, `p98=${res.p98} expected~${lumaRight}`);
  assert.ok(
    Math.abs(res.spread - expectedSpread) < 0.005,
    `spread=${res.spread} expected~${expectedSpread}`,
  );
  assert.equal(res.crushed, 0);
  assert.equal(res.blown, 0);
  assert.ok(!res.flags.includes("flat"));
});

test("Rec.709 weights green higher than red and blue on linearized sRGB", () => {
  const r = rec709LinearY(255, 0, 0);
  const g = rec709LinearY(0, 255, 0);
  const b = rec709LinearY(0, 0, 255);
  assert.ok(Math.abs(r - 0.2126) < 1e-6);
  assert.ok(Math.abs(g - 0.7152) < 1e-6);
  assert.ok(Math.abs(b - 0.0722) < 1e-6);
  assert.ok(rec709DisplayLuma(0, 255, 0) > rec709DisplayLuma(255, 0, 0));
  assert.ok(rec709DisplayLuma(255, 0, 0) > rec709DisplayLuma(0, 0, 255));
  assert.ok(rec709DisplayLuma(5, 5, 5) < CRUSHED_LUMA_THRESHOLD);
});

test("studio separation detects low separation below 0.12 threshold using clean plate", () => {
  assert.equal(LOW_SEPARATION_FLAG, 0.12);
  const w = 40;
  const h = 40;
  const plate = { width: w, height: h, rgb: solidRgb(w, h, 127, 127, 127) };
  const lowRgb = new Uint8Array(plate.rgb);
  paintRect(lowRgb, w, [12, 12, 28, 28], [148, 148, 148]);
  const low = computeFramesLuma([{ width: w, height: h, rgb: lowRgb }], {
    studioFrameCount: 1,
    cleanPlate: plate,
  });
  assert.ok(low.separation !== null && low.separation < 0.12, `got separation=${low.separation}`);
  assert.ok(low.flags.includes("low_separation"));

  const highRgb = new Uint8Array(plate.rgb);
  paintRect(highRgb, w, [12, 12, 28, 28], [240, 240, 240]);
  const high = computeFramesLuma([{ width: w, height: h, rgb: highRgb }], {
    studioFrameCount: 1,
    cleanPlate: plate,
  });
  assert.ok(
    high.separation !== null && high.separation > 0.35,
    `got separation=${high.separation}`,
  );
  assert.ok(!high.flags.includes("low_separation"));
});

test("clean-plate mask retains grey-metal actor pixels and flags low_separation", () => {
  const wall = [127, 127, 127];
  const floor = [104, 104, 104];
  const plate = {
    width: 100,
    height: 100,
    rgb: drawStudioFrame({
      wallRgb: wall,
      floorRgb: floor,
      floorRect: [4, 52, 96, 98],
      actorRgb: null,
    }),
  };
  const frameRgb = new Uint8Array(plate.rgb);
  paintRect(frameRgb, 100, [30, 30, 70, 70], [112, 112, 112]);
  paintRect(frameRgb, 100, [30, 60, 70, 70], [20, 20, 20]);

  const res = computeFramesLuma([{ width: 100, height: 100, rgb: frameRgb }], {
    studioFrameCount: 1,
    cleanPlate: plate,
  });
  assert.ok(
    Math.abs(res.min_fg_share - 0.16) < 0.001,
    `expected full actor share ~0.16, got ${res.min_fg_share}`,
  );
  assert.ok(
    res.separation < LOW_SEPARATION_FLAG,
    `expected grey-metal actor separation < 0.12, got ${res.separation}`,
  );
  assert.ok(res.flags.includes("low_separation"));
  assert.match(res.flag_reasons.low_separation, /Median actor-pixel luma separation/);
});

test("per-pixel local contrast passes two-tone actor straddling mid-grey backdrop", () => {
  const wall = [127, 127, 127];
  const floor = [104, 104, 104];
  const plate = {
    width: 100,
    height: 100,
    rgb: drawStudioFrame({
      wallRgb: wall,
      floorRgb: floor,
      floorRect: [4, 52, 96, 98],
      actorRgb: null,
    }),
  };
  const twoTone = new Uint8Array(plate.rgb);
  paintRect(twoTone, 100, [30, 30, 50, 70], [24, 24, 24]);
  paintRect(twoTone, 100, [50, 30, 70, 70], [234, 234, 234]);

  const passRes = computeFramesLuma([{ width: 100, height: 100, rgb: twoTone }], {
    studioFrameCount: 1,
    cleanPlate: plate,
  });
  assert.ok(passRes.separation > 0.35, `expected high local contrast, got ${passRes.separation}`);
  assert.ok(!passRes.flags.includes("low_separation"));

  const lowGrey = new Uint8Array(plate.rgb);
  paintRect(lowGrey, 100, [30, 30, 50, 70], [112, 112, 112]);
  paintRect(lowGrey, 100, [50, 30, 70, 70], [140, 140, 140]);
  const failRes = computeFramesLuma([{ width: 100, height: 100, rgb: lowGrey }], {
    studioFrameCount: 1,
    cleanPlate: plate,
  });
  assert.ok(
    failRes.separation < LOW_SEPARATION_FLAG,
    `expected low-contrast grey actor to fail separation, got ${failRes.separation}`,
  );
  assert.ok(failRes.flags.includes("low_separation"));
});

test("empty-studio planted fault fails blank-studio validation even with rich in_world frame", () => {
  const wall = [127, 127, 127];
  const floor = [104, 104, 104];
  const plate = {
    width: 100,
    height: 100,
    rgb: drawStudioFrame({
      wallRgb: wall,
      floorRgb: floor,
      floorRect: [0, 48, 100, 100],
      actorRgb: null,
    }),
  };
  const studioLabels = TURNTABLE_YAWS.map((y) => `${y}deg`);
  const blankStudioFrames = TURNTABLE_YAWS.map(() => ({
    width: 100,
    height: 100,
    rgb: new Uint8Array(plate.rgb),
  }));
  const richInWorld = {
    width: 100,
    height: 100,
    rgb: twoToneRgb(100, 100, [20, 45, 70], [235, 210, 175]),
  };

  const allBlank = validateStudioFrames([...blankStudioFrames, richInWorld], {
    studioFrameCount: 8,
    cleanPlate: plate,
    studioLabels,
  });
  assert.equal(allBlank.ok, false);
  assert.equal(allBlank.blankFrames.length, 8);
  assert.match(allBlank.error, /0deg/);
  assert.match(allBlank.error, /315deg/);
  assert.ok(allBlank.luma.spread > 0.25, "rich in_world frame must not mask blank studio frames");

  const oneBlankFrames = TURNTABLE_YAWS.map((yaw) => {
    const rgb = new Uint8Array(plate.rgb);
    if (yaw !== 135) {
      paintRect(rgb, 100, [35, 35, 65, 65], [30, 30, 30]);
    }
    return { width: 100, height: 100, rgb };
  });
  const oneBlank = validateStudioFrames([...oneBlankFrames, richInWorld], {
    studioFrameCount: 8,
    cleanPlate: plate,
    studioLabels,
    minActorShare: MIN_STUDIO_ACTOR_SHARE,
  });
  assert.equal(oneBlank.ok, false);
  assert.equal(oneBlank.blankFrames.length, 1);
  assert.match(oneBlank.error, /135deg/);
});

test("assertHeadlessGamescope fails fast on Linux when gamescope is missing", () => {
  assert.throws(
    () => assertHeadlessGamescope({ platform: "linux", findTool: () => null }),
    /requires headless 'gamescope'/,
  );
  assert.equal(
    assertHeadlessGamescope({ platform: "linux", findTool: () => "/usr/bin/gamescope" }),
    "/usr/bin/gamescope",
  );
  assert.equal(assertHeadlessGamescope({ platform: "darwin", findTool: () => null }), null);
});

test("makeScratchHomeRoot stays under repo artifacts/local/", () => {
  const root = makeScratchHomeRoot("/repo/worktree", "run-123");
  assert.equal(
    root,
    path.join("/repo/worktree", "artifacts", "local", "turntable-dailies-work", "run-123"),
  );
});

test("collectRangeStepErrors fails a subject loudly when setup or dead-frame steps fail", () => {
  const receipt = {
    steps: [
      { cmd: "seed 7", ok: true, text: "seed 7" },
      { cmd: "ui title", ok: true, text: "ui title" },
      { cmd: "pilot runner_gunner", ok: false, text: "!unknown pilot" },
      {
        cmd: "shot pilots_runner_gunner_y000",
        ok: true,
        text: "still",
        data: { dead_frame: false },
      },
      { cmd: "ui pause", ok: true, text: "ui pause" },
      {
        cmd: "shot ui_screens_pause_screen",
        ok: true,
        text: "still  dead frame: sky .85",
        data: { dead_frame: true },
      },
    ],
  };
  const pilotErrors = collectRangeStepErrors(receipt, 1, 4, 1);
  assert.equal(pilotErrors.length, 1);
  assert.match(pilotErrors[0], /pilot runner_gunner: !unknown pilot/);

  const deadErrors = collectRangeStepErrors(receipt, 4, 6, 1);
  assert.equal(deadErrors.length, 1);
  assert.match(deadErrors[0], /dead frame: sky/);
});

test("planted bad subject id yields ok:false entry error rather than silent gap", () => {
  const catalog = {
    spaces: [{ id: "park_dam", space_type: "park", stage: 1, world: 1, radius: 90 }],
    enemies: [{ id: "chaser", name: "Chaser", source: "roster", world: 0 }],
  };
  const filters = parseOnlySpec(["enemy:does_not_exist,space:park_dam,bogus:x"]);
  const { selected, missing } = resolveSelectedSubjects(catalog, filters);
  assert.equal(selected.length, 1);
  assert.equal(selected[0].id, "park_dam");
  assert.equal(missing.length, 2);
  assert.equal(missing[0].id, "does_not_exist");
  assert.match(missing[0].error, /does_not_exist/);
  assert.equal(missing[1].kind, "bogus");
  assert.match(missing[1].error, /Unknown subject kind/);

  const html = buildIndexHtml({
    sha: "abc123",
    generated: "2026-12-19T00:00:00Z",
    subjects: [
      {
        kind: "enemies",
        id: "does_not_exist",
        sheet: null,
        grey: null,
        frames: [],
        luma: null,
        ok: false,
        error: missing[0].error,
      },
    ],
  });
  assert.match(html, /does_not_exist/);
  assert.match(html, /FAIL/);
});

test("writeGreyscaleCompanion produces Rec.709 neutral PNG", () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "dailies-test-"));
  try {
    const src = path.join(dir, "src.png");
    const grey = path.join(dir, "src.grey.png");
    writeFileSync(src, encodeRgbPng(4, 4, solidRgb(4, 4, 255, 0, 0)));
    writeGreyscaleCompanion(src, grey);
    const decoded = decodePng(readFileSync(grey));
    const expected = Math.round(rec709DisplayLuma(255, 0, 0) * 255);
    assert.equal(decoded.rgb[0], decoded.rgb[1]);
    assert.equal(decoded.rgb[1], decoded.rgb[2]);
    assert.ok(Math.abs(decoded.rgb[0] - expected) <= 1, `got ${decoded.rgb[0]} vs ${expected}`);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("waitForQueuedReadingsAsync yields asynchronously while a writer is queued", async () => {
  const dir = mkdtempSync(path.join(os.tmpdir(), "dailies-lock-"));
  try {
    const lock = path.join(dir, "perf.lock");
    writeFileSync(lock, "");
    const { dev, ino } = statSync(lock);
    const d = BigInt(dev);
    const hex = (n) => n.toString(16).padStart(2, "0");
    const key = `${hex((d >> 8n) & 0xfffn)}:${hex((d & 0xffn) | ((d >> 12n) & 0xfff00n))}:${ino}`;
    const queuedLine = `1: -> FLOCK  ADVISORY  WRITE 99999 ${key} 0 EOF\n`;
    let polls = 0;
    let timerFired = false;
    setTimeout(() => {
      timerFired = true;
    }, 5);
    const left = await waitForQueuedReadingsAsync(lock, {
      waitS: 10,
      pauseMs: 20,
      table: () => (++polls < 3 ? queuedLine : ""),
    });
    assert.ok(polls >= 3, `expected >=3 polls, got ${polls}`);
    assert.equal(timerFired, true, "event loop must stay unblocked while waiting on queued writer");
    assert.ok(left > 0);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
