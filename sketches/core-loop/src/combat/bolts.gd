extends Node3D

const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const Density := preload("res://src/presentation/density.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const Palette := preload("res://src/core/palette.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const BOLT_SHADER := preload("res://assets/shaders/bolt_projectile.gdshader")
const LINE_SHADER := preload("res://assets/shaders/bolt_line.gdshader")
const LIGHT_SHADER := preload("res://assets/shaders/bolt_light.gdshader")
const TICK_SHADER := preload("res://assets/shaders/bolt_tick.gdshader")

const MAX_LIVE := 64
const PRIORITY := 0
const WORLD_MASK := 1
const WIDTH := 0.2
const STREAK_SECONDS := 0.06
const MAX_STREAK := 7.0
# A bolt that met something is drawn this much longer, its head on the point of contact and its tail catching up, so
# the eye gets the whole way from muzzle to contact however fast it flew.
const SPENT_S := 0.05
const MIN_STREAK := 0.8
# How a gun's shot looks where it differs: times as wide, share as long, its own tone. "mouth" is how high over the ball
# the gun's visible mouth sits; a gun that has one shows a light there, leaves a "trail" that many metres wide from
# there to the contact, and throws light off a machine it hits, both in the tone "light". Rivet's is a slug from one of
# the two side guns, Sable's a thin line from each of her two prongs. "stay" is how long that line stands after the contact, all
# but its last moment at full strength, and then it starts where the mouths are now, for the ball has rolled on.
const LOOKS := {
	"rapid_laser": {"wide": 2.0, "long": 0.45, "tone": Palette.SAND, "mouth": 0.0, "trail": 0.16, "stay": 0.1, "light": Palette.LEDGER_CREAM},
	"arc_caster": {"mouth": 1.4, "trail": 0.07, "stay": 0.1, "light": Palette.ARC},
}
const LINES := 8
# At its thinnest a trail is this many pixels per metre of its width.
const LINE_PIXELS := 28.0
const LINE_ALPHA := 0.8
# A line with this much of its time left stands whole from end to end; at 1.0 it begins to go from the muzzle on.
const LINE_WHOLE := 1.4
# The light at a gun's mouth when it goes off. It has a smallest size on the screen, a share of its height, so it reads
# at any distance, and is never brighter than its tone, so nothing glows. What a hit lights is HitLight's.
const LIGHTS := 4
const MOUTH_S := 0.034
const MOUTH_SIZE := Vector2(0.34, 0.034)
# A light that comes sooner than this after the last is left out, so held fire never flickers faster than three times
# a second.
const LIGHT_EVERY_S := 0.34
# The ticks round the point where a shot bit: four that jump apart and fade, eight and larger for a shot let go at speed,
# in the colour of what is the player's own, edged in ink so they stand off any paint.
# The ball hides the way of a shot fired straight ahead, so this is what tells the player that it landed. Their size is
# a share of the screen's height, so they read at any distance. A shot that a machine shrugs off draws none.
const TICKS := 6
const TICK_S := 0.22
const TICK_TALL := 0.065
const TICK_FAST := 1.4
const TICK_SHARE_M := 2.0
const ALPHA_FULL := 0.9
const ALPHA_CROWDED := 0.4
const CROWD_START := 16
const WAVE_RAMP := 6.0
const MULTI_BIT_WIDTH := 1.15
const DRAW_MERGE_M := 4.0
const RIVET_MUZZLE_SIDE_M := 1.26
const SPLIT_ANGLE_DEG := 18.0
const SPLIT_DAMAGE := 0.5
const SPLIT_REACH := 12.0
const BOUNCE_LIFT := 0.05
const MAX_EXTRA_BOUNCES := 2
const RICOCHET_HOME_REACH := 26.0
const RICOCHET_HOME_TURN := 0.75
const BOOMERANG_PAUSE_S := 0.15
const BOOMERANG_MAX_DAMAGE_MULT := 2.0
const BOOMERANG_MAX_WIDTH_MULT := 2.25
const BOOMERANG_RETURN_PIERCE := 4
const RAILGUN_MAX_BOOSTS := 2
# How far beside a low part a bolt still catches it. The round body keeps the whole width of the bolt.
const PART_EDGE := 0.1
const BOUND_SLACK := 0.01

const _RECORD_KEYS := {
	"origin": true, "fired_from": true, "dir": true, "vel_dir": true, "right": true, "up": true,
	"speed": true, "max_dist": true, "damage": true, "radius": true, "knock": true,
	"color": true, "kind": true, "weapon_id": true, "source": true, "width_scale": true, "ball_tier": true,
	"bits": true, "spent": true, "pierce": true, "pierce_on_weakpoint": true,
	"pierce_damage_keep": true, "pierce_speed_keep": true,
	"split_angle_deg": true, "split_knock": true,
	"chain_jumps": true, "chain_range": true, "chain_falloff": true,
	"extra_bounces": true, "ricochet_home": true, "ricochet_home_reach": true, "ricochet_home_turn": true,
	"skip_bounces": true, "skip_max_grazing_deg": true, "skip_speed_mult": true, "skip_damage_mult": true,
	"skip_chain_bonus": true, "skip_home_turn": true, "skip_home_reach_m": true,
	"ballistic": true, "shape_mode": true, "gravity": true, "accel": true, "min_speed": true, "max_speed": true,
	"wave_amp": true, "wave_hz": true, "phase": true,
	"arc_start_deg": true, "arc_end_deg": true, "arc_r_start": true, "arc_r_end": true, "arc_cant_deg": true,
	"pinch_side": true, "pinch_offset_m": true, "pinch_focus_m": true, "braid_amp": true, "braid_hz": true,
	"boomerang": true, "boomerang_pause": true, "boomerang_returned": true, "boomerang_pause_s": true,
	"boomerang_damage_mult": true, "boomerang_width_mult": true, "whiplash_pull": true,
	"railgun_ricochet": true, "railgun_speed_mult": true, "railgun_damage_mult": true,
	"railgun_max_stacks": true, "railgun_boosts": true, "railgun_boosted_last": true,
	"shown": true, "travelled": true, "age": true, "leg_t": true, "leg_v0": true,
	"draw_offset": true, "draw_origin": true, "line_from": true, "mouth_side": true,
	"exclude": true, "acts": true, "draw_slot": true,
	"bounces": true, "ricochet_curved": true, "skipped": true, "wp_pierce_used": true, "face": true,
	"spent_left": true, "trail": true, "trail_tone": true, "line_stay": true, "line_left": true,
	"dress": true,
}


@abstract
class FlightMode extends RefCounted:
	var gravity: float = 0.0
	var accel: float = 0.0
	var min_speed: float = 10.0
	var max_speed: float = 320.0
	var phase: float = 0.0

	func is_ballistic() -> bool:
		return false

	@abstract func eval_at(rec: BoltRecord, s: float, v: float, t_eff: float) -> Dictionary


class LinearFlight extends FlightMode:
	var wave_amp: float = 0.0
	var wave_hz: float = 0.0

	func step_position(rec: BoltRecord, delta: float) -> Vector3:
		rec.travelled = minf(rec.travelled + rec.speed * delta, rec.max_dist)
		var along: Vector3 = rec.origin + rec.dir * rec.travelled
		if wave_amp <= 0.0:
			return along
		var ramp: float = clampf(rec.travelled / WAVE_RAMP, 0.0, 1.0)
		var angle: float = TAU * wave_hz * rec.age + phase
		return along + (rec.right * cos(angle) + rec.up * sin(angle)) * wave_amp * ramp

	func eval_at(rec: BoltRecord, s: float, v: float, t_eff: float) -> Dictionary:
		var pos: Vector3 = rec.origin + rec.dir * s + Vector3.DOWN * (0.5 * gravity * t_eff * t_eff)
		var vel_vec: Vector3 = rec.dir * v + Vector3.DOWN * (gravity * t_eff)
		if wave_amp > 0.0:
			var ramp: float = clampf(s / WAVE_RAMP, 0.0, 1.0)
			var angle: float = TAU * wave_hz * (rec.age if rec.has_age else t_eff) + phase
			pos += (rec.right * cos(angle) + rec.up * sin(angle)) * (wave_amp * ramp)
		var tan_dir: Vector3 = vel_vec.normalized() if vel_vec.length_squared() > 0.0001 else rec.dir
		return {"pos": pos, "s": s, "v": v, "t_eff": t_eff, "tangent": tan_dir}


class BallisticFlight extends FlightMode:
	var wave_amp: float = 0.0
	var wave_hz: float = 0.0

	func is_ballistic() -> bool:
		return true

	func eval_at(rec: BoltRecord, s: float, v: float, t_eff: float) -> Dictionary:
		var pos: Vector3 = rec.origin + rec.dir * s + Vector3.DOWN * (0.5 * gravity * t_eff * t_eff)
		var vel_vec: Vector3 = rec.dir * v + Vector3.DOWN * (gravity * t_eff)
		if wave_amp > 0.0:
			var ramp: float = clampf(s / WAVE_RAMP, 0.0, 1.0)
			var angle: float = TAU * wave_hz * (rec.age if rec.has_age else t_eff) + phase
			pos += (rec.right * cos(angle) + rec.up * sin(angle)) * (wave_amp * ramp)
		var tan_dir: Vector3 = vel_vec.normalized() if vel_vec.length_squared() > 0.0001 else rec.dir
		return {"pos": pos, "s": s, "v": v, "t_eff": t_eff, "tangent": tan_dir}


class CrescentFlight extends FlightMode:
	var arc_start_deg: float = -40.0
	var arc_end_deg: float = 38.0
	var arc_r_start: float = 1.3
	var arc_r_end: float = 0.0
	var has_arc_r_end: bool = false
	var arc_cant_deg: float = 0.0

	func is_ballistic() -> bool:
		return true

	func eval_at(rec: BoltRecord, s: float, v: float, t_eff: float) -> Dictionary:
		var u: float = clampf(s / maxf(rec.max_dist, 0.01), 0.0, 1.0)
		var a0: float = deg_to_rad(arc_start_deg)
		var a1: float = deg_to_rad(arc_end_deg)
		var r0: float = arc_r_start
		var r1: float = arc_r_end if has_arc_r_end else rec.max_dist
		var ang: float = lerpf(a0, a1, u)
		var rad: float = lerpf(r0, r1, u)
		var tilt: float = deg_to_rad(arc_cant_deg)
		var plane_r: Vector3 = rec.right * cos(tilt) + rec.up * sin(tilt)
		var local_dir: Vector3 = rec.dir * cos(ang) + plane_r * sin(ang)
		var arc_pos: Vector3 = rec.origin + local_dir * rad + Vector3.DOWN * (0.5 * gravity * t_eff * t_eff)
		var da: float = a1 - a0
		var dr: float = r1 - r0
		var tang: Vector3 = local_dir * dr + (-rec.dir * sin(ang) + plane_r * cos(ang)) * (rad * da)
		return {"pos": arc_pos, "s": s, "v": v, "t_eff": t_eff, "tangent": tang.normalized() if tang.length_squared() > 0.0001 else rec.dir}


class PinchFlight extends FlightMode:
	var pinch_side: float = 0.0
	var pinch_offset_m: float = 0.0
	var pinch_focus_m: float = 18.0
	var braid_amp: float = 0.0
	var braid_hz: float = 0.0

	func is_ballistic() -> bool:
		return true

	func to_ballistic() -> BallisticFlight:
		var out := BallisticFlight.new()
		out.gravity = gravity
		out.accel = accel
		out.min_speed = min_speed
		out.max_speed = max_speed
		out.phase = phase
		return out

	func eval_at(rec: BoltRecord, s: float, v: float, t_eff: float) -> Dictionary:
		var pos: Vector3 = rec.origin + rec.dir * s + Vector3.DOWN * (0.5 * gravity * t_eff * t_eff)
		var vel_vec: Vector3 = rec.dir * v + Vector3.DOWN * (gravity * t_eff)
		var focus: float = maxf(pinch_focus_m, 1.0)
		var conv: float = 1.0 - clampf(s / focus, 0.0, 1.0)
		pos += rec.right * (pinch_side * pinch_offset_m * conv)
		if braid_amp > 0.0 and braid_hz > 0.0:
			var ang_b: float = TAU * braid_hz * t_eff + phase
			var env: float = sin(clampf(s / focus, 0.0, 1.0) * PI)
			pos += (rec.right * cos(ang_b) + rec.up * sin(ang_b)) * (braid_amp * env)
		var tan_dir: Vector3 = vel_vec.normalized() if vel_vec.length_squared() > 0.0001 else rec.dir
		return {"pos": pos, "s": s, "v": v, "t_eff": t_eff, "tangent": tan_dir}


class BoomerangState extends RefCounted:
	enum Phase { OUTBOUND, PAUSING, RETURNING }
	var phase: Phase = Phase.OUTBOUND
	var pause_left: float = 0.0
	var pause_s: float = BOOMERANG_PAUSE_S
	var damage_mult: float = 1.0
	var width_mult: float = 1.0
	var whiplash_pull: bool = false


class RailgunState extends RefCounted:
	var active: bool = false
	var speed_mult: float = 1.40
	var damage_mult: float = 1.35
	var max_stacks: int = RAILGUN_MAX_BOOSTS
	var boosts: int = 0
	var boosted_last: bool = false


class BoltDress extends RefCounted:
	var ready: bool = false
	var cached_flags: int = 0
	var cached_wide: float = 1.0
	var cached_has_color: bool = false
	var cached_color: Color = Color.WHITE
	var cached_source: String = ""
	var tint: Color = Color.WHITE
	var width: float = WIDTH
	var long: float = 1.0
	var boost: float = 0.0
	var flair: float = 0.25


class BoltRecord extends RefCounted:
	# Inherited core config
	var origin: Vector3 = Vector3.ZERO
	var fired_from: Vector3 = Vector3.ZERO
	var has_fired_from: bool = false
	var dir: Vector3 = Vector3.FORWARD
	var speed: float = 60.0
	var max_dist: float = 20.0
	var damage: float = 0.0
	var radius: float = 0.25
	var knock: float = 0.0
	var color: Color = Color.WHITE
	var has_color: bool = false
	var kind: String = ""
	var weapon_id: String = ""
	var source: String = "weapon"
	var has_source: bool = false
	var width_scale: float = 1.0
	var ball_tier: int = SpeedTier.WALK
	var bits: int = 0
	var spent: int = 0
	var pierce: int = 0
	var pierce_on_weakpoint: int = 0
	var pierce_damage_keep: float = 0.90
	var pierce_speed_keep: float = 0.90
	var split_angle_deg: float = SPLIT_ANGLE_DEG
	var split_knock: float = 0.0
	var chain_jumps: int = 0
	var chain_range: float = 0.0
	var chain_falloff: float = 1.0
	var has_extra_bounces: bool = false
	var extra_bounces: int = 0
	var ricochet_home: bool = false
	var ricochet_home_reach: float = RICOCHET_HOME_REACH
	var ricochet_home_turn: float = RICOCHET_HOME_TURN
	var skip_max_grazing_deg: float = 38.0
	var skip_speed_mult: float = 0.92
	var skip_damage_mult: float = 1.15
	var skip_chain_bonus: int = 0
	var skip_home_turn: float = 0.0
	var skip_home_reach_m: float = RICOCHET_HOME_REACH
	var extra: Dictionary = {}

	# Non-inherited flight / modifier / runtime state
	var flight: FlightMode = LinearFlight.new()
	var boomerang: BoomerangState = null
	var railgun: RailgunState = null
	var skip_bounces: int = 0
	var right: Vector3 = Vector3.RIGHT
	var up: Vector3 = Vector3.UP
	var vel_dir: Vector3 = Vector3.FORWARD
	var shown: Vector3 = Vector3.ZERO
	var travelled: float = 0.0
	var has_age: bool = false
	var age: float = 0.0
	var leg_t: float = 0.0
	var leg_v0: float = 60.0
	var draw_offset: Vector3 = Vector3.ZERO
	var has_draw_offset: bool = false
	var draw_origin: Vector3 = Vector3.ZERO
	var has_draw_origin: bool = false
	var line_from: Vector3 = Vector3.ZERO
	var mouth_side: int = -1
	var exclude: Array[int] = []
	var acts: int = 0
	var draw_slot: int = -1
	var bounces: int = 0
	var ricochet_curved: bool = false
	var skipped: bool = false
	var wp_pierce_used: bool = false
	var has_face: bool = false
	var face: Vector3 = Vector3.ZERO
	var spent_left: float = SPENT_S
	var trail: float = 0.0
	var trail_tone: Color = Color.WHITE
	var line_stay: float = SPENT_S
	var line_left: float = SPENT_S
	var is_spent: bool = false
	var dress: BoltDress = BoltDress.new()
	var _dict: Dictionary = {}

	static func from_dict(d: Dictionary) -> BoltRecord:
		var rec := BoltRecord.new()
		rec._dict = d
		rec.origin = d.get("origin", Vector3.ZERO)
		rec.has_fired_from = d.has("fired_from")
		if rec.has_fired_from:
			rec.fired_from = d["fired_from"]
		rec.dir = d.get("dir", Vector3.FORWARD)
		rec.vel_dir = d.get("vel_dir", rec.dir)
		rec.right = d.get("right", Vector3.RIGHT)
		rec.up = d.get("up", Vector3.UP)
		rec.speed = float(d.get("speed", 60.0))
		rec.leg_v0 = float(d.get("leg_v0", rec.speed))
		rec.max_dist = float(d.get("max_dist", 20.0))
		rec.damage = float(d.get("damage", 0.0))
		rec.radius = float(d.get("radius", 0.25))
		rec.knock = float(d.get("knock", 0.0))
		rec.has_color = d.has("color")
		if rec.has_color:
			rec.color = d["color"]
		rec.kind = String(d.get("kind", ""))
		rec.weapon_id = String(d.get("weapon_id", ""))
		rec.has_source = d.has("source")
		rec.source = String(d.get("source", "weapon"))
		rec.width_scale = float(d.get("width_scale", 1.0))
		rec.ball_tier = int(d.get("ball_tier", SpeedTier.WALK))
		rec.bits = int(d.get("bits", 0))
		rec.spent = int(d.get("spent", 0))
		rec.pierce = int(d.get("pierce", 0))
		rec.pierce_on_weakpoint = int(d.get("pierce_on_weakpoint", 0))
		rec.pierce_damage_keep = float(d.get("pierce_damage_keep", 0.90))
		rec.pierce_speed_keep = float(d.get("pierce_speed_keep", 0.90))
		rec.split_angle_deg = float(d.get("split_angle_deg", SPLIT_ANGLE_DEG))
		rec.split_knock = float(d.get("split_knock", 0.0))
		rec.chain_jumps = int(d.get("chain_jumps", 0))
		rec.chain_range = float(d.get("chain_range", 0.0))
		rec.chain_falloff = float(d.get("chain_falloff", 1.0))
		rec.has_extra_bounces = d.has("extra_bounces")
		rec.extra_bounces = int(d.get("extra_bounces", 0))
		rec.ricochet_home = bool(d.get("ricochet_home", false))
		rec.ricochet_home_reach = float(d.get("ricochet_home_reach", RICOCHET_HOME_REACH))
		rec.ricochet_home_turn = float(d.get("ricochet_home_turn", RICOCHET_HOME_TURN))
		rec.skip_bounces = int(d.get("skip_bounces", 0))
		rec.skip_max_grazing_deg = float(d.get("skip_max_grazing_deg", 38.0))
		rec.skip_speed_mult = float(d.get("skip_speed_mult", 0.92))
		rec.skip_damage_mult = float(d.get("skip_damage_mult", 1.15))
		rec.skip_chain_bonus = int(d.get("skip_chain_bonus", 0))
		rec.skip_home_turn = float(d.get("skip_home_turn", 0.0))
		rec.skip_home_reach_m = float(d.get("skip_home_reach_m", RICOCHET_HOME_REACH))
		rec.shown = d.get("shown", rec.origin)
		rec.travelled = float(d.get("travelled", 0.0))
		rec.has_age = d.has("age")
		rec.age = float(d.get("age", 0.0))
		rec.leg_t = float(d.get("leg_t", 0.0))
		rec.has_draw_origin = d.has("draw_origin")
		if rec.has_draw_origin:
			rec.draw_origin = d["draw_origin"]
		rec.has_draw_offset = d.has("draw_offset")
		if rec.has_draw_offset:
			rec.draw_offset = d["draw_offset"]
		rec.line_from = d.get("line_from", rec.origin)
		rec.mouth_side = int(d.get("mouth_side", -1))
		rec.exclude = []
		var ex_list: Array = d.get("exclude", [])
		for ex: Variant in ex_list:
			rec.exclude.append(int(ex))
		rec.acts = int(d.get("acts", 0))
		rec.draw_slot = int(d.get("draw_slot", -1))
		rec.bounces = int(d.get("bounces", 0))
		rec.ricochet_curved = bool(d.get("ricochet_curved", false))
		rec.skipped = bool(d.get("skipped", false))
		rec.wp_pierce_used = bool(d.get("wp_pierce_used", false))
		rec.has_face = d.has("face")
		if rec.has_face:
			rec.face = d["face"]
		rec.spent_left = float(d.get("spent_left", SPENT_S))
		rec.trail = float(d.get("trail", 0.0))
		rec.trail_tone = d.get("trail_tone", Color.WHITE)
		rec.line_stay = float(d.get("line_stay", SPENT_S))
		rec.line_left = float(d.get("line_left", SPENT_S))
		rec.flight = _flight_from_dict(d)
		if bool(d.get("boomerang", false)) or bool(d.get("boomerang_returned", false)) or float(d.get("boomerang_pause", 0.0)) > 0.0:
			var bm := BoomerangState.new()
			bm.pause_left = float(d.get("boomerang_pause", 0.0))
			bm.pause_s = float(d.get("boomerang_pause_s", BOOMERANG_PAUSE_S))
			bm.damage_mult = float(d.get("boomerang_damage_mult", 1.0))
			bm.width_mult = float(d.get("boomerang_width_mult", 1.0))
			bm.whiplash_pull = bool(d.get("whiplash_pull", false))
			if bool(d.get("boomerang_returned", false)):
				bm.phase = BoomerangState.Phase.RETURNING
			elif bm.pause_left > 0.0:
				bm.phase = BoomerangState.Phase.PAUSING
			else:
				bm.phase = BoomerangState.Phase.OUTBOUND
			rec.boomerang = bm
		if bool(d.get("railgun_ricochet", false)) or int(d.get("railgun_boosts", 0)) > 0:
			var rg := RailgunState.new()
			rg.active = bool(d.get("railgun_ricochet", false))
			rg.speed_mult = float(d.get("railgun_speed_mult", 1.40))
			rg.damage_mult = float(d.get("railgun_damage_mult", 1.35))
			rg.max_stacks = int(d.get("railgun_max_stacks", RAILGUN_MAX_BOOSTS))
			rg.boosts = int(d.get("railgun_boosts", 0))
			rg.boosted_last = bool(d.get("railgun_boosted_last", false))
			rec.railgun = rg
		for k: Variant in d:
			if not _RECORD_KEYS.has(k):
				rec.extra[k] = d[k]
		return rec

	static func _flight_from_dict(d: Dictionary) -> FlightMode:
		var shape_mode := String(d.get("shape_mode", ""))
		var g: float = float(d.get("gravity", 0.0))
		var a: float = float(d.get("accel", 0.0))
		var v_min: float = float(d.get("min_speed", 10.0))
		var v_max: float = float(d.get("max_speed", 320.0))
		var ph: float = float(d.get("phase", 0.0))
		if shape_mode == "crescent":
			var cf := CrescentFlight.new()
			cf.gravity = g
			cf.accel = a
			cf.min_speed = v_min
			cf.max_speed = v_max
			cf.phase = ph
			cf.arc_start_deg = float(d.get("arc_start_deg", -40.0))
			cf.arc_end_deg = float(d.get("arc_end_deg", 38.0))
			cf.arc_r_start = float(d.get("arc_r_start", 1.3))
			cf.has_arc_r_end = d.has("arc_r_end")
			cf.arc_r_end = float(d.get("arc_r_end", 0.0))
			cf.arc_cant_deg = float(d.get("arc_cant_deg", 0.0))
			return cf
		if shape_mode == "pinch":
			var pf := PinchFlight.new()
			pf.gravity = g
			pf.accel = a
			pf.min_speed = v_min
			pf.max_speed = v_max
			pf.phase = ph
			pf.pinch_side = float(d.get("pinch_side", 0.0))
			pf.pinch_offset_m = float(d.get("pinch_offset_m", 0.0))
			pf.pinch_focus_m = float(d.get("pinch_focus_m", 18.0))
			pf.braid_amp = float(d.get("braid_amp", 0.0))
			pf.braid_hz = float(d.get("braid_hz", 0.0))
			return pf
		if bool(d.get("ballistic", false)) or shape_mode != "":
			var bf := BallisticFlight.new()
			bf.gravity = g
			bf.accel = a
			bf.min_speed = v_min
			bf.max_speed = v_max
			bf.phase = ph
			bf.wave_amp = float(d.get("wave_amp", 0.0))
			bf.wave_hz = float(d.get("wave_hz", 0.0))
			return bf
		var lf := LinearFlight.new()
		lf.gravity = g
		lf.accel = a
		lf.min_speed = v_min
		lf.max_speed = v_max
		lf.phase = ph
		lf.wave_amp = float(d.get("wave_amp", 0.0))
		lf.wave_hz = float(d.get("wave_hz", 0.0))
		return lf

	func spawn_child(overrides: Dictionary) -> BoltRecord:
		var kid := BoltRecord.new()
		kid.origin = origin
		kid.fired_from = fired_from
		kid.has_fired_from = has_fired_from
		kid.dir = dir
		kid.speed = speed
		kid.max_dist = max_dist
		kid.damage = damage
		kid.radius = radius
		kid.knock = knock
		kid.color = color
		kid.has_color = has_color
		kid.kind = kind
		kid.weapon_id = weapon_id
		kid.source = source
		kid.has_source = has_source
		kid.width_scale = width_scale
		kid.ball_tier = ball_tier
		kid.pierce = pierce
		kid.pierce_on_weakpoint = pierce_on_weakpoint
		kid.pierce_damage_keep = pierce_damage_keep
		kid.pierce_speed_keep = pierce_speed_keep
		kid.split_angle_deg = split_angle_deg
		kid.split_knock = split_knock
		kid.chain_jumps = chain_jumps
		kid.chain_range = chain_range
		kid.chain_falloff = chain_falloff
		kid.has_extra_bounces = has_extra_bounces
		kid.extra_bounces = extra_bounces
		kid.ricochet_home = ricochet_home
		kid.ricochet_home_reach = ricochet_home_reach
		kid.ricochet_home_turn = ricochet_home_turn
		kid.skip_max_grazing_deg = skip_max_grazing_deg
		kid.skip_speed_mult = skip_speed_mult
		kid.skip_damage_mult = skip_damage_mult
		kid.skip_chain_bonus = skip_chain_bonus
		kid.skip_home_turn = skip_home_turn
		kid.skip_home_reach_m = skip_home_reach_m
		kid.extra = extra.duplicate()
		var lf := LinearFlight.new()
		lf.min_speed = flight.min_speed
		lf.max_speed = flight.max_speed
		lf.phase = flight.phase
		if flight is LinearFlight:
			var plf := flight as LinearFlight
			lf.wave_amp = plf.wave_amp
			lf.wave_hz = plf.wave_hz
		elif flight is BallisticFlight:
			var pbf := flight as BallisticFlight
			lf.wave_amp = pbf.wave_amp
			lf.wave_hz = pbf.wave_hz
		kid.flight = lf
		kid.has_draw_offset = true
		kid.draw_offset = Vector3.ZERO
		kid.has_draw_origin = false
		kid._apply_overrides(overrides)
		kid.bits = ShotBits.union(0, bits)
		kid.spent = ShotBits.union(0, spent)
		if kid.has_extra_bounces:
			kid.extra_bounces = clampi(kid.extra_bounces, 0, MAX_EXTRA_BOUNCES)
		return kid

	func _apply_overrides(overrides: Dictionary) -> void:
		for key: Variant in overrides:
			var k := String(key)
			var val: Variant = overrides[key]
			match k:
				"origin": origin = val
				"fired_from":
					fired_from = val
					has_fired_from = true
				"dir": dir = val
				"speed": speed = float(val)
				"max_dist": max_dist = float(val)
				"damage": damage = float(val)
				"radius": radius = float(val)
				"knock": knock = float(val)
				"color":
					color = val
					has_color = true
				"kind": kind = String(val)
				"weapon_id": weapon_id = String(val)
				"source":
					source = String(val)
					has_source = true
				"width_scale": width_scale = float(val)
				"ball_tier": ball_tier = int(val)
				"pierce": pierce = int(val)
				"pierce_on_weakpoint": pierce_on_weakpoint = int(val)
				"pierce_damage_keep": pierce_damage_keep = float(val)
				"pierce_speed_keep": pierce_speed_keep = float(val)
				"split_angle_deg": split_angle_deg = float(val)
				"split_knock": split_knock = float(val)
				"chain_jumps": chain_jumps = int(val)
				"chain_range": chain_range = float(val)
				"chain_falloff": chain_falloff = float(val)
				"extra_bounces":
					extra_bounces = int(val)
					has_extra_bounces = true
				"ricochet_home": ricochet_home = bool(val)
				"ricochet_home_reach": ricochet_home_reach = float(val)
				"ricochet_home_turn": ricochet_home_turn = float(val)
				"draw_origin":
					draw_origin = val
					has_draw_origin = true
					if not overrides.has("draw_offset"):
						has_draw_offset = false
				"draw_offset":
					draw_offset = val
					has_draw_offset = true
				"exclude":
					exclude = []
					var ex_arr: Array = val
					for ex: Variant in ex_arr:
						exclude.append(int(ex))
				"wave_amp":
					if flight is LinearFlight:
						(flight as LinearFlight).wave_amp = float(val)
				"wave_hz":
					if flight is LinearFlight:
						(flight as LinearFlight).wave_hz = float(val)
				"phase": flight.phase = float(val)
				"bits", "spent":
					pass
				_:
					extra[key] = val

	func to_child_dict() -> Dictionary:
		var out: Dictionary = extra.duplicate()
		out["origin"] = origin
		if has_fired_from:
			out["fired_from"] = fired_from
		out["dir"] = dir
		out["speed"] = speed
		out["max_dist"] = max_dist
		out["damage"] = damage
		out["radius"] = radius
		out["knock"] = knock
		if has_color:
			out["color"] = color
		out["kind"] = kind
		if weapon_id != "":
			out["weapon_id"] = weapon_id
		if has_source:
			out["source"] = source
		out["width_scale"] = width_scale
		out["ball_tier"] = ball_tier
		out["bits"] = bits
		out["spent"] = spent
		out["pierce"] = pierce
		if pierce_on_weakpoint > 0:
			out["pierce_on_weakpoint"] = pierce_on_weakpoint
		out["pierce_damage_keep"] = pierce_damage_keep
		out["pierce_speed_keep"] = pierce_speed_keep
		out["split_angle_deg"] = split_angle_deg
		if split_knock > 0.0:
			out["split_knock"] = split_knock
		out["chain_jumps"] = chain_jumps
		out["chain_range"] = chain_range
		out["chain_falloff"] = chain_falloff
		if has_extra_bounces:
			out["extra_bounces"] = extra_bounces
		if ricochet_home:
			out["ricochet_home"] = true
			out["ricochet_home_reach"] = ricochet_home_reach
			out["ricochet_home_turn"] = ricochet_home_turn
		if flight is LinearFlight:
			var lf := flight as LinearFlight
			out["wave_amp"] = lf.wave_amp
			out["wave_hz"] = lf.wave_hz
			out["phase"] = lf.phase
		if has_draw_origin:
			out["draw_origin"] = draw_origin
		if has_draw_offset:
			out["draw_offset"] = draw_offset
		if not exclude.is_empty():
			out["exclude"] = exclude.duplicate()
		return out

	func as_dict() -> Dictionary:
		sync_to_dict()
		return _dict

	func sync_to_dict() -> void:
		for k: Variant in extra:
			_dict[k] = extra[k]
		_dict["origin"] = origin
		if has_fired_from:
			_dict["fired_from"] = fired_from
		_dict["dir"] = dir
		_dict["vel_dir"] = vel_dir
		_dict["right"] = right
		_dict["up"] = up
		_dict["speed"] = speed
		_dict["max_dist"] = max_dist
		_dict["damage"] = damage
		_dict["radius"] = radius
		_dict["knock"] = knock
		if has_color:
			_dict["color"] = color
		_dict["kind"] = kind
		if weapon_id != "":
			_dict["weapon_id"] = weapon_id
		if has_source:
			_dict["source"] = source
		_dict["width_scale"] = width_scale
		_dict["ball_tier"] = ball_tier
		_dict["bits"] = bits
		_dict["spent"] = spent
		_dict["pierce"] = pierce
		if pierce_on_weakpoint > 0 or _dict.has("pierce_on_weakpoint"):
			_dict["pierce_on_weakpoint"] = pierce_on_weakpoint
		_dict["shown"] = shown
		_dict["travelled"] = travelled
		_dict["age"] = age
		_dict["leg_t"] = leg_t
		_dict["leg_v0"] = leg_v0
		if has_draw_origin:
			_dict["draw_origin"] = draw_origin
		else:
			_dict.erase("draw_origin")
		_dict["draw_offset"] = draw_offset
		_dict["line_from"] = line_from
		if mouth_side >= 0:
			_dict["mouth_side"] = mouth_side
		var ex_arr: Array = []
		for ex_id: int in exclude:
			ex_arr.append(ex_id)
		_dict["exclude"] = ex_arr
		_dict["acts"] = acts
		_dict["draw_slot"] = draw_slot
		if bounces > 0 or _dict.has("bounces"):
			_dict["bounces"] = bounces
		if has_extra_bounces or extra_bounces > 0 or _dict.has("extra_bounces"):
			_dict["extra_bounces"] = extra_bounces
		if skip_bounces > 0 or _dict.has("skip_bounces"):
			_dict["skip_bounces"] = skip_bounces
		if ricochet_curved:
			_dict["ricochet_curved"] = true
		if _dict.has("ricochet_home") or ricochet_home:
			_dict["ricochet_home"] = ricochet_home
		if skipped:
			_dict["skipped"] = true
		if wp_pierce_used:
			_dict["wp_pierce_used"] = true
		_dict["chain_jumps"] = chain_jumps
		_dict["chain_range"] = chain_range
		_dict["chain_falloff"] = chain_falloff
		if flight is LinearFlight:
			var lf := flight as LinearFlight
			if lf.wave_amp > 0.0 or _dict.has("wave_amp"):
				_dict["wave_amp"] = lf.wave_amp
		elif flight is BallisticFlight and _dict.get("shape_mode", "") == "pinch":
			_dict["shape_mode"] = ""
		if boomerang != null:
			_dict["boomerang"] = boomerang.phase != BoomerangState.Phase.RETURNING
			_dict["boomerang_pause"] = boomerang.pause_left
			_dict["boomerang_returned"] = boomerang.phase == BoomerangState.Phase.RETURNING
			_dict["whiplash_pull"] = boomerang.whiplash_pull
		if railgun != null:
			_dict["railgun_ricochet"] = railgun.active
			_dict["railgun_boosts"] = railgun.boosts
			_dict["railgun_boosted_last"] = railgun.boosted_last
		if has_face:
			_dict["face"] = face
		else:
			_dict.erase("face")
		if is_spent:
			_dict["spent_left"] = spent_left
			_dict["trail"] = trail
			_dict["trail_tone"] = trail_tone
			_dict["line_stay"] = line_stay
			_dict["line_left"] = line_left

	func sync_from_dict() -> void:
		has_face = _dict.has("face")
		if has_face:
			face = _dict["face"]
		max_dist = float(_dict.get("max_dist", max_dist))
		travelled = float(_dict.get("travelled", travelled))
		speed = float(_dict.get("speed", speed))
		damage = float(_dict.get("damage", damage))
		radius = float(_dict.get("radius", radius))
		knock = float(_dict.get("knock", knock))
		width_scale = float(_dict.get("width_scale", width_scale))
		ball_tier = int(_dict.get("ball_tier", ball_tier))
		kind = String(_dict.get("kind", kind))
		weapon_id = String(_dict.get("weapon_id", weapon_id))
		pierce = int(_dict.get("pierce", pierce))
		bounces = int(_dict.get("bounces", bounces))
		if _dict.has("extra_bounces"):
			has_extra_bounces = true
			extra_bounces = int(_dict["extra_bounces"])
		skip_bounces = int(_dict.get("skip_bounces", skip_bounces))
		chain_jumps = int(_dict.get("chain_jumps", chain_jumps))
		chain_range = float(_dict.get("chain_range", chain_range))
		chain_falloff = float(_dict.get("chain_falloff", chain_falloff))
		ricochet_home = bool(_dict.get("ricochet_home", ricochet_home))
		dir = _dict.get("dir", dir)
		vel_dir = _dict.get("vel_dir", vel_dir)
		right = _dict.get("right", right)
		up = _dict.get("up", up)
		origin = _dict.get("origin", origin)
		shown = _dict.get("shown", shown)
		if _dict.has("color"):
			has_color = true
			color = _dict["color"]
		bits = int(_dict.get("bits", bits))
		spent = int(_dict.get("spent", spent))
		if _dict.has("source"):
			has_source = true
			source = String(_dict["source"])
		if _dict.has("exclude"):
			var ex_in: Array = _dict["exclude"]
			exclude = []
			for ex_val: Variant in ex_in:
				exclude.append(int(ex_val))
		for k: Variant in _dict:
			if not _RECORD_KEYS.has(k):
				extra[k] = _dict[k]


static var reduce_flashes := false

# Where the player's gun has its mouths right now, for a gun whose line starts there. Empty when it shows none.
var gun_mouths: Callable
var on_hit: Callable
var on_shell: Callable
var on_stop: Callable
var on_world_hit: Callable
var on_bounce: Callable
var on_flight: Callable
var on_bolt_end: Callable
var peak_live := 0
var retired := 0
var fired := 0

var _records: Array[BoltRecord] = []
@warning_ignore("unused_private_class_variable")
var _bolts: Array:
	get:
		var out: Array = []
		for rec: BoltRecord in _records:
			out.append(rec.as_dict())
		return out
var _spent: Array[BoltRecord] = []
var _lines: MultiMesh
var _lights: Array = []
var _light_view: MultiMesh
var _ticks: Array = []
var _tick_view: MultiMesh
var _dark_for := 0.0
var _wall_ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, WORLD_MASK)
var _multimesh: MultiMesh
var _rivet_muzzle_shot := 0


static func bolt_mesh() -> ArrayMesh:
	return CraftedGear.bolt_dart_mesh()


static var _outline_shader: Shader


static func _outline_pass() -> ShaderMaterial:
	if _outline_shader == null:
		_outline_shader = Shader.new()
		_outline_shader.code = """shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, shadows_disabled, skip_vertex_transform;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec4 ink : source_color = vec4(0.022, 0.026, 0.032, 1.0);
uniform float width_px = 8.5;
uniform float width_cap = 0.16;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 out_dir = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	float depth = max(-at.z, 0.05);
	float per_px = 2.0 * depth / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	// Thin while the shot leaves the ball, full further out, where it has to stand off the ground.
	float w = min(width_px * per_px, width_cap) * mix(0.3, 1.0, smoothstep(2.0, 9.0, distance(at, horde_ball_view)));
	vec3 screen_out = out_dir - normalize(at) * dot(out_dir, normalize(at));
	vec3 push_dir = length(screen_out) > 0.001 ? normalize(screen_out) : out_dir;
	at += push_dir * w + normalize(at) * (w * 0.06);
	VERTEX = at;
	NORMAL = out_dir;
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
	if (IN_SHADOW_PASS) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}
void fragment() {
	float alpha = clamp(COLOR.a * 1.15, 0.0, 1.0);
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = ink.rgb;
	ALPHA = alpha * shot_coverage(VERTEX, horde_ball_view);
}
"""
	var out := ShaderMaterial.new()
	out.shader = _outline_shader
	out.resource_name = "bolt_projectile_outline"
	out.render_priority = PRIORITY - 1
	return out


