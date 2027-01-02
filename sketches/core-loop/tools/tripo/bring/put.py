"""Last step for a thing that stands still: its files, their import settings, its row in the park's list and in the registry.

It replaces the old model under the old file names. Prints what one place costs: triangles at each distance, and the pictures' memory."""
import json
import pathlib
import shutil
import struct
import subprocess
import sys

WORK, RECIPE = pathlib.Path(sys.argv[-2]), pathlib.Path(sys.argv[-1])
GAME = pathlib.Path(__file__).resolve().parents[3]
ROW = json.loads(RECIPE.read_text())
FACTS = json.loads((WORK / "facts.json").read_text())
PICTURES = ("color", "normal", "orm")
# What the importer may not guess: packed for the card, all sizes kept, and which one is a relief.
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=false
compress/normal_map=%d
mipmaps/generate=true
detect_3d/compress_to=1
"""


def _write(path, data):
    path.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n")


def _registry(rows, want):
    """Writes into the row that has this id, or adds it."""
    for row in rows:
        if row["id"] == want["id"]:
            row.update(want)
            return
    rows.append(want)


def _open(path):
    raw = path.read_bytes()
    length = struct.unpack("<I", raw[12:16])[0]
    return json.loads(raw[20 : 20 + length]), raw[28 + length :]


def _seat(new, old):
    """The new mesh in the place of one part of the old model, whose other parts and named points stay as they are. With `loses` the old
    part stays too, without the sides that wear those materials; `moves` shifts points and lifts sides of one material out of it."""
    (add, more), (kit, data) = _open(new), _open(old)
    blocks = [(data, view) for view in kit["bufferViews"]] + [(more, view) for view in add["bufferViews"]]
    was = {key: len(kit.get(key, [])) for key in ("bufferViews", "accessors", "images", "textures", "samplers", "materials", "meshes")}
    for row in add["accessors"] + add.get("images", []):
        row["bufferView"] += was["bufferViews"]
    for row in add.get("textures", []):
        row["source"] += was["images"]
        row["sampler"] += was["samplers"]
    for paint in add["materials"]:
        for spot in [*paint.get("pbrMetallicRoughness", {}).values(), *paint.values()]:
            if isinstance(spot, dict) and "index" in spot:
                spot["index"] += was["textures"]
    for mesh in add["meshes"]:
        for side in mesh["primitives"]:
            side["attributes"] = {key: at + was["accessors"] for key, at in side["attributes"].items()}
            side["indices"] += was["accessors"]
            side["material"] += was["materials"]
    for key in was:
        kit[key] = kit.get(key, []) + add.get(key, [])
    nodes = {node["name"]: node for node in kit["nodes"]}
    part = ROW["part"]
    names = [paint["name"] for paint in kit["materials"]]
    if "loses" in ROW:
        sides = kit["meshes"][nodes[part]["mesh"]]["primitives"]
        loose = {name: [side for side in sides if names[side.get("material", 0)] == name] for name in names}
        sides[:] = [side for side in sides if names[side["material"]] not in {*ROW["loses"], *ROW.get("moves", {})}]
    for name, way in ROW.get("moves", {}).items():
        if name in nodes:
            nodes[name]["translation"] = way
        else:
            kit["meshes"].append({"name": name, "primitives": loose[name]})
            nodes[part]["children"].append(len(kit["nodes"]))
            kit["nodes"].append({"name": name, "mesh": len(kit["meshes"]) - 1, "translation": way})
    for made in add["nodes"]:
        mesh = {**kit["meshes"][was["meshes"] + made["mesh"]], "name": made["name"]}
        seat = part if made["name"] == ROW["name"] and "loses" not in ROW else made["name"]
        if seat in nodes:
            nodes[seat]["mesh"] = len(kit["meshes"])
            if "translation" in made:
                nodes[seat]["translation"] = made["translation"]
        else:
            nodes[part]["children"].append(len(kit["nodes"]))
            kit["nodes"].append({**made, "mesh": len(kit["meshes"])})
        kit["meshes"].append({**mesh, "name": seat})
    for node in kit["nodes"]:
        if node["name"] in (ROW["name"], ROW.get("door", {}).get("name")) and "at" in ROW:
            node["translation"] = [a + b for a, b in zip(node.get("translation", [0, 0, 0]), ROW["at"])]
    # Only what is still worn is written.
    worn = sorted({node["mesh"] for node in kit["nodes"] if "mesh" in node})
    for node in kit["nodes"]:
        if "mesh" in node:
            node["mesh"] = worn.index(node["mesh"])
    kit["meshes"] = [kit["meshes"][k] for k in worn]
    used = {at for mesh in kit["meshes"] for side in mesh["primitives"] for at in [*side["attributes"].values(), side["indices"]]}
    keep = sorted(used)
    slot = {at: k for k, at in enumerate(keep)}
    for mesh in kit["meshes"]:
        for side in mesh["primitives"]:
            side["attributes"] = {key: slot[at] for key, at in side["attributes"].items()}
            side["indices"] = slot[side["indices"]]
    kit["accessors"] = [kit["accessors"][at] for at in keep]
    views, out = [], b""
    for row in kit["accessors"] + kit["images"]:
        source, view = blocks[row["bufferView"]]
        start = view.get("byteOffset", 0)
        row["bufferView"] = len(views)
        views.append({**view, "buffer": 0, "byteOffset": len(out)})
        out += source[start : start + view["byteLength"]]
        out += b"\0" * (-len(out) % 4)
    kit["bufferViews"], kit["buffers"] = views, [{"byteLength": len(out)}]
    text = json.dumps(kit, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    old.write_bytes(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(out)) + struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(out), 0x004E4942) + out)


def _one_piece(to, recipe):
    """A thing outside the parks' lists: one model with its pictures inside, and a row in the registry file the recipe names."""
    res = "res://" + str(to.relative_to(GAME))
    if "part" in ROW:
        _seat(WORK / "out.glb", to.with_suffix(".glb"))
    else:
        shutil.copyfile(WORK / "out.glb", to.with_suffix(".glb"))
    row = {"ships": True, "loader": ROW["loader"], "provenance": {"recipe": recipe, "notes": "Made with Tripo from a picture, thinned and painted by tools/tripo/bring.py."}}
    fragment = GAME / "assets/registry.d" / (ROW["registry"] + ".json")
    registry = json.loads(fragment.read_text())
    want = {"id": to.name, "path": res + ".glb", "class": ROW["class"], **row}
    if "part" in ROW:  # The rest of the model is as it was, and so are its limits and its history.
        was = next(old for old in registry["assets"] if old["path"] == want["path"])
        want = {"id": was["id"], "provenance": {**was["provenance"], "part": {"name": ROW["part"], **row["provenance"]}}}
    _registry(registry["assets"], want)
    for picture in PICTURES:  # The importer wants them beside the model under these names, and takes them out only when it knows none of them.
        shutil.copyfile(WORK / (picture + ".jpg"), to.with_name("%s_%s.jpg" % (to.name, picture)))
        to.with_name("%s_%s.jpg.import" % (to.name, picture)).write_text(IMPORT % (picture == "normal"))
        _registry(registry["assets"], {"id": "%s_%s" % (to.name, picture), "path": "%s_%s.jpg" % (res, picture), "class": "texture", **row})
    _write(fragment, registry)
    subprocess.run([sys.executable, str(GAME / "tools/fold_registry.py")], check=True, stdout=subprocess.DEVNULL)


