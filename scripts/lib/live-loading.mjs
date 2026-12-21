export function coldLaunch(output, control, change) {
  if (!output.includes("LIVE_PIPELINES per_frame=1") || !(change - control >= 30000))
    return { passed: false };
  // Include the very first draw after control and any long frame crossing the
  // 30-second boundary. The normal 50 ms gameplay limit still applies after 3 s.
  const coldFrames = [
    ...output.matchAll(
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
    .filter(({ end, ms: gap }) => end > control && end - gap < control + 30000);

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
