export function coldLaunch(output, control, change) {
  const start = output.indexOf("SCRAPKEEP_FIRST_CONTROL ms=");
  if (start < 0 || !output.includes("LIVE_PIPELINES per_frame=1") || !(change - control >= 30000))
    return { passed: false };
  // The control marker rounds down to whole milliseconds. Log order distinguishes
  // the last loading draw from the first playable one in that same millisecond.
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