def main():
    to = GAME / "assets/models" / ROW["to"]
    kind, home = to.name, to.parent
    if "registry" in ROW:
        return _one_piece(to, str(RECIPE.resolve().relative_to(GAME)))
    res = "res://" + str(home.relative_to(GAME)) + "/"
    recipe = str(RECIPE.resolve().relative_to(GAME))
    kit_file, fragment = home / "manifest.json", GAME / ("assets/registry.d/park_props_%s.json" % home.name)
    kit, registry = json.loads(kit_file.read_text()), json.loads(fragment.read_text())
    loader = next(row["loader"] for row in registry["assets"] if row["path"].startswith(res + kind + "_"))
    for picture in PICTURES:
        name = "%s_t_%s.jpg" % (kind, picture)
        shutil.copyfile(WORK / (picture + ".jpg"), home / name)
        settings = home / (name + ".import")
        if not settings.exists():
            settings.write_text(IMPORT % (picture == "normal"))
        note = "Worn by %s in every state, near and middle." % kind
        _registry(registry["assets"], {"id": "dprop_%s_%s_t_%s" % (home.name, kind, picture), "path": res + name, "class": "texture", "ships": True, "loader": loader, "provenance": {"recipe": recipe, "notes": note}})
    held = kit["kinds"][kind]["class"]
    for state, facts in FACTS["states"].items():
        variant = kit["kinds"][kind]["variants"][state]
        variant.pop("perch", None)
        variant.update(tris=facts["tris"], radius=facts["radius"], height=facts["height"], pictured=True)
        if "perch" in facts:
            variant["perch"] = facts["perch"]
        for level, tris in enumerate(facts["tris"]):
            name = "%s_%s%s" % (kind, state, "_lod%d" % level if level else "")
            shutil.copyfile(WORK / (name + ".glb"), home / (name + ".glb"))
            low, high = facts["bounds"][level]
            size = [round(b - a, 4) for a, b in zip(low, high)]
            note = "%s variant %s LOD%d (%d tris), made with Tripo from a picture, thinned and painted by tools/tripo/bring.py." % (kind, state, level, tris)
            _registry(registry["assets"], {"id": "dprop_%s_%s" % (home.name, name), "path": res + name + ".glb", "class": held if level == 2 or held != "dress_prop" else "dress_prop_pictured", "provenance": {"recipe": recipe, "notes": note}, "bounds": {"min": low, "max": high, "size": size}})
    _write(kit_file, kit)
    _write(fragment, registry)
    subprocess.run([sys.executable, str(GAME / "tools/fold_registry.py")], check=True, stdout=subprocess.DEVNULL)
    side = FACTS["picture"]
    memory = side * side * (0.5 + 1.0 + 0.5) * 4 / 3 / 2**20  # BC1, BC5, BC1, with all smaller sizes
    print(json.dumps({"name": kind, "triangles": FACTS["states"]["a"]["tris"], "pictures_mb": round(memory, 1), "draws_for_each_state_and_block": 1}))


main()
