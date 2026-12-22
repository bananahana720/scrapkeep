// quirk: Boot timestamps frame ends in milliseconds before the microsecond play probe starts.
export function frameWindow(log, startMs, endMs, limitMs) {
  if (!(endMs > startMs)) return { passed: false };
  let maxUs = 0;
  for (const m of log.matchAll(
    /LIVE_FRAME t=(\d+) gap=(\d+)|SCRAPKEEP_BOOT menu frame gap=(\d+)[^\n]*? ms=(\d+)/g,
  )) {
    const endUs = m[1] === undefined ? +m[4] * 1000 : +m[1];
    const gapUs = +(m[2] ?? m[3]);
    if (endUs >= startMs * 1000 && endUs - gapUs < (endMs + 1) * 1000)
      maxUs = Math.max(maxUs, gapUs);
  }
  return { maxMs: maxUs / 1000, passed: maxUs <= limitMs * 1000 };
}

export function coldLaunch(output, control, change) {
  const start = output.indexOf("SCRAPKEEP_FIRST_CONTROL ms=");
  if (start < 0 || !output.includes("LIVE_PIPELINES per_frame=1") || !(change - control >= 30000))
    return { passed: false };
  // quirk: Control rounds down to milliseconds, so the preceding draw may share its timestamp.
  const coldFrames = [
    ...output
      .slice(start)
      .matchAll(
        /LIVE_FRAME t=(\d+) gap=(\d+) draw=\d+ canvas=(\d+) mesh=(\d+) surface=(\d+) on_demand=(\d+) background=(\d+) build_us=(\d+)/g,
      ),
  ]
    .map((m) => ({
      end: +m[1] / 1000,
      ms: +m[2] / 1000,
      canvas: +m[3],
      mesh: +m[4],
      surface: +m[5],
      draw: +m[6],
      background: +m[7],
      buildUs: +m[8],
    }))
    .filter(({ end, ms: gap }) => end >= control && end - gap < control + 30000);

  const pipelines = Object.fromEntries(
    ["canvas", "mesh", "surface", "draw", "background"].map((kind) => [
      kind,
      coldFrames.reduce((sum, frame) => sum + frame[kind], 0),
    ]),
  );
  const longFrames = coldFrames.filter((frame) => frame.ms > 250);
  return {
    coldMaxMs: Math.max(0, ...coldFrames.map((f) => f.ms)),
    pipelines,
    longFrames,
    passed: pipelines.draw === 0 && !longFrames.length,
  };
}

export function pictureGaps(changes, phases) {
  const stillByPhase = {};
  let startupStill = 0;
  let index = 0;
  for (let i = 1; i < changes.length; i++) {
    const start = changes[i - 1];
    const end = changes[i];
    while (index + 1 < phases.length && phases[index + 1].at <= start) index++;
    for (let j = index; j < phases.length && phases[j].at < end; j++) {
      const { name, startup } = phases[j];
      stillByPhase[name] = Math.max(stillByPhase[name] ?? 0, end - start);
      if (startup) startupStill = Math.max(startupStill, end - start);
    }
  }
  return { stillByPhase, startupStill };
}

export function pipelineTotals(log) {
  const phases = {};
  for (const [, phase, ...counts] of log.matchAll(
    /LIVE_TOTAL (\w+) canvas=(\d+) mesh=(\d+) surface=(\d+) draw=(\d+) background=(\d+)/g,
  )) {
    const [canvas, mesh, surface, draw, background] = counts.map(Number);
    phases[phase] = {
      canvas,
      mesh,
      surface,
      draw,
      background,
      total: canvas + mesh + surface + draw + background,
    };
  }
  return phases;
}

export function rosterWindow(log, pressed, visible, warm) {
  const frames = frameWindow(log, pressed, visible, 100);
  const waitMs = visible - pressed;
  return { waitMs, maxMs: frames.maxMs, passed: frames.passed && (!warm || waitMs <= 1000) };
}
