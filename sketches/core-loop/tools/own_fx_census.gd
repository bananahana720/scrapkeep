extends "res://tools/self_play.gd"

# The bot plays while every drawn node under the player's own modules is measured: how much
# of the screen and of the ball it covers and how long it stays. Writes one JSON file.
#   --self-play-script=res://tools/own_fx_census.gd --own-fx-census=<file> --own-fx-seconds=40

const ScreenInk := preload("res://tools/screen_ink.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const EVERY := 12
const SCENERY := ["world/", "boss/", "presentation/park_", "presentation/site_markers", "presentation/set_dressing",
	"presentation/dig_", "presentation/highdraft_", "presentation/spillway", "presentation/landmark",
	"presentation/ambient", "presentation/world_", "presentation/title_"]

var _out := ""
var _seconds := 40.0
var _played := 0.0
var _tick := 0
var _samples := 0
var _rows := {}
var _last_seen := {}


func _ready() -> void:
	super()
	process_priority = 1000
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--own-fx-census="):
			_out = arg.trim_prefix("--own-fx-census=")
		elif arg.begins_with("--own-fx-seconds="):
			_seconds = float(arg.trim_prefix("--own-fx-seconds="))


func _process(delta: float) -> void:
	if _out == "" or game.flow == null or not game.flow.in_play():
		return
	_played += delta
	_tick += 1
	if _tick % EVERY == 0:
		_measure(delta * EVERY)
	if _played >= _seconds:
		_write()
		_out = ""
		get_tree().quit()


func _measure(span: float) -> void:
	var cam: Camera3D = game.get_viewport().get_camera_3d()
	if cam == null:
		return
	_samples += 1
	if _samples % 50 == 0:
		print("own-fx census: %.0f s of play measured" % _played)
	var ball := ScreenInk.circle_cells(cam, game.player.shown_position(), Tuning.RADIUS)
	var seen := {}
	for node in game.find_children("*", "GeometryInstance3D", true, false):
		if not node.is_visible_in_tree() or _scenery(node):
			continue
		var cells := {}
		if node is GPUParticles3D or node is CPUParticles3D:
			if not node.emitting:
				continue
		elif not ScreenInk.paint(node, cam, cells):
			continue
		var key := _label(node)
		var row: Dictionary = seen.get(key, {"cells": {}, "nodes": 0})
		row.cells.merge(cells)
		row.nodes += 1
		seen[key] = row
	for key in seen:
		var cells: Dictionary = seen[key].cells
		var on_ball := 0
		for cell in cells:
			if ball.has(cell):
				on_ball += 1
		var row: Dictionary = _rows.get(key, {"seconds": 0.0, "longest": 0.0, "run": 0.0, "screen_sum": 0.0, "screen_max": 0.0, "ball_sum": 0.0, "ball_max": 0.0, "n": 0, "nodes_max": 0, "first": _played})
		var screen := float(cells.size()) / float(ScreenInk.COLS * ScreenInk.ROWS)
		var over := float(on_ball) / float(maxi(1, ball.size()))
		row.n += 1
		row.seconds += span
		row.run = row.run + span if _last_seen.has(key) else span
		row.longest = maxf(row.longest, row.run)
		row.screen_sum += screen
		row.screen_max = maxf(row.screen_max, screen)
		row.ball_sum += over
		row.ball_max = maxf(row.ball_max, over)
		row.nodes_max = maxi(row.nodes_max, seen[key].nodes)
		_rows[key] = row
	_last_seen = seen


# The world and what lives in it are not the player's gear.
func _scenery(node: Node) -> bool:
	var at := node
	while at != null and at != game:
		if at.is_in_group("enemy"):
			return true
		var held: Script = at.get_script()
		if held != null:
			for prefix in SCENERY:
				if held.resource_path.begins_with("res://src/" + prefix):
					return true
		at = at.get_parent()
	return false


# The nearest script that owns the node, then the path of names below it.
func _label(node: Node) -> String:
	var names := PackedStringArray()
	var at := node
	var script := ""
	while at != null:
		var held: Script = at.get_script()
		if held != null and held.resource_path != "":
			script = held.resource_path.trim_prefix("res://src/")
			break
		names.append(_plain(at.name))
		at = at.get_parent()
	names.reverse()
	var mesh := ""
	var material: Material = (node as GeometryInstance3D).material_override
	if node is MeshInstance3D and node.mesh != null:
		mesh = node.mesh.get_class()
		if material == null and node.mesh.get_surface_count() > 0:
			material = node.get_active_material(0)
	elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null:
		mesh = "Multi"
		if material == null and node.multimesh.mesh.get_surface_count() > 0:
			material = node.multimesh.mesh.surface_get_material(0)
	var look := ""
	if material is ShaderMaterial and material.shader != null:
		look = "shader:" + str(hash(material.shader.code) % 10000)
	elif material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		look = "#%s%s" % [base.albedo_color.to_html(), " unshaded" if base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED else ""]
	return "%s | %s | %s %s %s" % [script, "/".join(names), node.get_class(), mesh, look]


func _plain(name: StringName) -> String:
	var text := String(name)
	if text.begins_with("@"):
		return text.get_slice("@", 1)
	return text.rstrip("0123456789")


func _write() -> void:
	var file := FileAccess.open(_out, FileAccess.WRITE)
	file.store_string(JSON.stringify({"seconds": _played, "samples": _samples, "rows": _rows}, "\t"))
	file.close()
	print("own-fx census: %d rows over %.1f s -> %s" % [_rows.size(), _played, _out])
