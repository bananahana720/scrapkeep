extends Node3D

# On trial, two rules about what a wreck leaves on the ball. Both are off unless somebody turns them on.
# Rattle: a machine the ball wrecks at speed clamps a piece to it. A slam that strikes a machine pays for all of them, the
# more the better each; a blow that costs something tears them off; a slow ball sheds them.
# Last two: the ball wears the weapons of the last two machines it wrecked, and once it has two its next ram or stomp fires both, the
# older one first. One alone waits for the second. The second goes off where the first one ended.
# A ram that meets a machine in the later half of its wind-up fires the weapons and keeps them.
# What anything else wrecks leaves its piece lying for a few seconds: the ball takes it by rolling through, at speed if
# the rattle rule is on. So the guns make openings and the ball collects.
# With both on the weapons are the newest two pieces, and the rest of the load makes them reach further.
# Neither ever touches how the ball rolls or where the player looks.

@warning_ignore_start("return_value_discarded", "integer_division", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "unsafe_cast")

const Palette := preload("res://src/core/palette.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const Accretion := preload("res://src/build/accretion.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const RATTLE_FLAG := "--rattle"
const LAST_TWO_FLAG := "--last-two"
const BALL := ["ram", "stomp", "slam"]
# Specials, discs and the ultimate deal rams and slams too; only what the ball itself touched counts.
const BALL_SOURCES := ["", "ram_or_contact", "drop_or_slam"]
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
const PAY := 4
const LIES := {"most": 6, "s": 5.0, "take_m": 2.6, "high_m": 4.0}
const SLOW_S := 1.5
const SHED_S := 0.5
# Below this share of health a pay-out also mends.
const LOW_HULL := 1.0 / 3.0
const MEND_SHARE := 0.03
# How far a wind-up must be for a ram into it to keep the weapons, and how near the ball it is watched.
const TIMED_FROM := 0.5
const WATCH := {"reach": 16.0, "most": 6}
const APART_S := 0.3
const SPEAR := {"mps": 34.0, "reach": 20.0, "cone": 0.35, "blind": 10.0, "radius": 0.8, "damage": 25.0, "knock": 20.0, "flight_s": 0.55}
const BURST := {"radius": 5.0, "damage": 30.0, "knock": 14.0, "most": 8}
const PULL := {"radius": 12.0, "damage": 4.0, "mps": 22.0, "most": 6}
# What each piece of the load beyond the two weapons adds.
const LOAD_REACH_M := 0.4
const LOAD_MOST := 1
const SOUNDS := {"load": "clank", "pay": "part_get", "lost": "scrap_rip", "spear": "bat_return_clang", "burst": "slam_boom",
	"pull": "active_magnet_sling"}
# Places of the pieces on the ball, and of the two weapons beside it as the camera sees it.
const PLACES := [Vector3(0.0, 1.0, 0.3), Vector3(0.8, 0.5, -0.3), Vector3(-0.8, 0.5, 0.3), Vector3(0.5, -0.4, 0.8), Vector3(-0.5, -0.5, -0.8),
	Vector3(0.3, 0.3, 1.0), Vector3(-0.2, -1.0, 0.2), Vector3(0.1, 0.4, -1.0)]
const BESIDE := [Vector3(-1.5, 0.75, -0.1), Vector3(1.5, 0.75, -0.1)]
# Turned up and outwards, so that whoever looks from behind sees the length of each.
const TILT := Vector2(0.75, 0.45)

# Blows wait for each other: a wrecked machine costs time, so at most this many land in one step.
const BLOWS_A_STEP := 2
const WALLS := 1

signal loaded(weapon: String, count: int)
signal paid(count: int, cogs: int, mended: float)
signal torn(count: int)
signal shed(count: int)
signal fired(weapon: String, met: int, order: int)
signal kept(count: int)
signal left_lying(weapon: String)

static var rattle := false
static var last_two := false

var ctx: Variant
# Oldest first: {"weapon", "live"}. A fired weapon stays as a dead piece while the rattle rule is on.
var _load: Array[Dictionary] = []
var _struck := {}
# Machines near the ball in the later half of a wind-up at the last step: the ram's own shove ends it before the hit is told.
var _wound := {}
var _volley: Array[Dictionary] = []
var _clock := 0.0
var _slow := 0.0
var _pay_due := false
var _flying: Array[Dictionary] = []
var _blows: Array[Dictionary] = []
# Machines a pull has thrown: not solid for the ball from the throw until they are clear of it, so it never runs into them.
var _thrown: Array[Dictionary] = []
var _lying: Array[Dictionary] = []
var _lying_views: Array[Node3D] = []
var _shell: Node3D
var _thrown_views: Array[Node3D] = []
var _next_view := 0
var _side: Node3D
var _pieces: Array[MeshInstance3D] = []
var _worn: Array[Node3D] = []


static func reset_for_tests() -> void:
	rattle = false
	last_two = false


static func any_on() -> bool:
	return rattle or last_two


static func weapon_of(kind: String) -> String:
	return String(WEAPONS.get(kind, "spear"))


# One piece pays 4 cogs, three pay 24, eight pay 144. A first park pays about 300 in all.
static func worth(pieces: int) -> int:
	return PAY * pieces * (pieces + 1) / 2


func setup(game_ctx: Variant) -> void:
	name = "Junk"
	ctx = game_ctx
	_shell = Node3D.new()
	ctx.player.roll_node().add_child(_shell)
	for i in PLACES.size():
		var piece := Accretion.plain_chunk()
		piece.mesh = CraftedGear.chunk_mesh(i)
		_shell.add_child(piece)
		var out: Vector3 = PLACES[i].normalized()
		piece.position = out * Tuning.RADIUS * 1.1
		piece.basis = Basis(Quaternion(Vector3.UP, out)).scaled(Vector3.ONE * 1.5)
		piece.visible = false
		_pieces.append(piece)
	Accretion.ink([_shell])
	_side = Node3D.new()
	_side.top_level = true
	add_child(_side)
	for at: Vector3 in BESIDE:
		var weapon := _weapon_views()
		_side.add_child(weapon)
		weapon.position = at
		weapon.basis = Basis.from_euler(Vector3(TILT.x, -signf(at.x) * TILT.y, 0.0))
		_worn.append(weapon)
	for i in LIVE * 2:
		var view := _weapon_views()
		view.top_level = true
		view.visible = false
		add_child(view)
		_thrown_views.append(view)
	for i in LIES.most:
		var view := _weapon_views()
		view.top_level = true
		view.visible = false
		add_child(view)
		_lying_views.append(view)
	ctx.events.enemy_struck.connect(_on_struck)
	ctx.events.enemy_killed.connect(_on_killed)
	ctx.events.player_blow.connect(_on_blow)
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.stage_content_cleared.connect(_on_park_won)
	ctx.events.player_died.connect(clear)


func count() -> int:
	return _load.size()


func lying() -> int:
	return _lying.size()


# The weapons the next ram fires, oldest first.
func live() -> Array[String]:
	var out: Array[String] = []
	for piece: Dictionary in _load:
		if piece.live:
			out.append(piece.weapon)
	return out


func clear() -> void:
	_load.clear()
	_volley.clear()
	_blows.clear()
	_struck.clear()
	for piece: Dictionary in _lying.duplicate():
		_pick_up(piece)
	_slow = 0.0
	_pay_due = false
	_show()


func _on_stage_entered(_stage: int, _retry: bool) -> void:
	clear()


# What still hangs on the ball when the park is won is paid out.
func _on_park_won(_reason: String) -> void:
	if rattle:
		_pay()
	clear()


func _fast() -> bool:
	return ctx.player.speed_tier() >= SpeedTier.FAST


func _on_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if not any_on() or not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	if kind not in BALL or ctx.spawner.pending_strike_source() not in BALL_SOURCES:
		# Somebody else's blow came last, so the wreck is not the ball's.
		_struck.erase(id)
		return
	_struck[id] = {"at": _clock, "fast": _fast()}
	if kind == "slam" and rattle and not _load.is_empty():
		_pay_due = true
	elif kind in FIRES and last_two and live().size() == LIVE:
		_fire(enemy)


func _on_killed(kind: String, at: Vector3, _value: int) -> void:
	if not any_on():
		return
	var id := int(ctx.run.kill_tags.get("id", 0))
	var struck: Dictionary = _struck.get(id, {})
	_struck.erase(id)
	var weapon := weapon_of(kind)
	if weapon == "":
		return
	if struck.is_empty() or _clock - float(struck.at) > FALL_S or (rattle and not struck.fast):
		_leave(weapon, at)
	else:
		_take(weapon)


func _leave(weapon: String, at: Vector3) -> void:
	if _lying.size() >= LIES.most:
		_pick_up(_lying[0])
	var view: Node3D = _lying_views.filter(func(v: Node3D) -> bool: return not v.visible)[0]
	view.global_transform = Transform3D(Basis.from_euler(Vector3(TILT.x, 0.0, 0.0)).scaled(Vector3.ONE * 1.4), at + Vector3.UP * 0.9)
	view.visible = true
	_wear(view, weapon)
	_lying.append({"weapon": weapon, "at": at, "until": _clock + LIES.s, "view": view})
	left_lying.emit(weapon)


func _pick_up(piece: Dictionary) -> void:
	piece.view.visible = false
	_lying.erase(piece)


func _look_down() -> void:
	var ball: Vector3 = ctx.player.ball_position()
	for piece: Dictionary in _lying.duplicate():
		if _clock >= piece.until:
			_pick_up(piece)
		elif (_fast() or not rattle) and _flat(piece.at - ball).length() < LIES.take_m and absf(piece.at.y - ball.y) < LIES.high_m:
			_pick_up(piece)
			_take(piece.weapon)


func _take(weapon: String) -> void:
	_load.append({"weapon": weapon, "live": last_two})
	if last_two:
		var over := live().size() - LIVE
		for piece: Dictionary in _load:
			if over > 0 and piece.live:
				piece.live = false
				over -= 1
	if not rattle:
		_load = _load.filter(func(piece: Dictionary) -> bool: return piece.live)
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
	if _wound.has(enemy.get_instance_id()):
		_wound.clear()
		_sound(SOUNDS.load, ctx.player.shown_position())
		kept.emit(weapons.size())
	else:
		for piece: Dictionary in _load:
			piece.live = false
		if not rattle:
			_load.clear()
	for i in weapons.size():
		_volley.append({"weapon": weapons[i], "due": _clock + APART_S * i, "order": i, "at": at, "way": way, "more": more,
			"skip": enemy.get_instance_id(), "from": _worn[i].global_transform})
	_show()


func _physics_process(delta: float) -> void:
	_clock += delta
	if not _thrown.is_empty():
		_let_go()
	if not any_on():
		if not (_load.is_empty() and _volley.is_empty() and _blows.is_empty() and _lying.is_empty()):
			clear()
		return
	if not _lying.is_empty():
		_look_down()
	if _pay_due:
		_pay()
	if not _volley.is_empty():
		_step_volley()
	for i in mini(BLOWS_A_STEP, _blows.size()):
		_land(_blows.pop_front())
	if rattle and not _load.is_empty():
		_shed(delta)
	if last_two:
		_watch()
	if _struck.size() > 32:
		for id: int in _struck.keys():
			if _clock - float(_struck[id].at) > FALL_S:
				_struck.erase(id)


func _watch() -> void:
	_wound.clear()
	if live().size() < LIVE:
		return
	for enemy: Node3D in ctx.spawner.nearest_enemies(ctx.player.ball_position(), WATCH.reach, WATCH.most):
		if enemy.has_method("windup_share") and enemy.windup_share() >= TIMED_FROM:
			_wound[enemy.get_instance_id()] = true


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
	var due := _volley.filter(func(shot: Dictionary) -> bool: return _clock >= shot.due)
	for shot: Dictionary in due:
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
		for later: Dictionary in _volley:
			if later.order > shot.order and later.skip == shot.skip:
				later.at = shot.at
		fired.emit(shot.weapon, met, shot.order)


# A machine straight ahead draws the spear, never the ball.
func _spear(shot: Dictionary) -> int:
	var reach: float = SPEAR.reach + shot.more * LOAD_REACH_M * 2.0
	var goal: Node3D = null
	for enemy: Node3D in ctx.spawner.nearest_enemies(shot.at, reach, 12):
		var to := _flat(enemy.global_position - shot.at)
		if enemy.get_instance_id() != shot.skip and to.length() > 0.5 and to.normalized().dot(shot.way) > SPEAR.cone and _open(shot.at, enemy):
			goal = enemy
			break
	var way: Vector3 = _flat(goal.global_position - shot.at).normalized() if goal != null else shot.way
	var flight := _free_way(shot.at, way, SPEAR.mps * SPEAR.flight_s)
	# With enough bodies rolling already it lands as a plain blow.
	if not ctx.spawner.bowl_body(shot.at + way * 0.6, way * flight / SPEAR.flight_s, SPEAR.radius) and goal != null:
		_blows.append({"enemy": goal, "damage": SPEAR.damage, "way": way + Vector3.UP * 0.2, "knock": SPEAR.knock})
	_fly("spear", shot.from.origin if shot.order == 0 else shot.at, shot.at + way * flight)
	shot.at = goal.global_position if goal != null else shot.at + way * minf(SPEAR.blind, flight)
	shot.way = way
	return 1 if goal != null else 0


func _burst(shot: Dictionary) -> int:
	var radius: float = BURST.radius + shot.more * LOAD_REACH_M
	var met := 0
	for enemy: Node3D in ctx.spawner.nearest_enemies(shot.at, radius, BURST.most + shot.more * LOAD_MOST):
		var away := _flat(enemy.global_position - shot.at)
		away = away.normalized() if away.length() > 0.1 else Vector3(shot.way)
		if not _open(shot.at, enemy):
			continue
		_blows.append({"enemy": enemy, "damage": BURST.damage, "way": away + Vector3.UP * 0.4, "knock": BURST.knock})
		met += 1
	ctx.spawner.effects.blast(shot.at, radius)
	return met


func _pull(shot: Dictionary) -> int:
	var radius: float = PULL.radius + shot.more * LOAD_REACH_M * 2.0
	var met := 0
	for enemy: Node3D in ctx.spawner.nearest_enemies(shot.at, radius, PULL.most + shot.more * LOAD_MOST):
		var to := _flat(shot.at - enemy.global_position)
		if to.length() < 1.5 or not enemy.has_method("is_big_body") or enemy.is_big_body() or not _open(shot.at, enemy):
			continue
		var weight: Variant = enemy.get("weight")
		ctx.spawner.effects.bolt(enemy.global_position + Vector3.UP * 0.6, shot.at + Vector3.UP * 0.6, Palette.LEDGER_CREAM, 0.35)
		_blows.append({"enemy": enemy, "damage": PULL.damage, "way": to.normalized() + Vector3.UP * 0.15,
			"knock": PULL.mps * (float(weight) if weight != null else 1.0)})
		_pass_through(enemy)
		met += 1
	return met


func _land(blow: Dictionary) -> void:
	if is_instance_valid(blow.enemy) and not blow.enemy.is_dead():
		ctx.spawner.deal_proc_hit(blow.enemy, "debris", blow.damage, blow.way, blow.knock)


# How far something thrown gets before a wall.
func _free_way(from: Vector3, way: Vector3, most: float) -> float:
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.8, from + Vector3.UP * 0.8 + way * most, WALLS)
	var wall := get_world_3d().direct_space_state.intersect_ray(ray)
	return most if wall.is_empty() else from.distance_to(wall.position)


