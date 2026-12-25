extends Node3D

# The sorter rides a circular overhead gantry. Its work head leads the arm
# on the way back and travels down the inside of the last turn to lay track.
# How high above the deck the middle of a carriage runs.
const RAIL_UP := 14.3
const Floors := preload("res://src/boss/waking_floors.gd")
const Finale := preload("res://src/boss/waking_finale.gd")
const Stage := preload("res://src/boss/waking_stage.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const Props := preload("res://src/core/craft_prop_meshes.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const Motion := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
# From its seat past the rim to its place over the deck.
const COME_SECONDS := 1.6
const STAND_UP := 8.0
const EYE_BEHIND := 12.0
# It sees a ball coming this long before, gets up in that time and sits down a little slower.
const GET_UP := 0.45
const SIT_DOWN := 0.7
const BELOW := Vector2(8.5, 10.0)
# The ram hangs this far over the last bolt and goes down this far with it.
const HAMMER_OVER := 3.05
const DRIVEN := 2.9
# How high the head stands in the last scene, and how high the ram's middle when it stands on the deck.
const AT_REST := 4.8
const RAM_FOOT := 0.7
# Nothing of it is drawn nearer to the lens than this.
const LENS_CLEAR := 2.4
const GOAL_GLOW := 1.35
# How far it sinks forward when the last bolt is in, and how fast. Then it rights itself and moves aside.
const BOW := 0.26
const BOW_SECONDS := 0.55
# The ram hangs so far ahead of the ball, in the picture. From RAM_GOES on it runs up to the bolt, and at RAM_THERE it is there.
const RAM_AHEAD := 0.6
const RAM_GOES := 1.4
const RAM_THERE := 2.5
const MODELS := "res://assets/models/bosses/"
const MODEL_STEMS := [
	"waking_eye_head",
	"waking_crown_back",
	"waking_broom",
	"waking_chute",
	"waking_fitter",
	"waking_patch",
	"waking_steel_rib",
	"waking_leaf_fastener",
	"waking_climb_plank",
	"waking_climb_bolt",
	"waking_falling_slab",
	"waking_rail_carriage",
	"waking_hub_collar",
]

static var _prewarmed := {}
static var _requested := false

var _iron: StandardMaterial3D
var _iron_vc: StandardMaterial3D
var _joint: StandardMaterial3D
var _joint_vc: StandardMaterial3D
var _brass: StandardMaterial3D
var _lamp: StandardMaterial3D
var _jaw_lamp: StandardMaterial3D
var _carriage_lamp: StandardMaterial3D
var _lens: StandardMaterial3D
var _glass: StandardMaterial3D
var _head := Node3D.new()
var _rubble: Node3D
var _rise := 0.0
var _rises := false
var _ball_was := Vector2.INF
var _rotor := Node3D.new()
var _eyelid: Node3D
var _pupil: Node3D
var _iris_outer: Array[Node3D] = []
var _iris_inner: Array[Node3D] = []
var _hub := Node3D.new()
var _rail := Node3D.new()
var _jaws: Array[Node3D] = []
var _lamps: Array[Node3D] = []
var _at_impact := Vector3.ZERO
var _glow: OmniLight3D
var _look: OmniLight3D
var _ram := Node3D.new()
var _hand := Node3D.new()
var _count := Node3D.new()
var _counted: Array[MeshInstance3D] = []
var _cream: StandardMaterial3D
var _lamp_off: Material
var _lamp_on: Material
var _eye_paint: Material
var _goal_ring: MeshInstance3D
var _bow := 0.0
var _last: Node3D
var _stage := Vector3.INF
var _from := Vector3.ZERO
var _drowsy := -1.0
# In the last scene: where the ball was a tick ago, and on which side of its way it stands.
var _to := Vector3.INF
var _left := Vector3.ZERO
var _come := 0.0


static func prepare_models() -> void:
	if _requested:
		return
	_requested = true
	for stem in MODEL_STEMS:
		var path: String = MODELS + stem + ".glb"
		if _prewarmed.has(stem):
			continue
		if not AppShell.headless() and ResourceLoader.exists(path) \
				and BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			BackgroundLoads.request(path)


static func warm_models() -> bool:
	for stem in MODEL_STEMS:
		if _prewarmed.has(stem):
			continue
		var path: String = MODELS + stem + ".glb"
		if not ResourceLoader.exists(path):
			_prewarmed[stem] = null
			return false
		var status := BackgroundLoads.status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_prewarmed[stem] = BackgroundLoads.take(path)
		else:
			BackgroundLoads.drop(path)
			_prewarmed[stem] = load(path)
		return false
	return true


static func settle_models() -> void:
	for stem in MODEL_STEMS:
		var path: String = MODELS + stem + ".glb"
		BackgroundLoads.drop(path)
	_prewarmed.clear()
	_requested = false


static func reset_for_tests() -> void:
	settle_models()
	_prewarmed.clear()
	_requested = false


static func take_model(stem: String) -> PackedScene:
	if _prewarmed.has(stem):
		return _prewarmed[stem] as PackedScene
	var path: String = MODELS + stem + ".glb"
	var packed: PackedScene = null
	if BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		packed = BackgroundLoads.take(path) as PackedScene
	elif ResourceLoader.exists(path):
		packed = load(path) as PackedScene
	_prewarmed[stem] = packed
	return packed


func build(steel: StandardMaterial3D, stone: StandardMaterial3D) -> void:
	_iron = steel.duplicate()
	_iron_vc = steel.duplicate()
	_iron_vc.vertex_color_use_as_albedo = true
	_iron_vc.roughness = 0.56
	_iron_vc.metallic = 0.52
	_iron_vc.uv1_world_triplanar = false
	_joint = stone.duplicate()
	_joint_vc = stone.duplicate()
	_joint_vc.vertex_color_use_as_albedo = true
	_joint_vc.uv1_world_triplanar = false
	_brass = steel.duplicate()
	_brass.albedo_color = Color("ff9e50")
	_brass.emission_enabled = true
	_brass.emission = Color("da631b")
	_brass.emission_energy_multiplier = 0.06
	_brass.metallic = 0.62
	_lamp = Palette.solid(Color("ff982e"), 1.35)
	_jaw_lamp = Palette.solid(Color("c8842a"), 0.72)
	_carriage_lamp = _iron.duplicate()
	_carriage_lamp.albedo_color = Color("2a2622")
	_carriage_lamp.roughness = 0.42
	_carriage_lamp.metallic = 0.25
	_lens = Palette.solid(Color("ffaa36"), 1.7)
	_glass = StandardMaterial3D.new()
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.albedo_texture = load("res://assets/textures/bosses/waking_eye_glass_albedo.png")
	_glass.roughness_texture = load("res://assets/textures/bosses/waking_eye_glass_rough.png")
	_glass.roughness = 1.0
	_glass.metallic = 0.08
	_glass.clearcoat_enabled = true
	_glass.clearcoat = 0.65
	_glass.clearcoat_roughness = 0.12
	_glass.cull_mode = BaseMaterial3D.CULL_BACK
	_glass.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for mat in [_iron, _iron_vc, _joint, _joint_vc, _brass, _lamp, _jaw_lamp, _carriage_lamp, _lens, _glass]:
		Palette.fade_scenery(mat)
		mat.distance_fade_min_distance = 2.0
		mat.distance_fade_max_distance = 4.2
	for part in [_hub, _head, _rail, _hand, _ram]:
		add_child(part)
	_head.add_child(_rotor)
	_build_face()
	_build_count()
	_build_rail()
	_build_hub()
	_build_last_bolts()
	_open_round_ball()


# Whatever of the machine stands between the lens and the ball opens in a window round the ball. The
# fade by distance thinned the whole part to a net instead and left the ball behind it.
func _open_round_ball() -> void:
	var paints := {}
	for part: Node3D in [_hub, _head, _hand, _ram]:
		ClearViewProps.mark(part, paints, LENS_CLEAR)
	_lamp_on = ClearViewProps.material(_lamp_on, LENS_CLEAR)
	_lamp_off = paints[_lamp_off]
	_eye_paint = paints[_lens]


func _shine_eye(energy: float) -> void:
	Guard.set_emission(_lens, 1.0, energy)
	if _eye_paint is ShaderMaterial:
		_eye_paint.set_shader_parameter("energy", _lens.emission_energy_multiplier)


# The furnace burns low while a bite is marked.
func bank_fire(left: float) -> void:
	if _glow != null:
		_glow.light_energy *= left


func light(eye: OmniLight3D, furnace: OmniLight3D) -> void:
	_look = eye
	_glow = furnace
	_look.reparent(_head, false)
	_look.position = Vector3(0, 0, 5.4)
	_glow.reparent(self, false)


func _view(at: Node3D, mesh: Mesh, p: Vector3, mat: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(view)
	view.position = p
	return view


func _bar(at: Node3D, p: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	return _view(at, Props.bevel_prop_box(size), p, mat)


func _wheel(at: Node3D, p: Vector3, r: float, h: float, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 16
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	return _view(at, mesh, p, mat)


func _hoop(at: Node3D, p: Vector3, r: float, width: float, mat: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = r - width
	mesh.outer_radius = r + width
	mesh.rings = 64
	mesh.ring_segments = 8
	return _view(at, mesh, p, mat)


func _build_face() -> void:
	_head.name = "SorterHead"
	var packed := take_model("waking_eye_head")
	if packed != null:
		var scene := packed.instantiate() as Node3D
		scene.name = "EyeHeadModel"
		_head.add_child(scene)
		for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var nm := String(view.name)
			if nm == "HeadLamp":
				view.material_override = _lens
			elif nm == "EyeLens":
				view.material_override = _glass
				view.sorting_offset = 2.0
			elif nm.ends_with("Lamp"):
				view.material_override = _jaw_lamp
			else:
				view.material_override = _iron_vc
		_eyelid = scene.find_child("EyeLid", true, false) as Node3D
		_pupil = scene.find_child("EyePupil", true, false) as Node3D
		_iris_outer.clear()
		_iris_inner.clear()
		for i in 8:
			var bo := scene.find_child("IrisOuter_%d" % i, true, false) as Node3D
			if bo != null:
				_iris_outer.append(bo)
			var bi := scene.find_child("IrisInner_%d" % i, true, false) as Node3D
			if bi != null:
				_iris_inner.append(bi)
		set_eye_sleep(0.0)
		var jl := scene.find_child("Jaw_L", true, false) as Node3D
		var jr := scene.find_child("Jaw_R", true, false) as Node3D
		if jl != null and jr != null:
			_jaws = [jl, jr]
		var rt := scene.find_child("Rotor", true, false) as Node3D
		if rt != null:
			_rotor = rt
		return
	push_error("arena_waking_machine: missing waking_eye_head")


# Articulated eyelid, counter-wound iris blades, and filament glow (0.0 awake, 1.0 half-down asleep).
func set_eye_sleep(sleep_t: float) -> void:
	var s := clampf(sleep_t, 0.0, 1.0)
	if _eyelid != null:
		_eyelid.rotation.x = lerpf(-0.82, -0.05, s)
	for b in _iris_outer:
		b.rotation.z = lerpf(0.0, 0.44, s)
	for b in _iris_inner:
		b.rotation.z = lerpf(0.0, -0.44, s)
	if _lens != null:
		_shine_eye(lerpf(1.7, 0.9, s))


# Five lamps on the brow, always turned to the ball with the face. One comes on and
# stands up for each leaf that is open. Worn cream paint marks what the player works with.
func _build_count() -> void:
	_cream = _iron.duplicate()
	_cream.albedo_color = Color("d9c9a0")
	_cream.metallic = 0.12
	_cream.roughness = 0.74
	_lamp_off = _iron.duplicate()
	_lamp_off.albedo_color = Color("23231f")
	_lamp_off.roughness = 0.3
	_lamp_on = Palette.solid(Color("fff1c4"), 2.2)
	for mat in [_cream, _lamp_off, _lamp_on]:
		Palette.fade_scenery(mat)
	_count.name = "LeafLamps"
	_head.add_child(_count)
	_count.position = Vector3(0, 4.0, 4.6)
	_bar(_count, Vector3(0, 0.12, 0), Vector3(11.2, 0.34, 1.7), _cream)
	var glass := CylinderMesh.new()
	glass.radial_segments = 20
	glass.top_radius = 0.62
	glass.bottom_radius = 0.78
	glass.height = 1.3
	for i in Floors.TEARS:
		var stem := Node3D.new()
		_count.add_child(stem)
		stem.position = Vector3((i - 2) * 2.2, 0.3, 0)
		_wheel(stem, Vector3.UP * 0.1, 0.96, 0.4, _cream)
		_counted.append(_view(stem, glass, Vector3.UP * 0.75, _lamp_off))


func _show_count(f: Floors, k: int) -> void:
	_count.visible = k == 2 or k == 3
	for i in _counted.size():
		var on := i < f.lamps()
		_counted[i].material_override = _lamp_on if on else _lamp_off
		var want := 1.15 if on else 0.45
		_counted[i].position.y = move_toward(_counted[i].position.y, want, get_physics_process_delta_time() * 4.0)


func _build_hub() -> void:
	var collar_packed := take_model("waking_hub_collar")
	if collar_packed != null:
		var collar := collar_packed.instantiate() as Node3D
		collar.name = "HubCollarModel"
		_hub.add_child(collar)
		for view: MeshInstance3D in collar.find_children("*", "MeshInstance3D", true, false):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var nm := String(view.name)
			if nm == "CollarLamp":
				view.material_override = _jaw_lamp
			elif nm == "CollarStone":
				view.material_override = _joint_vc
				_rubble = view
			else:
				view.material_override = _iron_vc
	else:
		push_error("arena_waking_machine: missing waking_hub_collar")
	# The press fits a board vertically, then lets go as the ball arrives.
	for side in [-1, 1]:
		_bar(_hand, Vector3(4.5, 0, side * 1.2), Vector3(9, 0.82, 0.7), _iron)
		_bar(_hand, Vector3(8, -1.7, side * 1.2), Vector3(0.9, 4.2, 0.9), _brass)
	_bar(_hand, Vector3(8, -3.7, 0), Vector3(1.1, 0.46, 4.8), _brass)
	_wheel(_ram, Vector3.ZERO, 2.3, 1.0, _brass)
	# The one amber ring of the climb: here the ball goes in. It goes ahead of the ball all the way.
	var goal := Palette.solid(Color("ff982e"), GOAL_GLOW)
	_goal_ring = _hoop(_ram, Vector3.DOWN * 0.5, 2.4, 0.28, goal)
	_goal_ring.name = "GoalRing"
	_wheel(_ram, Vector3.UP * 1.5, 1.75, 1.8, _iron)
	_hoop(_ram, Vector3.UP * 2.1, 1.68, 0.14, _iron)


func _build_rail() -> void:
	# Six powered maintenance carriages around the shaft, one for each radial leaf.
	# A pair of continuous tracks runs through the bogies; only the boss has an eye.
	for y in [RAIL_UP - 2.7, RAIL_UP + 2.6]:
		_hoop(_rail, Vector3.UP * y, 34.5, 0.68, ClearViewProps.material(_iron))
		_hoop(_rail, Vector3.UP * y, 33.77, 0.16, ClearViewProps.material(_brass))
	# They run above the rim, higher than a ball or the eye behind it gets there.
	var side := ClearViewProps.material(_iron_vc)
	var carriage_packed := take_model("waking_rail_carriage")
	if carriage_packed == null:
		push_error("arena_waking_machine: missing waking_rail_carriage")
		return
	for i in Floors.LEAVES:
		var yoke := Node3D.new()
		_rail.add_child(yoke)
		yoke.position = Floors.spoke(i) * 34
		yoke.rotation.y = i * Floors.ARC + PI
		var carriage := carriage_packed.instantiate() as Node3D
		carriage.position = Vector3(0, RAIL_UP, 0)
		yoke.add_child(carriage)
		for view: MeshInstance3D in carriage.find_children("*", "MeshInstance3D", true, false):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if String(view.name) == "CarriageLamp":
				view.material_override = _carriage_lamp
				_lamps.append(view)
			else:
				view.material_override = side


func work(f: Floors, floor_y: float, gaze := Vector3.FORWARD) -> void:
	position.y = floor_y
	var k := f.current_floor()
	var t := 0.0 if Motion.reduced_motion else f.age
	_rail.rotation.y = t * 0.082
	_show_count(f, k)
	_wake(f)
	_hub.visible = k == 3
	_hub.rotation.y = f.broom
	if _glow != null:
		_glow.visible = k < 3 and k > 0
		_glow.position = f.hump + Vector3.UP * 3.4
		_glow.light_energy = Guard.spike(3.0, 4.0 + 3.2 * f.bite_rise)
	var press := maxf(f.bite_rise, minf(1.0, f.bite_left))
	var look := f.ball_at
	_hand.visible = k == 0
	_ram.visible = k == 0
	if k == 0:
		_lay_track(f)
	elif k == 2:
		# It keeps ahead of the player's eyes and above the deck, so the lamps
		# are in the picture and no leaf is behind it.
		_head.position = _ahead(f.ball_at, gaze, 32.0, 2.4) + Vector3.UP * (7.6 + sin(t * 1.4) * 0.3)
	elif k == 3:
		var up := _out_of_the_way(f.ball_at, gaze)
		_hub.position.y = up
		if _rubble != null:
			_rubble.position.y = -1.3 * up
		_head.position = Vector3.UP * (7.2 + up + sin(t * 1.5) * 0.24)
		if f.reversing > 0.0:
			# The head checks the return path before the clutch engages.
			var wind := sin(PI * f.reversing / Floors.REVERSE_TIME)
			look = look.lerp(Vector3.BACK.rotated(Vector3.UP, f.broom - 1.2) * Floors.RING, wind)
			press = wind
	else:
		# Keep the bell inboard of the bit. Lift the jaws clear of the
		# roll line when the ball passes directly beneath the housing.
		var pivot := f.hump * 0.48
		var lift := 1.0 - smoothstep(6.0, 14.0, pivot.distance_to(look))
		var post := pivot + Vector3.UP * (6.8 + 4.8 * lift + 1.35 * f.bite_rise + sin(t * 1.4) * 0.3)
		if f.at_work:
			_come = minf(1.0, _come + get_physics_process_delta_time() / COME_SECONDS)
		else:
			_come = 0.0
		if f.seat.is_finite() and _come < 1.0:
			# Up out of the shaft past the rim, whole above it. Then over the deck to its work.
			var up := Floors.SEAT_DROP * (1.0 - f.risen())
			var stand := f.seat + Vector3.UP * (7.4 + _bank(f.seat) + sin(t * 1.4) * 0.3 - up)
			post = stand.lerp(post, smoothstep(0.0, 1.0, _come)) + Vector3.UP * 5.0 * sin(PI * smoothstep(0.0, 1.0, _come))
		_head.position = post
	if k != 0:
		var axis := look - _head.position
		if Vector2(axis.x, axis.z).length_squared() > 0.25:
			_head.rotation.y = atan2(axis.x, axis.z)
	_rotor.rotation.y = t * 1.5 + press * 2.0
	for i in 2:
		_jaws[i].rotation.z = (1 if i else -1) * (0.12 + press * 0.54 + sin(t * 2.0) * 0.09)


# On the third floor it stands in the middle, where balls roll. It never stops one: it gets up while
# the ball, or the eye behind it, passes below, as it lifts its jaws on the first floor.
func _out_of_the_way(ball: Vector3, gaze: Vector3) -> float:
	var dt := get_physics_process_delta_time()
	var flat := Vector2(ball.x, ball.z)
	var travel := (flat - _ball_was) / dt if _ball_was.is_finite() and flat.distance_to(_ball_was) < 2.0 else Vector2.ZERO
	_ball_was = flat
	var eye := flat - Vector2(gaze.x, gaze.z).normalized() * EYE_BEHIND
	var near := INF
	for end: Vector2 in [eye, flat + travel * GET_UP]:
		near = minf(near, Geometry2D.get_closest_point_to_segment(Vector2.ZERO, flat, end).length())
	_rises = near < (BELOW.y if _rises else BELOW.x)
	_rise = move_toward(_rise, float(_rises), dt / (GET_UP if _rises else SIT_DOWN))
	return STAND_UP * smoothstep(0.0, 1.0, _rise)


# It sleeps until somebody cracks its floor, blinks through the rest of the first one
# and is wide awake from the second on.
static func drowse(f: Floors) -> float:
	if f.current_floor() != 1:
		return 0.0
	return 1.0 if f.last_struck < 0 and f.strikes.is_empty() else 0.5


func _wake(f: Floors) -> void:
	var want := drowse(f)
	var was := _drowsy
	# A lid opens fast and closes slowly.
	_drowsy = want if _drowsy < 0.0 else move_toward(_drowsy, want, get_physics_process_delta_time() * (1.6 if want < _drowsy else 0.5))
	if _drowsy != was:
		set_eye_sleep(_drowsy)


func _lay_track(f: Floors) -> void:
	var a := minf(Floors.RAMP_ARC, f.built_angle + 0.70)
	var at := f.ramp_at(a)
	var radial := f.ramp_line.rotated(Vector3.UP, a)
	var step := a * Floors.RAMP_STEPS / Floors.RAMP_ARC
	var end := smoothstep(Floors.RAMP_ARC - 0.7, Floors.RAMP_ARC, a)
	var offset := radial.rotated(Vector3.UP, PI * 0.5)
	var lift := 4.1 + 1.5 * smoothstep(1.0, 2.0, a) + end * 1.2
	_head.position = at - radial * 8 + offset * 3.8 * end + Vector3.UP * lift
	_at_impact = _head.position
	var face := f.ball_at - _head.position
	_head.rotation.y = atan2(face.x, face.z)
	_hand.position = at - radial * 8 + Vector3.UP * (4.65 + 0.6 * absf(sin(step * PI)) + end * 2)
	_hand.rotation.y = atan2(radial.x, radial.z) - PI * 0.5
	_ram.position = ram_over(f)
	_rail.position.y = at.y * 0.75


# A place in the player's view at a set distance. The machine swings round to it with
# weight and then rides along with the ball. The view itself is left alone.
func _ahead(ball: Vector3, gaze: Vector3, reach: float, rate: float, rode := ball, edge := 46.0) -> Vector3:
	var from := (_head.position - rode) * Vector3(1, 0, 1)
	var ease := 1.0 - exp(-rate * get_physics_process_delta_time())
	var bearing := lerp_angle(atan2(from.x, from.z), atan2(gaze.x, gaze.z), ease)
	var out := lerpf(from.length(), reach, ease)
	return (ball * Vector3(1, 0, 1) + Vector3(sin(bearing), 0, cos(bearing)) * out).limit_length(edge)


# The deck ends in a bank. What stands beyond it stands on its rim.
static func _bank(at: Vector3) -> float:
	var s := clampf((Vector2(at.x, at.z).length() - 30.0) / 6.0, 0.0, 1.0)
	return 6.0 * (1.0 - sqrt(1.0 - s * s))


func _build_last_bolts() -> void:
	_last = (take_model("waking_leaf_fastener") as PackedScene).instantiate() as Node3D
	add_child(_last)
	_last.hide()
	for view: MeshInstance3D in _last.find_children("*", "MeshInstance3D", true, false):
		view.material_override = _cream


func bows() -> float:
	return _bow


func goal_lit() -> bool:
	return _goal_ring.is_visible_in_tree()


func face_at() -> Vector3:
	return _head.global_position


# What the last scene is about: the hammer, and the small bolt while it is out.
func finale_props() -> Array[Vector3]:
	var out: Array[Vector3] = [_ram.global_position]
	if _last.visible:
		out.append(_last.global_position)
	return out


func finale_at() -> Vector3:
	return _stage if _stage.is_finite() else _head.position


func _facing() -> Vector3:
	return (_head.basis.z * Vector3(1, 0, 1)).normalized()


# It picks its place for the last scene once, on free ground, where whoever goes on rolling will
# have it before their eyes.
func take_stage(ball: Vector3, travel: Vector3, eye: Camera3D) -> void:
	set_stage(Stage.place(ball, travel, global_transform.affine_inverse() * eye.global_transform, Stage.half_of(eye), Finale.GLIDE, Finale.HUSH - Finale.GO) if eye != null else Vector3.ZERO)


func set_stage(at: Vector3) -> void:
	if not _to.is_finite():
		_from = _ram.position
	_to = at


# The machine carries the ram ahead of the ball, so the player sees from the first planks what they are
# after. Before the ball is half way up the ram stands over the bolt and does not stir until the blow.
static func ram_over(f: Floors) -> Vector3:
	var ahead := lerpf(f.built_angle + RAM_AHEAD, Floors.RAMP_ARC, smoothstep(RAM_GOES, RAM_THERE, f.built_angle))
	if ahead >= Floors.RAMP_ARC:
		return seat(f) + Vector3.UP * HAMMER_OVER
	var high := 1.2 * (1.0 - smoothstep(Floors.RAMP_ARC - 0.5, Floors.RAMP_ARC, ahead))
	return f.ramp_at(ahead) + Vector3.UP * (1.8 + HAMMER_OVER + high)


# Where the last bolt stands before the blow.
static func seat(f: Floors) -> Vector3:
	return f.ramp_at(Floors.RAMP_ARC) + Vector3.UP * 1.8


# The blow, in the tick in which the ball meets the bolt: the ram stands on the driven bolt, and
# from here on nothing of the machine works any more.
func drive_home(f: Floors) -> void:
	position.y = 0.0
	_stage = f.ramp_at(Floors.RAMP_ARC)
	_left = _head.position
	_ram.visible = true
	_ram.scale = Vector3.ONE
	_ram.position = seat(f) + Vector3.UP * (HAMMER_OVER - DRIVEN)
	_hand.visible = false
	_count.hide()
	_hub.hide()
	# The goal is reached. What marked it is gone with the blow.
	_goal_ring.hide()


# One clock, one picture at a time: it stands still and goes dark, and moves aside. After the knock it
# picks up the small bolt that fell out of its own brow, puts it back, stops.
func play_finale(f: Floors, scene: Finale) -> void:
	var t := scene.clock
	var way := smoothstep(Finale.GO, Finale.GO + Finale.GLIDE, t)
	if _to.is_finite() and t < Finale.HUSH:
		_head.position = _left.lerp(_to + Vector3.UP * AT_REST, way) + Vector3.UP * 1.6 * sin(PI * way)
		# It turns to the ball on its way. Once it stands it does not move from there.
		if way > 0.0 and way < 1.0:
			var axis := f.ball_at - _head.position
			_head.rotation.y = lerp_angle(_head.rotation.y, atan2(axis.x, axis.z), 0.12)
		_stage = _head.position * Vector3(1, 0, 1) + _facing() * Stage.HAMMER
		_ram.position = _from.lerp(_stage + Vector3.UP * RAM_FOOT, way) + Vector3.UP * 3.0 * sin(PI * way)
	# The blow runs through the whole machine once. Then the light goes.
	var jolt := exp(-t * 5.0) * sin(t * 26.0)
	_bow = BOW * smoothstep(0.0, BOW_SECONDS, t) * (1.0 - way)
	_head.rotation.x = _bow - 0.10 * jolt
	_head.rotation.z = 0.05 * jolt
	var dark := smoothstep(0.1, 1.2, t)
	var wakes := smoothstep(0.0, 0.3, scene.since_knock()) * 0.55
	set_eye_sleep(maxf(0.0, dark * 0.92 - wakes))
	_shine_eye(lerpf(1.7, 0.22, dark) + wakes * 1.1)
	if _look != null:
		_look.light_energy = Guard.info(2.4) * (1.0 - 0.85 * dark + wakes * 0.6)
	if _glow != null:
		_glow.visible = false
	var out := scene.bolt()
	for i in _jaws.size():
		var hold := smoothstep(Finale.PICK, Finale.PICK + 0.5, out) * (1.0 - smoothstep(Finale.PLACE, Finale.PLACE + 0.4, out))
		_jaws[i].rotation.z = (1 if i else -1) * (0.12 + 0.62 * dark - 0.5 * hold)
	_place_last(out, _stage)


# The bolt springs out of its brow, `t` seconds ago. It takes it from the deck, holds it
# before its own eye and turns it home.
func _place_last(t: float, deck: Vector3) -> void:
	var socket := _head.to_global(Vector3(0, 3.2, 6.5)) if is_inside_tree() else _head.transform * Vector3(0, 3.2, 6.5)
	if is_inside_tree():
		socket = to_local(socket)
	var lying := deck + _head.basis.x * 3.4 + _head.basis.z * 1.2 + Vector3.UP * 0.1
	_last.visible = t >= 0.0
	_last.scale = Vector3.ONE * 0.72
	if t < Finale.LOOSE:
		var u := clampf(t / Finale.LOOSE, 0.0, 1.0)
		_last.position = socket.lerp(lying, u) + Vector3.UP * 5.0 * u * (1.0 - u)
		_last.rotation = Vector3(u * 9.0, u * 4.0, 0)
	elif t < Finale.PICK:
		_last.position = lying
		_last.rotation = Vector3.ZERO
	else:
		var u := smoothstep(Finale.PICK, Finale.PLACE - 0.45, t)
		var home := smoothstep(Finale.PLACE - 0.45, Finale.PLACE, t)
		var held := socket + _head.basis.z * 1.5 * (1.0 - home)
		_last.position = lying.lerp(held, u) + _head.basis.z * 2.2 * sin(PI * u)
		var turned := Basis(_head.basis.x.normalized(), PI * 0.5 * u) * Basis(Vector3.UP, TAU * home)
		_last.basis = turned.scaled(Vector3.ONE * 0.72)
