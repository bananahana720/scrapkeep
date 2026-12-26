extends Node3D

# One sprung rack stands on the shoulder of each park's road: two real parts and one repair. A dear piece hangs alone
# beside the free gates. Rolling through costs nothing and gives nothing: the hook holds and rings. The use key takes a
# piece while its sign shows it, near it, at any speed. The run's gift is free and is taken with the same key, from farther
# off on the way to it. The hook that just sold a piece takes it back with the same key, for the full price, while the ball
# stays at the rack and buys nothing else.
# Nothing here has a body, so a rack never stops or turns the ball. Every price comes from ring_rows.gd.

const Palette := preload("res://src/core/palette.gd")
const SignMeshes := preload("res://src/core/sign_meshes.gd")
const Parts := preload("res://src/build/parts.gd")
const Hunts := preload("res://src/build/hunts.gd")
const Items := preload("res://src/build/items.gd")
const Synergies := preload("res://src/build/synergies.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const Relics := preload("res://src/build/relics.gd")
const RelicShapes := preload("res://src/build/relic_shapes.gd")
const PartShapes := preload("res://src/build/part_shapes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const BuildSheet := preload("res://src/build/build_sheet.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")

const BUILD_M := 130.0
# An unlock hangs the wares while the ball is still this many times as far away.
const PREVIEW_REACH := 2.0
const SHOULDER_M := [12.0, -12.0, 14.5, -14.5]
const ALONG_M := [0.0, 8.0, -8.0, 16.0, -16.0]
const HOOK_GAP := 6.0
const POST_ROOM := 2.9
# Steel pipe, thin enough that a post never hides the ball from the player behind it.
const POST_M := 0.18
# No loose scrap lies this near a rack on the road: seen from the ball it would stand in front of a piece.
const CLEAR_M := 14.0
const BEAM_Y := 8.2
const BEAM_HALF_M := 0.4
const ROPE := 5.8
const PART_REACH := 1.9
# Every part hangs equally big, whatever its size on the ball. Part and tag must read 1.5 s before a hit at 25 m/s.
const PART_M := 4.4
const TAG_Y := -2.0
const TAG := Vector2(4.2, 2.7)
const HOLE_ROW_M := 1.05
const HOLE_R := 0.34
const HOLE_STEP := 0.78
const SIGN_M := 1.35
const SIGN_Z := 0.16
const SYMBOL_M := 1.95
const SYMBOLS := "res://assets/icons/%s.svg"
const HOLES := 5
# The signs on a tag, one unit high: the way out for the part that makes room, and health going a step down.
const OUT_ARROW := [Vector2(-0.6, -0.14), Vector2(0.1, -0.14), Vector2(0.1, -0.42), Vector2(0.6, 0.0), Vector2(0.1, 0.42), Vector2(0.1, 0.14), Vector2(-0.6, 0.14)]
const STEP_DOWN := [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, -0.2), Vector2(0.17, -0.2), Vector2(0.17, 0.12), Vector2(-0.17, 0.12), Vector2(-0.17, 0.45), Vector2(-0.5, 0.45)]
# The red of the health bar.
const HEART := Color("f34846")
const BOLT := [Vector2(0.18, 0.8), Vector2(-0.5, -0.1), Vector2(-0.06, -0.1), Vector2(-0.18, -0.8), Vector2(0.5, 0.14), Vector2(0.06, 0.14)]
const HEART_SHAPE := [Vector2(0.0, -0.5), Vector2(0.5, 0.08), Vector2(0.5, 0.3), Vector2(0.38, 0.45), Vector2(0.2, 0.45), Vector2(0.0, 0.25),
	Vector2(-0.2, 0.45), Vector2(-0.38, 0.45), Vector2(-0.5, 0.3), Vector2(-0.5, 0.08)]
const HIT_SPEED := 7.0
# A piece knocked off its hook goes onto the ball in sight of the player: it rides along over the ball and over the name
# there, small enough to leave the way free, and then comes down into it. Its shape says what was won before the word does.
const WON_FLY_S := 0.85
const WON_OVER := 5.0
const WON_AHEAD := 1.5
const WON_SMALL := 0.5
# In a fight it stays low and smaller still: no attacker and no warning may be behind it.
const WON_FIGHT_OVER := 2.5
const WON_FIGHT_SMALL := 0.335
# Shares of the flight: up there from here on, and down from here on.
const WON_UP := 0.2
const WON_DOWN := 0.68
const DEAR_TURN := 0.5
const DEAR_TURN_RATE := 0.7
const SWEEP_MAX_M := 8.0
const SWING_G := 22.0
const SWING_DAMP := 0.9
const SWING_KICK := 0.4
const SWING_MAX := 1.35
const STILL := 0.05
const SIDE_KICK := 9.0
# The spring gives every real hit a little more than the roll loses, bought or not, along the ball's own way.
const SPRING_PUSH := 1.0
# A swinging part never fills the picture of the player who hit it.
const LENS_M := 7.5
# Too poor: the empty holes stand out and shiver for this long.
const NAG_S := 0.9
# A price light is a cog cut from sheet, this thick, so that it stands out of the board on both sides.
const HOLE_DEEP := 0.34 / SignMeshes.SHEET_M
const HOLE_FULL := Vector3(1.0, 1.0, HOLE_DEEP)
const HOLE_EMPTY := Vector3(0.6, 0.6, HOLE_DEEP)
const HOLE_SWELL := Vector3(1.2, 1.2, HOLE_DEEP * 1.6)
const HOIST_M := 3.0
const HOIST_S := 0.45
# A dear piece is for sale only once it has hung as long as a free gate stands before it takes: wound up out of reach
# at first, it swings down into place in the last HOIST_S of that wait.
const DEAR_WAIT_S := RewardGates.READY_S
# While a Warden or a boss fights, or machines fight the player close by, every rack is wound up. Afterwards a hook comes
# down only once the ball is this far from where it hangs, now and on the way it rolls for this long.
const FREE_M := 6.0
const FREE_S := 1.5
# The part that makes room is thrown ahead of the ball, in sight, and comes back to the empty hook.
const OLD_FLY_S := 1.0
const OLD_AHEAD_S := 1.1
const OLD_UP_M := 7.0
const OLD_ASIDE_M := 7.0
const LEVEL_M := 1.6
# Hung, a part is bare metal with a rest of its paint: brass under a warm paint, steel under a cold one.
const METAL := {"metallic": 0.6, "roughness": 0.85, "tile_m": 8.0, "relief": 0.9, "dirt": 0.08}
# A dark park hangs one warm work lamp on the beam, on an arm toward the coming ball. It lights the parts; they do not glow.
const LAMP_AT := Vector3(0.0, 2.4, 5.0)
const LAMP_M := 0.9
const LAMP_WARM := Color("ffe0b4")
const LAMP_ENERGY := 16.0
const LAMP_REACH_M := 24.0
const LAMP_ANGLE := 58.0
const PART := "part"
const REPAIR := "repair"
const DEAR := "dear"
const GIFT := "gift"
const LINE := "line"
const MINT := Color("59e3b8")
# The last hook holds the repair for a hurt ball and a charge cell for a whole one. It changes only this far off.
const CHANGE_M := 45.0
# The piece the ball is heading for is named from this near, and keeps its name a little farther out and a little off the line.
const NAME_M := 25.0
const NAME_KEEP_M := 29.0
const NAME_KEEP_OFF_M := 1.5
# Slower than this the ball has no way of its own, and the player looks where they mean to go.
const NAME_SLOW := 3.0
# From here the use key buys the piece, and it stays the one it buys a little farther out and while no other is this much nearer.
const BUY_M := 9.0
const BUY_KEEP_M := 11.0
const BUY_SWAP_M := 1.0
const BUY_HIGH_M := 8.0
# A fast ball reaches this long ahead on its way, so that the key can be read and pressed before the piece is past.
const BUY_AHEAD_S := 0.75
# As the key goes from one piece to the next it takes nothing for this long: a press meant for the first never buys the second.
const TURN_S := 0.2
# The gift stands beside the first road of a run, before its player knows the key: it is on the key from this far off,
# while the ball heads for it.
const GIFT_M := 22.0
# So long after a purchase the key buys nothing, so a second press never takes the piece beside it.
const BUY_AGAIN_S := 1.5
# A ball this far from the rack has left it, and what it bought there stays bought.
const LEFT_M := NAME_KEEP_M
const TAKEN := "hook_taken"
const HELD := "hook_held"
# The run goes on from the last rack that sold something.
const SALE := "forge_sold"


signal bought(row: Dictionary)
signal returned(row: Dictionary)


class Hook extends Node3D:
	var row := {}
	var part: Node3D
	var tag: Node3D
	var holes: Array[MeshInstance3D] = []
	var lit := -1
	var nag := 0.0
	var age := 0.0
	var tilt := Vector2.ZERO
	var spin := Vector2.ZERO
	var hoist := 0.0
	# How far below the beam it hangs, so that its piece is over its own ground.
	var level := 0.0
	var open := true
	var touching := false
	# Seconds before this piece is for sale.
	var wait := 0.0
	# The old part of a swap stays in sight on its hook.
	var spent := false
	var keeps := false
	var fly := -1.0
	var fly_from := Vector3.ZERO
	var fly_over := Vector3.ZERO
	# What this piece would do to the ball as it is now.
	var signs: Node3D
	# The cream half of the tag. It hangs only while it has something to say.
	var leaf: Node3D
	var signs_for := 0
	var old := ""
	var health := 0.0
	var poorer := false
	# Wound up for a fight.
	var stowed := false
	# What the piece it just sold can be given back for: {"price", "old", "before", "after"}, the last two being the ball
	# around the sale. Empty when there is nothing to give back.
	var back := {}

	# The use key does something here.
	func trades() -> bool:
		return open and (not back.is_empty() or part != null and not spent)

	func at() -> Vector3:
		return part.global_position if part != null else to_global(Vector3.DOWN * ROPE)


class Rack extends Node3D:
	var kind := PART
	# The place in the park's data this rack hangs at. A dear piece has none.
	var spot := ""
	var stage := 1
	var purchases := 0
	# This many buys do not make the next one dearer.
	var spared := 0
	# A gift rack on a selling place: once the gift is taken, the paid pieces come down on it.
	var sells_next := false
	var hooks: Array[Hook] = []
	var beam: Node3D
	# How much higher the beam is where the ground beside the rack's middle rises.
	var lift := 0.0
	var shake := 0.0
	var clock := 0.0

	func price_on(hook: Hook) -> int:
		return price(hook.row) if hook.back.is_empty() else int(hook.back["price"])

	func price(row: Dictionary) -> int:
		match String(row["kind"]):
			REPAIR:
				return RingRows.repair_price(stage, maxi(0, purchases - spared))
			DEAR:
				return RingRows.dear_price(stage)
			GIFT:
				return 0
		return RingRows.part_price(stage, int(row["tier"]), maxi(0, purchases - spared))


var ctx
var _lamp: SpotLight3D
var racks: Array[Rack] = []
var _ahead: Hook
# The piece the use key buys now.
var _in_reach: Hook
# Whether the player sees the sign of this piece, and the key on it when that is asked too. A dear piece is named by the gates
# it hangs beside. Unset where nothing draws a sign.
var sign_offers := Callable()
var dear_offers := Callable()
var _bought_s := 0.0
var _turn_s := 0.0
# Something else in the park answers the use key just now.
var key_busy := false
var _spots: Array = []
var _stage := 1
var _last := Vector3.INF
var _gold: StandardMaterial3D
var _price: StandardMaterial3D
var _dark: StandardMaterial3D
var _cream: StandardMaterial3D
var _worn: StandardMaterial3D
var _dull: StandardMaterial3D
var _frame: StandardMaterial3D
var _mint: StandardMaterial3D
var _red: StandardMaterial3D
var _metals := {}
var _hung := {}
var _badges := {}
var sold := 0
var _known := false
var _laid := false
# The pieces on their way from a hook onto the ball.
var _won: Array[Dictionary] = []


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	_gold = Palette.solid(Palette.BRASS, 0.0, false)
	# Cream, for it can be had here: amber is the goal's, and its lamp hangs before these lights.
	_price = Palette.solid(Palette.LEDGER_CREAM, 0.6, false)
	_dark = Palette.solid(Palette.CHARCOAL, 0.0, false)
	_dull = Palette.solid(Palette.SLATE, 0.0, false)
	_cream = Palette.solid(Palette.LEDGER_CREAM, 0.35, false)
	_worn = Palette.solid(Palette.LEDGER_CREAM.lerp(Palette.CHARCOAL, METAL["dirt"]))
	_frame = Palette.solid(Palette.VERDIGRIS)
	_mint = Palette.solid(MINT, 0.6, false)
	_red = Palette.solid(HEART, 0.5, false)
	# The light outlives every rack: one freed with its stage crashes the renderer.
	_lamp = SpotLight3D.new()
	_lamp.name = "RackLamp"
	_lamp.light_color = LAMP_WARM
	_lamp.light_energy = LAMP_ENERGY
	_lamp.spot_range = LAMP_REACH_M
	_lamp.spot_angle = LAMP_ANGLE
	_lamp.shadow_enabled = false
	_lamp.visible = false
	add_child(_lamp)
	ctx.events.run_started.connect(func(_id: String) -> void: _known = false)
	ctx.events.boss_defeated.connect(func() -> void:
		if _known:
			_hand_in.call_deferred(ctx.player.shown_position()))


func clear() -> void:
	for rack in racks:
		rack.queue_free()
	racks.clear()
	for one in _won:
		one["part"].queue_free()
	_won.clear()
	_ahead = null
	_in_reach = null
	_bought_s = 0.0
	_lamp.visible = false
	_spots.clear()
	_laid = false
	_last = Vector3.INF


# What hangs near a place, for a tool that plays by hand: part, price and whether it can be hit.
func near(at: Vector3, reach: float) -> Array:
	var out: Array = []
	for rack in racks:
		if rack.global_position.distance_to(at) <= reach:
			for hook in rack.hooks:
				out.append([hook.row["kind"], hook.row["id"], rack.price(hook.row), hook.open, str(hook.at().snappedf(0.1))])
	return out


# One selling rack stands on the park's road, and a park may hang the gift somewhere else.
func lay_out(terrain, stage: int) -> void:
	clear()
	_laid = true
	_stage = stage
	var map = terrain.map_for(stage) if terrain != null and terrain.has_method("map_for") else null
	if map != null and "ring_spots" in map:
		_spots = map.ring_spots.duplicate()
	for spot in _spots:
		if spot.has("always"):
			ctx.run.hold_in_start_pick(spot["always"])


# A gift rack stands on the road itself, not beside it.
func on_the_road() -> Array:
	return _spots.filter(func(spot: Dictionary) -> bool: return spot["kind"] == GIFT).map(func(spot: Dictionary) -> Vector2: return spot["at"])


# What hangs open now, for a pilot that is not a person. A rack that is not up yet is only a place to roll to.
func wares() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spot in _spots:
		var at: Vector2 = spot["at"]
		out.append({"kind": "", "id": "", "price": 0, "buys": 0, "at": Vector3(at.x, ctx.terrain.height(at.x, at.y), at.y), "facing": spot["facing"]})
	for rack: Rack in racks:
		for hook in rack.hooks:
			if hook.trades() and hook.back.is_empty():
				out.append({"kind": hook.row["kind"], "id": hook.row["id"], "price": rack.price(hook.row), "buys": rack.purchases,
					"at": hook.at(), "facing": -rack.global_basis.z})
	return out


# What Continue needs to hang the same pieces again. Null while no park is laid out.
func as_it_stands() -> Variant:
	if not _laid:
		return null
	return {"known": _known, "racks": racks.map(func(rack: Rack) -> Dictionary:
		return {"kind": rack.kind, "spot": rack.spot, "stage": rack.stage, "purchases": rack.purchases, "sells_next": rack.sells_next,
			"at": ParkGiven.spot(rack.global_position), "facing": ParkGiven.spot(-rack.global_basis.z),
			"hooks": rack.hooks.map(func(hook: Hook) -> Dictionary:
				return {"row": hook.row.duplicate(), "sold": hook.part == null or hook.spent, "old": hook.old if hook.spent else ""})})}


# The racks hang as they hung when the run was closed: the same pieces, the empty hooks empty, the next one as dear.
func stand_as_left(before: Variant) -> void:
	if not before is Dictionary or not before.get("racks") is Array:
		return
	_known = bool(before.get("known", false))
	for left: Variant in before["racks"]:
		if not left is Dictionary or not left.get("hooks") is Array or not left["hooks"].all(_can_hang):
			continue
		var facing := ParkGiven.at_spot(left.get("facing"), Vector3.BACK)
		var rows: Array = left["hooks"].map(func(hook: Dictionary) -> Dictionary: return hook["row"].duplicate())
		var rack := _raise(ParkGiven.at_spot(left.get("at")), facing, rows, String(left.get("kind", PART)), int(left.get("stage", _stage)))
		rack.spot = String(left.get("spot", ""))
		rack.purchases = int(left.get("purchases", 0))
		rack.sells_next = bool(left.get("sells_next", false))
		for i in rack.hooks.size():
			if left["hooks"][i].get("sold", false):
				_leave_empty(rack.hooks[i], String(left["hooks"][i].get("old", "")))
		_spots = _spots.filter(func(spot: Dictionary) -> bool: return spot.get("id", "") != rack.spot)


static func _can_hang(hook: Variant) -> bool:
	if not hook is Dictionary or not hook.get("row") is Dictionary:
		return false
	var row: Dictionary = hook["row"]
	if row.has("instead_of") and not _can_hang({"row": row["instead_of"]}):
		return false
	return row.get("kind") is String and row.get("id") is String and row.has("tier") and row.get("fits") is String \
		and (row["kind"] == REPAIR or row["id"] == "cogs" or Parts.has(row["id"]))


func _leave_empty(hook: Hook, old: String) -> void:
	hook.part.queue_free()
	hook.part = null
	if Parts.has(old):
		hook.part = _show_piece(old, PART_M)
		hook.part.position.y = -ROPE
		hook.add_child(hook.part)
		hook.spent = true
		hook.keeps = true
		hook.old = old
	else:
		hook.hoist = 1.0


# The dear piece while it hangs for sale, for the name beside the gates. Empty once it is sold.
func dear_on_sale() -> Dictionary:
	for rack in racks:
		if rack.kind == DEAR and rack.hooks[0].open:
			return {"id": rack.hooks[0].row["id"]}.merged(_deal(rack, rack.hooks[0])).merged(_name_points(rack, rack.hooks[0]))
	return {}


# What the sign says about the trade: the price, what is in the purse, and whether the use key buys it now.
func _deal(rack: Rack, hook: Hook) -> Dictionary:
	return {"price": rack.price_on(hook), "purse": ctx.run.cogs, "key": hook == _in_reach and _affordable(), "back": not hook.back.is_empty(),
		"unused": not hook.back.is_empty() and not _filled(hook.back).is_empty(), "old": hook.back.get("old", "")}


# A piece is near enough for the use key, whether the purse has enough or not.
func in_reach() -> bool:
	return is_instance_valid(_in_reach) and _in_reach.open and ctx.flow.in_stage() and ctx.run.alive()


# The piece that is on the use key, by its row, whether its sign is drawn yet or not. Empty when there is none.
func on_the_key() -> Dictionary:
	return _in_reach.row if _affordable() else {}


# What no sign offers the key does not take: past the hooks, behind the player, it would be a piece nobody saw.
func can_buy() -> bool:
	return _affordable() and _seen(true)


# A piece hangs near enough, its sign can be read, and the purse is too small for it.
func too_dear() -> bool:
	return in_reach() and _too_poor() and _seen(false)


# The key is on its way from one signed piece to the next. It takes nothing then, and nobody else gets the press either.
func turning() -> bool:
	return in_reach() and not key_busy and _turn_s > 0.0 and _seen(false)


func _seen(with_key: bool) -> bool:
	var offers := dear_offers if _rack_of(_in_reach).kind == DEAR else sign_offers
	return not offers.is_valid() or offers.call(_in_reach.row, with_key)


func _too_poor() -> bool:
	return _in_reach.back.is_empty() and ctx.run.cogs < _rack_of(_in_reach).price(_in_reach.row)


func _affordable() -> bool:
	return in_reach() and not key_busy and _turn_s <= 0.0 and not _too_poor()


# The use key. False when nothing was bought. With too few cogs the empty lights swell.
func buy() -> bool:
	if not in_reach():
		return false
	var hook := _in_reach
	var rack := _rack_of(hook)
	if not hook.back.is_empty():
		_in_reach = null
		_bought_s = BUY_AGAIN_S
		_take_back(rack, hook)
		return true
	var before := _ball_now()
	var price := rack.price(hook.row)
	if hook.row["kind"] == GIFT:
		if not ctx.run.take_hung_gift(hook.row["id"]):
			return false
		ctx.flow.show_start_card()
	elif not ctx.run.spend_cogs(price):
		_refuse(hook)
		return false
	_in_reach = null
	_bought_s = BUY_AGAIN_S
	var velocity: Vector3 = ctx.player.state.velocity
	_hand_over(rack, hook, ctx.player.ball_position(), Vector3(velocity.x, 0.0, velocity.z))
	_offer_back(hook, price, before)
	return true


func _rack_of(hook: Hook) -> Rack:
	return hook.get_parent().get_parent()


func _refuse(hook: Hook) -> void:
	hook.nag = NAG_S
	ctx.events.world_fact.emit(HELD, hook.at())


# The piece the ball is heading for and where its name may stand. A dear piece is named beside the gates, as they are.
func ahead() -> Dictionary:
	if not is_instance_valid(_ahead) or not _ahead.open or not _ahead.visible:
		return {}
	return {"row": _ahead.row}.merged(_deal(_rack_of(_ahead), _ahead)).merged(_name_points(_rack_of(_ahead), _ahead))


# On the beam, and right under the price lights.
func _name_points(rack: Rack, hook: Hook) -> Dictionary:
	var low := TAG_Y - TAG.y * 0.5 if hook.leaf.visible else TAG_Y + TAG.y * 0.5 - HOLE_ROW_M - 0.15
	var beam := BEAM_Y + rack.lift
	return {"top": rack.to_global(Vector3(hook.position.x, beam + BEAM_HALF_M, 0.0)), "low": rack.to_global(Vector3(hook.position.x, beam + hook.level + low, 0.0))}


# Where the prices stand on the screen, on the boards near enough to be read.
func price_rects(eye: Camera3D, ball: Vector3) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for rack in racks:
		if rack.global_position.distance_to(ball) > NAME_KEEP_M:
			continue
		for hook in rack.hooks:
			if not hook.open or not hook.is_visible_in_tree() or rack.price(hook.row) <= 0:
				continue
			var corners := [Vector2(-0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, -0.5)].map(func(corner: Vector2) -> Vector3:
				return hook.tag.to_global(Vector3(TAG.x * corner.x, _light_row() + HOLE_ROW_M * corner.y, 0.0)))
			if corners.any(eye.is_position_behind):
				continue
			var box := Rect2(eye.unproject_position(corners[0]), Vector2.ZERO)
			for corner: Vector3 in corners:
				box = box.expand(eye.unproject_position(corner))
			out.append(box)
	return out


# The height of the price lights under the hook.
static func _light_row() -> float:
	return TAG_Y + (TAG.y - HOLE_ROW_M) * 0.5 - 0.07


func _look_ahead(ball: Vector3, velocity: Vector3, eye: Camera3D, had: Hook) -> void:
	var before := _ahead if is_instance_valid(_ahead) else null
	_ahead = null
	_head_for(ball, velocity, eye, before)
	# What the ball heads for is what the sign names and the key takes. Right under the hooks and past them it is the nearest.
	if in_reach() and _rack_of(_in_reach).kind == DEAR:
		return
	if is_instance_valid(_ahead) and _bought_s <= 0.0 and _ahead.hoist <= 0.0 and _off_way(_ahead, ball, velocity) <= (GIFT_M if _ahead.row["kind"] == GIFT else BUY_KEEP_M if _ahead == had else BUY_M):
		_in_reach = _ahead
	elif in_reach():
		_ahead = _in_reach


# How far a piece hangs from the ball and from where it rolls next, on the level. INF for one too high or too low. It is
# measured from where the piece hangs at rest, so that one still swinging can be had too.
func _off_way(hook: Hook, ball: Vector3, velocity: Vector3) -> float:
	var off := hook.global_position + Vector3.DOWN * ROPE - ball
	if absf(off.y) > BUY_HIGH_M:
		return INF
	var level := Vector2(off.x, off.z)
	var way := Vector2(velocity.x, velocity.z)
	way = way.normalized() * maxf(0.0, way.length() * BUY_AHEAD_S - BUY_M)
	return Geometry2D.get_closest_point_to_segment(level, Vector2.ZERO, way).distance_to(level)


func _head_for(ball: Vector3, velocity: Vector3, eye: Camera3D, before: Hook) -> void:
	var way := Vector3(velocity.x, 0.0, velocity.z)
	if way.length() < NAME_SLOW and eye != null:
		way = Vector3(-eye.global_basis.z.x, 0.0, -eye.global_basis.z.z)
	if way.length_squared() < 0.01:
		return
	way = way.normalized()
	var least := INF
	for rack in racks:
		if rack.kind == DEAR:
			continue
		for hook in rack.hooks:
			var keeps := hook == before
			var off := hook.at() - ball
			off.y = 0.0
			var along := off.dot(way)
			var aside := absf(off.cross(way).y) - (NAME_KEEP_OFF_M if keeps else 0.0)
			if hook.trades() and off.length() <= (NAME_KEEP_M if keeps else NAME_M) and along > 0.0 and aside < along and aside < least:
				least = aside
				_ahead = hook


func _look_for_reach(ball: Vector3, velocity: Vector3, had: Hook) -> void:
	_in_reach = null
	if _bought_s > 0.0:
		return
	var least := INF
	for rack in racks:
		for hook in rack.hooks:
			if not hook.trades() or hook.hoist > 0.0:
				continue
			var far := _off_way(hook, ball, velocity)
			if far > (BUY_KEEP_M if hook == had else BUY_M):
				continue
			far -= BUY_SWAP_M if hook == had else 0.0
			if far < least:
				least = far
				_in_reach = hook


func has_dear() -> bool:
	return racks.any(func(rack: Rack) -> bool: return rack.kind == DEAR)


func open_for_trade() -> bool:
	return not ctx.run.override_on("shops_and_crates_shut")


# The run's one gift hangs on the first rack the player reaches, wherever that is. While this is true no card asks for it.
func gift_waits() -> bool:
	return ctx.run.start_pick_pending() and (not _spots.is_empty() \
		or racks.any(func(rack: Rack) -> bool: return rack.kind == GIFT))


# The first gift of a run: three hooks without a price. Take one and the other two wind up out of reach.
func hang_gift(at: Vector3, facing: Vector3, stage: int) -> Rack:
	return _raise(at, facing, _gifts(), GIFT, stage)


# The same rack for whoever asks the driver for its looks before the player comes near. It hangs nowhere.
func gift_view() -> Node3D:
	var rack := _bare(GIFT)
	_build(rack, _gifts())
	_sync(rack)
	return rack


func _gifts() -> Array:
	for missing: String in Parts.withheld() + Parts.promised():
		ctx.run.keep_out_of_start_pick(missing)
	return ctx.run.start_pick_options().map(func(id: String) -> Dictionary:
		return {"kind": GIFT, "id": id, "tier": 1, "fits": ""})


func hang_dear(at: Vector3, facing: Vector3, part_id: String, stage: int) -> Rack:
	var rack := _raise(at, facing, [{"kind": DEAR, "id": part_id, "tier": 3, "fits": ""}], DEAR, stage)
	var hook: Hook = rack.hooks[0]
	hook.wait = DEAR_WAIT_S
	hook.hoist = 1.0
	hook.position.y = hook.level + HOIST_M
	return rack


# Two parts and one repair, at a place somebody else has chosen.
func hang_shop(at: Vector3, facing: Vector3, stage: int) -> Rack:
	var rack := _raise(at, facing, _stock(stage), PART, stage)
	_follow_hunts(rack)
	return rack


# Once its guard is behind, the missing half of a hunted pair takes the first part hook that still sells. When the
# pair closes, the part it stood in for comes back.
func _follow_hunts(rack: Rack) -> void:
	var due := Parts.promised()
	var selling := rack.hooks.filter(func(hook: Hook) -> bool:
		return hook.part != null and not hook.spent and not hook.row.get("last", false))
	for hook: Hook in selling:
		if hook.row.has("instead_of") and hook.row["id"] not in due and _hangs_still(hook):
			_redress(hook, hook.row["instead_of"])
	for id: String in due:
		var free := selling.filter(func(hook: Hook) -> bool: return not hook.row.has("instead_of"))
		if free.is_empty() or _sells(id):
			continue
		if _hangs_still(free[0]):
			_redress(free[0], _ware(id).merged({"instead_of": free[0].row}))


func _sells(id: String) -> bool:
	return racks.any(func(rack: Rack) -> bool: return rack.kind == PART and rack.hooks.any(func(hook: Hook) -> bool:
		return hook.row["id"] == id and hook.part != null and not hook.spent))


# A piece that is being hit or still swings is never exchanged.
func _hangs_still(hook: Hook) -> bool:
	return not hook.touching and hook.nag <= 0.0 and hook.tilt.length() < STILL and hook.spin.length() < STILL


func _redress(hook: Hook, row: Dictionary) -> void:
	hook.part.queue_free()
	hook.tag.queue_free()
	_dress(hook, row)
	hook.signs_for = 0
	hook.lit = -1


func step(ball: Vector3, velocity: Vector3, delta: float) -> void:
	_bring(ball, delta)
	if not ctx.flow.in_stage() or not ctx.run.alive():
		_last = Vector3.INF
		_ahead = null
		_in_reach = null
		return
	_raise_near(ball)
	var lens := get_viewport().get_camera_3d()
	var eye := lens.global_position if lens != null else Vector3.INF
	var from := ball if _last == Vector3.INF or _last.distance_to(ball) > SWEEP_MAX_M else _last
	_last = ball
	_end_offers(ball, delta)
	for rack: Rack in racks.duplicate():
		if rack.global_position.distance_squared_to(ball) > BUILD_M * BUILD_M:
			continue
		if rack.sells_next and not ctx.run.start_pick_pending() and rack.hooks.all(func(hook: Hook) -> bool: return hook.hoist >= 1.0):
			_turn_over(rack)
			continue
		if rack.kind == PART and rack.global_position.distance_to(ball) > CHANGE_M:
			_change_last(rack)
			_follow_hunts(rack)
		_count_down(rack, from, ball, delta)
		_stow(rack, ball, velocity)
		_sync(rack)
		for hook in rack.hooks:
			_swing(hook, delta)
			# A gift that was not chosen is gone, not hanging out of reach.
			var gone: bool = hook.row["kind"] == GIFT and hook.hoist >= 1.0 and not ctx.run.start_pick_pending()
			hook.visible = not gone and hook.at().distance_to(eye) > LENS_M
			if hook.open and hook.back.is_empty():
				_touch(rack, hook, from, ball, velocity)
		_sway(rack, delta)
	_bought_s = maxf(0.0, _bought_s - delta)
	_turn_s = maxf(0.0, _turn_s - delta)
	var had := _in_reach if is_instance_valid(_in_reach) else null
	_look_for_reach(ball, velocity, had)
	_look_ahead(ball, velocity, lens, had)
	if had != null and _in_reach != null and _in_reach != had:
		_turn_s = TURN_S


func _raise_near(ball: Vector3) -> void:
	if _spots.is_empty():
		return
	var reach := BUILD_M * (PREVIEW_REACH if _progress() != null and _progress().shelf_preview_unlocked() else 1.0)
	for spot in _spots:
		var at: Vector2 = spot["at"]
		if at.distance_to(Vector2(ball.x, ball.z)) <= reach:
			_spots.erase(spot)
			_raise_spot(at, spot)
			return


func _raise_spot(at: Vector2, spot: Dictionary) -> void:
	var facing: Vector3 = spot["facing"]
	var gift: bool = ctx.run.start_pick_pending()
	if spot["kind"] == GIFT:
		if gift:
			hang_gift(ctx.terrain.drop_point(at.x, at.y, 0.0), facing, _stage).spot = spot.get("id", "")
		return
	var foot := _shoulder(at, facing, spot.get("side", 1.0))
	if gift:
		var first := hang_gift(foot, facing, _stage)
		first.sells_next = open_for_trade()
		first.spot = spot.get("id", "")
	elif open_for_trade():
		hang_shop(foot, facing, _stage).spot = spot.get("id", "")


func _change_last(rack: Rack) -> void:
	var hook: Hook = rack.hooks[-1]
	if hook.spent or hook.part == null or not hook.row.get("last", false) or not _hangs_still(hook):
		return
	var row := _last_row(rack)
	if row["kind"] == hook.row["kind"]:
		return
	_redress(hook, row)


# The gift is gone from this selling rack: its hooks are wound up, and the paid ones come down in their place.
func _turn_over(rack: Rack) -> void:
	var fresh := hang_shop(rack.global_position, -rack.global_basis.z, rack.stage)
	for hook in fresh.hooks:
		hook.hoist = 1.0
	fresh.spot = rack.spot
	racks.erase(rack)
	rack.queue_free()


# Beside the driving line, never on it: rolling past costs nothing.
func _shoulder(road: Vector2, facing: Vector3, first := 1.0) -> Vector3:
	var space := get_world_3d().direct_space_state
	var side := facing.cross(Vector3.UP).normalized() * first
	var half := HOOK_GAP + POST_ROOM
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(half * 2.0 + 0.5, BEAM_Y - 1.5, 5.0)
	query.shape = shape
	query.collision_mask = 1
	for along: float in ALONG_M:
		for off: float in SHOULDER_M:
			var mid := Vector3(road.x, 0.0, road.y) + side * off + facing * along
			mid.y = ctx.terrain.height(mid.x, mid.z)
			var level := absf(mid.y - ctx.terrain.height(road.x, road.y)) <= LEVEL_M * 1.5
			for s: float in [-1.0, -0.5, 0.5, 1.0]:
				var foot := mid + side * half * s
				level = level and absf(ctx.terrain.height(foot.x, foot.z) - mid.y) <= LEVEL_M
			query.transform = Transform3D(Basis.looking_at(facing, Vector3.UP), mid + Vector3.UP * (LEVEL_M + BEAM_Y * 0.5))
			if level and space.intersect_shape(query, 1).is_empty():
				return mid
	return ctx.terrain.drop_point(road.x + side.x * SHOULDER_M[0], road.y + side.z * SHOULDER_M[0], 0.0)


# The first part shares a maker or an element with one already on the ball.
func _stock(stage: int) -> Array:
	var run = ctx.run
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([ctx.flow.run_key(), stage, "hook_rack"])
	var rarities := Parts.source_rarities("fabricator", stage)
	# A park with a second selling rack never shows the same piece twice, and no half of a hunted pair hangs by chance.
	var kept_out := _on_sale_beside(null) + Hunts.parts()
	var pool: Array = Parts.offer_pool(run.class_id(), rarities).filter(func(id: String) -> bool:
		return id not in run.parts and id not in kept_out and not Parts.stacked_out(id, run.parts))
	pool.sort()
	var poor := pool.filter(func(id: String) -> bool: return _poorer(id, _in_its_place(id)))
	pool = pool.filter(func(id: String) -> bool: return id not in poor)
	var fits := pool.filter(func(id: String) -> bool: return _fit_of(id) != "")
	var maker := _wanted_maker()
	var pinned := pool.filter(func(id: String) -> bool: return maker != "" and Parts.maker_of(id) == maker)
	var ids := []
	for from: Array in [pinned, pinned] if not pinned.is_empty() else [fits]:
		var left := from.filter(func(id: String) -> bool: return id not in ids)
		var other := left.filter(func(id: String) -> bool: return not _twin_among(id, ids))
		if not other.is_empty():
			left = other
		if not left.is_empty():
			ids.append(left[rng.randi_range(0, left.size() - 1)])
	var twins := []
	while ids.size() < 2:
		var next := Parts.roll_for_stage(rng, rarities, run.class_id(), run.parts, 1, stage, ids + poor + twins + kept_out)
		if next.is_empty():
			ids.append_array(twins.slice(0, 2 - ids.size()))
			break
		if _twin_among(next[0], ids):
			twins.append(next[0])
			continue
		ids.append(next[0])
	var rows := ids.map(func(id: String) -> Dictionary:
		return _ware(id))
	rows.append(_last_row(null))
	return rows


# The pieces the park's other selling racks hold.
func _on_sale_beside(own: Rack) -> Array:
	var ids := []
	for rack in racks:
		if rack != own and rack.kind == PART:
			for hook in rack.hooks:
				ids.append(hook.row["id"])
				if hook.row.has("instead_of"):
					ids.append(hook.row["instead_of"]["id"])
	return ids


# Two pieces of one shape cannot be told apart from the road, so they never hang side by side.
func alike(one: String, other: String) -> bool:
	return PartShapes.look_of(one) == PartShapes.look_of(other)


func _twin_among(id: String, hung: Array) -> bool:
	return hung.any(func(other: String) -> bool: return alike(id, other))


func hung_mesh(id: String) -> Mesh:
	var look := PartShapes.look_of(id) if Parts.has(id) else id
	if not _hung.has(look):
		var piece := PartShapes.build(look, Palette.solid(PartShapes.colour(look)), _metal(_gold), _worn, _metal(_dull))
		_hung[look] = piece.mesh
		piece.free()
	return _hung[look]


func _ware(id: String) -> Dictionary:
	return {"kind": PART, "id": id, "tier": Fabricators.tier_of(id), "fits": _fit_of(id)}


func _last_row(own: Rack) -> Dictionary:
	if ctx.run.hp >= ctx.run.max_hp - 0.01:
		var beside := _on_sale_beside(own)
		var cells: Array = ctx.build.shop.charge_offers().filter(func(offer: Dictionary) -> bool: return offer["can"] and offer["part_id"] not in Hunts.parts())
		var other := cells.filter(func(offer: Dictionary) -> bool: return offer["part_id"] not in beside)
		if not cells.is_empty():
			return _ware((cells if other.is_empty() else other)[0]["part_id"]).merged({"last": true})
	return {"kind": REPAIR, "id": "", "tier": 1, "fits": "", "last": true}


# An order card can pin the maker whose parts hang here.
func _wanted_maker() -> String:
	if not ctx.run.override_on("maker_focused_shelves"):
		return ""
	var pinned: String = _progress().pinned_maker() if _progress() != null else ""
	return pinned if pinned != "" else ctx.build.maker_target()


func _progress():
	return ctx.root.get("progress")


func _fit_of(id: String) -> String:
	var tags: Array = Parts.def(id).tags
	for held: String in ctx.run.parts:
		var d: Resource = Parts.def(held)
		if d != null and held != id and ((Parts.maker_of(id) != "" and Parts.maker_of(held) == Parts.maker_of(id)) \
				or d.tags.any(func(tag) -> bool: return tag in tags)):
			return held
	return ""


func _raise(at: Vector3, facing: Vector3, rows: Array, kind: String, stage: int) -> Rack:
	var rack := _bare(kind)
	rack.stage = stage
	rack.spared = 1 if _progress() != null and _progress().has_extra_reroll() else 0
	add_child(rack)
	rack.global_position = at
	rack.global_basis = Basis.looking_at(facing.normalized(), Vector3.UP)
	_build(rack, rows)
	if stage in RingRows.LAMP_STAGES:
		_hang_lamp(rack)
	racks.append(rack)
	return rack


func _bare(kind: String) -> Rack:
	var rack := Rack.new()
	rack.name = "HookRack_%s" % kind
	rack.kind = kind
	return rack


# A rack that stands in the park fits the ground under it, so it is placed first.
func _build(rack: Rack, rows: Array) -> void:
	var half := float(rows.size() - 1) * 0.5 * HOOK_GAP + POST_ROOM
	var grounds: Array = range(rows.size()).map(func(i: int) -> float: return _rise(rack, _hook_x(i, rows.size())))
	rack.lift = maxf(0.0, grounds.max())
	var beam_y := BEAM_Y + rack.lift
	for s: float in [-1.0, 1.0]:
		var foot := minf(0.0, _rise(rack, s * half)) - 1.5
		PartShapes.Kit.tin(rack, POST_M * 0.5, POST_M * 0.5, beam_y - foot, Vector3(s * half, (beam_y + foot) * 0.5, 0.0), _frame, 10).name = "Post%d" % s
		# Short enough to stay off the outer tags.
		var brace := _box(rack, Vector3(POST_M, 0.9, POST_M), Vector3(s * (half - 0.4), beam_y - 0.55, 0.0), _frame)
		brace.rotation.z = -s * 0.75
	rack.beam = Node3D.new()
	rack.beam.position.y = beam_y
	rack.add_child(rack.beam)
	_box(rack.beam, Vector3(half * 2.0 + 1.0, 0.55, 0.55), Vector3.ZERO, _frame)
	for i in rows.size():
		var hook := Hook.new()
		hook.level = grounds[i] - rack.lift
		hook.position = Vector3(_hook_x(i, rows.size()), hook.level, 0.0)
		rack.beam.add_child(hook)
		if hook.level < -0.05:
			_box(rack.beam, Vector3(POST_M, -hook.level, POST_M), Vector3(hook.position.x, hook.level * 0.5, 0.0), _frame)
		_box(hook, Vector3(0.12, ROPE, 0.12), Vector3.DOWN * ROPE * 0.5, _dark)
		_dress(hook, rows[i])
		rack.hooks.append(hook)


static func _hook_x(i: int, of: int) -> float:
	return (float(i) - float(of - 1) * 0.5) * HOOK_GAP


# How much higher the ground is this far to the side of the rack's middle. In the Crown one hook stands 0.7 m up the slope
# and another 0.4 m down it.
func _rise(rack: Rack, x: float) -> float:
	if not rack.is_inside_tree():
		return 0.0
	var at := rack.to_global(Vector3(x, 0.0, 0.0))
	return clampf(ctx.terrain.height(at.x, at.z) - ctx.terrain.height(rack.global_position.x, rack.global_position.z), -LEVEL_M, LEVEL_M)


func _hang_lamp(rack: Rack) -> void:
	var arm := _box(rack.beam, Vector3(0.22, 0.22, LAMP_AT.length()), LAMP_AT * 0.5, _frame)
	arm.rotation.x = -atan2(LAMP_AT.y, LAMP_AT.z)
	var bulb := Palette.solid(LAMP_WARM, 3.0, false)
	for part: Array in [[SignMeshes.cage(LAMP_M), _dark], [SignMeshes.bulb(LAMP_M), bulb]]:
		var view := MeshInstance3D.new()
		view.mesh = part[0]
		view.material_override = part[1]
		view.position = LAMP_AT
		rack.beam.add_child(view)
	_lamp.global_position = rack.beam.to_global(LAMP_AT)
	_lamp.look_at(rack.beam.to_global(Vector3(0.0, -ROPE, 0.0)))
	_lamp.visible = true


func _dress(hook: Hook, row: Dictionary) -> void:
	hook.row = row
	hook.part = _shape(row)
	hook.part.position.y = -ROPE
	hook.add_child(hook.part)
	hook.holes.clear()
	_hang_tag(hook)


func _show_piece(id: String, size: float) -> Node3D:
	var whole := Node3D.new()
	var own := MeshInstance3D.new()
	own.mesh = hung_mesh(id)
	var room := own.mesh.get_aabb()
	own.scale = Vector3.ONE * size / room.get_longest_axis_size()
	own.position = -room.get_center() * own.scale.x
	whole.add_child(own)
	return whole


# On the ball a charge cell looks like a head for the hook. Hung, it is a battery with a bolt on it, unlike any part.
func _battery() -> Node3D:
	var cell := Node3D.new()
	for tin: Array in [[1.15, 3.6, 0.0, _dull], [1.22, 0.45, 1.5, _gold], [1.22, 0.45, -1.5, _gold], [0.45, 0.6, 2.1, _gold]]:
		var ring := _disc(tin[0], tin[1], 24)
		ring.rotation = Vector3.ZERO
		ring.position.y = tin[2]
		ring.material_override = _metal(tin[3])
		cell.add_child(ring)
	# On both sides: a hook swings round, and a rack is seen from behind too.
	for side: float in [1.0, -1.0]:
		var bolt := _cut(BOLT, _cream)
		bolt.position.z = 1.2 * side
		bolt.rotation.y = 0.0 if side > 0.0 else PI
		cell.add_child(bolt)
	return cell


func _shape(row: Dictionary) -> Node3D:
	if row["id"] in Items.CELLS:
		return _battery()
	if row["kind"] == DEAR:
		var own := RelicShapes.build(Relics.relic_of(row["id"]), _metal(_gold), _worn, _metal(_dull))
		if own != null:
			return own
	if row["kind"] != REPAIR:
		return _show_piece(row["id"], PART_M)
	var patch := Node3D.new()
	var enamel := _metal(_mint, 1.0)
	_box(patch, Vector3(3.2, 1.1, 0.7), Vector3.ZERO, enamel)
	_box(patch, Vector3(1.1, 3.2, 0.7), Vector3.ZERO, enamel)
	return patch


# Worn plate, never a glow. Colour stays only where it says something: the repair's cross.
func _metal(paint: StandardMaterial3D, painted := 0.0) -> StandardMaterial3D:
	if not _metals.has(paint):
		var metal := paint.duplicate() as StandardMaterial3D
		var warm := paint.albedo_color.r > paint.albedo_color.b
		metal.albedo_color = (Palette.BRASS if warm else Palette.STEEL).lerp(paint.albedo_color, painted).lerp(Palette.CHARCOAL, METAL["dirt"])
		metal.emission_enabled = false
		metal.metallic = METAL["metallic"]
		metal.roughness = METAL["roughness"]
		Palette.apply_look_pbr(metal, "rusted-salvaged-plate" if warm else "riveted-gyro-metal", METAL["tile_m"], METAL["relief"])
		_metals[paint] = metal
	return _metals[paint]


# Five cog holes are the whole price. A hole shines for every fifth the purse already covers, so all five shine on a gift.
func _hang_tag(hook: Hook) -> void:
	hook.tag = Node3D.new()
	hook.add_child(hook.tag)
	var row_y := _light_row()
	_box(hook.tag, Vector3(TAG.x + 0.16, HOLE_ROW_M + 0.16, 0.24), Vector3(0.0, row_y, 0.0), _dark)
	hook.leaf = Node3D.new()
	hook.leaf.visible = false
	hook.tag.add_child(hook.leaf)
	_box(hook.leaf, Vector3(TAG.x + 0.16, TAG.y + 0.16, 0.12), Vector3(0.0, TAG_Y, 0.0), _dark)
	_box(hook.leaf, Vector3(TAG.x, TAG.y, 0.18), Vector3(0.0, TAG_Y, 0.0), _cream)
	for i in HOLES:
		var hole := MeshInstance3D.new()
		hole.mesh = SignMeshes.plate("cog", HOLE_R * 2.0)
		hole.position = Vector3((float(i) - float(HOLES - 1) * 0.5) * HOLE_STEP, row_y, 0.0)
		hook.tag.add_child(hole)
		hook.holes.append(hole)


# The lower half of a tag is about the ball as it is now. The place is full: the part that flies out, and its way out.
# Less health than before: a heart and a step down. Neither: the symbol of what this piece does.
func _read_out(hook: Hook) -> void:
	var held: Array = ctx.run.parts
	hook.signs_for = held.hash()
	_clear_signs(hook)
	hook.poorer = false
	if hook.row["kind"] == REPAIR or not Parts.has(hook.row["id"]):
		return
	hook.old = _in_its_place(hook.row["id"])
	hook.health = _health_change(hook.row["id"], hook.old)
	hook.poorer = hook.row["kind"] == PART and _poorer(hook.row["id"], hook.old)
	var signs: Array[Node3D] = []
	if hook.old != "":
		signs.append(_show_piece(hook.old, SIGN_M))
		signs.append(_cut(OUT_ARROW, _dark))
	if hook.health < -0.5:
		signs.append(_cut(HEART_SHAPE, _red))
		signs.append(_cut(STEP_DOWN, _dark))
	if signs.is_empty():
		signs.append(_symbol(Parts.icon_of(hook.row["id"])))
	_hang_signs(hook, signs)


# On the hook that just sold: what would leave the ball again.
func _read_out_back(hook: Hook) -> void:
	_clear_signs(hook)
	if hook.row["kind"] == REPAIR:
		_hang_signs(hook, [_cut(HEART_SHAPE, _red), _cut(STEP_DOWN, _dark)])
		return
	var piece := _shape(hook.row)
	piece.scale = Vector3.ONE * SIGN_M / PART_M
	_hang_signs(hook, [piece, _cut(OUT_ARROW, _dark)])


func _clear_signs(hook: Hook) -> void:
	if hook.signs != null:
		hook.signs.queue_free()
		hook.signs = null
	hook.leaf.visible = false


func _hang_signs(hook: Hook, signs: Array[Node3D]) -> void:
	hook.leaf.visible = true
	hook.signs = Node3D.new()
	hook.signs.position = Vector3(0.0, TAG_Y - HOLE_ROW_M * 0.5, SIGN_Z)
	hook.add_child(hook.signs)
	var step := minf(TAG.x / maxf(1.0, signs.size()), SIGN_M)
	for i in signs.size():
		signs[i].position.x = (float(i) - float(signs.size() - 1) * 0.5) * step
		signs[i].scale *= minf(1.0, step / SIGN_M)
		hook.signs.add_child(signs[i])


# The same badge the player knows from every list of parts, on both sides of the tag.
func _symbol(icon: String) -> Node3D:
	if not _badges.has(icon):
		var paint := StandardMaterial3D.new()
		paint.albedo_texture = load(SYMBOLS % icon)
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		paint.roughness = 0.9
		# As pale as the tag it stands on, also in the shade.
		paint.emission_enabled = true
		paint.emission_texture = paint.albedo_texture
		paint.emission_energy_multiplier = 0.35
		_badges[icon] = paint
	var badge := Node3D.new()
	badge.name = icon
	for turned: bool in [false, true]:
		var side := MeshInstance3D.new()
		var face := QuadMesh.new()
		face.size = Vector2.ONE * SYMBOL_M
		side.mesh = face
		side.material_override = _badges[icon]
		if turned:
			side.position.z = -2.0 * SIGN_Z
			side.rotation.y = PI
		badge.add_child(side)
	return badge


func _cut(points: Array, mat: Material) -> MeshInstance3D:
	var flat := PackedVector2Array(points)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.BACK)
	var order := Geometry2D.triangulate_polygon(flat)
	for i in range(0, order.size(), 3):
		var corners := [flat[order[i]], flat[order[i + 1]], flat[order[i + 2]]]
		if (corners[1] - corners[0]).cross(corners[2] - corners[0]) > 0.0:
			corners.reverse()
		for corner: Vector2 in corners:
			tool.add_vertex(Vector3(corner.x, corner.y, 0.0) * SIGN_M)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = mat
	return node