# No blow goes through a wall.
func _open(from: Vector3, enemy: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.8, enemy.global_position + Vector3.UP * 0.8, WALLS)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _pass_through(enemy: Node3D) -> void:
	var held: Variant = ctx.player.exceptions
	if enemy is PhysicsBody3D and not held.holding(enemy):
		held.hold(enemy)
		_thrown.append({"body": enemy, "since": _clock})


func _let_go() -> void:
	for row: Dictionary in _thrown.duplicate():
		if is_instance_valid(row.body):
			if _clock - float(row.since) < APART_S:
				continue
			# One that stands in the ball walks out of it, and is solid again once it is clear.
			if not ctx.player.exceptions.clear_of(row.body):
				row.body.steps_off_ball()
			ctx.player.exceptions.let_go(row.body)
		_thrown.erase(row)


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
	for shot: Dictionary in _flying.duplicate():
		shot.age += delta
		var view: Node3D = shot.view
		var share := clampf(shot.age / 0.45, 0.0, 1.0)
		view.global_position = shot.from.lerp(shot.to, share)
		if share >= 1.0:
			_flying.erase(shot)
			view.visible = false


func _fly(weapon: String, from: Vector3, to: Vector3) -> void:
	var view := _thrown_views[_next_view]
	_next_view = (_next_view + 1) % _thrown_views.size()
	_flying = _flying.filter(func(shot: Dictionary) -> bool: return shot.view != view)
	view.visible = true
	view.basis = Basis.IDENTITY
	_wear(view, weapon)
	view.global_position = from
	if from.distance_to(to) > 0.1 and absf((to - from).normalized().y) < 0.95:
		view.look_at(to)
	view.scale = Vector3.ONE * 1.5
	_flying.append({"view": view, "from": from, "to": to, "age": 0.0})


# The two weapons stand beside the ball, the rest of the load is lumps on its shell.
func _show() -> void:
	var weapons := live()
	for i in _worn.size():
		_wear(_worn[i], weapons[i] if i < weapons.size() else "")
	for i in _pieces.size():
		_pieces[i].visible = i < _load.size() - weapons.size()


func _wear(views: Node3D, weapon: String) -> void:
	for view: Node3D in views.get_children():
		view.visible = view.name == weapon


# Three shapes that cannot be taken for each other: a long point, a wide tube, a horseshoe. Each points along -Z.
# Steel like any scrap, with the end that does the work in cream, the colour of what can be used.
static func _weapon_views() -> Node3D:
	var steel := Palette.solid(Palette.STEEL_RIM)
	steel.metallic = 0.4
	steel.roughness = 0.55
	var cream := Palette.solid(Palette.LEDGER_CREAM, 0.5)
	var out := Node3D.new()
	var spear := _named(out, "spear")
	_put(spear, _cone(0.15, 0.15, 0.9), steel, Vector3(0.0, 0.0, 0.25))
	_put(spear, _cone(0.0, 0.3, 0.8), cream, Vector3(0.0, 0.0, -0.6))
	var burst := _named(out, "burst")
	_put(burst, _cone(0.36, 0.28, 0.95), steel, Vector3.ZERO)
	_put(burst, _cone(0.45, 0.45, 0.2), cream, Vector3(0.0, 0.0, -0.45))
	_put(burst, _cone(0.33, 0.33, 0.04), Palette.solid(Palette.CHARCOAL), Vector3(0.0, 0.0, -0.56))
	var pull := _named(out, "pull")
	_put(pull, _box(Vector3(0.95, 0.3, 0.3)), steel, Vector3(0.0, 0.0, 0.35))
	for side: float in [-1.0, 1.0]:
		_put(pull, _box(Vector3(0.28, 0.3, 0.6)), steel, Vector3(0.34 * side, 0.0, -0.05))
		_put(pull, _box(Vector3(0.3, 0.32, 0.3)), cream, Vector3(0.34 * side, 0.0, -0.5))
	Accretion.ink([out])
	return out


static func _named(under: Node3D, weapon: String) -> Node3D:
	var view := Node3D.new()
	view.name = weapon
	view.visible = false
	under.add_child(view)
	return view


static func _put(under: Node3D, mesh: PrimitiveMesh, paint: Material, at: Vector3) -> void:
	var tool := SurfaceTool.new()
	tool.append_from(mesh, 0, Transform3D(Basis.IDENTITY if mesh is BoxMesh else Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO))
	var view := MeshInstance3D.new()
	view.mesh = tool.commit()
	view.material_override = paint
	view.position = at
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.add_child(view)


static func _cone(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh
