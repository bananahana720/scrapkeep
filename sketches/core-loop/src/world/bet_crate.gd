extends "res://src/world/device.gd"


const Altar := preload("res://src/world/ambush_altar.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const ODDS := 0.5
const SPIN := 0.9
const LAND := 0.35
const TURNS := 3.0

var _hopper: Altar.Hopper
var _signal: SalvageSignal
var stake := 0
var outcome := false
var rolling := false
var last := {}
var _clock := 0.0
var _idle_clock := 0.0
var _needle: Node3D
var _beacon_mat: StandardMaterial3D
var _landed := false

const ModelKit := preload("res://src/world/model_kit.gd")
const MODEL := "res://assets/models/world_one/bet_crate.glb"
const REQUIRED := ["BetHousing", "OddsDial", "OddsNeedle"]


static func parts() -> Array:
	return ModelKit.device_parts(MODEL, REQUIRED)


func _init() -> void:
	family = "bet"


func knock_boxes() -> Array:
	return [{"at": Vector3.UP * 0.95, "half": Vector3(1.3, 0.95, 1.3)}]


func build() -> void:
	var kit := parts()
	if not kit.is_empty():
		var housing := ModelKit.attach(kit, "BetHousing", self)
		housing.material_override = Altar.finish(Palette.VERDIGRIS)
		var dial := ModelKit.attach(kit, "OddsDial", self)
		dial.material_override = Altar.finish(Palette.BRASS)
		_needle = ModelKit.attach(kit, "OddsNeedle", self)
		_needle.material_override = Altar.finish(Palette.CHARCOAL)
	else:
		_build_greybox()
	_build_status_lantern()
	_hopper = Altar.Hopper.mount(self, 2.12, 1.38)
	_signal = SalvageSignal.mount(self, Vector3.UP * 7.05, Interactables.row(family).shape, 0.86)
	_sync_state_visuals()


func _build_greybox() -> void:
	var verdigris := Altar.finish(Palette.VERDIGRIS)
	var sand := Altar.finish(Palette.SAND)
	var copper := Altar.finish(Palette.COPPER)
	var brass := Altar.finish(Palette.BRASS)
	box(Vector3(2.4, 1.8, 2.4), Vector3.UP * 0.9, verdigris)
	box(Vector3(2.55, 0.32, 2.55), Vector3.UP * 1.2, sand)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(Vector3(0.24, 1.86, 0.24), Vector3(sx * 1.18, 0.93, sz * 1.18), brass, false)
	cylinder(0.18, 2.6, Vector3(0.0, 3.1, 0.0), copper)
	var dial := Node3D.new()
	dial.position = Vector3(0.0, 4.6, 0.0)
	add_child(dial)
	var bezel := cylinder(1.32, 0.16, Vector3(0.0, 0.0, -0.02), brass, dial)
	bezel.rotation.x = PI * 0.5
	var face := cylinder(1.2, 0.12, Vector3.ZERO, sand, dial)
	face.rotation.x = PI * 0.5
	box(Vector3(1.1, 2.2, 0.06), Vector3(-0.56, 0.0, 0.08), Palette.solid(Palette.ARC, 0.8), false, dial)
	box(Vector3(1.1, 2.2, 0.06), Vector3(0.56, 0.0, 0.08), Palette.solid(Palette.RUST), false, dial)
	_needle = Node3D.new()
	_needle.position = Vector3(0.0, 0.0, 0.16)
	dial.add_child(_needle)
	box(Vector3(0.14, 1.0, 0.05), Vector3(0.0, 0.45, 0.0), Palette.solid(Palette.CHARCOAL), false, _needle)


func _build_status_lantern() -> void:
	_beacon_mat = Palette.solid(Palette.ARC, 1.0)
	_beacon_mat.vertex_color_use_as_albedo = true
	var lamp := MeshInstance3D.new()
	lamp.name = "BetStatusLantern"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.34
	cyl.height = 0.36
	lamp.mesh = cyl
	lamp.material_override = _beacon_mat
	lamp.position = Vector3(0.0, 2.02, 0.0)
	add_child(lamp)


func reach_point() -> Vector3:
	return global_position + Vector3.UP * 1.2


func ready_now() -> bool:
	return not spent and not rolling and ctx != null and ctx.run.bonus_cores >= 1


func visual_state() -> String:
	if rolling:
		return "active"
	if spent:
		return "spent_won" if outcome else "spent_lost"
	return "armed" if ready_now() else "cooling"


func gauge() -> float:
	return _clock / (SPIN + LAND) if rolling else 0.0


func terms() -> String:
	var n: int = ctx.run.bonus_cores
	return "%d %s or none" % [n, "core" if n == 1 else "cores"]


func fire() -> bool:
	if _given() != null and id != "":
		_given().take("bet/" + id, ctx.run.bonus_cores)
	return _roll(ctx.run.bonus_cores)


# A bet that was rolling when the run was closed rolls to its end.
func roll_on() -> void:
	var laid: Variant = _given().left_of("bet/" + id) if _given() != null else null
	if not spent and (laid is int or laid is float):
		_roll(int(laid))


func _roll(cores: int) -> bool:
	stake = cores
	outcome = system.luck(id).randf() < ODDS
	rolling = true
	_landed = false
	_clock = 0.0
	_sync_state_visuals()
	return false


# The needle sweeps TURNS turns and eases onto the middle of the winning half: left
# (mint) for heads, right (rust) for tails.
func tick(delta: float) -> void:
	_idle_clock += delta
	if not rolling:
		_sync_state_visuals()
		return
	_clock += delta
	var rest := PI * 0.5 if outcome else -PI * 0.5
	var t := clampf(_clock / SPIN, 0.0, 1.0)
	_needle.rotation.z = rest + TAU * TURNS * (1.0 - t) * (1.0 - t)
	_sync_state_visuals()
	if _clock >= SPIN:
		_hopper.open(_clock - SPIN)
	if not _landed and _clock >= SPIN:
		_landed = true
		system.fired(self)
	if _clock >= SPIN + LAND:
		rolling = false
		_resolve()


func stand_spent() -> void:
	super()
	_signal.finish(false)
	_hopper.settle(false)
	_sync_state_visuals()


func _sync_state_visuals() -> void:
	if _beacon_mat == null:
		return
	var calm := MotionPrefs.reduced_motion
	var st := visual_state()
	_signal.available(st == "armed")
	match st:
		"active":
			var wave := 1.0 if calm else 0.5 + 0.5 * sin(_clock * TAU * FlashGuard.rate(2.0))
			_beacon_mat.albedo_color = Palette.AMBER
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.AMBER
			_beacon_mat.emission_energy_multiplier = FlashGuard.spike(1.5, 1.5 + 0.9 * wave)
		"armed":
			var breathe := 1.0 if calm else 0.75 + 0.25 * sin(_idle_clock * 3.0)
			_beacon_mat.albedo_color = Palette.ARC
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.ARC
			_beacon_mat.emission_energy_multiplier = FlashGuard.spike(0.9, 1.2 * breathe)
		"cooling":
			_beacon_mat.albedo_color = Palette.SAND.darkened(0.25)
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.AMBER
			_beacon_mat.emission_energy_multiplier = 0.35
		"spent_won":
			_beacon_mat.albedo_color = Palette.ARC
			_beacon_mat.emission_enabled = true
			_beacon_mat.emission = Palette.ARC
			_beacon_mat.emission_energy_multiplier = 0.75
		_:
			_beacon_mat.albedo_color = Palette.CHARCOAL
			_beacon_mat.emission_enabled = false


func _resolve() -> void:
	var at := reach_point()
	if outcome:
		for i in stake:
			ctx.run.add_core("bet", at)
	else:
		ctx.run.burn_cores()
	spent = true
	_signal.finish(false)
	_hopper.settle(outcome)
	if outcome:
		Altar.spill(self, _hopper.position, ctx)
	_sync_state_visuals()
	last = {"won": outcome, "stake": stake, "cores": ctx.run.bonus_cores}
	ctx.events.bet_resolved.emit(id, outcome, stake, at)
