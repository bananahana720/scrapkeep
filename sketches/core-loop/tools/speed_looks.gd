extends "res://tools/self_play.gd"
# Names every set of paint switches and every shader that turns up for the first time in play, and every picture over 150 ms.
const PK := preload("res://src/core/paint_keep.gd")
var _seen := {}
var _alive := {}
var _n := 0

func _ready() -> void:
	super()
	RenderingServer.frame_post_draw.connect(_drawn)

var _last := -1
var _built := 0
var _on := false

func _drawn() -> void:
	var now_us := Time.get_ticks_usec()
	var built := 0
	for m in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		built += int(Performance.get_monitor(m))
	var ms := (now_us - _last) / 1000.0
	if _last > 0 and ms > 150.0 and _on:
		print("STOP %.3f s, %.0f ms, new pipelines %d, park %d %s, stage_time %.2f" % [now_us / 1e6, ms, built - _built, game.run.stage, game.flow.state_name(), game.run.stage_time])
	_last = now_us
	_built = built

# The set that is about to be drawn is written down before the picture, so a new look stands right above its STOP.
func _process(_d: float) -> void:
	if game == null or game.flow == null or game.run == null: return
	_on = game.flow.in_play()
	if not _on: return
	var from := Time.get_ticks_usec()
	var now := {}
	_walk(get_tree().root, now)
	_n += 1
	for key in now:
		if not _seen.has(key):
			_seen[key] = true
			if _n > 1: print("NEW %.3f s, stage_time %.2f: %s <- %s" % [Time.get_ticks_usec() / 1e6, game.run.stage_time, key, now[key]])
		elif not _alive.has(key):
			print("BACK %.3f s: %s" % [Time.get_ticks_usec() / 1e6, key])
	_alive = now
	if _n % 600 == 0: print("WALK %.1f ms" % ((Time.get_ticks_usec() - from) / 1000.0))

func _name(m) -> String:
	if m is ShaderMaterial:
		if m.shader == null: return "none"
		return "S:" + (m.shader.resource_path if m.shader.resource_path != "" else "code%d#%d" % [hash(m.shader.code), m.shader.get_instance_id() % 1000003])
	if m is StandardMaterial3D:
		return "P:%d" % hash(PK._set_of(m))
	return m.get_class()

func _add(now: Dictionary, m, n: Node, fmt: int, more := "") -> void:
	var guard := 0
	while m != null and guard < 5:
		var key := _name(m) + " f%x" % (fmt & 0xffffff) + more
		if not now.has(key):
			var sw := ""
			if m is StandardMaterial3D: sw = " t%d s%d em%s cull%d" % [m.transparency, m.shading_mode, m.emission_enabled, m.cull_mode]
			now[key] = str(n.get_path()).right(110) + sw
		m = m.next_pass
		guard += 1

func _walk(n: Node, now: Dictionary) -> void:
	if n is Node3D and not n.visible: return
	if n is GeometryInstance3D:
		var more := " i" if n is MultiMeshInstance3D or n is GPUParticles3D or n is CPUParticles3D else ""
		if n.transparency > 0.0: more += " fade"
		var mesh = null
		if n is MeshInstance3D: mesh = n.mesh
		elif n is MultiMeshInstance3D and n.multimesh != null: mesh = n.multimesh.mesh
		elif n is GPUParticles3D: mesh = n.draw_pass_1
		elif n is CPUParticles3D: mesh = n.mesh
		if n.material_overlay != null: _add(now, n.material_overlay, n, 0, more + " over")
		if mesh != null:
			for i in mesh.get_surface_count():
				var m = n.material_override
				if m == null and n is MeshInstance3D: m = n.get_surface_override_material(i)
				if m == null: m = mesh.surface_get_material(i)
				var fmt := 0
				if mesh is ArrayMesh: fmt = mesh.surface_get_format(i)
				if m != null: _add(now, m, n, fmt, more)
				else: now["NOMAT f%x" % fmt + more] = str(n.get_path()).right(110)
	elif n is Light3D:
		now["LIGHT %s shadow%s" % [n.get_class(), n.shadow_enabled]] = str(n.get_path()).right(110)
	elif n is Decal: now["DECAL"] = str(n.get_path()).right(110)
	elif n is SubViewport: now["VIEW %s" % n.size] = str(n.get_path()).right(110)
	elif n is WorldEnvironment and n.environment != null:
		var e = n.environment
		now["ENV glow%s fog%s vol%s ssr%s ssao%s adj%s" % [e.glow_enabled, e.fog_enabled, e.volumetric_fog_enabled, e.ssr_enabled, e.ssao_enabled, e.adjustment_enabled]] = "env"
	for c in n.get_children(): _walk(c, now)