static func fallback_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = PRIORITY
	return mat


func setup() -> void:
	name = "Bolts"
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.use_custom_data = true
	InstanceBuffer.reserve(_multimesh, MAX_LIVE)
	_multimesh.mesh = bolt_mesh()
	var view := MultiMeshInstance3D.new()
	view.multimesh = _multimesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if BOLT_SHADER != null:
		var mat := ShaderMaterial.new()
		mat.shader = BOLT_SHADER
		mat.resource_name = "bolt_projectile"
		mat.render_priority = PRIORITY
		mat.next_pass = _outline_pass()
		view.material_override = mat
	else:
		view.material_override = fallback_material()
	view.top_level = true
	add_child(view)
	var line_view := _flat_view(LINES, LINE_SHADER)
	_lines = line_view.multimesh
	add_child(line_view)
	var light_view := _flat_view(LIGHTS, LIGHT_SHADER)
	_light_view = light_view.multimesh
	add_child(light_view)
	var tick_view := _flat_view(TICKS, TICK_SHADER)
	(tick_view.material_override as ShaderMaterial).render_priority = PRIORITY
	_tick_view = tick_view.multimesh
	add_child(tick_view)


static func _flat_view(count: int, shader: Shader) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.instance_count = count
	many.visible_instance_count = 0
	var look := ShaderMaterial.new()
	look.shader = shader
	look.render_priority = PRIORITY - 1
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.material_override = look
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.top_level = true
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	return view


# Each flat material on one instance, for the warm-up behind the loading cover.
static func warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for shader: Shader in [LINE_SHADER, LIGHT_SHADER, TICK_SHADER]:
		var view := _flat_view(1, shader)
		view.multimesh.visible_instance_count = 1
		view.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
		view.top_level = false
		out.append(view)
	return out


static func _as_record(bolt: Variant) -> BoltRecord:
	if bolt is BoltRecord:
		var existing: BoltRecord = bolt
		return existing
	var d: Dictionary = bolt
	return BoltRecord.from_dict(d)


# The lines standing right now, the newest first, each from a muzzle to its contact with what is left of its time.
func lines() -> Array:
	var out := []
	for i in range(_spent.size() - 1, -1, -1):
		var rec: BoltRecord = _spent[i]
		if rec.trail <= 0.0:
			continue
		var from_arms: bool = rec.line_stay > SPENT_S
		var left := clampf(rec.line_left / SPENT_S, 0.0, 1.0)
		if from_arms and rec.line_left > SPENT_S:
			left = LINE_WHOLE
		for from: Vector3 in _mouths(rec, from_arms):
			out.append({"from": from, "to": rec.shown, "left": left, "tone": rec.trail_tone, "wide": rec.trail, "off_glass": from_arms})
			if out.size() == LINES:
				return out
	return out


func _mouths(rec: BoltRecord, from_arms: bool) -> PackedVector3Array:
	var arms := PackedVector3Array()
	if from_arms and gun_mouths.is_valid():
		arms = gun_mouths.call()
	if arms.size() == 2 and rec.mouth_side >= 0:
		return PackedVector3Array([arms[rec.mouth_side]])
	return arms if not arms.is_empty() else PackedVector3Array([rec.line_from])


# The lights at the gun's mouth right now.
func lights() -> Array:
	return _lights


func _light(rec: BoltRecord) -> void:
	if not _look_record(rec).has("light") or _dark_for > 0.0:
		return
	_dark_for = LIGHT_EVERY_S
	if _lights.size() >= LIGHTS:
		_lights.pop_front()
	_lights.append({"at": rec.line_from, "tone": _light_tone(rec), "left": MOUTH_S})


# Marks the place where the bolt bit. The bolts of one volley share a mark.
func tick(bolt: Variant, at: Vector3) -> void:
	var rec := _as_record(bolt)
	var fast := rec.ball_tier >= SpeedTier.FAST
	for held: Dictionary in _ticks:
		var held_at: Vector3 = held["at"]
		if float(held["age"]) <= 0.0 and held_at.distance_squared_to(at) < TICK_SHARE_M * TICK_SHARE_M:
			held["fast"] = bool(held["fast"]) or fast
			return
	if _ticks.size() >= TICKS:
		_ticks.pop_front()
	_ticks.append({"at": at, "fast": fast, "age": 0.0})


func ticks() -> Array:
	return _ticks


# What a hit of this bolt throws up has the pilot's own colour, whatever bits it carries.
static func spark_tone(bolt: Variant) -> Color:
	var c: Color = _look_record(_as_record(bolt)).get("light", Palette.SAND)
	return c


# What the bits in a bolt make of its colour wins; without any, the gun's own light.
static func _light_tone(rec: BoltRecord) -> Color:
	if ShotBits.count(rec.bits) < 1:
		var c: Color = _look_record(rec)["light"]
		return c
	return _tint_record(rec)


static func crowd_alpha(live_count: int) -> float:
	if live_count <= CROWD_START:
		return ALPHA_FULL
	var t := clampf(float(live_count - CROWD_START) / float(MAX_LIVE - CROWD_START), 0.0, 1.0)
	return lerpf(ALPHA_FULL, ALPHA_CROWDED, t)


func live() -> int:
	return _records.size()


func clear() -> void:
	_records.clear()
	_spent.clear()
	_lights.clear()
	_ticks.clear()
	_dark_for = 0.0
	_rivet_muzzle_shot = 0
	if _multimesh != null:
		_multimesh.visible_instance_count = 0
		_lines.visible_instance_count = 0
		_light_view.visible_instance_count = 0
		_tick_view.visible_instance_count = 0


