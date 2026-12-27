"""Verify all 39 shipped enemy clip GLBs against src/combat/telegraph_record.gd.

  blender --background --python-exit-code 1 -P verify_field_clips.py -- [--kind chaser] [--rebuild] [--selftest]
  python3 verify_field_clips.py [--kind chaser] [--rebuild] [--selftest]

Reads timing authority directly from src/combat/telegraph_record.gd (B10) and checks every
baked *_clips.glb (B11: 23 W1 field+specials + splitter_pod + 5 W2 Dig + 5 W3 Highdraft
+ 2 bosses + 3 rogues = 39 clip libraries):

  1. a clips-only file: no mesh, one skin, exactly the six clips;
  2. windup matches TelegraphRecord startup/clip lead within one 30 fps frame AND stays within
     one 30 fps frame of 60 / 90 / 120 Hz quantized gameplay ticks; attack matches TelegraphRecord
     active/clip window (capped at CLIP_ATTACK_CAP); nothing is longer than 4 s;
  3. idle and move loop: every channel's last key equals its first;
  4. windup starts at rest and hit and attack end at rest, so the hard cuts never pop;
  5. idle never out-moves the wind-up (the idle is never read as a telegraph): the idle's
     largest rotation and squash stay under the wind-up's, and under 20 degrees and 6%;
  6. the file is under 64 KiB.

--rebuild also rebuilds every clip file with its motion builder into a scratch directory
(bpy needed) and requires the shipped bytes to match exactly. --selftest seeds a broken
seam, a wrong wind-up length and an extra mesh into copies and requires each to FAIL.
"""
import argparse
import ast
import json
import math
import os
from pathlib import Path
import re
import struct
import sys
import tempfile

HERE = Path(__file__).resolve().parent
SKETCH = HERE.parents[1]
RECORD_PATH = SKETCH / "src/combat/telegraph_record.gd"
CLIP_DIRS = {
    "w1": SKETCH / "assets/models/world_one/clips",
    "w2": SKETCH / "assets/models/world_two/clips",
    "w3": SKETCH / "assets/models/world_three/clips",
    "bosses": SKETCH / "assets/models/bosses/clips",
    "rogues": SKETCH / "assets/models/rogues/clips",
}
CLIP_DIR = CLIP_DIRS["w1"]

FPS = 30
CLIPS = ("idle", "move", "windup", "attack", "hit", "death")
W1_FIELD_KINDS = (
    "chaser", "lobber", "mag_trapper", "plated_brute", "winch_drone", "jolt_layer", "hooker",
    "ramp_flipper", "boom_tender", "netcaster", "bola_thrower", "swatter", "catch_trap",
    "deflector", "gyro_jammer",
)
W1_SPECIAL_KINDS = (
    "dispatcher", "foreman", "linker", "miniboss", "reactor", "splitter", "swarm_remnant", "vault",
)
W2_KINDS = ("burrower", "drill_crew", "lamp_swarm", "pit_jaw", "prop_crew")
W3_KINDS = ("line_cutter", "anchor_crew", "kite_drone", "ballast_heavy", "gap_net")
PROCEDURAL_UPGRADE_KINDS = (
    "warden", "mind_hand", "splitter_pod", "rogue_crane", "rogue_skip", "rogue_tender",
)
KINDS = W1_FIELD_KINDS + W1_SPECIAL_KINDS + W2_KINDS + W3_KINDS + PROCEDURAL_UPGRADE_KINDS

KIND_FOLDER = {
    **{k: "w1" for k in W1_FIELD_KINDS + W1_SPECIAL_KINDS + ("splitter_pod",)},
    **{k: "w2" for k in W2_KINDS},
    **{k: "w3" for k in W3_KINDS},
    "warden": "bosses",
    "mind_hand": "bosses",
    "rogue_crane": "rogues",
    "rogue_skip": "rogues",
    "rogue_tender": "rogues",
}

SIZE_CAP = 64 * 1024
TOL = 1e-4
IDLE_ROT_CAP = 20.0
IDLE_SCALE_CAP = 0.06
TICK_RATES = (60.0, 90.0, 120.0)
COMPONENTS = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}

sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "world_one"))
sys.path.insert(0, str(HERE / "world_two"))
sys.path.insert(0, str(HERE / "world_three"))


def _snap(seconds, fps=FPS):
    return round(seconds * fps) / fps


def _strip_gd_comments(text):
    out = []
    for line in text.splitlines():
        in_str = False
        escaped = False
        cut = len(line)
        for i, ch in enumerate(line):
            if escaped:
                escaped = False
                continue
            if ch == "\\" and in_str:
                escaped = True
            elif ch == '"':
                in_str = not in_str
            elif ch == "#" and not in_str:
                cut = i
                break
        out.append(line[:cut])
    return "\n".join(out)