func _after(id: String, old: String) -> Array:
	var after: Array = ctx.run.parts.duplicate()
	after.erase(old)
	after.append(id)
	return after


func _health_change(id: String, old: String) -> float:
	return BuildSheet.from_parts(_after(id, old)).max_hp_bonus - BuildSheet.from_parts(ctx.run.parts).max_hp_bonus


# Nothing hangs for sale that takes a better part's place and gives nothing for it.
func _poorer(id: String, old: String) -> bool:
	if old == "" or _health_change(id, old) > 0.0:
		return false
	var step := Fabricators.tier_of(id) - Fabricators.tier_of(old)
	return step < 0 or (step == 0 and _health_change(id, old) < 0.0 and Parts.grapple_mutation_id_of(id) == Parts.grapple_mutation_id_of(old))


func _disc(radius: float, depth: float, sides: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = depth
	disc.radial_segments = sides
	disc.rings = 1
	node.mesh = disc
	node.rotation.x = PI * 0.5
	return node


# No trade in a fight: every hook is wound up until it is over. The gift costs nothing, so only a Warden or a boss shuts it.
func _stow(rack: Rack, ball: Vector3, velocity: Vector3) -> void:
	var busy = ctx.get("screen_busy")
	var fight: bool = busy != null and (busy.gate_fight() if rack.kind == GIFT else busy.trade_shut())
	var from := Vector2(ball.x, ball.z)
	var to := from + Vector2(velocity.x, velocity.z) * FREE_S
	for hook in rack.hooks:
		if fight:
			hook.stowed = true
		elif hook.stowed:
			var foot := Vector2(hook.global_position.x, hook.global_position.z)
			hook.stowed = Geometry2D.get_closest_point_to_segment(foot, from, to).distance_to(foot) <= FREE_M


# A shut hook winds up out of reach, so nobody rams a thing that is not for sale.
func _sync(rack: Rack) -> void:
	for hook in rack.hooks:
		if hook.signs_for != ctx.run.parts.hash() and hook.part != null and not hook.spent:
			_read_out(hook)
		hook.open = hook.part != null and not hook.spent and not hook.poorer and hook.wait <= 0.0 and not hook.stowed
		if not hook.back.is_empty():
			# Not yet for a ball that takes a piece and rolls on.
			hook.open = not hook.stowed and _bought_s <= 0.0
		elif hook.row["kind"] == REPAIR:
			hook.open = hook.open and ctx.run.hp < ctx.run.max_hp - 0.01
		elif hook.row["kind"] == GIFT:
			hook.open = hook.open and ctx.run.start_pick_pending()
		var cost := rack.price(hook.row)
		# Nothing shines on what cannot be had.
		var lit := 0 if not hook.open else HOLES if cost <= 0 or not hook.back.is_empty() else clampi(floori(float(HOLES) * ctx.run.cogs / cost), 0, HOLES)
		if lit != hook.lit:
			hook.lit = lit
			for i in hook.holes.size():
				hook.holes[i].material_override = _price if i < lit else _dull
				hook.holes[i].scale = HOLE_FULL if i < lit else HOLE_EMPTY


# A ball still in reach as a piece comes up for sale must roll out of reach before a hit buys it.
func _count_down(rack: Rack, from: Vector3, ball: Vector3, delta: float) -> void:
	for hook in rack.hooks:
		if hook.wait > 0.0:
			hook.wait = maxf(0.0, hook.wait - delta)
			hook.touching = hook.wait <= 0.0 and _reaches(hook.at(), from, ball)


static func _reaches(at: Vector3, from: Vector3, ball: Vector3) -> bool:
	return Geometry3D.get_closest_point_to_segment(at, from, ball).distance_to(at) <= Tuning.RADIUS + PART_REACH


func _touch(rack: Rack, hook: Hook, from: Vector3, ball: Vector3, velocity: Vector3) -> void:
	var at := hook.at()
	if not _reaches(at, from, ball):
		hook.touching = false
		return
	if hook.touching:
		return
	hook.touching = true
	var push := (rack.global_basis.inverse() * velocity) * SWING_KICK
	# Knocked ahead and out of the lane, to the side it was not hit on.
	var aside := rack.to_local(at).x - rack.to_local(ball).x
	hook.spin += Vector2(push.x + (SIDE_KICK if aside >= 0.0 else -SIDE_KICK), push.z) / ROPE * 3.0
	rack.shake = clampf(velocity.length() / 30.0, 0.15, 1.0)
	rack.clock = 0.0
	var way := Vector3(velocity.x, 0.0, velocity.z)
	if way.length() < HIT_SPEED:
		return
	ctx.player.shove(way.normalized() * SPRING_PUSH)
	_refuse(hook)


# The piece comes off its hook and onto the ball.
func _hand_over(rack: Rack, hook: Hook, ball: Vector3, way: Vector3) -> void:
	var at := hook.at()
	for other in racks:
		for one in other.hooks:
			if not one.back.is_empty():
				_end_offer(one)
	rack.purchases += 1
	sold += 1
	_hand_in(at)
	_win(hook, ball, way)
	hook.touching = false
	ctx.events.world_fact.emit(TAKEN, at)
	ctx.events.world_fact.emit("fabricator_used", at)
	if hook.row["kind"] == REPAIR:
		ctx.run.heal(ctx.run.max_hp * RingRows.REPAIR_SHARE)
	elif hook.row["kind"] != GIFT:
		var old := _in_its_place(hook.row["id"])
		if old != "" and ctx.run.remove_part(old):
			_hang_old(hook, old, ball, way)
		ctx.run.add_part(hook.row["id"], "dear_ring" if hook.row["kind"] == DEAR else "fabricator")
	if hook.row["kind"] != GIFT:
		ctx.events.world_fact.emit(SALE, at)
	bought.emit(hook.row)


func _win(hook: Hook, ball: Vector3, way: Vector3) -> void:
	var part := hook.part
	hook.part = null
	part.reparent(self)
	var fight: bool = ctx.get("screen_busy") != null and ctx.screen_busy.fighting()
	_won.append({"part": part, "age": 0.0, "from": part.global_position - ball, "over": Vector3.UP * (WON_FIGHT_OVER if fight else WON_OVER) + way.normalized() * WON_AHEAD,
		"size": part.scale, "small": WON_FIGHT_SMALL if fight else WON_SMALL})


# Measured from the ball, so the piece keeps up with it at any speed.
func _bring(ball: Vector3, delta: float) -> void:
	for one in _won.duplicate():
		one["age"] += delta / WON_FLY_S
		var t: float = one["age"]
		if t >= 1.0:
			one["part"].queue_free()
			_won.erase(one)
			continue
		var up := smoothstep(0.0, WON_UP, t)
		var down := smoothstep(WON_DOWN, 1.0, t)
		one["part"].global_position = ball + (one["from"] as Vector3).lerp(one["over"], up).lerp(Vector3.ZERO, down)
		one["part"].scale = one["size"] * lerpf(1.0, one["small"], up) * lerpf(1.0, 0.3, down)


# What flies onto the ball right now.
func on_the_way() -> Array:
	return _won.map(func(one: Dictionary) -> Node3D: return one["part"])


# Whoever trades at a rack hands in the ledger leaves they carry, and from then on every leaf a boss gives up.
func _hand_in(at: Vector3) -> void:
	_known = true
	if _progress() != null:
		_progress().return_leaves(at)


# Only the hook's head, line and drive hold one part each, and only a part whose evolution is whole sits there.
# Everything else on the ball has room for more.
func _in_its_place(id: String) -> String:
	var after: Array = ctx.run.parts + [id]
	var place := _place_of(id, after)
	if place == "":
		return ""
	for held: String in ctx.run.parts:
		if held != id and _place_of(held, ctx.run.parts) == place:
			return held
	return ""


static func _place_of(id: String, held: Array) -> String:
	var mut := Parts.grapple_mutation_id_of(id)
	return Parts.GRAPPLE_MUTATIONS[mut]["swaps"] if mut != "" and Synergies.evolution_live(id, held) else ""


func _hang_old(hook: Hook, old: String, ball: Vector3, way: Vector3) -> void:
	hook.part = _show_piece(old, PART_M)
	hook.add_child(hook.part)
	hook.spent = true
	hook.keeps = true
	hook.old = old
	_clear_signs(hook)
	_fly_to_hook(hook, ball, way)


func _fly_to_hook(hook: Hook, ball: Vector3, way: Vector3) -> void:
	hook.fly = 0.0
	hook.fly_from = ball
	hook.fly_over = ball + way * OLD_AHEAD_S + Vector3.UP * OLD_UP_M + way.cross(Vector3.UP).normalized() * OLD_ASIDE_M
	hook.part.global_position = ball


# What a sale may change on the ball, and what else it could have brought along.
func _ball_now() -> Dictionary:
	var run = ctx.run
	return ctx.build.standing().merged({"else": [run.mass, run.scrap, run.bonus_cores, run.consumables.duplicate(), run.panels.duplicate()]})


# Only a piece that brought nothing but itself can be given back: no copy, no scrap, no part that grew out of two.
func _offer_back(hook: Hook, price: int, before: Dictionary) -> void:
	var after := _ball_now()
	var swapped: String = hook.old if hook.spent else ""
	var due: Array = before["parts"].duplicate()
	if hook.row["kind"] != REPAIR:
		due.erase(swapped)
		due.append(hook.row["id"])
	if hook.row["kind"] == GIFT or hook.row.has("instead_of") or after["parts"] != due or after["else"] != before["else"]:
		return
	hook.back = {"price": price, "old": swapped, "before": before, "after": after, "seconds": 0.0}
	_read_out_back(hook)


# The offer ends when the ball leaves the rack, and when the piece has done something for it: a part more or less, or
# health or a charge that is gone again.
func _end_offers(ball: Vector3, delta: float) -> void:
	for rack in racks:
		for hook in rack.hooks:
			if hook.back.is_empty():
				continue
			hook.back["seconds"] += delta
			if (rack.global_position.distance_to(ball) > LEFT_M or ctx.run.parts != hook.back["after"]["parts"] \
					or ctx.run.hp < hook.back["after"]["health"] - 0.01 or _charge_used(hook.back)):
				_end_offer(hook)


# Whether an ability that the piece filled has been used since, however full it is again.
func _charge_used(back: Dictionary) -> bool:
	var now: Dictionary = ctx.player.abilities.fill()
	return _filled(back).any(func(slot: String) -> bool: return now[slot]["uses"] > back["before"]["fill"][slot]["uses"])


# The abilities that got a charge with the piece.
func _filled(back: Dictionary) -> Array:
	var before: Dictionary = back["before"]["fill"]
	return before.keys().filter(func(slot: String) -> bool: return back["after"]["fill"][slot]["full"] > before[slot]["full"])


func _end_offer(hook: Hook) -> void:
	hook.back = {}
	_clear_signs(hook)


# The piece goes from the ball back onto its hook, and what it took the place of comes back.
func _take_back(rack: Rack, hook: Hook) -> void:
	var back := hook.back
	var velocity: Vector3 = ctx.player.state.velocity
	var way := Vector3(velocity.x, 0.0, velocity.z)
	var ball: Vector3 = ctx.player.ball_position()
	_end_offer(hook)
	if hook.part != null:
		_win(hook, ball, way)
	hook.spent = false
	hook.keeps = false
	hook.old = ""
	hook.signs_for = 0
	hook.lit = -1
	hook.part = _shape(hook.row)
	hook.add_child(hook.part)
	# A ball that already stands there has not hit it.
	hook.touching = true
	_fly_to_hook(hook, ball, way)
	rack.purchases -= 1
	sold -= 1
	ctx.build.undo_purchase(int(back["price"]), back["before"], back["after"], back["seconds"])
	ctx.events.world_fact.emit(HELD, hook.at())
	returned.emit(hook.row)


func _swing(hook: Hook, delta: float) -> void:
	hook.spin -= Vector2(sin(hook.tilt.x), sin(hook.tilt.y)) * SWING_G / ROPE * delta
	hook.spin *= exp(-SWING_DAMP * delta)
	hook.tilt = (hook.tilt + hook.spin * delta).limit_length(SWING_MAX)
	hook.rotation = Vector3(-hook.tilt.y, 0.0, hook.tilt.x)
	var down := hook.open or not hook.stowed and (hook.keeps or not hook.back.is_empty() or (hook.wait > 0.0 and hook.wait <= HOIST_S))
	hook.hoist = move_toward(hook.hoist, 0.0 if down else 1.0, delta / HOIST_S)
	hook.position.y = hook.level + HOIST_M * smoothstep(0.0, 1.0, hook.hoist)
	if hook.row["kind"] == DEAR and hook.part != null and not MotionPrefs.reduced_motion:
		# To and fro, never all the way round: seen from the side a pair would be one.
		hook.age += delta
		hook.part.rotation.y = sin(hook.age * DEAR_TURN_RATE) * DEAR_TURN
	if hook.nag > 0.0:
		hook.nag = maxf(0.0, hook.nag - delta)
		var wide := smoothstep(0.0, 0.3, hook.nag) * (1.0 + 0.15 * sin(hook.nag * 40.0) * (0.0 if MotionPrefs.reduced_motion else 1.0))
		for i in range(maxi(hook.lit, 0), hook.holes.size()):
			hook.holes[i].scale = HOLE_EMPTY.lerp(HOLE_SWELL, wide)
	if hook.fly >= 0.0:
		hook.fly += delta / OLD_FLY_S
		var t := minf(hook.fly, 1.0)
		var home := hook.to_global(Vector3.DOWN * ROPE)
		hook.part.global_position = hook.fly_from.lerp(hook.fly_over, t).lerp(hook.fly_over.lerp(home, t), t)
		if t >= 1.0:
			hook.fly = -1.0
			hook.part.position = Vector3.DOWN * ROPE


func _sway(rack: Rack, delta: float) -> void:
	if rack.shake <= 0.0:
		return
	rack.clock += delta
	rack.shake = maxf(0.0, rack.shake - delta * 0.8)
	var calm := 0.25 if MotionPrefs.reduced_motion else 1.0
	rack.beam.position.y = BEAM_Y + rack.lift + sin(rack.clock * 24.0) * 0.22 * rack.shake * calm
	rack.beam.rotation.z = sin(rack.clock * 17.0) * 0.025 * rack.shake * calm


static func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	if parent != null:
		parent.add_child(node)
	return node