func fire(bolt: Variant) -> void:
	var rec: BoltRecord = _as_record(bolt)
	if _records.size() >= MAX_LIVE:
		_records.pop_front()
		retired += 1
	if rec.dir.length_squared() < 1e-6:
		rec.dir = Vector3.FORWARD
	var up_hint := Vector3.UP if absf(rec.dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	rec.right = rec.dir.cross(up_hint).normalized()
	rec.up = rec.right.cross(rec.dir).normalized()
	rec.draw_offset = _initial_draw_offset(rec)
	rec.has_draw_offset = true
	rec.travelled = 0.0
	rec.has_age = true
	rec.age = 0.0
	rec.leg_t = 0.0
	rec.leg_v0 = rec.speed
	rec.vel_dir = rec.dir
	if rec.flight is CrescentFlight or rec.flight is PinchFlight:
		rec.shown = eval_leg(rec, 0.0)["pos"]
	else:
		rec.shown = rec.origin
	rec.line_from = _line_from_record(rec)
	rec.exclude = rec.exclude.duplicate()
	rec.acts = 0
	rec.draw_slot = -1
	rec.is_spent = false
	if bolt is Dictionary:
		rec.sync_to_dict()
	_records.append(rec)
	fired += 1
	if _from_gun_record(rec):
		_light(rec)
	peak_live = maxi(peak_live, _records.size())


func _initial_draw_offset(rec: BoltRecord) -> Vector3:
	if rec.has_draw_origin:
		var off: Vector3 = rec.draw_origin - rec.origin
		return off if off.is_finite() else Vector3.ZERO
	if rec.has_draw_offset:
		return rec.draw_offset if rec.draw_offset.is_finite() else Vector3.ZERO
	if rec.weapon_id == "rapid_laser" and rec.source == "weapon":
		var side := -1.0 if (_rivet_muzzle_shot % 2) == 0 else 1.0
		_rivet_muzzle_shot += 1
		rec.mouth_side = 0 if side < 0.0 else 1
		return rec.right * (side * RIVET_MUZZLE_SIDE_M)
	return Vector3.ZERO


# A bolt straight from the gun draws its line from the gun's mouth; what splits off or glances starts where it did so.
static func _line_from_record(rec: BoltRecord) -> Vector3:
	var from: Vector3 = rec.origin
	return from + _draw_offset_record(rec) + Vector3.UP * float(_look_record(rec).get("mouth", 0.0)) if _from_gun_record(rec) else from


static func _from_gun_record(rec: BoltRecord) -> bool:
	return rec.has_fired_from and rec.origin == rec.fired_from


static func child(parent: Variant, overrides: Dictionary) -> Dictionary:
	return _as_record(parent).spawn_child(overrides).to_child_dict()


static func passes_left(bolt: Variant) -> int:
	var rec := _as_record(bolt)
	return rec.pierce + (1 if _pierce_bit_ready(rec) else 0)


static func _pierce_bit_ready(rec: BoltRecord) -> bool:
	return _bit_ready_record(rec, "pierce")


static func _bit_ready_record(rec: BoltRecord, bit_name: String) -> bool:
	var b := ShotBits.bit(bit_name)
	return ShotBits.has(rec.bits, b) and not ShotBits.has(rec.spent, b)


static func bit_ready(bolt: Variant, bit_name: String) -> bool:
	return _bit_ready_record(_as_record(bolt), bit_name)


static func split_spent(parent_spent: int) -> int:
	var spent := ShotBits.union(parent_spent, ShotBits.bit("split") | ShotBits.bit("pull"))
	return ShotBits.without(spent, ShotBits.bit("pierce"))


static func split_children(parent: Variant, point: Vector3, struck_id: int, used_dist := -1.0) -> Array:
	var rec := _as_record(parent)
	if not _bit_ready_record(rec, "split"):
		return []
	var used := used_dist if used_dist >= 0.0 else rec.travelled
	var left := clampf(rec.max_dist - used, 0.0, SPLIT_REACH)
	if left <= 0.05:
		return []
	var exclude: Array[int] = rec.exclude.duplicate()
	exclude.append(struck_id)
	var angle := deg_to_rad(rec.split_angle_deg)
	var out: Array = []
	for side: float in [-1.0, 1.0]:
		var kid := rec.spawn_child({
			"origin": point,
			"dir": rec.dir.rotated(rec.up, angle * side).normalized(),
			"max_dist": left,
			"damage": rec.damage * SPLIT_DAMAGE,
			"pierce": 0,
		})
		kid.extra.erase("hoar")
		kid.extra.erase("hoar_spared")
		kid.spent = split_spent(rec.spent)
		kid.exclude = exclude.duplicate()
		if rec.split_knock > 0.0:
			kid.knock = maxf(kid.knock, rec.split_knock)
		out.append(kid.to_child_dict())
	return out


static func _tint_record(rec: BoltRecord) -> Color:
	var held: Array = ShotBits.names(rec.bits) if ShotBits.count(rec.bits) > 0 else []
	if not held.is_empty():
		var bit_color: Color = ShotBits.TABLE[held[0]]["color"]
		return bit_color
	var look_color: Color = _look_record(rec).get("tone", rec.color)
	return look_color


static func tint(bolt: Variant) -> Color:
	return _tint_record(_as_record(bolt))


static func _look_record(rec: BoltRecord) -> Dictionary:
	if rec.source != "weapon":
		return {}
	var look: Dictionary = LOOKS.get(rec.weapon_id, {})
	return look


static func _width_record(rec: BoltRecord) -> float:
	return WIDTH * float(_look_record(rec).get("wide", 1.0)) * rec.width_scale * (MULTI_BIT_WIDTH if ShotBits.count(rec.bits) >= 2 else 1.0)


static func width(bolt: Variant) -> float:
	return _width_record(_as_record(bolt))


static func drawn_width(bolt: Variant) -> float:
	return _width_record(_as_record(bolt))


static func leg_axial(v0: float, accel: float, v_min: float, v_max: float, t: float) -> Dictionary:
	var tt := maxf(t, 0.0)
	var start_v := clampf(v0, maxf(v_min, 0.1), maxf(v_max, v_min))
	if absf(accel) <= 0.0001 or tt <= 0.0:
		return {"s": start_v * tt, "v": start_v}
	var target_v := v_max if accel > 0.0 else v_min
	var t_sat := (target_v - start_v) / accel
	if t_sat <= 0.0:
		return {"s": target_v * tt, "v": target_v}
	if tt <= t_sat:
		return {"s": start_v * tt + 0.5 * accel * tt * tt, "v": start_v + accel * tt}
	var s_sat := start_v * t_sat + 0.5 * accel * t_sat * t_sat
	return {"s": s_sat + target_v * (tt - t_sat), "v": target_v}


static func leg_time(v0: float, accel: float, v_min: float, v_max: float, dist: float) -> float:
	var d := maxf(dist, 0.0)
	var start_v := clampf(v0, maxf(v_min, 0.1), maxf(v_max, v_min))
	if d <= 0.0:
		return 0.0
	if absf(accel) <= 0.0001:
		return d / start_v
	var target_v := v_max if accel > 0.0 else v_min
	var t_sat := (target_v - start_v) / accel
	if t_sat <= 0.0:
		return d / maxf(target_v, 0.1)
	var s_sat := start_v * t_sat + 0.5 * accel * t_sat * t_sat
	if d >= s_sat:
		return t_sat + (d - s_sat) / maxf(target_v, 0.1)
	# Closed-form Citardauq root of 0.5*a*t^2 + v0*t - d = 0 (numerically stable for small a).
	var disc := maxf(start_v * start_v + 2.0 * accel * d, 0.0)
	return (2.0 * d) / maxf(start_v + sqrt(disc), 0.0001)


static func eval_leg(bolt: Variant, t: float) -> Dictionary:
	var rec := _as_record(bolt)
	var f := rec.flight
	var ax := leg_axial(rec.leg_v0, f.accel, f.min_speed, f.max_speed, t)
	var s: float = minf(float(ax["s"]), rec.max_dist)
	var t_eff: float = t
	if float(ax["s"]) > rec.max_dist and rec.max_dist > 0.0:
		t_eff = leg_time(rec.leg_v0, f.accel, f.min_speed, f.max_speed, rec.max_dist)
	return f.eval_at(rec, s, float(ax["v"]), t_eff)


# What of a bolt's looks holds from picture to picture, read anew only when what it is made of has changed.
static func _dress_record(rec: BoltRecord) -> BoltDress:
	var d := rec.dress
	if not d.ready or ShotBits.differ(d.cached_flags, rec.bits) or d.cached_wide != rec.width_scale \
			or d.cached_has_color != rec.has_color or d.cached_color != rec.color or d.cached_source != rec.source:
		var held := ShotBits.count(rec.bits)
		var flair := 0.25
		if held > 0:
			if ShotBits.has(rec.bits, ShotBits.bit("pierce")) or ShotBits.has(rec.bits, ShotBits.bit("heat")):
				flair = 0.90
			elif ShotBits.has(rec.bits, ShotBits.bit("bounce")) or ShotBits.has(rec.bits, ShotBits.bit("split")):
				flair = 0.60
		d.cached_flags = rec.bits
		d.cached_wide = rec.width_scale
		d.cached_has_color = rec.has_color
		d.cached_color = rec.color
		d.cached_source = rec.source
		d.tint = _tint_record(rec) if rec.has_color else Color.WHITE
		d.width = _width_record(rec)
		d.long = float(_look_record(rec).get("long", 1.0))
		d.boost = clampf(float(held) / 2.0, 0.0, 1.0)
		d.flair = flair
		d.ready = true
	return d


static func _line_candidates(index: SpatialHash, from: Vector3, end: Vector3, bolt_radius: float, enemies: Variant) -> Array:
	if index != null:
		return index.query_line(from, end, bolt_radius)
	var list: Array = enemies
	return list


static func _radius_candidates(targets: Variant, origin: Vector3, reach: float) -> Array:
	if targets is SpatialHash:
		var index: SpatialHash = targets
		return index.query_radius(origin, reach, 0.0)
	var list: Array = targets
	return list


func step(delta: float, space: PhysicsDirectSpaceState3D, enemies: Variant, shells: Array = []) -> void:
	if _records.is_empty():
		return
	var survivors: Array[BoltRecord] = []
	var spawned: Array = []
	var index: SpatialHash = enemies if enemies is SpatialHash else null
	for rec: BoltRecord in _records:
		if rec.boomerang != null and rec.boomerang.phase == BoomerangState.Phase.PAUSING:
			rec.age += delta
			rec.boomerang.pause_left = maxf(0.0, rec.boomerang.pause_left - delta)
			if rec.boomerang.pause_left <= 0.0:
				_flip_boomerang(rec)
			if not rec._dict.is_empty():
				rec.sync_to_dict()
			survivors.append(rec)
			continue
		var from: Vector3 = rec.shown
		var before: float = rec.travelled
		rec.age += delta
		var is_bal: bool = rec.flight.is_ballistic()
		var to: Vector3
		if is_bal:
			rec.leg_t += delta
			var ev := eval_leg(rec, rec.leg_t)
			rec.travelled = float(ev["s"])
			rec.speed = float(ev["v"])
			rec.vel_dir = ev["tangent"]
			to = ev["pos"]
		else:
			to = (rec.flight as LinearFlight).step_position(rec, delta)
		var end := to
		var blocked := false
		var normal := Vector3.ZERO
		var wall_collider: Object = null
		if from.distance_squared_to(to) > 0.000001:
			_wall_ray.from = from
			_wall_ray.to = to
			var wall := space.intersect_ray(_wall_ray)
			if not wall.is_empty():
				end = wall["position"]
				normal = wall.get("normal", Vector3.ZERO)
				wall_collider = wall.get("collider", null)
				blocked = true
		var bolt_radius: float = rec.radius
		var candidates: Array = _line_candidates(index, from, end, bolt_radius, enemies)
		var left := from.distance_to(end) if blocked else rec.max_dist - before
		var target := _first_enemy(from, end, bolt_radius, candidates, rec.exclude, left)
		var shell := _first_shell(from, end, bolt_radius, shells)
		if not shell.is_empty() and (target.is_empty() or float(shell["along"]) < float(target["along"])):
			if on_shell.is_valid():
				var shell_dict := rec.as_dict()
				var swallowed: bool = bool(on_shell.call(shell_dict, shell["shell"]))
				rec.sync_from_dict()
				if swallowed:
					continue
		var stopped := false
		var flown := end
		while not target.is_empty():
			var hit_enemy: Node3D = target["enemy"]
			var hit_point: Vector3 = target["point"]
			var hit_part: String = String(target["part"])
			var hit_id: int = hit_enemy.get_instance_id()
			var acts := 0
			var hit_used := before + from.distance_to(hit_point)
			if hit_part != "" and rec.pierce_on_weakpoint > 0 and not rec.wp_pierce_used:
				rec.pierce += rec.pierce_on_weakpoint
				rec.wp_pierce_used = true
			if rec.pierce < 1 and _pierce_bit_ready(rec):
				acts = ShotBits.union(acts, ShotBits.bit("pierce"))
			if _bit_ready_record(rec, "split") and rec.max_dist - hit_used > 0.05:
				acts = ShotBits.union(acts, ShotBits.bit("split"))
			rec.acts = acts
			rec.has_face = false
			if on_hit.is_valid():
				var hit_dict := rec.as_dict()
				on_hit.call(hit_dict, hit_enemy, hit_point, hit_part)
				rec.sync_from_dict()
			rec.acts = 0
			if ShotBits.has(acts, ShotBits.bit("split")):
				spawned.append_array(split_children(rec, hit_point, hit_id, hit_used))
				rec.spent = ShotBits.union(rec.spent, ShotBits.bit("split"))
			if rec.pierce > 0:
				rec.pierce -= 1
				if is_bal:
					rec.damage *= rec.pierce_damage_keep
					if rec.pierce_speed_keep < 0.999:
						var left_p := maxf(rec.max_dist - hit_used, 0.1)
						var v_dir: Vector3 = rec.vel_dir
						rec.origin = hit_point
						rec.dir = v_dir.normalized() if v_dir.length_squared() > 1e-6 else rec.dir
						rec.leg_v0 = maxf(rec.flight.min_speed, rec.speed * rec.pierce_speed_keep)
						rec.speed = rec.leg_v0
						rec.leg_t = 0.0
						rec.max_dist = left_p
						rec.travelled = 0.0
						rec.shown = hit_point
			elif _pierce_bit_ready(rec):
				rec.spent = ShotBits.union(rec.spent, ShotBits.bit("pierce"))
			else:
				stopped = true
				flown = hit_point
				# Who was told of the hit has looked for the plate already.
				_spend_record(rec, rec.face if rec.has_face else _plates(hit_enemy, flown, rec.dir), before + from.distance_to(flown))
				break
			rec.exclude.append(hit_id)
			if index != null:
				candidates = index.query_line(from, end, bolt_radius)
			target = _first_enemy(from, end, bolt_radius, candidates, rec.exclude, left)
		if on_flight.is_valid():
			var flight_dict := rec.as_dict()
			on_flight.call(flight_dict, from, flown)
			rec.sync_from_dict()
		if stopped:
			if on_bolt_end.is_valid():
				on_bolt_end.call(rec.as_dict(), flown, "hit")
			continue
		if blocked:
			if on_world_hit.is_valid():
				var world_dict := rec.as_dict()
				on_world_hit.call(world_dict, wall_collider, end, normal)
				rec.sync_from_dict()
			if _glance_record(rec, end, normal, before + from.distance_to(end), enemies):
				if not rec._dict.is_empty():
					rec.sync_to_dict()
				survivors.append(rec)
				continue
			_spend_record(rec, end, before + from.distance_to(end))
			if on_stop.is_valid():
				on_stop.call(end, rec.color)
			if on_bolt_end.is_valid():
				on_bolt_end.call(rec.as_dict(), end, "wall")
			continue
		if rec.travelled >= rec.max_dist:
			if rec.boomerang != null and rec.boomerang.phase == BoomerangState.Phase.OUTBOUND:
				rec.shown = to
				rec.boomerang.phase = BoomerangState.Phase.PAUSING
				rec.boomerang.pause_left = maxf(0.01, rec.boomerang.pause_s)
				if not rec._dict.is_empty():
					rec.sync_to_dict()
				survivors.append(rec)
			elif on_bolt_end.is_valid():
				on_bolt_end.call(rec.as_dict(), to, "range")
			continue
		rec.shown = to
		if not rec._dict.is_empty():
			rec.sync_to_dict()
		survivors.append(rec)
	_records = survivors
	for kid: Variant in spawned:
		fire(kid)


# The outside of a machine where a shot met it: the hit test answers with a point in its middle.
static func _plates(enemy: Node3D, point: Vector3, dir: Vector3) -> Vector3:
	return enemy.armour_at(point, dir) if enemy.has_method("armour_at") else point


func _spend_record(rec: BoltRecord, at: Vector3, flown: float) -> void:
	rec.shown = at
	rec.travelled = flown
	rec.spent_left = SPENT_S
	rec.draw_slot = -1
	rec.trail = float(_look_record(rec).get("trail", 0.0)) * rec.width_scale
	if rec.trail > 0.0:
		rec.trail_tone = _light_tone(rec)
	rec.line_stay = float(_look_record(rec).get("stay", SPENT_S)) if _from_gun_record(rec) else SPENT_S
	rec.line_left = rec.line_stay
	rec.is_spent = true
	if not rec._dict.is_empty():
		rec.sync_to_dict()
	_spent.append(rec)


func _glance(bolt: Variant, at: Vector3, normal: Vector3, used: float, targets: Variant = []) -> bool:
	if bolt is BoltRecord:
		var existing: BoltRecord = bolt
		return _glance_record(existing, at, normal, used, targets)
	var d: Dictionary = bolt
	var rec := BoltRecord.from_dict(d)
	var ok := _glance_record(rec, at, normal, used, targets)
	if ok:
		rec.sync_to_dict()
	return ok


func _glance_record(rec: BoltRecord, at: Vector3, normal: Vector3, used: float, targets: Variant = []) -> bool:
	var left := rec.max_dist - used
	if normal.length_squared() < 0.0001 or left <= 0.0:
		return false
	var n := normal.normalized()
	var incoming: Vector3 = rec.vel_dir.normalized() if rec.vel_dir.length_squared() > 1e-6 else rec.dir.normalized()
	var bounce_ready := _bit_ready_record(rec, "bounce")
	var extra := clampi(rec.extra_bounces, 0, MAX_EXTRA_BOUNCES)
	var skip_left := rec.skip_bounces
	var use_skip := false
	if not bounce_ready and extra <= 0:
		if skip_left <= 0:
			return false
		var graze_deg := rad_to_deg(asin(clampf(absf(incoming.dot(n)), 0.0, 1.0)))
		if graze_deg > rec.skip_max_grazing_deg + 0.001:
			return false
		use_skip = true
	var dir: Vector3 = incoming.bounce(n).normalized()
	if bounce_ready:
		rec.spent = ShotBits.union(rec.spent, ShotBits.bit("bounce"))
	elif extra > 0:
		rec.extra_bounces = extra - 1
		rec.has_extra_bounces = true
	else:
		rec.skip_bounces = skip_left - 1
	var lift_origin := at + n * BOUNCE_LIFT
	var do_home := rec.ricochet_home or (use_skip and rec.skip_home_turn > 0.0)
	if do_home:
		var home_reach := rec.skip_home_reach_m if use_skip else rec.ricochet_home_reach
		var home_turn := rec.skip_home_turn if use_skip else rec.ricochet_home_turn
		var ricochet_pool: Array = _radius_candidates(targets, lift_origin, home_reach)
		if not ricochet_pool.is_empty():
			var curved := _ricochet_curve(dir, lift_origin, ricochet_pool, rec.exclude, home_reach, home_turn)
			if not curved.is_equal_approx(dir):
				dir = curved
				rec.ricochet_curved = true
	rec.bounces += 1
	rec.origin = lift_origin
	rec.line_from = lift_origin
	rec.dir = dir
	rec.vel_dir = dir
	rec.max_dist = left
	rec.travelled = 0.0
	rec.leg_t = 0.0
	rec.shown = rec.origin
	rec.has_draw_origin = false
	rec.draw_offset = Vector3.ZERO
	rec.has_draw_offset = true
	var up_hint := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	rec.right = dir.cross(up_hint).normalized()
	rec.up = rec.right.cross(dir).normalized()
	if use_skip:
		rec.skipped = true
		var next_spd := clampf(rec.speed * rec.skip_speed_mult, rec.flight.min_speed, rec.flight.max_speed)
		rec.speed = next_spd
		rec.leg_v0 = next_spd
		rec.damage *= rec.skip_damage_mult
		if rec.skip_chain_bonus > 0:
			rec.chain_jumps += rec.skip_chain_bonus
		if rec.flight is PinchFlight:
			rec.flight = (rec.flight as PinchFlight).to_ballistic()
	else:
		rec.leg_v0 = rec.speed
	if rec.railgun != null and rec.railgun.active:
		var max_boosts := clampi(rec.railgun.max_stacks, 1, RAILGUN_MAX_BOOSTS)
		if rec.railgun.boosts < max_boosts:
			rec.railgun.boosts += 1
			rec.speed *= rec.railgun.speed_mult
			rec.leg_v0 = rec.speed
			rec.damage *= rec.railgun.damage_mult
			rec.color = Palette.LEDGER
			rec.has_color = true
			rec.railgun.boosted_last = true
		else:
			rec.railgun.boosted_last = false
	if on_bounce.is_valid():
		var bounce_dict := rec.as_dict()
		on_bounce.call(bounce_dict, at)
		rec.sync_from_dict()
	return true


func _flip_boomerang(bolt: Variant) -> void:
	if bolt is BoltRecord:
		var existing: BoltRecord = bolt
		_flip_boomerang_record(existing)
		return
	var d: Dictionary = bolt
	var rec := BoltRecord.from_dict(d)
	_flip_boomerang_record(rec)
	rec.sync_to_dict()


func _flip_boomerang_record(rec: BoltRecord) -> void:
	if rec.boomerang == null:
		rec.boomerang = BoomerangState.new()
	var back_dir: Vector3 = -rec.dir
	if back_dir.length_squared() < 1e-6:
		back_dir = Vector3.BACK
	else:
		back_dir = back_dir.normalized()
	var dmg_mult := clampf(rec.boomerang.damage_mult, 1.0, BOOMERANG_MAX_DAMAGE_MULT)
	var wid_mult := clampf(rec.boomerang.width_mult, 1.0, BOOMERANG_MAX_WIDTH_MULT)
	rec.boomerang.phase = BoomerangState.Phase.RETURNING
	rec.boomerang.pause_left = 0.0
	rec.dir = back_dir
	rec.vel_dir = back_dir
	rec.origin = rec.shown
	rec.travelled = 0.0
	rec.leg_t = 0.0
	rec.leg_v0 = rec.speed
	rec.exclude = []
	rec.damage *= dmg_mult
	rec.width_scale *= wid_mult
	rec.radius *= wid_mult
	rec.source = "item_proc"
	rec.has_source = true
	rec.bits = 0
	rec.spent = 0
	rec.chain_jumps = 0
	rec.extra_bounces = 0
	rec.has_extra_bounces = true
	rec.skip_bounces = 0
	if rec.railgun != null:
		rec.railgun.active = false
		rec.railgun.boosts = 0
		rec.railgun.boosted_last = false
	rec.ricochet_home = false
	rec.extra["sixth_hot"] = false
	rec.pierce = maxi(rec.pierce, BOOMERANG_RETURN_PIERCE)
	var lf := LinearFlight.new()
	lf.min_speed = rec.flight.min_speed
	lf.max_speed = rec.flight.max_speed
	rec.flight = lf
	rec.has_draw_origin = false
	rec.draw_offset = Vector3.ZERO
	rec.has_draw_offset = true
	var up_hint := Vector3.UP if absf(back_dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	rec.right = back_dir.cross(up_hint).normalized()
	rec.up = rec.right.cross(back_dir).normalized()


static func _ricochet_curve(reflected: Vector3, origin: Vector3, candidates: Array, exclude: Array,
		reach: float, turn: float) -> Vector3:
	var best_dir := Vector3.ZERO
	var limit_d2 := reach * reach
	var best_d2 := limit_d2
	var best: Node3D = null
	for enemy in candidates:
		if not is_instance_valid(enemy) or enemy.is_dead() or (not exclude.is_empty() and enemy.get_instance_id() in exclude):
			continue
		var centre: Vector3 = enemy.global_position
		var to: Vector3 = centre - origin
		var d2 := to.length_squared()
		if not is_finite(d2) or d2 <= 0.0001 or d2 >= limit_d2:
			continue
		if d2 < best_d2 or (d2 == best_d2 and SpatialHash.target_before(enemy, best)):
			best_d2 = d2
			best = enemy
			best_dir = to.normalized()
	if best_dir == Vector3.ZERO:
		return reflected
	var mixed := reflected.lerp(best_dir, clampf(turn, 0.0, 1.0))
	return mixed.normalized() if mixed.length_squared() > 0.0001 else best_dir


static func _is_better_hit(best: Dictionary, along: float, perp_d2: float, part: String, enemy: Node3D) -> bool:
	if best.is_empty():
		return true
	var best_along: float = best["along"]
	var best_perp_d2: float = best["perp_d2"]
	var best_part: String = best["part"]
	if along != best_along:
		return along < best_along
	if perp_d2 != best_perp_d2:
		return perp_d2 < best_perp_d2
	if part != best_part:
		if best_part == "":
			return true
		if part == "":
			return false
		return part < best_part
	return SpatialHash.target_before(enemy, best["enemy"])


# `left` is how far the bolt can still fly from `from`.
func _first_enemy(from: Vector3, to: Vector3, bolt_radius: float, candidates: Array, exclude: Array = [], left := INF) -> Dictionary:
	var best := {}
	var mid := (from + to) * 0.5
	var half_span := from.distance_to(to) * 0.5
	var pad := half_span + maxf(bolt_radius, PART_EDGE) + BOUND_SLACK
	for enemy in candidates:
		if not is_instance_valid(enemy):
			continue
		var body: Node3D = enemy
		var machine := body as EnemyBase
		# Most machines stand nowhere near the bolt, so they are let go before anything else is asked of them.
		# A weak point may hang far from its machine, so one that shows any is always looked at in full.
		if machine != null:
			var span := pad + maxf(machine.body_reach, maxf(machine.radius, machine.half_height))
			if machine.global_position.distance_squared_to(mid) > span * span and machine.weak_points().is_empty():
				continue
		if enemy.is_dead() or (not exclude.is_empty() and enemy.get_instance_id() in exclude):
			continue
		var centre := body.global_position
		var mid_d2 := centre.distance_squared_to(mid)
		var weak_list: Array = machine.weak_points() if machine != null else enemy.weak_points()
		for weak in weak_list:
			var at: Vector3 = weak["at"]
			var w_reach: float = float(weak["radius"]) + bolt_radius
			var w_bound := half_span + w_reach + BOUND_SLACK
			if at.distance_squared_to(mid) > w_bound * w_bound:
				continue
			var near := Geometry3D.get_closest_point_to_segment(at, from, to)
			var perp_d2 := near.distance_squared_to(at)
			if perp_d2 <= w_reach * w_reach:
				var weak_along := from.distance_to(near) - 0.01
				if not is_finite(weak_along) or not is_finite(perp_d2):
					continue
				var part_id: String = String(weak["id"])
				if _is_better_hit(best, weak_along, perp_d2, part_id, enemy):
					best = {"enemy": enemy, "point": near, "part": part_id, "along": weak_along, "perp_d2": perp_d2}
		if machine != null and machine.body_reach > 0.0:
			var far := machine.body_reach + PART_EDGE
			var bound := half_span + far
			if mid_d2 <= bound * bound:
				var edge := Footprint.line_hit(enemy, from, to, minf(bolt_radius, PART_EDGE))
				if edge.is_finite():
					var edge_along := from.distance_to(edge)
					if _is_better_hit(best, edge_along, 0.0, "", enemy) \
							and (weak_list.is_empty() or not _weak_ahead(enemy, weak_list, from, (to - from).normalized(), minf(left, edge_along + far * 2.0), bolt_radius)):
						best = {"enemy": enemy, "point": edge, "part": "", "along": edge_along, "perp_d2": 0.0}
		var rad: float = machine.radius if machine != null else float(enemy.radius)
		var inner := maxf(0.0, (machine.half_height if machine != null else float(enemy.half_height)) - rad)
		var reach := rad + bolt_radius
		var cap_reach := half_span + reach + inner + BOUND_SLACK
		if mid_d2 > cap_reach * cap_reach:
			continue
		var points := Geometry3D.get_closest_points_between_segments(from, to,
			centre - Vector3.UP * inner, centre + Vector3.UP * inner)
		var body_perp_d2: float = points[0].distance_squared_to(points[1])
		if body_perp_d2 > reach * reach:
			continue
		var along := from.distance_to(points[0])
		if not is_finite(along) or not is_finite(body_perp_d2):
			continue
		if _is_better_hit(best, along, body_perp_d2, "", enemy):
			best = {"enemy": enemy, "point": points[0], "part": "", "along": along, "perp_d2": body_perp_d2}
	return best


# A low part never takes the shot from a weak point the bolt would still reach past it before the round body stops it.
func _weak_ahead(enemy: Node3D, weak_list: Array, from: Vector3, dir: Vector3, reach: float, bolt_radius: float) -> bool:
	var to := from + dir * reach
	var inner := maxf(0.0, float(enemy.half_height) - float(enemy.radius))
	var centre: Vector3 = enemy.global_position
	var body := Geometry3D.get_closest_points_between_segments(from, to, centre - Vector3.UP * inner, centre + Vector3.UP * inner)
	var stop := from.distance_to(body[0]) if body[0].distance_to(body[1]) <= float(enemy.radius) + bolt_radius else INF
	for weak in weak_list:
		var near := Geometry3D.get_closest_point_to_segment(weak["at"], from, to)
		if near.distance_to(weak["at"]) <= float(weak["radius"]) + bolt_radius and from.distance_to(near) - 0.01 <= stop:
			return true
	return false


func _first_shell(from: Vector3, to: Vector3, bolt_radius: float, shells: Array) -> Dictionary:
	var best := {}
	var best_along := INF
	for shell in shells:
		if not is_instance_valid(shell) or shell.returned:
			continue
		var at: Vector3 = shell.global_position
		var near := Geometry3D.get_closest_point_to_segment(at, from, to)
		if near.distance_to(at) <= shell.HIT_RADIUS + bolt_radius:
			var along := from.distance_to(near)
			if along < best_along:
				best_along = along
				best = {"shell": shell, "along": along}
	return best


static func custom_data(bolt: Variant, dress: BoltDress = null) -> Color:
	var rec := _as_record(bolt)
	if dress == null:
		dress = _dress_record(rec)
	var flow := fmod(rec.age * maxf(rec.speed / 42.0, 0.5) + rec.flight.phase, 64.0)
	var flash_scale := 0.45 if reduce_flashes else 1.0
	return Color(flow, dress.boost, dress.flair, flash_scale)


func _process(delta: float) -> void:
	show_for(delta)


# Draws what stands now, then lets `delta` of its time go.
func show_for(delta: float) -> void:
	_draw_bolts()
	# Counted down after drawing, so what has just landed gets its whole time.
	for i in range(_spent.size() - 1, -1, -1):
		var rec: BoltRecord = _spent[i]
		rec.spent_left -= delta
		rec.line_left -= delta
		if maxf(rec.spent_left, rec.line_left if rec.trail > 0.0 else 0.0) <= 0.001:
			_spent.remove_at(i)
	for i in range(_lights.size() - 1, -1, -1):
		_lights[i]["left"] -= delta
		if float(_lights[i]["left"]) <= 0.001:
			_lights.remove_at(i)
	for i in range(_ticks.size() - 1, -1, -1):
		_ticks[i]["age"] += delta
		if float(_ticks[i]["age"]) >= TICK_S:
			_ticks.remove_at(i)
	_dark_for -= delta


static func tick_tall(held: Dictionary) -> float:
	return TICK_TALL * (TICK_FAST if held["fast"] else 1.0)


func _draw_ticks() -> void:
	if _tick_view.visible_instance_count != _ticks.size():
		_tick_view.visible_instance_count = _ticks.size()
	for i in _ticks.size():
		var held: Dictionary = _ticks[i]
		_tick_view.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * tick_tall(held)), held["at"]))
		_tick_view.set_instance_color(i, Color(Palette.ARC.srgb_to_linear(), 0.6 if reduce_flashes else 1.0))
		_tick_view.set_instance_custom_data(i, Color(float(held["age"]) / TICK_S, 1.0 if held["fast"] else 0.0, 0.0, 0.0))


