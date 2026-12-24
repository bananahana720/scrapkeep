extends Node3D
# What prizes that hang in the open look like: the sign of a find with a column of light over it, seen from the way in,
# and an iron ring for each that still holds it. The rings glow while the player can break one.

const ActivityView := preload("res://src/world/activity_view.gd")
const HungPrizes := preload("res://src/world/hung_prizes.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")

# From afar the sign keeps its size on the screen. It is seen from the way in, and small enough to fly through.
const SIGN_SCALE := Vector2(3.5, 16.0)
const SIGN_PER_M := 0.032
const HOME_S := 0.7
const COLUMN_M := 60.0
const COLUMN_ALPHA := 0.4
# The column is thin air for whoever is under it.
const COLUMN_FADE_M := Vector2(30.0, 90.0)
const RING_M := 4.4
const RING_THICK_M := 0.45
const RING_GAP_M := 1.5
const RINGS_FROM_M := -4.0
const HINT_M := 110.0
const TURN := 0.6

var _prizes: HungPrizes
var _audio
var _views: Array[Node3D] = []
var _iron: StandardMaterial3D
var _hot: StandardMaterial3D
# The signs on their way to the ball: [sign, from, seconds].
var _going: Array = []


func show_prizes(prizes: HungPrizes, audio) -> void:
	_prizes = prizes
	_audio = audio
	_iron = HeatView.paint(HeatView.SOOT, 0.0)
	_hot = HeatView.paint(HeatView.FIRE, 2.2)
	for p in prizes.prizes:
		_views.append(_view(p))
	prizes.loosened.connect(_broke)
	prizes.won.connect(_give)


# Child 0 is the sign, child 1 the column, then the rings from the lowest up.
func _view(p: Dictionary) -> Node3D:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = p.at
	var sign_of := ActivityView.gem("cracked_cache")
	holder.add_child(sign_of)
	var column := MeshInstance3D.new()
	column.mesh = PropMeshes.scrap_beacon_column(1.1, 0.5, COLUMN_M)
	column.material_override = Palette.unshaded(Color(HeatView.FIRE, COLUMN_ALPHA))
	column.position.y = COLUMN_M * 0.5 + 4.0
	holder.add_child(column)
	for i in int(p.rings):
		var hoop := TorusMesh.new()
		hoop.inner_radius = RING_M
		hoop.outer_radius = RING_M + RING_THICK_M
		var ring := MeshInstance3D.new()
		ring.mesh = hoop
		ring.position.y = RINGS_FROM_M + i * RING_GAP_M
		holder.add_child(ring)
	return holder


func _process(delta: float) -> void:
	var at: Vector3 = _prizes.ball.shown_position()
	_fly_home(delta, at)
	for i in _views.size():
		var p := _prizes.prizes[i]
		var view := _views[i]
		view.visible = not p.won
		if p.won:
			continue
		if p.has("on"):
			var body: Node3D = p.on
			view.global_position = p.at + body.get_global_transform_interpolated().origin - body.global_position
		var off := at.distance_to(p.at)
		var sign_of: Node3D = view.get_child(0)
		sign_of.rotate_y(TURN * delta)
		sign_of.scale = Vector3.ONE * clampf(off * SIGN_PER_M, SIGN_SCALE.x, SIGN_SCALE.y)
		var column: MeshInstance3D = view.get_child(1)
		column.material_override.albedo_color.a = COLUMN_ALPHA * smoothstep(COLUMN_FADE_M.x, COLUMN_FADE_M.y, off)
		var ready := off < HINT_M and _prizes.ready_for(p)
		for k in range(2, view.get_child_count()):
			var ring: MeshInstance3D = view.get_child(k)
			ring.visible = k - 2 < p.left
			ring.material_override = _hot if ready else _iron


# The sign flies to the ball and is gone in a shower of sparks there.
func _give(p: Dictionary) -> void:
	var sign_of := ActivityView.gem("cracked_cache")
	add_child(sign_of)
	sign_of.scale = Vector3.ONE * SIGN_SCALE.x
	sign_of.global_position = p.at
	_going.append([sign_of, p.at, 0.0])
	_sound(p.at, "rarity_bell_rare", 3.0, 1.0)


func _fly_home(delta: float, at: Vector3) -> void:
	for g in _going.duplicate():
		g[2] += delta
		var t := clampf(g[2] / HOME_S, 0.0, 1.0)
		g[0].global_position = (g[1] as Vector3).lerp(at + Vector3.UP * 2.5 * (1.0 - t), t * t)
		g[0].scale = Vector3.ONE * lerpf(SIGN_SCALE.x, 0.8, t)
		if t >= 1.0:
			_sparks(at, 1.0)
			g[0].queue_free()
			_going.erase(g)


# The highest ring that still held falls apart in sparks.
func _broke(p: Dictionary) -> void:
	_sparks(p.at + Vector3.UP * (RINGS_FROM_M + p.left * RING_GAP_M), RING_M)
	_sound(p.at, "reveal_clank", 2.0, 0.8 + 0.15 * (int(p.rings) - p.left))


func _sparks(at: Vector3, wide: float) -> void:
	var out := HeatView.cloud(90, 1.1, Vector2(0.6, 0.6), Color(1.0, 0.85, 0.5, 1.0), Color(1.0, 0.3, 0.05, 0.0))
	out.one_shot = true
	out.explosiveness = 0.95
	var way: ParticleProcessMaterial = out.process_material
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	way.emission_ring_axis = Vector3.UP
	way.emission_ring_radius = wide + RING_THICK_M
	way.emission_ring_inner_radius = wide
	way.emission_ring_height = 0.4
	way.spread = 180.0
	way.initial_velocity_min = 3.0
	way.initial_velocity_max = 9.0
	way.gravity = Vector3(0, -14, 0)
	add_child(out)
	out.global_position = at
	out.emitting = true
	out.finished.connect(out.queue_free)


func _sound(at: Vector3, sound: String, db: float, pitch: float) -> void:
	if _audio != null:
		_audio.play_at("boss_phase_changed", at, db, pitch, "SFX", sound)
