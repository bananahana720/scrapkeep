import { bare, tableFor } from "./motion-measure.mjs";

// Compares a report with the numbers of a reference set (motion.json). The reference names joints and moves in plain words:
// "names" in motion-limits.json says which joint and which angle they are here, such as "barrel": "harpoon:x" or, the other way
// round, "harpoon:-x"; "moves" does the same for clips.
export function against(rig, report, reference, table) {
  const rows = tableFor(rig, table, report.model);
  const out = [];
  const sourced = (row) => row?.source !== undefined && row.source !== "estimate";
  const span = (what, [min, max], [low, high], row) => {
    const ok = (low === undefined || min >= low) && (high === undefined || max <= high);
    const found = min === max ? min : `${min} to ${max}`;
    out.push({
      ok,
      sourced: sourced(row),
      text: `${what} ${found}, reference ${low ?? ""} to ${high ?? ""}`,
    });
  };
  for (const [name, row] of Object.entries(reference.joints ?? {})) {
    const [joint, how] = (rows.names?.[name] ?? "").split(":");
    if (!joint) {
      out.push({ ok: null, text: `joint ${name}: no row in "names"` });
      continue;
    }
    const what = how.replace("-", "");
    const seen = report.clips.flatMap((c) =>
      c.joints.filter((j) => (j.joint === joint || bare(j.joint) === joint) && j[what]),
    );
    if (!seen.length) {
      out.push({ ok: null, text: `joint ${name}: ${joint} never moves` });
      continue;
    }
    const ends = [
      Math.min(...seen.map((j) => j[what].min)),
      Math.max(...seen.map((j) => j[what].max)),
    ];
    const both = how.startsWith("-") ? [-ends[1], -ends[0]] : ends;
    if (row.min_deg !== undefined || row.max_deg !== undefined)
      span(`joint ${name} (degrees)`, both, [row.min_deg, row.max_deg], row);
    if (row.max_deg_per_s) {
      const top = Math.max(...seen.map((j) => j.speed));
      span(`joint ${name} (degrees a second)`, [top, top], [undefined, row.max_deg_per_s], row);
    }
  }
  for (const [name, move] of Object.entries(reference.moves ?? {})) {
    const clip = report.clips.find((c) => c.name === (rows.moves?.[name] ?? name));
    if (!clip) {
      out.push({ ok: null, text: `move ${name}: no such clip, and no row in "moves"` });
      continue;
    }
    if (Array.isArray(move.seconds))
      span(`${name} (seconds)`, [clip.seconds, clip.seconds], move.seconds, move);
    const have = {
      stride_m: clip.walk?.stride,
      cadence_hz: clip.walk?.cadence,
      planted_fraction: clip.walk?.planted,
    };
    for (const [number, given] of Object.entries(move.numbers ?? {})) {
      const row = Array.isArray(given) ? move : given;
      const wanted = Array.isArray(given) ? given : given.range;
      const found = have[number];
      if (found === undefined || !wanted)
        out.push({ ok: null, text: `${name} ${number}: not measured here` });
      else span(`${name} ${number}`, [found, found], wanted, row);
    }
  }
  return out;
}