func _draw_lines() -> void:
	var drawn := 0
	var shows := LINE_ALPHA * (0.5 if reduce_flashes else 1.0)
	if not _spent.is_empty():
		for line: Dictionary in lines():
			var way: Vector3 = line["to"] - line["from"]
			var tone: Color = line["tone"]
			_lines.set_instance_transform(drawn, Transform3D(Basis(Vector3.RIGHT * line["wide"], Vector3.UP, way), line["from"] + way * 0.5))
			_lines.set_instance_color(drawn, Color(tone.srgb_to_linear(), shows))
			_lines.set_instance_custom_data(drawn, Color(line["left"], maxf(2.0, LINE_PIXELS * line["wide"]), 1.0 if line["off_glass"] else 0.0, 0.0))
			drawn += 1
	if _lines.visible_instance_count != drawn:
		_lines.visible_instance_count = drawn


func _draw_lights() -> void:
	if _light_view.visible_instance_count != _lights.size():
		_light_view.visible_instance_count = _lights.size()
	for i in _lights.size():
		var light: Dictionary = _lights[i]
		var tone: Color = light["tone"]
		_light_view.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(MOUTH_SIZE.x, MOUTH_SIZE.y, 1.0)), light["at"]))
		_light_view.set_instance_color(i, Color(tone.srgb_to_linear(), 0.5 if reduce_flashes else 1.0))