def _extract_gd_block(text, name):
    m = re.search(r"^const\s+%s\s*:=\s*\{" % re.escape(name), text, re.M)
    assert m, "missing const %s in %s" % (name, RECORD_PATH)
    start = m.end() - 1
    depth = 0
    in_str = False
    escaped = False
    for idx in range(start, len(text)):
        ch = text[idx]
        if escaped:
            escaped = False
            continue
        if ch == "\\" and in_str:
            escaped = True
        elif ch == '"':
            in_str = not in_str
        elif not in_str:
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    return text[start:idx + 1]
    raise AssertionError("unclosed block %s" % name)


def _parse_gd_dict(block, scalars):
    clean = _strip_gd_comments(block)
    clean = re.sub(r"\bHOLD_REASON\b", '"HOLD_REASON"', clean)
    for k, v in scalars.items():
        clean = re.sub(r"\b%s\b" % re.escape(k), repr(v), clean)
    return ast.literal_eval(clean)


def load_telegraph_record():
    """Parse startup/active/recovery/clip authority directly from src/combat/telegraph_record.gd."""
    raw = RECORD_PATH.read_text()
    scalars = {}
    for name in ("CLIP_FPS", "CLIP_ATTACK_CAP", "RECOVERY"):
        m = re.search(r"^const\s+%s\s*:=\s*([0-9.]+)\s*$" % name, raw, re.M)
        assert m, "missing const %s in %s" % (name, RECORD_PATH)
        scalars[name] = float(m.group(1))
    rows = _parse_gd_dict(_extract_gd_block(raw, "ROWS"), scalars)
    active_map = _parse_gd_dict(_extract_gd_block(raw, "ACTIVE_SECONDS"), scalars)
    specials = _parse_gd_dict(_extract_gd_block(raw, "SPECIAL_WINDOWS"), scalars)
    clip_specials = _parse_gd_dict(_extract_gd_block(raw, "CLIP_SPECIAL_WINDOWS"), scalars)
    overrides = _parse_gd_dict(_extract_gd_block(raw, "CLIP_TIMING_OVERRIDES"), scalars)
    aliases = _parse_gd_dict(_extract_gd_block(raw, "CLIP_KIND_ALIASES"), scalars)
    return {
        "fps": scalars["CLIP_FPS"],
        "attack_cap": scalars["CLIP_ATTACK_CAP"],
        "recovery": scalars["RECOVERY"],
        "rows": rows,
        "active": active_map,
        "specials": specials,
        "clip_specials": clip_specials,
        "overrides": overrides,
        "aliases": aliases,
    }


def record_timings():
    """Return ({kind: (snapped_windup, snapped_attack, raw_windup, raw_attack)}, attack_cap)."""
    rec = load_telegraph_record()
    fps = rec["fps"]
    cap = rec["attack_cap"]
    by_kind = {}
    for rid, row in rec["rows"].items():
        kind = row["kind"]
        by_kind[kind] = (float(row["pre_shoot"]), float(rec["active"][rid]))
    for rid, row in rec["specials"].items():
        kind = row["kind"]
        if kind not in by_kind:
            by_kind[kind] = (float(row["startup"]), float(row["active"]))
    for kind, row in rec["clip_specials"].items():
        if kind not in by_kind:
            by_kind[kind] = (float(row["startup"]), float(row["active"]))

    out = {}
    for kind in KINDS:
        canonical = rec["aliases"].get(kind, kind)
        assert canonical in by_kind, "missing TelegraphRecord timing for %s (%s)" % (kind, canonical)
        raw_windup, raw_active = by_kind[canonical]
        over = rec["overrides"].get(canonical, {})
        if "windup" in over:
            raw_windup = float(over["windup"])
        raw_attack = float(over["attack"]) if "attack" in over else (cap if raw_active <= 0.0 else min(raw_active, cap))
        out[kind] = (_snap(raw_windup, fps), _snap(raw_attack, fps), raw_windup, raw_attack)
    return out, cap


def leads():
    """Backwards-compatible accessor: {kind: (windup, attack)} and attack_cap."""
    timings, cap = record_timings()
    return {k: (v[0], v[1]) for k, v in timings.items()}, cap


def clip_path(kind):
    return CLIP_DIRS[KIND_FOLDER[kind]] / ("%s_clips.glb" % kind)


def read_glb(data):
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    at = 20 + size
    blob = b""
    if at < len(data):
        length = struct.unpack_from("<I", data, at)[0]
        blob = data[at + 8:at + 8 + length]
    return doc, blob


