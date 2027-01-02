"""One list of files a park for far_land.gd, and their rows in the asset registry: `far_bundle.py`.

The game asks for a park's bundle once and everything in it comes along on one thread.
"""

import json
import re
from pathlib import Path

import far_signs
import far_stand

HERE = Path(__file__).resolve().parent.parent
FAR = HERE / "assets" / "far"
SHADERS = {"land": "far_land", "water": "far_water", "sky": "far_sky", "cloud": "far_cloud"}
PILLARS = FAR / "pillars"


def rows():
    text = (HERE / "src/presentation/far_land.gd").read_text()
    table = text[text.index("const ROWS := {") :].split("\n}", 1)[0]
    read = re.findall(r'^\t"(\w+)": \{(.*)\},$', table, re.M)
    lines = table.splitlines()[1:]
    assert len(read) == len(lines), "a row of ROWS spans lines: keep each place on one line, or its bundle is skipped"
    for park, row in read:
        yield park, dict(re.findall(r'"(land|sky|towers|signs)": "?(\w+)"?', row)), '"lake"' in row, '"sea"' in row


def pick(folder, stem, kind):
    return sorted(folder.glob(f"{stem}_*{kind}"), key=lambda p: int(p.stem.split("_")[-1]))


def write(park, row, lake, sea):
    files, parts = [], {}
    def add(key, paths, one=False):
        if not paths:
            return
        for p in paths:
            if p not in files:
                files.append(p)
        ids = [f'ExtResource("{files.index(p) + 1}")' for p in paths]
        parts[key] = ids[0] if one else "[" + ", ".join(ids) + "]"
    shaders = HERE / "assets/shaders"
    for key, name in SHADERS.items():
        if key == "sky" or "land" in row and (key == "land" or key == "water" and lake or key == "cloud" and sea):
            add(key + "_shader", [shaders / f"{name}.gdshader"], True)
    if "land" in row:
        land = FAR / row["land"]
        for ring in ("wide",) if sea else ("wide", "near"):
            add(ring, pick(land, ring, ".glb"))
            add(ring + "_maps", pick(land, ring, ".webp"))
        add("collar", [] if sea else pick(FAR / park, "collar", ".glb"))
        add("works", pick(FAR / park, "works", ".glb"))
        add("own_maps", pick(FAR / park, "own", ".webp"))
    if sea:
        add("sea_maps", [FAR / "sea.webp"])
        add("inside_shader", [shaders / "far_inside.gdshader"], True)
        add("pillar_shader", [shaders / "far_pillar.gdshader"], True)
        if "towers" in row:
            add("tower_shader", [shaders / "far_tower.gdshader"], True)
            add("towers", [FAR / "towers_0.glb"])
        if "signs" in row:
            add("sign_shader", [shaders / "far_sign.gdshader"], True)
            add("fall_shader", [shaders / "far_fall.gdshader"], True)
            add("signs", pick(FAR / park, "signs", ".glb"))
            parts["signs_at"] = "[" + ", ".join("Transform3D(" + ", ".join(f"{v:.6g}" for v in pose) + ")" for pose in far_signs.poses()) + "]"
        add("pine_shader", [shaders / "far_pine.gdshader"], True)
        add("pillars", [PILLARS / f"{kind}_{level}.glb" for kind in far_stand.KINDS for level in range(3)])
        add("pillar_solids", [PILLARS / f"{kind}.webp" for kind in far_stand.KINDS])
        parts["stand"] = "PackedFloat32Array(" + ", ".join(f"{v:.6g}" for v in far_stand.stand(park, far_stand.PARKS[park]).ravel()) + ")"
    add("sky_maps", pick(FAR / "sky", row["sky"] + "_fine", ".webp"))
    add("light", [FAR / "sky" / f"{row['sky']}_light.hdr"], True)
    kind = {".glb": "PackedScene", ".webp": "Image", ".hdr": "Texture2D", ".gdshader": "Shader"}
    out = [f'[gd_resource type="Resource" load_steps={len(files) + 1} format=3]', ""]
    out += [f'[ext_resource type="{kind[p.suffix]}" path="res://{p.relative_to(HERE)}" id="{i + 1}"]' for i, p in enumerate(files)]
    out += ["", "[resource]", "metadata/files = {"] + [f'"{k}": {v},' for k, v in parts.items()] + ["}", ""]
    (FAR / f"{park}.tres").write_text("\n".join(out))
    print(f"{park}: {len(files)} files")


def registry():
    note = HERE / "assets/registry.d/far_land.json"
    skies = {r["id"].split("_")[2]: r["provenance"] for r in json.loads(note.read_text())["assets"] if r["id"].startswith("far_sky_")}
    out = []
    for p in sorted(q for q in FAR.rglob("*") if q.suffix in (".glb", ".webp", ".hdr")):
        name = "_".join(p.relative_to(FAR).with_suffix("").parts)
        glb = p.suffix == ".glb"
        row = {"id": "far_" + name + ("" if glb else p.suffix), "path": f"res://{p.relative_to(HERE)}", "class": "landform" if glb else "texture",
               "ships": True, "loader": "src/presentation/far_land.gd"}
        if glb:
            row["origin"] = "centre"
        if p.parent.name == "sky":
            row["provenance"] = skies[p.name.split("_")[0]]
        elif p.parent == PILLARS:
            row["provenance"] = {"source": "Original granite carved out of a solid block along its joints and beds in tools/far_pillar.py",
                                 "recipe": "python tools/far_pillar.py: " + ("stone and cliff pines, one of three levels of detail." if glb else "distances to the surface, 256 layers of height in one grey picture.")}
        elif p.stem == "towers_0":
            row["provenance"] = {"source": "Original dead clock towers of cut stone made in tools/far_tower.py", "recipe": "python tools/far_tower.py."}
        elif p.stem.startswith("signs_"):
            row["provenance"] = {"source": "Original mine headframe and falling water made in tools/far_signs.py", "recipe": "python tools/far_signs.py, then tools/far_bundle.py."}
        elif p.stem == "sea":
            row["provenance"] = {"source": "Original cloud tops made of domes upon domes in tools/far_sea.py",
                                 "recipe": "python tools/far_sea.py: slope east, slope south, height and open sky, four grey tiles."}
        else:
            what = "a slice of a ring of land round the parks" if glb else "slopes, open sky, shore, sun and washes in grey"
            if p.stem == "works_0":
                what = "a headframe and a line of poles behind the rim"
            row["provenance"] = {"source": "Original ground worn by water and rockfall in tools/far_land.py",
                                 "recipe": f"python tools/far_land.py, then tools/far_bundle.py: {what}."}
        out.append(row)
    note.write_text(json.dumps({"assets": out}, indent=1) + "\n")
    print(f"{len(out)} registry rows")


if __name__ == "__main__":
    for each in rows():
        write(*each)
    registry()
