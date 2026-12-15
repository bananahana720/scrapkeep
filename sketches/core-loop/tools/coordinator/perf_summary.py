#!/usr/bin/env python3
"""Summarise perf_matrix.sh receipts: median and range across runs per series.

    perf_summary.py <out-dir> [--json]
"""
import json
import statistics
import sys
from pathlib import Path

ROWS = [("frame_ms", "p50"), ("frame_ms", "p95"), ("frame_ms", "p99"), ("frame_ms", "max"),
    ("perf_physics_ms", "p50"), ("perf_physics_ms", "p99"), ("physics_ms", "p50"), ("process_ms", "p50"),
    ("gpu_ms", "p50"), ("render_cpu_ms", "p50"), ("draws", "p50"), ("nodes", "p50")]


def series(folder):
    runs = [json.loads(p.read_text()) for p in sorted(folder.glob("run*.json"))]
    out = {"runs": len(runs), "invalid": sum(1 for r in runs if not r["valid"]),
        "errors": sorted({e for r in runs for e in r["errors"]})}
    def spread(values):
        return {"median": round(statistics.median(values), 2), "min": round(min(values), 2), "max": round(max(values), 2)}
    for key, stat in ROWS:
        out[f"{key}.{stat}"] = spread([r["stats"][key][stat] for r in runs])
    out["sound_ready_at_s"] = spread([r["sound_ready_at_s"] for r in runs])
    out["rss_mb"] = spread([r["memory"]["at_close"]["rss_mb"] for r in runs])
    out["video_mb"] = spread([r["memory"]["at_close"]["video_mb"] for r in runs])
    out["texture_mb"] = spread([r["memory"]["at_close"]["texture_mb"] for r in runs])
    out["carve_max_ms"] = spread([r["carve_max_ms"] for r in runs])
    out["carves_over_budget"] = spread([r["carves_over_budget"] for r in runs])
    return out


def main():
    root = Path(sys.argv[1])
    table = {d.name: series(d) for d in sorted(root.iterdir()) if d.is_dir() and list(d.glob("run*.json"))}
    if "--json" in sys.argv:
        print(json.dumps(table, indent=1))
        return
    for name, row in table.items():
        print(f"== {name}: {row['runs']} runs, {row['invalid']} invalid {row['errors']}")
        for key, value in row.items():
            if isinstance(value, dict):
                print(f"   {key:22} {value['median']:>10} [{value['min']} .. {value['max']}]")


main()
