extends Node3D

# On trial, two rules about what a wreck leaves on the ball. Both are off unless somebody turns them on.
# Rattle: a machine the ball wrecks at speed clamps a piece to it. A slam that strikes a machine pays for all of them, the
# more the better each; a blow that costs something tears them off; a slow ball sheds them.
# Last two: the ball wears the weapons of the last two machines it wrecked, and its next ram or stomp fires both, the
# older one first. The second goes off where the first one ended.
# With both on the weapons are the newest two pieces, and the rest of the load makes them reach further.
# Neither ever touches how the ball rolls or where the player looks.

const Palette := preload("res://src/core/palette.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const RATTLE_FLAG := "--rattle"
const LAST_TWO_FLAG := "--last-two"
const BALL := ["ram", "stomp", "slam"]
const FIRES := ["ram", "stomp"]
# Which weapon a machine leaves. Whoever is not named leaves the spear; the empty ones leave nothing.
const WEAPONS := {
	"lobber": "burst", "boom_tender": "burst", "lamp_swarm": "burst", "plated_brute": "burst", "prop_crew": "burst",
	"mag_trapper": "pull", "winch_drone": "pull", "hooker": "pull", "dispatcher": "pull", "foreman": "pull", "pit_jaw": "pull",
	"warden": "", "vault": "", "miniboss": "",
}
const MAX_LOAD := 8
const LIVE := 2
# A machine that dies this long after the ball struck it still counts as the ball's.
const FALL_S := 3.0
const SLOW_S := 1.5
const SHED_S := 0.5
# Below this share of health a pay-out also mends.
const LOW_HULL := 1.0 / 3.0
const MEND_SHARE := 0.03
const APART_S := 0.3
const SPEAR := {"mps": 34.0, "reach": 18.0, "cone": 0.7, "blind": 10.0, "radius": 0.8}
const BURST := {"radius": 5.0, "damage": 30.0, "knock": 14.0, "most": 8}
const PULL := {"radius": 12.0, "damage": 4.0, "mps": 15.0, "most": 6}
# What each piece of the load beyond the two weapons adds.
const LOAD_REACH_M := 0.4
const LOAD_MOST := 1
const SOUNDS := {"load": "clank", "pay": "part_get", "lost": "scrap_rip", "spear": "bat_return_clang", "burst": "slam_boom",
	"pull": "active_magnet_sling"}
# Places of the pieces on the ball, and of the two weapons beside it as the camera sees it.
const PLACES := [Vector3(0.0, 1.0, 0.3), Vector3(0.8, 0.5, -0.3), Vector3(-0.8, 0.5, 0.3), Vector3(0.5, -0.4, 0.8), Vector3(-0.5, -0.5, -0.8),
	Vector3(0.3, 0.3, 1.0), Vector3(-0.2, -1.0, 0.2), Vector3(0.1, 0.4, -1.0)]
const BESIDE := [Vector3(-1.35, 0.35, -0.2), Vector3(1.35, 0.35, -0.2)]

signal loaded(weapon: String, count: int)
signal paid(count: int, cogs: int, mended: float)
signal torn(count: int)
signal shed(count: int)
signal fired(weapon: String, met: int, order: int)

static var rattle := false
static var last_two := false
static var _meshes := {}
static var _paints := {}

var ctx: Variant
# Oldest first: {"weapon", "live"}. A fired weapon stays as a dead piece while the rattle rule is on.
var _load: Array[Dictionary] = []
var _struck := {}
var _volley: Array[Dictionary] = []
var _clock := 0.0
var _slow := 0.0
var _pay_due := false
var _flying: Array[Dictionary] = []
var _shell: Node3D
var _side: Node3D
var _pieces: Array[MeshInstance3D] = []
var _worn: Array[MeshInstance3D] = []


static func reset_for_tests() -> void:
	rattle = false
	last_two = false
	_meshes.clear()
	_paints.clear()


static func any_on() -> bool:
	return rattle or last_two


static func weapon_of(kind: String) -> String:
	return String(WEAPONS.get(kind, "spear"))


# One piece pays one cog, eight pay thirty-six.
static func worth(count: int) -> int:
	return count * (count + 1) / 2


func setup(game_ctx: Variant) -> void:
	name = "Junk"
	ctx = game_ctx
	_shell = Node3D.new()
	ctx.player.roll_node().add_child(_shell)
	for at: Vector3 in PLACES:
		var piece := _mesh_view()
		_shell.add_child(piece)
		piece.position = at.normalized() * Tuning.RADIUS * 1.05
		piece.basis = Basis.looking_at(at.normalized(), Vector3.RIGHT)
		_pieces.append(piece)
	_side = Node3D.new()
	_side.top_level = true
	add_child(_side)
	for at: Vector3 in BESIDE:
		var weapon := _mesh_view()
		_side.add_child(weapon)
		weapon.position = at
		_worn.append(weapon)
	ctx.events.enemy_struck.connect(_on_struck)
	ctx.events.enemy_killed.connect(_on_killed)
	ctx.events.player_blow.connect(_on_blow)
	ctx.events.stage_entered.connect(_on_stage_entered)


func count() -> int:
	return _load.size()


# The weapons the next ram fires, oldest first.
func live() -> Array[String]:
	var out: Array[String] = []
	for piece in _load:
		if piece.live:
			out.append(piece.weapon)
	return out


func clear() -> void:
	_load.clear()
	_volley.clear()
	_struck.clear()
	_slow = 0.0
	_pay_due = false
	_show()


func _on_stage_entered(_stage: int, _retry: bool) -> void:
	clear()


func _fast() -> bool:
	return ctx.player.speed_tier() >= SpeedTier.FAST


func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if not any_on() or not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	if kind not in BALL:
		# Somebody else's blow came last, so the wreck is not the ball's.
		_struck.erase(id)
		return
	_struck[id] = {"at": _clock, "fast": _fast()}
	if kind == "slam" and rattle and not _load.is_empty():
		_pay_due = true
	elif kind in FIRES and last_two and not live().is_empty():
		_fire(enemy)


func _on_killed(kind: String, _at: Vector3, _value: int) -> void:
	if not any_on():
		return
	var id := int(ctx.run.kill_tags.get("id", 0))
	var struck: Dictionary = _struck.get(id, {})
	_struck.erase(id)
	var weapon := weapon_of(kind)
	if weapon == "" or struck.is_empty() or _clock - float(struck.at) > FALL_S or (rattle and not struck.fast):
		return
	_load.append({"weapon": weapon, "live": last_two})
	if last_two:
		var over := live().size() - LIVE
		for piece in _load:
			if over > 0 and piece.live:
				piece.live = false
				over -= 1
	if not rattle:
		_load = _load.filter(func(piece): return piece.live)
	while _load.size() > MAX_LOAD:
		_load.pop_front()
	_sound(SOUNDS.load, ctx.player.shown_position())
	_show()
	loaded.emit(weapon, _load.size())


func _on_blow(blow: Dictionary) -> void:
	if not rattle or _load.is_empty() or float(blow.get("lost", 0.0)) <= 0.0:
		return
	var had := _load.size()
	_load.clear()
	_pay_due = false
	_show()
	_sound(SOUNDS.lost, ctx.player.shown_position())
	var way: Vector3 = ctx.player.planar_velocity()
	if ctx.run.alive() and way.length() > 1.0 and ctx.build != null:
		var from: Vector3 = ctx.player.ball_position() + way.normalized() * 14.0
		ctx.build.scrap.drop_cogs_line(from, way.normalized(), 16.0, worth(had) / 2)
	torn.emit(had)


func _pay() -> void:
	_pay_due = false
	if _load.is_empty() or not ctx.run.alive():
		return
	var had := _load.size()
	_load.clear()
	var cogs := worth(had)
	ctx.run.add_cogs(cogs)
	ctx.events.cogs_collected.emit(cogs, ctx.run.cogs)
	var before: float = ctx.run.hp
	if before < ctx.run.max_hp * LOW_HULL:
		ctx.run.heal(ctx.run.max_hp * MEND_SHARE * had)
	_sound(SOUNDS.pay, ctx.player.shown_position())
	_show()
	paid.emit(had, cogs, ctx.run.hp - before)


# The strike is still being dealt here, so everything it sets off waits for the next step.
func _fire(enemy: Node3D) -> void:
	var at := enemy.global_position
	var way: Vector3 = ctx.player.pre_contact_velocity()
	way.y = 0.0
	if way.length() < 1.0:
		way = at - ctx.player.ball_position()
		way.y = 0.0
	way = way.normalized() if way.length() > 0.01 else Vector3.FORWARD
	var weapons := live()
	var more := maxi(0, _load.size() - weapons.size())
	for piece in _load:
		piece.live = false
	if not rattle:
		_load.clear()
	for i in weapons.size():
		_volley.append({"weapon": weapons[i], "due": _clock + APART_S * i, "order": i, "at": at, "way": way, "more": more,
			"skip": enemy.get_instance_id(), "from": _worn[i].global_transform})
	_show()


func _physics_process(delta: float) -> void:
	if not any_on():
		if not _load.is_empty() or not _volley.is_empty():
			clear()
		return
	_clock += delta
	if _pay_due:
		_pay()
	if not _volley.is_empty():
		_step_volley()
	if rattle and not _load.is_empty():
		_shed(delta)
	if _struck.size() > 32:
		for id in _struck.keys():
			if _clock - float(_struck[id].at) > FALL_S:
				_struck.erase(id)


func _shed(delta: float) -> void:
	if ctx.player.speed_tier() >= SpeedTier.CRUISE:
		_slow = 0.0
		return
	_slow += delta
	if _slow < SLOW_S:
		return
	_slow -= SHED_S
	_load.pop_front()
	_show()
	shed.emit(_load.size())


func _step_volley() -> void:
	var due := _volley.filter(func(shot): return _clock >= shot.due)
	for shot in due:
		_volley.erase(shot)
		var before: Vector3 = shot.at
		var met := 0
		match shot.weapon:
			"spear":
				met = _spear(shot)
			"burst":
				met = _burst(shot)
			"pull":
				met = _pull(shot)
		_sound(SOUNDS[shot.weapon], before)
		# What comes after it goes off where this one ended.
		for later in _volley:
			if later.order > shot.order and later.skip == shot.skip:
				later.at = shot.at
		fired.emit(shot.weapon, met, shot.order)


# A machine straight ahead draws the spear, never the ball.
func _spear(shot: Dictionary) -> int:
	var reach: float = SPEAR.reach + shot.more * LOAD_REACH_M * 2.0
	var goal: Node3D = null
	for enemy: Node3D in ctx.spawner.nearest_enemies(shot.at, reach, 12):
		var to := _flat(enemy.global_position - shot.at)
		if enemy.get_instance_id() != shot.skip and to.length() > 0.5 and to.normalized().dot(shot.way) > SPEAR.cone:
			goal = enemy
			break
	var way: Vector3 = _flat(goal.global_position - shot.at).normalized() if goal != null else shot.way
	ctx.spawner.bowl_body(shot.at + way * 0.6, way * SPEAR.mps, SPEAR.radius)
	_fly("spear", shot.from.origin if shot.order == 0 else shot.at, shot.at + way * SPEAR.mps * 0.55)
	shot.at = goal.global_position if goal != null else shot.at + way * SPEAR.blind
	shot.way = way
	return 1 if goal != null else 0


func _burst(shot: Dictionary) -> int:
	var radius: float = BURST.radius + shot.more * LOAD_REACH_M
	var met := 0
	for enemy: Node3D in ctx.spawner.nearest_enemies(shot.at, radius, BURST.most + shot.more * LOAD_MOST):
		var away := _flat(enemy.global_position - shot.at)
		away = away.normalized() if away.length() > 0.1 else Vector3(shot.way)
		ctx.spawner.deal_proc_hit(enemy, "debris", BURST.damage, away + Vector3.UP * 0.4, BURST.knock)
		met += 1
	ctx.spawner.effects.blast(shot.at, radius)
	return met


func _pull(shot: Dictionary) -> int:
	var radius: float = PULL.radius + shot.more * LOAD_REACH_M * 2.0
	var met := 0
	for enemy: Node3D in ctx.spawner.nearest_enemies(shot.at, radius, PULL.most + shot.more * LOAD_MOST):
		var to := _flat(shot.at - enemy.global_position)
		if to.length() < 1.5:
			continue
		var weight: Variant = enemy.get("weight")
		ctx.spawner.effects.arc(enemy.global_position, shot.at + Vector3.UP * 0.6, Palette.LEDGER_CREAM)
		ctx.spawner.deal_proc_hit(enemy, "debris", PULL.damage, to.normalized() + Vector3.UP * 0.15, PULL.mps * (float(weight) if weight != null else 1.0))
		met += 1
	return met


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _sound(id: String, at: Vector3) -> void:
	var shown: Variant = ctx.root.get("presentation")
	if shown != null and shown.audio != null:
		shown.audio.play_at(id, at, 0.0, 1.0, "SFX", id)


func _process(delta: float) -> void:
	_side.visible = last_two and not _load.is_empty()
	if _side.visible:
		_side.global_transform = Transform3D(ctx.camera.yaw_basis(), ctx.player.shown_position())
	for shot in _flying.duplicate():
		shot.age += delta
		var view: MeshInstance3D = shot.view
		var share := clampf(shot.age / 0.45, 0.0, 1.0)
		view.global_position = shot.from.lerp(shot.to, share)
		if share >= 1.0:
			_flying.erase(shot)
			view.queue_free()


func _fly(weapon: String, from: Vector3, to: Vector3) -> void:
	var view := _mesh_view()
	view.top_level = true
	add_child(view)
	view.mesh = _mesh(weapon)
	view.visible = true
	view.material_override = _paint(true)
	view.global_position = from
	if from.distance_to(to) > 0.1 and absf((to - from).normalized().y) < 0.95:
		view.look_at(to)
	view.scale = Vector3.ONE * 1.5
	_flying.append({"view": view, "from": from, "to": to, "age": 0.0})


# The two weapons stand beside the ball, the rest of the load is lumps on its shell.
func _show() -> void:
	var weapons := live()
	for i in _worn.size():
		_worn[i].visible = i < weapons.size()
		if _worn[i].visible:
			_worn[i].mesh = _mesh(weapons[i])
			_worn[i].material_override = _paint(true)
	var lumps := _load.filter(func(piece): return not piece.live)
	for i in _pieces.size():
		_pieces[i].visible = i < lumps.size()
		if _pieces[i].visible:
			_pieces[i].mesh = _mesh(lumps[i].weapon)
			_pieces[i].material_override = _paint(false)


static func _mesh_view() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.visible = false
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


# Usable things are cream.
static func _paint(is_live: bool) -> Material:
	if not _paints.has(is_live):
		_paints[is_live] = Palette.solid(Palette.LEDGER_CREAM if is_live else Palette.COPPER, 0.6 if is_live else 0.0)
	return _paints[is_live]


# Three shapes that cannot be taken for each other: a long point, a wide tube, a flat horseshoe. Each points along -Z.
static func _mesh(weapon: String) -> Mesh:
	if _meshes.has(weapon):
		return _meshes[weapon]
	var tool := SurfaceTool.new()
	match weapon:
		"spear":
			_add(tool, _cone(0.0, 0.22, 1.5), Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.0, 0.0, -0.3)))
		"burst":
			_add(tool, _cone(0.42, 0.3, 0.8), Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO))
			_add(tool, _cone(0.5, 0.5, 0.14), Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.0, 0.0, -0.4)))
		_:
			for side: float in [-1.0, 1.0]:
				_add(tool, _box(Vector3(0.2, 0.24, 0.9)), Transform3D(Basis.IDENTITY, Vector3(0.34 * side, 0.0, -0.2)))
			_add(tool, _box(Vector3(0.88, 0.24, 0.24)), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.3)))
	_meshes[weapon] = tool.commit()
	return _meshes[weapon]


static func _add(tool: SurfaceTool, mesh: Mesh, at: Transform3D) -> void:
	tool.append_from(mesh, 0, at)


static func _cone(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh
