extends Node3D

# A park played as a pinball table: it watches the ball go through the shots of table_rows.gd, counts by table_rules.gd,
# lights the ground at each shot and pays. It puts no force on the ball and brings no machine: a mode asks the park's one horde (horde.gd) to come.
# A lit shot is a ring of cream arrow heads that point in, set flush like the inserts of a playfield. A made one is a
# closed teal band. Four drop targets with the same colour stand round the mouth and fall as it is made. While the peak runs every light swells and shrinks.
# Over an open shot hangs the piece it holds: the third shot of a chain decides which one the peak brings.

const BallStep := preload("res://src/movement/ball_step.gd")
const Context := preload("res://src/core/context.gd")
const Director := preload("res://src/world/director.gd")
const Horde := preload("res://src/world/horde.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const Palette := preload("res://src/core/palette.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const TableRows := preload("res://src/world/table_rows.gd")
const TableRules := preload("res://src/world/table_rules.gd")

const DIAL := "park.table"
const PIECE := "park_table_piece_%d"
# A mouth 12 m wide: a ball at speed can aim for it, and so can a throw.
const REACH_M := 6.0
const HIGH_M := 8.0
# Faster than any ball: it was put there and has rolled through nothing.
const PLACED_MPS := 200.0
const HEADS := 10
const HEAD_M := Vector2(1.4, 2.0)
const BAND_M := 0.55
const BAND_PARTS := 60
const PROUD_M := 0.08
const RIM_M := 0.16
const TARGETS := 4
const TARGET_OUT_M := 7.2
const TARGET_M := 6.0
const LAMP_M := 1.9
# What is left over the ground of a dropped target is its lamp.
const DROP_M := 5.4
const RAIL_M := 0.4
# The lamps are globes in an iron cage and the rails are boards between iron edges, so that the sign looks built at every
# distance. They take the light of the place, and burn a little of their own so that they stay cream in the night.
const SIGN_GLOW := 0.65
const SIGN_IRON := 0.14
const GLOBE_PX := Vector2i(64, 32)
const GLOBE_RIB_PX := 2
const GLOBE_CAP_PX := 6
const BOARD_PX := 16
const BOARD_EDGE_PX := 3
# The piece hangs over the sign, longest side so long; when the next shot decides, every one that can be won grows.
const PIECE_M := 4.0
const PIECE_UP_M := 10.0
const PIECE_GROWS := 1.5
# The piece of a peak waits at the farthest shot within so far of the ball, under a pillar of light that shows over the
# crests, and hangs there larger still.
const PRIZE_FAR_M := 200.0
const PRIZE_GROWS := 2.5
const PILLAR_M := Vector2(1.6, 90.0)
const PILLAR_RIM_M := 0.7
# Behind a cliff it shows through, thin and faint, for it is then drawn over whatever stands in that line. Near the shot
# it does not.
const PILLAR_THROUGH := 0.3
const PILLAR_THROUGH_FROM_M := 60.0
# It shows its broad side to the ball and sways a little, so that its depth can be seen.
const PIECE_SWAY := 0.45
const PIECE_SWAY_S := 3.0
const PIECE_GLOW := 0.55
const DROP_S := 0.18
# Under every rail hangs one lamp for each step the chain has. Without a chain none does: a row of dark ones would hang
# before the way ahead.
const STEP_LAMP_M := 1.2
const STEP_GAP_M := 1.8
const STEP_UNDER_M := 1.5
# The rail gets shorter in so many steps.
const RAIL_STEPS := 60
const FLASH_S := 0.35
const BEAT_S := 0.5
# A ball this near to a shot can go for it, and call the horde with it.
const SHOT_REACH_M := 150.0
# A called horde comes from where the ball rolls to, so that it is met and not left behind.
const AHEAD_M := 400.0
# Over every made shot hangs what the next pass through it would bank, as a cog: wider with the pot, up to COG_MOST_M
# across at COG_FULL. It is dark iron until the pot is full enough for the steps. A blow that hurts lets it fall.
const COG_LEAST_M := 3.0
const COG_MOST_M := 7.0
const COG_FULL := 100.0
const COG_OVER_M := 3.0
const COG_GROWS_S := 0.25
const COG_FALLS_S := 0.45
# A wider plate of the same shape behind cogs and pieces makes a rim, so that cream reads on snow and
# iron on dark rock: dark round cream, teal round iron.
const RIM_WIDE_M := 0.4
const COG_GLOW := 0.9
# The player looks at the ball and not at a far shot, so the pot also shows there, as cogs. Banked and lost are told apart
# at a glance: what is banked comes down in one straight line, one cog close behind the other, and stays. What a blow
# takes bursts off to both sides and behind, tumbles and falls.
const FLOCK := 8
const FLOCK_SHARE := 0.2
# When the next cog sets out, and how long each is on its way.
const HOME_NEXT_S := 0.045
const HOME_S := 0.3
# To the right of the ball, over it and a little ahead: straight ahead a machine or its warning would be behind them.
const HOME_FROM_M := Vector3(5.5, 4.5, 2.0)
# How big a cog is as it sets out and as it arrives: the line gets thin towards the ball, so that it shows where it goes.
const HOME_SIZE := Vector2(1.5, 0.5)
const LOST_S := 0.7
# To the side and up, and how much of the speed of the ball the lost cogs keep.
const LOST_MPS := Vector2(11.0, 6.0)
const LOST_KEEPS := 0.6
const LOST_FALLS := 24.0
# Smaller than the banked ones: they fly past the machines beside the ball and may hide none.
const LOST_SMALLER := 0.6
# The fan of the lost cogs leaves the way ahead clear by so much on both sides.
const LOST_CLEAR := PI / 3.0
# What counts as a move: how long a flight or a ride along a steep bank lasts, and how fast the ball leaves a slam. A jump
# on the flat lasts 1.0 s and is none.
const AIR_S := 1.25
const BANK_S := 0.5
const SLAM_MPS := 20.0
const SLAM_FLAT := 0.7
# A landing or a slam is judged this long after the touch.
const JUDGED_S := 0.25
const FLIGHT := "air"
const SLAM := "slam"
const ROLLS_MPS := 3.0

# One place and what is drawn there. Without a picture the lights are missing.
class Shot:
	var id := ""
	var at := Vector3.ZERO
	var inside := false
	var flash := 0.0
	var up := 1.0
	var lit: MeshInstance3D
	var dark: MeshInstance3D
	var targets: Array[Node3D] = []
	# The panel it holds, and its picture.
	var piece := ""
	var held: MeshInstance3D
	var cog: MeshInstance3D
	var rails: Array[MeshInstance3D] = []
	var rail_m: Array[float] = []
	# The lamps of the chain, step by step: the first MOST belong to the first rail.
	var steps: Array[MeshInstance3D] = []
	# How wide it was drawn last, and whether as a lit one.
	var wide := 0.0
	var drawn_lit := false


var rules: TableRules
var _ctx: Context
var _shots: Array[Shot] = []
var _last_ball := Vector3.INF
var _clock := 0.0
# The mode that runs has not had its horde yet.
var _owes_horde := false
var _shown_steps := -1
# How wide the cogs of the pot are now, and how far they have fallen: 0 they hang, 1 they are down.
var _cog_m := 0.0
var _fallen := 0.0
# The cogs at the ball: seconds since they set out, and what they had then.
var _flock: MultiMeshInstance3D
var _flock_s := INF
var _comes_home := false
var _flock_from := Vector3.ZERO
var _flock_way := Vector3.ZERO
var _flock_rolls := Vector3.ZERO
var _flock_m := 0.0
var _counts_moves := false
# Seconds in the air, and the level speed there last.
var _air_s := 0.0
var _air_mps := 0.0
# The move that is judged soon, and when.
var _judged := ""
var _judged_in := 0.0
var _shown_time := -1
var _pillar: MeshInstance3D
var _pillar_through: MeshInstance3D
# All parts of one form share it, so that the engine draws those of one colour in one go.
var _post := CylinderMesh.new()
var _lamp := SphereMesh.new()
var _rail := _board()
var _iron := _paint(Color(0.2, 0.2, 0.22))
var _lamp_lit := _paint(Palette.LEDGER_CREAM)
var _lamp_made := _paint(Palette.ARC)
var _caged := _cage_picture()
var _edged := _board_picture()
var _globe_lit := _sign_paint(Palette.LEDGER_CREAM, _caged)
var _globe_made := _sign_paint(Palette.ARC, _caged)
var _board_lit := _sign_paint(Palette.LEDGER_CREAM, _edged)
var _board_made := _sign_paint(Palette.ARC, _edged)
# Cream as everything that can be used. It glows enough to stand out before a dark wall and is still shaded.
var _piece := Palette.solid(Palette.LEDGER_CREAM, PIECE_GLOW)
var _cog_cream := Palette.solid(Palette.LEDGER_CREAM, COG_GLOW)
var _rim_dark := Palette.unshaded(Palette.CHARCOAL)


static func _paint(color: Color) -> StandardMaterial3D:
	var out := Palette.unshaded(color)
	Palette.fade_scenery(out)
	return out


# The picture says where the iron is: it takes the colour and the glow away there.
static func _sign_paint(color: Color, picture: Texture2D) -> StandardMaterial3D:
	var out := Palette.solid(color, SIGN_GLOW, false)
	out.roughness = 0.45
	out.albedo_texture = picture
	out.emission_texture = picture
	out.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	Palette.fade_scenery(out)
	return out


static func _sign_picture(size: Vector2i, is_iron: Callable) -> ImageTexture:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGB8)
	for y in size.y:
		for x in size.x:
			var on_iron: bool = is_iron.call(x, y)
			image.set_pixel(x, y, Color.WHITE * SIGN_IRON if on_iron else Color.WHITE)
	var _error := image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# Four ribs from cap to cap and a hoop round the middle.
static func _cage_picture() -> ImageTexture:
	return _sign_picture(GLOBE_PX, func(x: int, y: int) -> bool:
		return x % (GLOBE_PX.x >> 2) < GLOBE_RIB_PX or y < GLOBE_CAP_PX or y >= GLOBE_PX.y - GLOBE_CAP_PX or absi(y - (GLOBE_PX.y >> 1)) < GLOBE_RIB_PX)


static func _board_picture() -> ImageTexture:
	return _sign_picture(Vector2i(1, BOARD_PX), func(_x: int, y: int) -> bool: return y < BOARD_EDGE_PX or y >= BOARD_PX - BOARD_EDGE_PX)


# A box of 1 m along z. Across each long side runs the whole picture, so the iron lies on all its edges.
# The ends are iron: they show as the board gets shorter.
static func _board() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 6:
		var is_end := side >= 4
		var turned := Basis(Vector3.RIGHT, (side - 4.5) * PI) if is_end else Basis(Vector3.BACK, side * PI * 0.5)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(turned.y)
			st.set_uv(Vector2(0.5, 0.0 if is_end else corner.x))
			st.add_vertex(turned * Vector3(corner.x - 0.5, 0.5, corner.y - 0.5))
	return st.commit()


static func rows_in(park: Dictionary) -> Array:
	if ChallengeDials.f(DIAL) <= 0.0:
		return []
	var places := TableRows.shots_of(park)
	return [] if places.is_empty() else [{"shots": places, "map": park.get("map", "")}]


func setup(ctx_ref: Context, row: Dictionary, draw: bool) -> void:
	name = "ParkTable"
	top_level = true
	_ctx = ctx_ref
	_post.height = 1.0
	_post.radial_segments = 10
	_post.rings = 1
	_lamp.radial_segments = 16
	_lamp.rings = 8
	var ids: Array[String] = []
	var places: Array = row.shots
	for place: Dictionary in places:
		var flat: Vector2 = place.at
		var shot := Shot.new()
		shot.id = place.id
		var high: float = place.get("y", _height(flat.x, flat.y))
		shot.at = Vector3(flat.x, high, flat.y)
		if draw:
			shot.cog = _cog()
			_add_back(shot.cog)
			shot.lit = _light(shot.at, _heads(shot.at))
			shot.dark = _light(shot.at, _band(shot.at))
			shot.targets = _targets(shot)
		_shots.append(shot)
		ids.append(shot.id)
	rules = TableRules.new(ids)
	_deal(draw)
	if draw:
		_pillar = _make_pillar()
		_flock = _make_flock()
	for paint: StandardMaterial3D in [_cog_cream, _rim_dark]:
		Palette.fade_scenery(paint)
	_show(0.0)
	var _killed := _ctx.events.enemy_killed.connect(_on_killed)
	_counts_moves = ChallengeDials.f("park.moves") > 0.0 and TableRows.counts_moves(String(row.get("map", "")))
	SignalLifetime.listen(self, _ctx.events.player_blow, _on_blow)
	if _counts_moves:
		_hear_moves()
	var horde: Horde = _world().get(&"horde")
	var _mown := horde.horde_mown.connect(_on_mown)


func _height(x: float, z: float) -> float:
	return _ctx.terrain.call(&"height", x, z)


## The mouths that are lit now, seen from above.
func lit_places() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for shot in _shots:
		if rules.lit(shot.id):
			out.append(Vector2(shot.at.x, shot.at.z))
	return out


func shots() -> Array[Shot]:
	return _shots


func _physics_process(delta: float) -> void:
	if not _ctx.flow.call(&"in_stage"):
		_last_ball = Vector3.INF
		if _flock != null:
			_flock.visible = false
			_flock_s = INF
		return
	var crowd: Director = _world().get(&"director")
	# The park gets its director after its table, so it is told here which mouths are lit.
	if not crowd.lit_shots.is_valid():
		crowd.lit_shots = lit_places
	if crowd.rhythm != null:
		crowd.rhythm.shots_call()
	var ball: Vector3 = _ctx.player.shown_position()
	if crowd.rhythm != null:
		crowd.rhythm.shot_in_reach = _shots.any(func(shot: Shot) -> bool: return rules.lit(shot.id) and shot.at.distance_to(ball) <= SHOT_REACH_M)
	var before := _last_ball
	_last_ball = ball
	var rolled := BallStep.rolled(before, ball, PLACED_MPS * delta)
	var fast: bool = Vector2(ball.x - before.x, ball.z - before.z).length() >= TableRules.FAST_MPS * delta if rolled else false
	var by_blink := BallStep.by_blink(before, ball, PLACED_MPS * delta)
	for shot in _shots:
		var inside := within(shot.at, ball)
		# A blink can enter a shot and leave it in the same step.
		var entered := inside or by_blink and within(shot.at, Geometry3D.get_closest_point_to_segment(shot.at, before, ball))
		if entered and fast and not shot.inside:
			# A ball the park has thrown chose no shot, so it banks none.
			if rules.banks(shot.id) and not _world().call(&"is_thrown") and _pays():
				_bank(shot, ball)
			else:
				_shoot(shot)
		# A slow ball that speeds up inside has still not made the shot: it has to come in fast.
		shot.inside = inside
	if _counts_moves:
		_judge(delta)
	var combat := _ctx.spawner
	if combat != null and combat.has_method(&"thrown_flown"):
		var flown: Array[PackedVector3Array] = combat.call(&"thrown_flown", delta)
		for way in flown:
			thrown(way[0], way[1])
	var phase := rules.phase
	var reached := rules.mult
	# Taking the part at the way out ends the chain with its pay. Later is too late: a park has ways out that end it at once.
	var leaves: String = _ctx.flow.call(&"state_name")
	var pay := rules.end() if leaves == "launch" else rules.tick(delta, _world().call(&"is_thrown"))
	if reached > 0 and rules.mult == 0:
		if pay > 0.0:
			var _cogs: int = _ctx.build.call(&"give_cogs", ball, pay)
		_ctx.events.table_chain_ended.emit(reached, pay if _pays() else 0.0)
	_tell_phase(phase)
	_call_owed(ball)
	_show(delta)


# The chain from 0 to 1, for whoever wants to show how well the ball came in. 0 when none runs.
func line_share() -> float:
	return float(rules.steps()) / TableRules.MOST


func _hear_moves() -> void:
	var bus := _ctx.events
	SignalLifetime.listen(self, bus.near_miss, func(_kind: String, _at: Vector3) -> void: _move("miss"))
	SignalLifetime.listen(self, bus.grapple_released, _move.bind("hook"))
	SignalLifetime.listen(self, bus.dismounted, func(velocity: Vector3) -> void:
		if velocity.slide(Vector3.UP).length() >= TableRules.FAST_MPS:
			_move("wall", 0.0))
	SignalLifetime.listen(self, bus.vault_kicked, func(_at: Vector3, _speed: float) -> void: _move("wall"))
	SignalLifetime.listen(self, bus.carved, func(_at: Vector3, seconds: float, _speed: float) -> void:
		if seconds >= BANK_S:
			_move("bank"))
	SignalLifetime.listen(self, bus.slammed, func(_at: Vector3, _strength: float, flatness: float) -> void:
		if flatness < SLAM_FLAT:
			_judged = SLAM
			_judged_in = JUDGED_S)
	SignalLifetime.listen(self, _ctx.player.put_elsewhere, func() -> void:
		_air_s = 0.0
		_judged = "")
	var throws: Variant = _ctx.spawner.get(&"machine_throw") if _ctx.spawner != null else null
	if throws is MachineThrow:
		var thrower: MachineThrow = throws
		# Both are gone with the rules when the park is left: the thrower lives on.
		thrower.fly_on = rules.carried
		thrower.take_fly_on = rules.spend


func _level_mps() -> float:
	return _ctx.player.planar_velocity().length()


func _move(kind: String, least := TableRules.FAST_MPS) -> void:
	if _ctx.flow.call(&"in_stage") and _level_mps() >= least and rules.move(kind):
		_ctx.events.table_move.emit(kind, rules.steps())


func _spoil() -> void:
	if rules.spoil():
		_ctx.events.table_move.emit("", rules.steps())


# One blow, one sign: what it takes goes at once. A blow that armour stopped or a ride slid off takes nothing.
func _on_blow(blow: Dictionary) -> void:
	var hurt: float = blow.lost
	if hurt <= 0.0:
		return
	var lost := rules.lose()
	if lost > 0.0:
		_fallen = maxf(_fallen, 0.01)
		_leap(false)
	if rules.spoil() or lost > 0.0:
		_ctx.events.table_move.emit(TableRules.LOST if lost > 0.0 else "", rules.steps())


func _leap(home: bool) -> void:
	_comes_home = home
	# As wide as the cogs at the shots were, at the scale of the ball.
	_flock_m = _cog_m * FLOCK_SHARE
	_flock_s = 0.0 if _flock_m > 0.0 else INF
	_flock_from = _ctx.player.shown_position()
	_flock_way = _ctx.heading().slide(Vector3.UP).normalized()
	_flock_rolls = _ctx.player.planar_velocity()


func _make_flock() -> MultiMeshInstance3D:
	var view := MultiMeshInstance3D.new()
	view.multimesh = MultiMesh.new()
	view.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	view.multimesh.mesh = ScrapField.cog_mesh()
	view.multimesh.instance_count = FLOCK
	var brass := Palette.solid(Palette.BRASS, PIECE_GLOW)
	Palette.fade_scenery(brass)
	view.material_override = brass
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visible = false
	# The cogs are placed in the world, far from where the table stands.
	view.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(view)
	return view


func _show_flock(delta: float) -> void:
	var lasts := HOME_S + HOME_NEXT_S * (FLOCK - 1) if _comes_home else LOST_S
	_flock.visible = _flock_s < lasts and _flock.multimesh.mesh != null
	if not _flock.visible:
		return
	_flock_s += delta
	var box := _flock.multimesh.mesh.get_aabb()
	var size := _flock_m / box.get_longest_axis_size()
	for i in FLOCK:
		var place := _home_at(i, box) if _comes_home else _lost_at(i)
		place.basis = place.basis.scaled(Vector3.ONE * size)
		_flock.multimesh.set_instance_transform(i, place)


# One straight line down into the ball, faster and faster, each cog with its face to the player.
func _home_at(i: int, box: AABB) -> Transform3D:
	var gone := (_flock_s - HOME_NEXT_S * i) / HOME_S
	var from := _flock_way.cross(Vector3.UP) * HOME_FROM_M.x + Vector3.UP * HOME_FROM_M.y + _flock_way * HOME_FROM_M.z
	var near := clampf(gone, 0.0, 1.0) ** 2
	var at := _ctx.player.shown_position() + from * (1.0 - near)
	var turned := Basis(Vector3.UP, atan2(-_flock_way.x, -_flock_way.z)) * _thin_side(box)
	return Transform3D(turned.scaled(Vector3.ONE * (lerpf(HOME_SIZE.x, HOME_SIZE.y, near) if gone > 0.0 and gone < 1.0 else 0.001)), at)


func _lost_at(i: int) -> Transform3D:
	var side := lerpf(LOST_CLEAR, TAU - LOST_CLEAR, (i + 0.5) / FLOCK)
	var way := _flock_way.rotated(Vector3.UP, side) * LOST_MPS.x + _flock_rolls * LOST_KEEPS
	# Every second one flies higher, so that they make no ring.
	var up := LOST_MPS.y * (1.5 if i % 2 == 0 else 1.0)
	var at := _flock_from + way * _flock_s + Vector3.UP * (up * _flock_s - LOST_FALLS * 0.5 * _flock_s * _flock_s)
	var turned := Basis(Vector3.UP, side + _flock_s * 9.0) * Basis(Vector3.RIGHT, i + _flock_s * 13.0)
	return Transform3D(turned.scaled(Vector3.ONE * maxf(0.001, LOST_SMALLER * (1.0 - (_flock_s / LOST_S) ** 3))), at)


func _pays() -> bool:
	return not _ctx.build.call(&"scrapless")


func _bank(shot: Shot, ball: Vector3) -> void:
	var reached := rules.mult
	var pay := rules.bank(shot.id)
	_leap(true)
	var _cogs: int = _ctx.build.call(&"give_cogs", ball, pay)
	shot.flash = 1.0
	_ctx.events.table_chain_ended.emit(reached, pay)


# A long flight counts once the ball has landed and kept its speed.
func _judge(delta: float) -> void:
	var ball: PlayerBall = _ctx.player
	if _judged != "":
		_judged_in -= delta
		if _judged_in <= 0.0:
			var kept := _level_mps() / maxf(_air_mps, 0.1)
			if _judged == SLAM:
				_move(SLAM, SLAM_MPS)
			elif kept >= TableRules.LANDS_WELL:
				_move(FLIGHT)
			elif kept < TableRules.LANDS_BADLY:
				_spoil()
			_judged = ""
	if ball.state.grounded or ball.kit.hooked or ball.kit.mounted:
		if _air_s >= AIR_S and ball.state.grounded and _judged == "":
			_judged = FLIGHT
			_judged_in = JUDGED_S
		_air_s = 0.0
	elif _judged == "":
		_air_s += delta
		_air_mps = _level_mps()


static func within(at: Vector3, ball: Vector3) -> bool:
	return Vector2(ball.x - at.x, ball.z - at.z).length() <= REACH_M and absf(ball.y - at.y) <= HIGH_M


# For whoever throws a machine: it flew from one place to the next in a tick. It makes a shot as the ball does.
func thrown(before: Vector3, now: Vector3) -> void:
	for shot in _shots:
		if not within(shot.at, before) and within(shot.at, Geometry3D.get_closest_point_to_segment(shot.at, before, now)):
			_shoot(shot, true)


func _shoot(shot: Shot, by_throw := false) -> void:
	var phase := rules.phase
	if not rules.shoot(shot.id, by_throw):
		return
	if rules.take_prize(shot.id):
		_pay_piece(shot)
	if by_throw:
		var pay := rules.thrown_pay()
		var _cogs: int = _ctx.build.call(&"give_cogs", shot.at, pay)
		_ctx.events.table_throw_paid.emit(pay if _pays() else 0.0)
	shot.flash = 1.0
	_ctx.events.table_shot.emit(shot.id, shot.at, rules.mult)
	_tell_phase(phase)
	if rules.all_made():
		var _said: Variant = _ctx.build.call(&"table_cleared")


func _on_killed(_kind: String, _at: Vector3, worth: int) -> void:
	var phase := rules.phase
	rules.wreck(float(worth))
	_tell_phase(phase)
	_tell_rise()


func _on_mown(count: int, _at: Vector3) -> void:
	var phase := rules.phase
	var machines := float(count) / TableRules.LIGHT_ONES
	rules.wreck(machines, machines)
	_tell_phase(phase)
	_tell_rise()


func _tell_rise() -> void:
	if rules.phase == TableRules.MODE:
		_ctx.events.table_rises.emit(rules.peak_share())


func _world() -> Node:
	return _ctx.root.get(&"world")


func _tell_phase(before: String) -> void:
	if rules.phase != before:
		_ctx.events.table_phase.emit(rules.phase)
		if rules.phase == TableRules.MODE:
			_owes_horde = true
		if rules.phase == TableRules.PEAK:
			_bring_piece()
		# A piece nobody fetched is not gone: every shot holds again what it held, for the next chain.
		elif before == TableRules.PEAK and _pieces_paid() < TableRules.PIECES:
			_deal(_draws())


# How many pieces the park has dropped: a run that was continued counts its peaks from nothing.
func _pieces_paid() -> int:
	for i in TableRules.PIECES:
		if not _ctx.given.taken(PIECE % (i + 1)):
			return i
	return TableRules.PIECES


func _draws() -> bool:
	return _shots[0].lit != null


# The peak brings what the shot that started the mode showed to a far one. Fetching it is the player's to do.
func _bring_piece() -> void:
	if _pieces_paid() >= TableRules.PIECES:
		return
	var won := ""
	for shot in _shots:
		if shot.id == rules.closed_by:
			won = shot.piece
	# A run without scrap has no pieces.
	if won == "":
		return
	var ball := _ctx.player.shown_position()
	var far: Shot = null
	var most := -INF
	for shot in _shots:
		var away := Vector2(shot.at.x - ball.x, shot.at.z - ball.z).length()
		# When all lie too far off, the nearest.
		var counts := away if away <= PRIZE_FAR_M else -away
		if counts > most:
			most = counts
			far = shot
	far.piece = won
	if _draws():
		far.held.mesh = ScrapField.ground_plate(far.piece)
		_pillar.position = far.at + Vector3.UP * (PIECE_UP_M + PILLAR_M.y * 0.5)
	# A ball that stands in the mouth has to come in again.
	rules.bring(far.id)


# It is fetched: it drops before the ball, then every shot holds another one.
func _pay_piece(shot: Shot) -> void:
	_ctx.given.take(PIECE % (_pieces_paid() + 1))
	var _paid: Variant = _ctx.build.call(&"job_paid", _ctx.player.shown_position(), shot.piece)
	_ctx.events.table_piece_paid.emit()
	_deal(_draws())


func _deal(draw: bool) -> void:
	var paid := _pieces_paid()
	var pieces: Array[String] = []
	if paid < TableRules.PIECES:
		pieces = _ctx.build.call(&"table_pieces", _shots.size(), paid)
	for i in _shots.size():
		var shot := _shots[i]
		shot.piece = pieces[i] if i < pieces.size() else ""
		if not draw:
			continue
		if shot.held == null:
			shot.held = MeshInstance3D.new()
			shot.held.material_override = _piece
			shot.held.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(shot.held)
			_add_back(shot.held)
		shot.held.mesh = ScrapField.ground_plate(shot.piece) if shot.piece != "" else null


func _make_pillar() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = PILLAR_M.x * 0.5
	mesh.bottom_radius = PILLAR_M.x * 0.5
	mesh.height = PILLAR_M.y
	mesh.radial_segments = 12
	mesh.rings = 1
	view.mesh = mesh
	view.material_override = _lamp_lit
	# Dark round the edge, so that it reads before pale rock too.
	var rim := Palette.unshaded(Palette.CHARCOAL)
	rim.cull_mode = BaseMaterial3D.CULL_FRONT
	rim.grow = true
	rim.grow_amount = PILLAR_RIM_M
	view.material_overlay = rim
	_pillar_through = MeshInstance3D.new()
	_pillar_through.mesh = mesh
	var through := Palette.unshaded(Color(Palette.LEDGER_CREAM, PILLAR_THROUGH))
	through.no_depth_test = true
	through.render_priority = -1
	_pillar_through.material_override = through
	_pillar_through.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(_pillar_through)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visible = false
	add_child(view)
	return view


func _cog() -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = ScrapField.cog_mesh()
	view.material_override = _cog_cream
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visible = false
	add_child(view)
	return view


func _add_back(view: MeshInstance3D) -> void:
	var back := MeshInstance3D.new()
	back.material_override = _rim_dark
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(back)


static func _back_of(view: MeshInstance3D) -> MeshInstance3D:
	return view.get_child(0)


# `size` is how many metres one unit of the mesh has now. The plate reaches from the middle of the mesh to behind it.
static func _place_back(view: MeshInstance3D, size: float) -> void:
	var back := _back_of(view)
	back.mesh = view.mesh
	var box := view.mesh.get_aabb()
	var wider := 1.0 + 2.0 * RIM_WIDE_M / (box.get_longest_axis_size() * size)
	var behind := box.get_shortest_axis() * box.get_shortest_axis_size() * wider * -0.5
	back.transform = Transform3D(Basis.from_scale(Vector3.ONE * wider), box.get_center() * (1.0 - wider) + behind)


func _show_pot(delta: float) -> void:
	var hangs := rules.pot >= TableRules.BANK_LEAST and _pays()
	if _fallen > 0.0 and hangs:
		_fallen = 0.0
		_cog_m = 0.0
	if _fallen > 0.0:
		_fallen += delta / COG_FALLS_S
		if _fallen < 1.0:
			return
		_fallen = 0.0
		_cog_m = 0.0
	var full := sqrt(clampf(rules.pot / COG_FULL, 0.0, 1.0))
	var wide := lerpf(COG_LEAST_M, COG_MOST_M, full) if hangs else 0.0
	_cog_m = move_toward(_cog_m, wide, COG_MOST_M * delta / COG_GROWS_S) if wide > 0.0 else 0.0


# It turns its broad side to the ball, like the pieces of the open shots, and the ball rolls through under it.
func _show_cog(shot: Shot) -> void:
	shot.cog.visible = shot.cog.mesh != null and _cog_m > 0.0 and not rules.lit(shot.id)
	if not shot.cog.visible:
		return
	# What falls keeps the look it had.
	if _fallen == 0.0:
		var full := rules.full_enough()
		shot.cog.material_override = _cog_cream if full else _iron
		_back_of(shot.cog).material_override = _rim_dark if full else _lamp_made
	var to_ball := _ctx.player.shown_position() - shot.at
	var up := (COG_OVER_M + _cog_m * 0.5) * (1.0 - _fallen * _fallen)
	var box := shot.cog.mesh.get_aabb()
	var turned := Basis(Vector3.UP, atan2(to_ball.x, to_ball.z)) * Basis(Vector3.BACK, _clock) * _thin_side(box)
	var size := _cog_m / box.get_longest_axis_size()
	turned = turned.scaled(Vector3.ONE * size)
	_place_back(shot.cog, size)
	shot.cog.transform = Transform3D(turned, shot.at + Vector3.UP * up - turned * box.get_center())


# Turns the thin side of a plate to the front.
static func _thin_side(box: AABB) -> Basis:
	match box.get_shortest_axis_index():
		Vector3.AXIS_X:
			return Basis(Vector3.UP, -PI * 0.5)
		Vector3.AXIS_Y:
			return Basis(Vector3.RIGHT, PI * 0.5)
	return Basis.IDENTITY


# What is won hangs there alone until it drops, so that the choice can be read after it was made.
func _show_piece(shot: Shot) -> void:
	shot.held.visible = shot.held.mesh != null and rules.offers(shot.id)
	if not shot.held.visible:
		return
	var box := shot.held.mesh.get_aabb()
	var grows := PIECE_GROWS if rules.decides(shot.id) or rules.phase == TableRules.MODE else 1.0
	if rules.prize != "":
		grows = PRIZE_GROWS
	var size := PIECE_M / box.get_longest_axis_size() * grows
	var to_ball := _ctx.player.shown_position() - shot.at
	var facing := atan2(to_ball.x, to_ball.z) + PIECE_SWAY * sin(TAU * _clock / PIECE_SWAY_S)
	var turned := (Basis(Vector3.UP, facing) * _thin_side(box)).scaled(Vector3.ONE * size)
	_place_back(shot.held, size)
	shot.held.transform = Transform3D(turned, shot.at + Vector3.UP * PIECE_UP_M - turned * box.get_center())


# The horde keeps its own siren and limits. One that can not come yet comes as soon as it can while the mode runs.
func _call_owed(ball: Vector3) -> void:
	if not _owes_horde:
		return
	if rules.phase != TableRules.MODE:
		_owes_horde = false
		return
	var rolls := _ctx.player.state.velocity.slide(Vector3.UP)
	var way: Vector3 = rolls if rolls.length() > ROLLS_MPS else _ctx.heading()
	var horde: Horde = _world().get(&"horde")
	_owes_horde = not horde.call_horde(ball + way.normalized() * AHEAD_M)


# What the chain is worth and how long it lasts can be read at every open gate, where the player looks anyway.
func _show_chain() -> void:
	var time := ceili(rules.time_share() * RAIL_STEPS)
	var steps := rules.steps()
	if steps != _shown_steps:
		_shown_steps = steps
		for shot in _shots:
			for i in shot.steps.size():
				shot.steps[i].visible = i % TableRules.MOST < steps
	if time != _shown_time:
		_shown_time = time
		for shot in _shots:
			for i in shot.rails.size():
				var long := shot.rail_m[i] * maxf(0.02, float(time) / RAIL_STEPS)
				shot.rails[i].basis = shot.rails[i].basis.orthonormalized() * Basis.from_scale(Vector3(RAIL_M, RAIL_M, long))


func _show(delta: float) -> void:
	_clock += delta
	_show_chain()
	_show_pot(delta)
	if _flock != null:
		_show_flock(delta)
	var beat := 0.06 * sin(TAU * _clock / BEAT_S) if rules.phase == TableRules.PEAK else 0.0
	if _pillar != null:
		_pillar.visible = rules.prize != ""
		if _pillar.visible:
			var away := _ctx.player.shown_position() - _pillar.position
			_pillar_through.visible = away.slide(Vector3.UP).length() > PILLAR_THROUGH_FROM_M
	for shot in _shots:
		if shot.lit == null:
			return
		_show_piece(shot)
		_show_cog(shot)
		shot.flash = maxf(0.0, shot.flash - delta / FLASH_S)
		var lit := rules.lit(shot.id)
		shot.lit.visible = lit
		shot.dark.visible = not lit
		var view: MeshInstance3D = shot.lit if lit else shot.dark
		# The band closes from outside as the ball goes through.
		var wide: float = 1.0 + 0.2 * shot.flash + beat
		var stands := 1.0 if lit else 0.0
		if shot.wide == wide and shot.drawn_lit == lit and shot.up == stands:
			continue
		shot.wide = wide
		shot.drawn_lit = lit
		view.scale = Vector3(wide, 1.0, wide)
		shot.up = move_toward(shot.up, stands, delta / DROP_S)
		for target: Node3D in shot.targets:
			target.position.y = lerpf(-DROP_M, 0.0, shot.up)
			for part: int in [1, 3]:
				var ball := part == 1
				(target.get_child(part) as MeshInstance3D).material_override = (_globe_lit if ball else _board_lit) if lit else (_globe_made if ball else _board_made)


# Drop targets: posts round the mouth with a lamp on top, seen from afar over a crest where the ground light is not. The
# ball rolls between them; none is solid. They drop as the shot is made and come up again with the next chain.
func _targets(shot: Shot) -> Array[Node3D]:
	var at := shot.at
	var out: Array[Node3D] = []
	for i in TARGETS:
		var turn := TAU * (i + 0.5) / TARGETS
		var foot := Vector3(at.x + cos(turn) * TARGET_OUT_M, 0.0, at.z + sin(turn) * TARGET_OUT_M)
		foot.y = _height(foot.x, foot.z)
		var stand := Node3D.new()
		stand.position = foot
		add_child(stand)
		var target := Node3D.new()
		stand.add_child(target)
		var _p: MeshInstance3D = _part(target, _post, Vector3(0.22, TARGET_M + 1.0, 0.22), (TARGET_M - 1.0) * 0.5, _iron)
		_p = _part(target, _lamp, Vector3.ONE * LAMP_M, TARGET_M, _globe_lit)
		_p = _part(target, _post, Vector3(LAMP_M * 1.25, 0.25, LAMP_M * 1.25), TARGET_M - LAMP_M * 0.45, _iron)
		out.append(target)
	# A rail from lamp to lamp makes one sign of the four. It falls with the post that carries it.
	for i in TARGETS:
		var here: Vector3 = (out[i].get_parent() as Node3D).position
		var way: Vector3 = (out[(i + 1) % TARGETS].get_parent() as Node3D).position - here
		var rail := _part(out[i], _rail, Vector3(RAIL_M, RAIL_M, way.length()), 0.0, _board_lit)
		rail.transform = Transform3D(Basis.looking_at(way) * Basis.from_scale(rail.scale), way * 0.5 + Vector3.UP * TARGET_M)
		shot.rail_m.append(way.length())
		shot.rails.append(rail)
		var along := way.normalized()
		for step in TableRules.MOST:
			var lamp := _part(out[i], _lamp, Vector3.ONE * STEP_LAMP_M, 0.0, _globe_made)
			lamp.position = way * 0.5 + along * STEP_GAP_M * (step - (TableRules.MOST - 1) * 0.5) + Vector3.UP * (TARGET_M - STEP_UNDER_M)
			shot.steps.append(lamp)
	return out


func _part(on: Node3D, mesh: Mesh, size: Vector3, up: float, paint: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.scale = size
	view.position.y = up
	view.material_override = paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(view)
	return view


func _light(at: Vector3, mesh: ArrayMesh) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.position = at
	view.mesh = mesh
	var paint := Palette.unshaded(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	view.material_override = paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view


# Every corner lies on the ground of its own spot, so a light follows a slope.
func _corner(st: SurfaceTool, at: Vector3, turn: float, far: float, side: float, proud: float) -> void:
	var out := Vector2(cos(turn), sin(turn))
	var flat := out * far + Vector2(-out.y, out.x) * side
	var high: float = _height(at.x + flat.x, at.z + flat.y) + proud
	st.add_vertex(Vector3(flat.x, high - at.y, flat.y))


# A dark rim under every light, so that it reads on pale rock too.
func _heads(at: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer: Array in [[Palette.CHARCOAL, RIM_M, PROUD_M * 0.5], [Palette.LEDGER_CREAM, 0.0, PROUD_M]]:
		st.set_color(layer[0])
		var rim: float = layer[1]
		for i in HEADS:
			var turn := TAU * i / HEADS
			_corner(st, at, turn, REACH_M - HEAD_M.y - rim * 2.0, 0.0, layer[2])
			_corner(st, at, turn, REACH_M + rim, HEAD_M.x * 0.5 + rim * 1.5, layer[2])
			_corner(st, at, turn, REACH_M + rim, -HEAD_M.x * 0.5 - rim * 1.5, layer[2])
	return st.commit()


func _band(at: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer: Array in [[Palette.CHARCOAL, RIM_M, PROUD_M * 0.5], [Palette.ARC, 0.0, PROUD_M]]:
		st.set_color(layer[0])
		var outer: float = REACH_M + layer[1]
		var inner: float = REACH_M - BAND_M - layer[1]
		for i in BAND_PARTS:
			var from := TAU * i / BAND_PARTS
			var to := TAU * (i + 1) / BAND_PARTS
			for corner: Array in [[from, outer], [to, outer], [to, inner], [from, outer], [to, inner], [from, inner]]:
				_corner(st, at, corner[0], corner[1], 0.0, layer[2])
	return st.commit()