func _draw_bolts() -> void:
	_draw_lines()
	_draw_lights()
	_draw_ticks()
	var live_count := _records.size()
	# A line may outlast its bolt; bolts go in the order they landed, so those whose time is up stand first.
	var over := 0
	while over < _spent.size() and _spent[over].spent_left <= 0.001:
		over += 1
	var count := mini(live_count + _spent.size() - over, MAX_LIVE)
	_multimesh.visible_instance_count = count
	if count == 0:
		return
	var alpha := crowd_alpha(live_count)
	var tail := Density.SHED_STREAK_SCALE if Density.live().sheds("bolt_tails") else 1.0
	for i in count:
		var bolt: BoltRecord = _records[i] if i < live_count else _spent[over + i - live_count]
		var dress := _dress_record(bolt)
		_multimesh.set_instance_transform(i, drawn_transform(bolt, tail * bolt.spent_left / SPENT_S, dress))
		_multimesh.set_instance_color(i, drawn_color(bolt, alpha, dress))
		_multimesh.set_instance_custom_data(i, custom_data(bolt, dress))
		if bolt.draw_slot != i:
			_multimesh.reset_instance_physics_interpolation(i)
			bolt.draw_slot = i


static func _draw_offset_record(rec: BoltRecord) -> Vector3:
	if rec.has_draw_offset:
		return rec.draw_offset if rec.draw_offset.is_finite() else Vector3.ZERO
	if rec.has_draw_origin:
		var off: Vector3 = rec.draw_origin - rec.origin
		return off if off.is_finite() else Vector3.ZERO
	return Vector3.ZERO


static func _merge_weight(travelled: float) -> float:
	var t := clampf(travelled / DRAW_MERGE_M, 0.0, 1.0)
	return 1.0 - t * t * (3.0 - 2.0 * t)


static func drawn_position(bolt: Variant) -> Vector3:
	var rec := _as_record(bolt)
	var head: Vector3 = rec.shown
	var offset := _draw_offset_record(rec)
	if offset.length_squared() <= 1e-12:
		return head
	if rec.travelled >= DRAW_MERGE_M:
		return head
	return head + offset * _merge_weight(rec.travelled)


static func drawn_color(bolt: Variant, alpha: float, dress: BoltDress = null) -> Color:
	if dress == null:
		dress = _dress_record(_as_record(bolt))
	return Color(dress.tint, alpha)


static func drawn_transform(bolt: Variant, tail := 1.0, dress: BoltDress = null) -> Transform3D:
	var rec := _as_record(bolt)
	var dir: Vector3 = rec.vel_dir
	if dir.length_squared() < 1e-6:
		dir = Vector3.FORWARD
	else:
		dir = dir.normalized()
	var travelled := rec.travelled
	if dress == null:
		dress = _dress_record(rec)
	var streak := minf(clampf(rec.speed * STREAK_SECONDS, MIN_STREAK, MAX_STREAK) * dress.long, maxf(0.2, travelled)) * tail
	# Past the merge it flies on its own line.
	var offset := _draw_offset_record(rec) if travelled < DRAW_MERGE_M else Vector3.ZERO
	var vis_dir := dir
	var head: Vector3 = rec.shown
	if offset.length_squared() > 1e-12:
		var t := clampf(travelled / DRAW_MERGE_M, 0.0, 1.0)
		head = head + offset * _merge_weight(travelled)
		var dw_dd := -6.0 * t * (1.0 - t) / DRAW_MERGE_M
		var tilt_scale := clampf(travelled / maxf(streak, 0.001), 0.0, 1.0)
		var tangent := dir + offset * (dw_dd * tilt_scale)
		if tangent.length_squared() > 1e-6 and tangent.dot(dir) > 0.1:
			vis_dir = tangent.normalized()
	var up_hint := Vector3.UP if absf(vis_dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	var side: float = dress.width
	var basis := Basis.looking_at(vis_dir, up_hint) * Basis.from_scale(Vector3(side, side, streak))
	return Transform3D(basis, head - vis_dir * streak * 0.5)