def accessor(doc, blob, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    width = COMPONENTS[acc["type"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    flat = struct.unpack_from("<%df" % (acc["count"] * width), blob, start)
    return [flat[i * width:(i + 1) * width] for i in range(acc["count"])]


def channels(doc, blob):
    """{clip: {(bone, path): (times, values)}} and {bone: rest translation}."""
    names = {i: n.get("name") for i, n in enumerate(doc["nodes"])}
    rests = {n.get("name"): tuple(n.get("translation", (0, 0, 0))) for n in doc["nodes"]}
    out = {}
    for anim in doc.get("animations", []):
        rows = {}
        for ch in anim["channels"]:
            sampler = anim["samplers"][ch["sampler"]]
            rows[(names[ch["target"]["node"]], ch["target"]["path"])] = (
                [t[0] for t in accessor(doc, blob, sampler["input"])], accessor(doc, blob, sampler["output"]))
        out[anim["name"]] = rows
    return out, rests


def at_rest(path, value, rest):
    if path == "translation":
        return all(abs(a - b) <= TOL for a, b in zip(value, rest))
    if path == "rotation":
        return abs(abs(value[3]) - 1.0) <= TOL
    return all(abs(a - 1.0) <= TOL for a in value)


def angle(q):
    return math.degrees(2 * math.acos(min(1.0, abs(q[3]))))


def peaks(rows, rests):
    rot, squash = 0.0, 0.0
    for (bone, path), (_, values) in rows.items():
        for v in values:
            if path == "rotation":
                rot = max(rot, angle(v))
            elif path == "scale":
                squash = max(squash, max(abs(c - 1.0) for c in v))
    return rot, squash


def verify(kind, data, lead_table, attack_cap, raw_table=None):
    if len(data) > SIZE_CAP:
        return "file %d bytes over %d" % (len(data), SIZE_CAP)
    doc, blob = read_glb(data)
    if doc.get("meshes"):
        return "a clips file carries no mesh"
    if len(doc.get("skins", [])) != 1:
        return "one motion skin, found %d" % len(doc.get("skins", []))
    clips, rests = channels(doc, blob)
    if sorted(clips) != sorted(CLIPS):
        return "clips %s" % sorted(clips)
    lengths = {name: max(max(t) for t, _ in rows.values()) for name, rows in clips.items()}
    windup, attack = lead_table[kind]
    if abs(lengths["windup"] - windup) > 1.0 / FPS + TOL:
        return "windup %.4f s against the lead %.4f s" % (lengths["windup"], windup)
    if attack is not None and abs(lengths["attack"] - attack) > 1.0 / FPS + TOL:
        return "attack %.4f s against the strike %.4f s" % (lengths["attack"], attack)
    if raw_table and kind in raw_table:
        raw_w, raw_a = raw_table[kind]
        for hz in TICK_RATES:
            tick_w = round(raw_w * hz) / hz
            if abs(lengths["windup"] - tick_w) > 1.0 / FPS + TOL:
                return "windup %.4f s drifts from %.0fHz tick %.4f s" % (lengths["windup"], hz, tick_w)
            if raw_a is not None:
                tick_a = round(raw_a * hz) / hz
                if abs(lengths["attack"] - tick_a) > 1.0 / FPS + TOL:
                    return "attack %.4f s drifts from %.0fHz tick %.4f s" % (lengths["attack"], hz, tick_a)
    if lengths["attack"] > attack_cap + 1.0 / FPS:
        return "attack %.4f s over the cap" % lengths["attack"]
    if max(lengths.values()) > 4.0:
        return "a clip over 4 s"
    for name in ("idle", "move"):
        for (bone, path), (times, values) in clips[name].items():
            if any(abs(a - b) > TOL for a, b in zip(values[0], values[-1])):
                return "%s seam: %s %s first %s last %s" % (name, bone, path, values[0], values[-1])
    for name, index, where in (("windup", 0, "starts"), ("hit", -1, "ends"), ("attack", -1, "ends")):
        for (bone, path), (_, values) in clips[name].items():
            if not at_rest(path, values[index], rests.get(bone, (0, 0, 0))):
                return "%s %s off rest: %s %s %s" % (name, where, bone, path, values[index])
    idle_rot, idle_squash = peaks(clips["idle"], rests)
    wind_rot, wind_squash = peaks(clips["windup"], rests)
    if idle_rot > IDLE_ROT_CAP or idle_squash > IDLE_SCALE_CAP:
        return "idle peaks %.1f deg, %.3f squash over the caps" % (idle_rot, idle_squash)
    if idle_rot >= wind_rot:
        return "idle rotation %.1f deg reaches the wind-up's %.1f deg" % (idle_rot, wind_rot)
    if idle_squash >= wind_squash:
        return "idle squash %.3f reaches the wind-up's %.3f" % (idle_squash, wind_squash)
    return None


def _builder_for(kind):
    if kind in W1_FIELD_KINDS:
        import field_motion as mod
        return mod, mod.OUT
    if kind in W1_SPECIAL_KINDS:
        import specials_field_motion as mod
        return mod, mod.OUT
    if kind in W2_KINDS:
        import dig_field_motion as mod
        return mod, mod.OUT
    if kind in W3_KINDS:
        import highdraft_field_motion as mod
        return mod, mod.OUT
    import procedural_clips_motion as mod
    return mod, mod.OUT_MAP


def rebuild(kinds):
    """Rebuilds into a scratch copy of each clip folder and compares bytes."""
    failures = {}
    with tempfile.TemporaryDirectory(prefix="scrapkeep-vfc-") as scratch:
        for kind in kinds:
            mod, orig_out = _builder_for(kind)
            try:
                if isinstance(orig_out, dict):
                    mod.OUT_MAP = {k: scratch for k in orig_out}
                else:
                    mod.OUT = scratch
                mod.build(kind)
            finally:
                if isinstance(orig_out, dict):
                    mod.OUT_MAP = orig_out
                else:
                    mod.OUT = orig_out
            fresh = (Path(scratch) / ("%s_clips.glb" % kind)).read_bytes()
            shipped = clip_path(kind).read_bytes()
            if fresh != shipped:
                failures[kind] = "rebuild differs from the shipped bytes"
    return failures


def selftest(lead_table, attack_cap, raw_table):
    data = clip_path("chaser").read_bytes()
    assert verify("chaser", data, lead_table, attack_cap, raw_table) is None, "clean chaser must pass"
    doc, blob = read_glb(data)

    def pack(d, b):
        text = json.dumps(d, separators=(",", ":")).encode()
        text += b" " * ((4 - len(text) % 4) % 4)
        body = b"".join([struct.pack("<I4s", len(text), b"JSON"), text, struct.pack("<I4s", len(b), b"BIN\x00"), b])
        return struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body

    broken = {}
    meshy = json.loads(json.dumps(doc))
    meshy["meshes"] = [{"primitives": []}]
    broken["extra mesh"] = pack(meshy, blob)
    wrong = dict(lead_table)
    wrong["chaser"] = (lead_table["chaser"][0] + 0.2, lead_table["chaser"][1])
    seam_blob = bytearray(blob)
    idle = next(a for a in doc["animations"] if a["name"] == "idle")
    sampler = idle["samplers"][idle["channels"][0]["sampler"]]
    acc = doc["accessors"][sampler["output"]]
    view = doc["bufferViews"][acc["bufferView"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    value = struct.unpack_from("<f", seam_blob, start)[0]
    struct.pack_into("<f", seam_blob, start, value + 0.25)
    broken["broken seam"] = pack(doc, bytes(seam_blob))
    ok = True
    for label, bad in broken.items():
        result = verify("chaser", bad, lead_table, attack_cap, raw_table)
        print("SELFTEST %s -> %s" % (label, "FAIL as required" if result else "PASSED (wrong)"))
        ok = ok and result is not None
    result = verify("chaser", data, wrong, attack_cap, raw_table)
    print("SELFTEST wrong wind-up -> %s" % ("FAIL as required" if result else "PASSED (wrong)"))
    return ok and result is not None


def _script_argv():
    if "--" in sys.argv:
        return sys.argv[sys.argv.index("--") + 1:]
    for flag in ("-P", "--python"):
        if flag in sys.argv:
            return sys.argv[sys.argv.index(flag) + 2:]
    return sys.argv[1:]


def main():
    argv = _script_argv()
    parser = argparse.ArgumentParser()
    parser.add_argument("--kind")
    parser.add_argument("--rebuild", action="store_true")
    parser.add_argument("--selftest", action="store_true")
    opts = parser.parse_args(argv)
    kinds = [opts.kind] if opts.kind else list(KINDS)
    timings, attack_cap = record_timings()
    lead_table = {k: (v[0], v[1]) for k, v in timings.items()}
    raw_table = {k: (v[2], v[3]) for k, v in timings.items()}
    failed = False
    passed = 0
    if opts.selftest and not selftest(lead_table, attack_cap, raw_table):
        print("FIELD_CLIPS: FAIL selftest")
        failed = True
    rebuilt = rebuild(kinds) if opts.rebuild else {}
    for kind in kinds:
        path = clip_path(kind)
        why = "missing" if not path.exists() else verify(kind, path.read_bytes(), lead_table, attack_cap, raw_table)
        why = why or rebuilt.get(kind)
        if why:
            failed = True
            print("FIELD_CLIPS: FAIL %s: %s" % (kind, why))
        else:
            passed += 1
            print("FIELD_CLIPS: PASS %s %d clips%s" % (kind, len(CLIPS), " (rebuild byte-identical)" if opts.rebuild else ""))
    print("FIELD_CLIPS: SUMMARY %d/%d verified" % (passed, len(kinds)))
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
