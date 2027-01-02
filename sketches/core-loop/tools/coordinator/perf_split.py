#!/usr/bin/env python3
"""Split a perf.data from perf_record.sh into engine areas by self time, and list
inclusive time under a few engine entry points.

    perf_split.py <perf.data>
"""
import re
import subprocess
import sys
from collections import Counter

AREAS = [
    ("gdscript_vm", r"GDScript|Variant|StringName|Callable|Array::|Dictionary::|Packed|HashMap|RefCounted|Object::|ClassDB|MethodBind|String::|CowData|Memory::|malloc|free|_int_|memcpy|memmove|memset"),
    ("jolt_physics", r"JPH::|Jolt"),
    ("rendering", r"Render|Rasterizer|Vulkan|vk|Shader|Mesh|Material|Texture|Light|Cull|BVH|Canvas|Viewport|Visual|Font|TextServer|Particles|MultiMesh|Skeleton"),
    ("audio", r"Audio|Pulse|pa_|Vorbis|vorbis|stb_|Resampl"),
    ("scene_tree", r"Node|SceneTree|Transform|Basis|Vector3|Quaternion|AABB|Animation|Tween|Control|Area3D|CollisionObject|RigidBody|CharacterBody|PhysicsServer|PhysicsDirect"),
]
ENTRY = ["GDScriptFunction::call", "JPH::PhysicsSystem::Update", "JoltSpace3D::step", "SceneTree::physics_process",
    "SceneTree::process", "RenderingServerDefault::_draw", "RendererViewport::draw_viewports", "AudioServer::_mix_step",
    "AudioServer::_driver_process", "JoltPhysicsDirectSpaceState3D::intersect_ray", "MultiMesh::set_buffer",
    "ArrayMesh::add_surface_from_arrays", "ImmediateMesh::surface_end", "Node::add_child", "Object::emit_signalp",
    "Node::duplicate", "JoltShapedObject3D::_try_build_shape", "ResourceLoader::load"]


def report(data, *args):
    cmd = ["perf", "report", "-i", data, "--stdio", "-g", "none", *args]
    return subprocess.run(cmd, capture_output=True, text=True).stdout


def main():
    data = sys.argv[1]
    areas = Counter()
    dsos = Counter()
    threads = Counter()
    for line in report(data, "--no-children", "--sort", "comm,dso,symbol").splitlines():
        m = re.match(r"\s*([\d.]+)%\s+(\S+)\s+(\S+)\s+\[.\]\s+(.*)", line)
        if not m:
            continue
        pct, comm, dso, symbol = float(m[1]), m[2], m[3], m[4]
        threads[comm] += pct
        dsos[dso] += pct
        if "godot" not in dso:
            area = "driver_and_libs:" + dso
        else:
            area = next((name for name, pattern in AREAS if re.search(pattern, symbol)), "engine_other")
        areas[area] += pct
    print("self time by thread:")
    for name, pct in threads.most_common(8):
        print(f"  {pct:6.2f}%  {name}")
    print("self time by area:")
    for name, pct in areas.most_common(14):
        print(f"  {pct:6.2f}%  {name}")
    print("inclusive time under entry points (overlapping):")
    inclusive = report(data, "--children", "--sort", "symbol")
    for entry in ENTRY:
        best = 0.0
        for line in inclusive.splitlines():
            m = re.match(r"\s*([\d.]+)%\s+([\d.]+)%\s+\[.\]\s+(.*)", line)
            if m and m[3].startswith(entry):
                best = max(best, float(m[1]))
        print(f"  {best:6.2f}%  {entry}")


main()
