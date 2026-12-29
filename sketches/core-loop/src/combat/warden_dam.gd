extends RefCounted

const Count := preload("res://src/combat/dam_count.gd")
const Miss := preload("res://src/combat/dam_miss.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Drift := preload("res://src/combat/dam_drift.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const CORE_RADIUS := 4.6
const TIMBER_TIME := 1.2
const TIMBER_SCRAP := 12
# How many timbers have paid, in the list of what the park has given.
const TIMBER_PAID := "warden_timber"
# Blows in quick succession get one answer.
const SHRUG := 0.9
const NO_GATE := 9
# The gates stand this far behind its home, and their mark this high on them.
const GATE_BEHIND := 19.0
const GATE_MARK := 5.0
# The yard before the gates, and how low a ball has to be to have rolled into it.
const YARD_WIDE := 48.0
const YARD_LOW := 4.0
# So far from its home its fight is what the player looks at.
const QUIET_M := 110.0
# A ball that leaves has to be this much farther before it no longer does, so that nothing flickers at the border.
const QUIET_KEPT_M := 10.0
# Racks of wares this near its home are down while it fights: the one at the run-up and the one at the bend. The park's
# row can say another distance ("shuts_racks_m").
const SHUTS_RACKS_M := 210.0
# The last blow throws its helpers this far off and keeps them down until the river has come.
const CLEARS := 70.0
const CLEAR_FORCE := 46.0
const CLEAR_SECONDS := 4.0
# A ball in the air or a hook that misses the drum by no more than this was meant for it.
const NEAR_MISS := 4.0
const HOOK_MISS := 2.0
# From farther away nobody throws a hook at it in earnest. The rope is shorter: such a throw falls short and still counts.
const HOOK_FAR := 60.0
# From further off, up to here, it is only seen to fall short.
const HOOK_SEEN := 90.0
const HOOK_SPEED := 112.0
# Lower than this over the ground the ball rolls or lands past the drum.
const LEAP := 3.0
# So fast and so straight a leap heads for the drum.
const LEAP_SPEED := 6.0
const LEAP_AIM := 0.5
# A fast ball that comes this close to the drum without touching it sets it ringing, once per pass. A pass is over
# this far off.
const BRUSH := 2.5
const BRUSH_SPEED := 10.0
# A part falls to a ball that brings this much speed of its own. A jump into the eye always counts.
const HITS_AT := 12.0
# Before one that comes slower the drum backs off and hangs this far ahead of it at the height of the ball, its eye open.
# Once the ball finds the speed the drum stays where it is until they meet. It backs off by this much at most, up to the
# gates, and this fast. Where that leaves no room it is lifted over a slow ball, and comes down before a fast one only
# while it is this far ahead of it.
const HOLDS_M := 12.0
const BACKS_M := 24.0
const BACKS_MPS := 40.0
const YIELDS := 6.5
const YIELDS_M := 7.5
const YIELDS_S := 0.25
const CLEAR_M := 6.5
# The eye sees a slow ball coming and shuts its slats before it: a blow is a matter of being there first. It does so this
# many seconds ahead of the touch and keeps them shut as long as the ball comes on slowly. In the moment the ball is fast
# they are open, so the player sees their own speed do it. Before one that turns off it looks out again so long after.
const BLINKS_AHEAD_S := 0.4
const BLINK_S := 0.33
# From anywhere in the yard the slats follow the ball's own speed: so far shut for one that lies still and for one that is
# just too slow. The first push moves them most, so whoever waits sees whom they answer. With the speed for a blow they
# spring open, and stay so until it has lost this much of it again.
const LID_AT_REST := 0.9
const LID_TOO_SLOW := 0.4
const LID_KEEPS := 1.0
# A jump opens them only from so near that it can still reach the eye.
const LEAP_M := 16.0
# The eye turns to the ball, this fast at most, and follows it round the yard. A ball meets it when it touches the drum
# at least this share of the way round to it, so a ball from above does not.
const FACE := 0.25
const TURNS := 4.2
# One winch holds the gate and the drum: the gate goes up and the drum comes down into its stream, to where a ball that
# rolls meets its open eye. It is down this soon after the water starts, and up again this long after the gate has shut.
const DROPS_S := 0.45
const HOISTS_S := 1.1
# Shut it hangs out of the way of whoever rolls, and only a leap or a hook gets near it.
const HANGS := 10.0
# In a single lane it stands in the middle, so that whoever aims at it stays on the water, and meets the ball only over
# the last metres.
const MEETS_M := 16.0
# A ball whose way leads past it this close has it lean over. One that only rolls by does not.
const LEANS := 4.0
const PASS_ENDS := 6.0
# With every miss it leans this much further. Two gates are 22 m apart, so it stays in its own lane.
const LEANS_MORE := 1.0
# A ball that comes at the gates and this near to the drum tried for it, and still did when the drum went up no longer ago
# than this. One that goes by beside it no farther than this sees it swing to its side.
const TRIES_M := 14.0
const TRIES_MPS := 6.0
const LATE_S := 2.0
const BESIDE_M := 12.0
# So many shots at the drum with no longer pause than this between them, and it answers as it does to a blow.
const SHOTS := 8
const SHOTS_APART_S := 1.5
const BODY_BLOWS := ["ram", "stomp", "slam"]
# It would throw the ball out of the yard, onto the ledge above.
const YARD_VENT := "apron_overlook_geyser"

# The winch yields to the rider. Use the combat door for the hit, but
# don't leave a solid kinematic body across the takeoff or the runout.
class GatePosture extends "res://src/combat/boss_posture.gd":
	var mounted_warden: WeakRef
	var contact := false
	# A blow landed that the machine does not feel. Shots are no blows.
	var bounced := false

	func judge(hit: Dictionary) -> Dictionary:
		var result := super.judge(hit)
		result["gain"] = 0.0
		if contact and hit.kind == "ram":
			result["part"] = hit.point
			result["full"] = true
			result["glance"] = false
			result["shatter"] = true
			result["dealt"] = float(hit.hp) / chunks
		else:
			# No number, no light and no kick for what costs it nothing.
			result["absorbed"] = true
			result["futile"] = true
		return result

	func apply(result: Dictionary, frame: int) -> void:
		if contact and result.get("shatter", false) and chunks > 0:
			chunks -= 1
			shatter_frame = frame
			contact = false
		else:
			bounced = bounced or result.get("contact", false)


var count := Count.new(true)
var vent := Vent.new()
var misses := Miss.new()
var drift := Drift.new()
var riding := false
var timber := false
var _broken_timbers := 0
# The ball is between the water and the gates, and has not come back to the yard since.
var _beyond := false
# It rolls at the gate, or is on its water.
var _coming := false
# A lamp has counted in this fight.
var _tolled := false
var _quiet := false
var _running := false
var _struck := false
var _entry_speed := 0.0
var _recoil := 0.0
# How far the drum has come down, 0 to 1.
var _down := 0.0
var _reach := 0.0
# Which way the eye looks, as a turn away from the yard.
var looks := 0.0
var _shrugged := SHRUG
var _touching := false
# The ball has jumped and not come down since.
var _jumped := false
var _swift := false
var _lid := LID_AT_REST
# How far the drum is lifted over a slow ball, 0 to 1, how many metres it has backed off and to which side of its place.
var _lifts := 0.0
var _backed := 0.0
var _backs := 1.0
var _blink := 0.0
# The opening the ball has tried for, and whether that has been counted as a miss.
var _tried := -1
var _counted := -1
var _shots := 0
var _shot_at := -INF
var _yielding := false
var _leaping := false
# From the drum to the ball a step ago, how near this pass has come, and whether the drum has had its answer in it.
var _from_drum := Vector3.INF
var _nearest := INF
var _answered := false
# Seconds until a hook on its way to the drum is there or at the end of its rope.
var _hook_flies := INF
var _returning := false
var _clock := 0.0
var _view
var _trace := OS.has_environment("DAM_TRACE")
var _after: Array[Dictionary] = []
var _source := ""


func install(w) -> void:
	w.replace_posture(GatePosture.new())
	w.posture_model().chunks = w.chunk_count()
	w.set_meta("head", "dam")
	w.set_meta("guardless", true)
	# At the outside doors the beacon circle starts halfway up the ride.
	# Wake at the run-up so the first visible sheet already supports a roll.
	w.set_meta("engage_radius", 82.0)
	# Its name and the line on it need their time before that: it is announced from this far off to a ball that
	# hardly rolls, to a faster one from as far as these seconds before the fight take it, up to the limit.
	w.set_meta("sight_radius", 96.0)
	w.set_meta("sight_seconds", 4.5)
	w.set_meta("sight_limit", 200.0)
	# The beacon stands between the yard and the gates, right in front of its face.
	w.set_meta("hides_beacon", true)
	w.set_meta("shuts_racks_m", float(w.spec.get("shuts_racks_m", SHUTS_RACKS_M)))
	# An open crew job in the yard does not keep it asleep before a ball that looks at it.
	w.set_meta("starts_on_sight", true)
	# Its line waits for the ball to be past the yard before its own floor.
	w.set_meta("intro_within_m", 96.0)
	w.hide_placeholder_body()
	for child in w.get_children():
		if child is CollisionShape3D:
			child.disabled = true
	w.set_meta("warden_hint", "")


func bind_winch(view) -> void:
	_view = view


func figure() -> Array:
	return _view.figure() if is_instance_valid(_view) else []


# The fight begins with a ball on the ground of the yard, before the place where the water comes down, and the drum
# before its camera. One that comes along the foot of the dam sees neither the gates nor their stream from there.
func in_sight_of(w, ball: Vector3) -> bool:
	if _beyond or ball.z > foot(w).z or absf(ball.x - w.home.x) > YARD_WIDE or ball.y - w.terrain.height(ball.x, ball.z) > YARD_LOW:
		return false
	return in_picture(w)


# A shot from between the gates and the water does not begin it either. The ball's own body does, from anywhere.
func wakes_to(w: Variant, kind: String, ball: Vector3) -> bool:
	return kind in BODY_BLOWS or not (_beyond or ball.z > foot(w).z)


# Announced only to a camera that has the drum in its picture and nothing solid before it.
func in_plain_view(w) -> bool:
	var camera: Camera3D = w.get_viewport().get_camera_3d()
	if camera == null:
		return true
	var eye := camera.global_position
	var drum: Vector3 = w.family_point_at()
	# This far off the drum is drawn where it hangs, so looking over or under it counts as well.
	if not camera.is_position_in_frustum(drum):
		return false
	# Up to its near side: the gates it hangs before are solid too.
	var ray := PhysicsRayQueryParameters3D.create(eye, drum + drum.direction_to(eye) * CORE_RADIUS, Hitscan.WORLD)
	return w.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


# Only the direction counts: the drum drawn at the gates sinks or rises until the picture holds it.
static func in_picture(w) -> bool:
	var camera: Camera3D = w.get_viewport().get_camera_3d()
	if camera == null:
		return true
	var to: Vector3 = w.family_point_at() - camera.global_position
	var ahead := -camera.global_basis.z
	var size := camera.get_viewport().get_visible_rect().size
	var half := atan(tan(deg_to_rad(camera.fov * 0.5)) * size.x / size.y)
	return absf(Vector2(ahead.x, ahead.z).angle_to(Vector2(to.x, to.z))) < half


func jam_gates(seconds: float) -> void:
	count.jam(seconds)


func sheet_live() -> bool:
	return count.live()


func crest(w) -> Vector3:
	# The runaway drum drags low upstream of the reward arches.
	var last := count.phase == 3
	return Vector3(w.home.x + count.lane * Count.PITCH, Count.STANDS, w.home.z - (42.0 if last else 12.0))


func foot(w) -> Vector3:
	var at := crest(w) + Vector3.FORWARD * Count.RUN
	at.y = w.terrain.height(at.x, at.z)
	return at


# It falls like a weight and is wound up slowly.
func lowered() -> float:
	return _down * _down if sheet_live() else smoothstep(0.0, 1.0, _down)


# Where the eye looks, along the ground.
func facing() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, looks)


func _look_at_ball(w: Variant, ball: Vector3, asleep: bool, delta: float) -> void:
	var to: Vector3 = ball - w.family_point_at()
	to.y = 0.0
	# Right under it there is no side to turn to. Before the fight and after it the eye looks at the yard.
	var goal := 0.0 if asleep or w.hp <= 0.0 else Vector3.FORWARD.signed_angle_to(to, Vector3.UP) if to.length() > 2.0 else looks
	looks = rotate_toward(looks, goal, TURNS * delta)


func mount_offset(w, _time: float) -> Vector3:
	var point := crest(w)
	point.x = w.home.x + count.travel() + _reach
	point.z += _recoil * 2.0
	# Shut it hangs high over the yard, a little lower over a ball that comes under it.
	var gap: float = point.z - w.fleet.ctx.player.shown_position().z
	var high := 15.5 + 4.0 * smoothstep(12.0, 45.0, gap)
	point.y = lerpf(lerpf(HANGS, high, smoothstep(4.0, 12.0, gap)), point.y, lowered()) + _recoil * 11.0 + _lifts * YIELDS
	point.z += _backs * _backed
	return point - w.home - (w.family_point_at() - w.global_position)


# The picture of the ride (way_picture.gd) would come with "counts" in here. The stream has to say it without one.
func plate_reading(w) -> Dictionary:
	return {"mount": "dam_face", "open": sheet_live(), "coming": _coming, "gate": gate(w)}


# Why the last try missed, and how many have been told so far.
func last_miss() -> Dictionary:
	return {"why": misses.why, "told": misses.told}


# From the first lamp that counts until the water has stopped. The room keeps the way up the water free, so a ball behind
# the water needs none.
func where_clears(w) -> bool:
	return w.hp > 0.0 and count.time >= 0.0 and not _beyond


# Only a rider on the falling water reaches the drum. The water stands still once the last piece is off.
func plate_targets(w) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if riding and w.hp > 0.0:
		out.append({"at": w.family_point_at(), "what": "ram"})
	return out


# Where the player should go: at the gate the water comes out of next or now. Null once it carries them, for then
# the drum itself is the mark. From between the water and the gates it is the place where the drum comes down, for its eye
# turns there too. Only the fight itself begins from the yard.
func where_now(w: Variant) -> Variant:
	if riding:
		return null
	return _from_behind(w) if _beyond else gate(w)


func _from_behind(w: Variant) -> Vector3:
	return crest(w) + Vector3.RIGHT * _reach if w.fleet.ctx.flow.engaged() else run_up(w)


# Where the water meets the ball, short of the gate: from there the free way goes up the ramp ("lane_on").
func where_lane(w: Variant) -> Variant:
	if riding:
		return null
	return _from_behind(w) if _beyond else foot(w)


# Whether that place can be used now. Null on the way back to the run-up before the fight: no water waits there, so the
# sign that leads to it is the goal's lamp and not the drum's head.
func where_open(w: Variant) -> Variant:
	if _beyond and not w.fleet.ctx.flow.engaged():
		return null
	return sheet_live()


# Whether the arrowheads in the picture call the ball to that place: in the fight only while the eye there is open.
# Out of the picture the sign at its edge leads there all the time.
func where_calls(w: Variant) -> bool:
	return (sheet_live() and not blinks()) or not w.fleet.ctx.flow.engaged()


# On the leaf that opens next, low enough to stay clear of the drum before it.
func gate(w: Variant) -> Vector3:
	var at := Vector3(foot(w).x, 0.0, w.home.z + GATE_BEHIND)
	at.y = w.terrain.height(at.x, at.z) + GATE_MARK
	return at


# From the first lamp of the fight until its end the eye belongs to the gates and their stream, all over the yard.
func hushes_shoot_sign(w: Variant) -> bool:
	return _quiet and w.hp > 0.0


# So does the ring on what its helpers throw. A shell can be sent back all the same.
func hushes_shell_ring(w: Variant) -> bool:
	return hushes_shoot_sign(w)


# A hook thrown at the gates or the slope behind them takes the ball out of the fight: no sign asks for it there. One
# that bites behind the drum was thrown at the drum, and that opens a gate. While the lamps count one is about to open.
func hook_leads_away(w: Variant, at: Vector3) -> bool:
	return w.hp > 0.0 and at.z > crest(w).z + 8.0 and at.z < w.home.z + 60.0 and (count.counting() or not _through_drum(w, at))


func run_up(w) -> Vector3:
	var at := foot(w) + Vector3.FORWARD * Count.LAMP_RUN
	at.y = w.terrain.height(at.x, at.z)
	return at


# Whether a ball is on its way to the water of the gate, counted from the foot of it.
static func heads_in(from_foot: Vector3, v: Vector3) -> bool:
	return v.z > Count.SKIM * 0.8 and absf(from_foot.x) < 12.0 and from_foot.z > -30.0 and from_foot.z < Count.RUN


# Two lines, so that the mark does not jump to and fro at one of them. Before the fight the first is the foot of the
# water: from there on the way leads back to where a run-up begins.
func _watch_side(w: Variant, ball: Vector3, asleep: bool) -> void:
	if ball.z > (foot(w).z if asleep else crest(w).z):
		_beyond = true
	elif ball.z < foot(w).z - Count.LAMP_RUN * 0.5:
		_beyond = false


func step(w, delta: float) -> void:
	var ctx = w.fleet.ctx
	var player = ctx.player
	var ball: Vector3 = player.shown_position()
	var v: Vector3 = player.body().linear_velocity
	var asleep: bool = not ctx.flow.engaged()
	_down = move_toward(_down, 1.0 if sheet_live() else 0.0, delta / (DROPS_S if sheet_live() else HOISTS_S))
	_watch_side(w, ball, asleep)
	_look_at_ball(w, ball, asleep, delta)
	_coming = riding or heads_in(ball - foot(w), v)
	ctx.root.world.shut_launcher(YARD_VENT, w.hp > 0.0)
	var before := count.lamps()
	_tolled = _tolled or count.counting()
	_quiet = _tolled and ball.distance_to(w.home) < QUIET_M + (QUIET_KEPT_M if _quiet else 0.0)
	if asleep and not in_picture(w):
		count.rest()
		_tolled = false
	elif ball.y - w.terrain.height(ball.x, ball.z) <= YARD_LOW:
		# A ball in the air goes for the drum, not for the ramp.
		count.approach(crest(w).z - Count.RUN - ball.z, ball.x - w.home.x, v)
	if asleep and w.hp > 0.0 and touches(w, ball):
		w.fleet.combat.strike(w, "ram", v.length() * player.heft(), w.family_point())
	_jumped = _jumped and not (player.state.grounded and v.y < 1.0)
	_answer(w, delta, ball)
	_yield(w, ball, v, delta)
	_leap(w, ball, v)
	_pass_by(w, ball, v)
	_try(w, ball, v)
	_hook_flies -= delta
	if _hook_flies <= 0.0:
		_hook_flies = INF
		_just_missed(w)
	if asleep or w.hp <= 0.0:
		if _view != null:
			_view.follow(w, self, asleep and w.hp > 0.0, delta)
			if count.lamps() < before:
				_clunk(w)
		return
	if not _running:
		_running = true
		w.fleet.events().grapple_fired.connect(_on_hook.bind(w))
		w.fleet.events().hook_thrown_empty.connect(_on_thrown.bind(w))
		w.fleet.events().jumped.connect(func(_air: bool): _jumped = true)
		_log(w, "start")
		if _trace:
			ctx.events.player_hit.connect(_record_hit.bind(w))
	_clock += delta
	misses.watch(delta, ball - foot(w), v, player.held_heading(), count, _wide(), riding)
	_bank(ball - w.home, Vector3(v.x, 0.0, v.z))
	_recoil = move_toward(_recoil, 0.0, delta * 0.55)
	# When all three doors open the drum can pay out across the whole
	# rail. Move the machine to meet the rider, keeping contact physical.
	var side := 33.0 if count.jammed else (22.0 if count.phase == 1 else Count.SPAN)
	var target := clampf(ball.x - w.home.x, -33.0, 33.0)
	var gap := crest(w).z + _backs * _backed - ball.z
	var across := 0.0
	if riding and (count.jammed or gap < MEETS_M):
		across = clampf(target - count.lane * Count.PITCH, -side, side)
	elif sheet_live() and absf(gap) < MEETS_M:
		# It does not run away from a ball that has come off the water right before it, and leans over to one that comes at it.
		var passes: float = ball.x - w.home.x - count.lane * Count.PITCH + (v.x * gap / v.z if v.z * gap > 0.0 else INF)
		var leans := LEANS + LEANS_MORE * count.misses
		across = clampf(passes, -leans, leans) if not count.jammed and absf(passes) < leans + CORE_RADIUS and absf(passes - _reach) > 1.0 else _reach
	elif count.jammed and sheet_live() and not _beyond:
		# While the water of all gates runs it stands before whoever comes up the yard, and near a ball it stands still.
		across = clampf(target, -side, side) if gap > MEETS_M and gap < Count.RUN * 2.0 and v.z > 0.0 else _reach
	_reach = move_toward(_reach, across, (38.0 if count.jammed else 24.0) * delta)
	_pressure(w, delta, ball, v)
	var cycle := count.turns
	if riding:
		count.hold(delta)
	count.advance(delta, ball.x - w.home.x)
	if cycle != count.turns:
		_reset_sheet(w)
	_drive(w, ball, v, delta)
	if count.lamps() < before or (cycle != count.turns and count.helped):
		_clunk(w)
	if _view != null:
		_view.follow(w, self, false, delta)
	if _trace:
		if Engine.get_physics_frames() % 30 == 0:
			_log(w, "roll")
		while not _after.is_empty() and _clock >= _after[0].at:
			_log(w, _after.pop_front().event)
	var base := foot(w)
	var rel := ball - base
	var wide := _wide()
	var speed := Vector2(v.x, v.z).length()
	var offset := rel.x - _reach if count.phase == 1 and riding and not count.jammed else rel.x
	if not riding and _open_to(w, ball, v) and touches(w, ball):
		_blow(w, speed * player.heft())
		return
	if sheet_live() and not riding and absf(offset) <= wide:
		_wash(player, ball, -rel.z, v)
	if absf(offset) > wide or rel.z > Count.RUN + 1.0 or rel.z < -18.0:
		_leave(w)
		return
	if not sheet_live():
		return
	if count.phase == 2 and timber and count.time < Count.COUNT + TIMBER_TIME:
		var log_at := log_position(w)
		# A rider's bow wave reaches the rack before the lens can.
		var bow := 7.0 if (riding or Count.skims(speed)) and v.z > 0.0 else 2.0
		if absf(ball.x - log_at.x) < 8.0 and absf(ball.z - log_at.z) < bow and absf(ball.y - log_at.y) < 3.5:
			# In the lane that carries it only breaks. It pays whoever comes at it.
			timber = false
			if riding or Count.skims(speed):
				_pay_timber(ctx, ball)
			if _view != null:
				_view.break_timber(log_at)
			_log(w, "smash")
	if rel.z < 0.0:
		return
	if not riding and not Count.takes(v, player.held_heading()):
		return
	if v.z <= 0.0:
		_leave(w)
		return
	if not riding:
		if rel.z > Count.TAKES_TO or ball.y - w.terrain.height(ball.x, ball.z) > Count.STANDS:
			return
		riding = true
		count.carries()
		_entry_speed = speed
		w.fleet.events().world_fact.emit("ride_sheet", ball)
		_log(w, "ride")
	var distance := Count.RUN - rel.z
	var ground := lerpf(base.y + Tuning.RADIUS, 0.0, rel.z / Count.RUN)
	var lift := Count.lift(distance, ball.y - ground, v, player.tuning.f("gravity"))
	var skim := Vector3(v.x, 0, v.z).normalized() * clampf((_entry_speed - speed) * 8.0, 0.0, 16.0)
	player.add_external_accel(lift + skim)
	if touches(w, ball) and _hard(w, ball, v):
		_blow(w, speed * player.heft())


func touches(w: Variant, ball: Vector3) -> bool:
	return ball.distance_to(w.family_point_at()) <= CORE_RADIUS + Tuning.RADIUS


# While its face stands open it takes any ball that meets it there with speed of its own, on the wave, off a hook or out
# of a jump, from the yard or from the gates. Shut, only leaned on, or struck from above or behind the eye, it shrugs.
func _open_to(w: Variant, ball: Vector3, v: Vector3) -> bool:
	var to := ball.direction_to(w.family_point_at())
	return _hard(w, ball, v) and v.dot(to) > 0.0 and _in_the_eye(w, ball)


# Whether the ball is before the open eye, not over it or behind it.
func _in_the_eye(w: Variant, ball: Vector3) -> bool:
	return sheet_live() and -ball.direction_to(w.family_point_at()).dot(facing()) >= FACE


# Whether the ball brings the speed for a blow. The drum's own way to the ball adds nothing.
func _hard(w: Variant, ball: Vector3, v: Vector3) -> bool:
	return v.length() >= HITS_AT or (_jumped and v.dot(ball.direction_to(w.family_point_at())) > 0.0)


# A slow ball at the open eye: the drum gives way to it and stays before it, so nobody gets a part for lying where it comes
# down. A ball that then comes with speed finds it there: it neither swings back over the ball nor flees from it.
func _yield(w: Variant, ball: Vector3, v: Vector3, delta: float) -> void:
	var off: Vector3 = w.family_point_at() - ball
	var ahead := off.z * _backs
	var hard := _hard(w, ball, v)
	if not sheet_live() or w.hp <= 0.0 or _recoil > 0.0:
		_yielding = false
	elif _yielding:
		_yielding = Vector2(off.x, off.z).length() < HOLDS_M + PASS_ENDS and not (hard and ahead < 0.0)
	elif not hard and touches(w, ball) and _in_the_eye(w, ball):
		var side := 1.0 if off.z >= 0.0 else -1.0
		# On its way back from the other side it first comes home.
		_yielding = _backed == 0.0 or side == _backs
		_backs = side if _yielding else _backs
	var rolled: float = (ball.z - crest(w).z) * _backs
	var back := 0.0
	var lift := 0.0
	if _yielding and hard:
		back = _backed if _lifts == 0.0 else clampf(rolled + HOLDS_M, _backed, BACKS_M)
		lift = 0.0 if ahead >= CLEAR_M else _lifts
	elif _yielding:
		back = clampf(rolled + HOLDS_M, 0.0, BACKS_M)
		lift = 1.0 - smoothstep(YIELDS_M, HOLDS_M - 1.0, Vector2(off.x, BACKS_M - rolled).length())
	_backed = move_toward(_backed, back, BACKS_MPS * delta)
	_lifts = move_toward(_lifts, lift, delta / YIELDS_S)
	var near := off.length() < LEAP_M
	_swift = v.length() >= HITS_AT - (LID_KEEPS if _swift else 0.0) or (near and hard)
	_lid = 0.0 if _swift else lerpf(LID_AT_REST, LID_TOO_SLOW, sqrt(minf(v.length() / HITS_AT, 1.0)))
	_blink = maxf(0.0, _blink - delta)
	if not sheet_live() or w.hp <= 0.0 or _hard(w, ball, v):
		_blink = 0.0
	elif _in_the_eye(w, ball) and (touches(w, ball) or _comes_slowly(w, ball, v)):
		_blink = BLINK_S


func _comes_slowly(w: Variant, ball: Vector3, v: Vector3) -> bool:
	var to: Vector3 = w.family_point_at() - ball
	var closing := v.dot(to.normalized())
	return v.length() < HITS_AT and closing > 1.0 and (_yielding or to.length() - CORE_RADIUS - Tuning.RADIUS < closing * BLINKS_AHEAD_S)


# How far the slats lie over the eye: 1 shut, 0 free.
func lid() -> float:
	return 1.0 if blinks() or not sheet_live() else _lid


# Whether the open eye has shut its slats before a slow ball.
func blinks() -> bool:
	return _blink > 0.0


# The one blow that counts.
func _blow(w: Variant, force: float) -> void:
	var posture: GatePosture = w.posture_model()
	posture.contact = true
	w.fleet.combat.strike(w, "ram", force, w.family_point())
	posture.contact = false


# The timber beside the lane breaks on the ball it meets: it pays one that comes at it with speed. One that comes at the
# gates more slowly while the eye is open keeps its way too. It hurts any other.
func _drive(w: Variant, ball: Vector3, v: Vector3, delta: float) -> void:
	drift.step(count, ball.x - w.home.x, delta)
	if not drift.meets(Vector3(ball.x - w.home.x, ball.y - w.terrain.height(ball.x, ball.z), ball.z - w.home.z)):
		return
	drift.breaks()
	if _view != null:
		_view.break_drift(ball)
	if v.z > 0.0 and Count.skims(Vector2(v.x, v.z).length()):
		_pay_timber(w.fleet.ctx, ball)
		_log(w, "smash")
	elif v.z > Count.LIES and sheet_live():
		_log(w, "snap")
	else:
		_hurt(w, "timber")


# The water costs ground and time, never health. It holds only a ball that lies in it, where it is drawn.
func _wash(player: Variant, ball: Vector3, out: float, v: Vector3) -> void:
	if player.state.grounded and (_view == null or _view.wets(ball)):
		player.add_external_accel(Count.washes(count.time - Count.COUNT, out, v, player.held_heading()))


# The fight starts over after Continue, but a timber that has paid does not pay again.
func _pay_timber(ctx, at: Vector3) -> void:
	_broken_timbers += 1
	if _broken_timbers <= int(ctx.given.left_of(TIMBER_PAID, 0)):
		return
	ctx.given.take(TIMBER_PAID, _broken_timbers)
	ctx.run.add_scrap(TIMBER_SCRAP, at)


# The drum shrugs off a blow or a touch while its face is shut.
func _answer(w, delta: float, ball: Vector3) -> void:
	_shrugged += delta
	var posture: GatePosture = w.posture_model()
	var v: Vector3 = w.fleet.ctx.player.body().linear_velocity
	var counts: bool = _hard(w, ball, v) if riding else _open_to(w, ball, v)
	var touching: bool = not counts and touches(w, ball)
	var asked := posture.bounced or (touching and not _touching)
	posture.bounced = false
	_touching = touching
	# While it still swings from a blow that did count, nothing else is answered.
	if not asked or w.hp <= 0.0 or _recoil > 0.0 or _shrugged < SHRUG:
		return
	_leaping = false
	_ask(w, true)


# Whoever goes for the drum where no water stands is shown the way: it flies back against the gate nearest to them,
# and that gate opens next. A blow knocks it there. What only just misses it makes it flinch, with the same end.
func _ask(w, struck: bool) -> void:
	_shrugged = 0.0
	var ctx = w.fleet.ctx
	var ball: Vector3 = ctx.player.shown_position()
	var across: float = ball.x - w.home.x
	var cycle := count.turns
	if ctx.flow.engaged():
		misses.went_for_it(count)
	var opens: bool = ctx.flow.engaged() and count.ask(across)
	if cycle != count.turns:
		_reset_sheet(w)
	if _view != null and (struck or opens):
		_view.recoil(ball, struck, Count.nearest(across) if opens else NO_GATE)
	_log(w, ("shrug" if struck else "flinch") + (" opens" if opens else ""))


func _just_missed(w) -> void:
	if w.hp > 0.0 and w.fleet.ctx.flow.engaged() and not riding and not sheet_live() and _recoil <= 0.0 and _shrugged >= SHRUG:
		_ask(w, false)


# A leap counts at its nearest point, once it can no longer become a touch.
func _leap(w, ball: Vector3, v: Vector3) -> void:
	if w.fleet.ctx.player.state.grounded or riding:
		_leaping = false
		return
	var to: Vector3 = w.family_point_at() - ball
	var closing := v.dot(to.normalized())
	if closing >= LEAP_SPEED and closing >= LEAP_AIM * v.length():
		_leaping = true
	elif _leaping and closing <= 0.0:
		_leaping = false
		if to.length() <= CORE_RADIUS + Tuning.RADIUS + NEAR_MISS and ball.y - w.terrain.height(ball.x, ball.z) >= LEAP:
			_just_missed(w)


# With water or without, on the wave or in the air. It costs the machine nothing and the ball nothing.
func _pass_by(w, ball: Vector3, v: Vector3) -> void:
	var before := _from_drum
	_from_drum = ball - w.family_point_at()
	var far := _from_drum.length()
	var touch := CORE_RADIUS + Tuning.RADIUS
	if far > touch + PASS_ENDS or not before.is_finite():
		_nearest = INF
		_answered = false
		return
	_nearest = minf(_nearest, Geometry3D.get_closest_point_to_segment(Vector3.ZERO, before, _from_drum).length())
	_answered = _answered or _nearest <= touch or w.hp <= 0.0 or _recoil > 0.0
	if _answered or far < before.length() or _nearest > touch + BRUSH or v.length() < BRUSH_SPEED:
		return
	# A ball that only rolls past below was not meant for it.
	if not w.fleet.ctx.flow.engaged() or (not riding and ball.y - w.terrain.height(ball.x, ball.z) < LEAP):
		return
	_answered = true
	# A rider's ride is over soon enough, and then it is told.
	if not riding:
		misses.went_for_it(count)
	_log(w, "brush")
	if _view != null:
		_view.brush(ball)


# Where the drum is seen. The picture lowers it into view, so this can be metres away from where it is hit.
func drawn_at(w) -> Vector3:
	return _drum(w)


# Every opening counts once: it is a miss when the ball has gone by, when the drum goes up without a part, or when the ball
# comes just after that.
func _try(w: Variant, ball: Vector3, v: Vector3) -> void:
	if not w.fleet.ctx.flow.engaged() or w.hp <= 0.0:
		return
	if riding:
		_tried = count.turns if _counted != count.turns else -1
		return
	var off: Vector3 = w.family_point_at() - ball
	var flat := Vector2(off.x, off.z).length()
	if _tried == count.turns:
		if off.z < -CORE_RADIUS and not _yielding:
			_miss(w, ball, flat)
		return
	if _tried >= 0:
		_miss(w, ball, INF)
		return
	var late := count.turns > 0 and _counted != count.turns - 1 and count.time < LATE_S - Count.RESET
	if _counted != count.turns and off.z > 0.0 and flat < TRIES_M and v.z >= TRIES_MPS and v.z > absf(v.x):
		if sheet_live():
			_tried = count.turns
		elif late and _recoil <= 0.0:
			_tried = count.turns
			_miss(w, ball, INF)


func _miss(w: Variant, ball: Vector3, beside: float) -> void:
	_counted = _tried
	_tried = -1
	count.missed()
	_log(w, "missed %d" % count.misses)
	if _view != null and not _answered and beside < BESIDE_M:
		_view.points(ball)


# A shot has glanced off the drum. A player who goes on shooting wants something from it, and is shown the gate.
func shot_off(w: Variant) -> void:
	_shots = _shots + 1 if _clock - _shot_at < SHOTS_APART_S else 1
	_shot_at = _clock
	if _shots >= SHOTS and w.fleet.ctx.flow.engaged() and not sheet_live() and _recoil <= 0.0 and _shrugged >= SHRUG:
		_shots = 0
		_ask(w, false)


func _drum(w) -> Vector3:
	return _view.wreck_at() if _view != null else w.family_point_at()


func _on_hook(at: Vector3, w) -> void:
	if not is_instance_valid(w) or w.hp <= 0.0:
		return
	if _through_drum(w, at):
		_just_missed(w)


func _through_drum(w: Variant, at: Vector3) -> bool:
	var drum := _drum(w)
	return Geometry3D.get_closest_point_to_segment(drum, w.fleet.ctx.player.shown_position(), at).distance_to(drum) <= CORE_RADIUS + HOOK_MISS


# A hook that finds nothing to hold. With the crosshair on the drum it was meant for the drum: it flies there, or as
# far as the rope goes, and the drum answers when it arrives. Thrown from too far it falls short, and nothing answers.
func _on_thrown(w) -> void:
	if not is_instance_valid(w) or w.hp <= 0.0:
		return
	var ctx = w.fleet.ctx
	var ball: Vector3 = ctx.player.shown_position()
	var from: Vector3 = ctx.aim_origin()
	var drum := _drum(w)
	var near := Geometry3D.get_closest_point_to_segment(drum, from, from + ctx.aim_forward() * from.distance_to(drum) * 2.0)
	var far := ball.distance_to(drum)
	if near.distance_to(drum) > CORE_RADIUS + HOOK_MISS or far > HOOK_SEEN:
		return
	var on_shell := sqrt(maxf(0.0, CORE_RADIUS * CORE_RADIUS - near.distance_squared_to(drum)))
	var flight := minf(ball.distance_to(near) - on_shell, ctx.player.tuning.f("rope_range"))
	var seconds := flight / HOOK_SPEED
	if far <= HOOK_FAR:
		_hook_flies = seconds
	if _view != null:
		_view.throw_hook(ball + ball.direction_to(near) * flight, seconds)


func in_backwash() -> bool:
	return _returning


# Whether the ball is on its way back from the doors, for the water in the yard.
# It ends at the lower lip, once the ball lies still or rolls uphill again. The ground alone
# turns the ball: nothing here pushes it.
func _bank(at: Vector3, flat: Vector3) -> void:
	if absf(at.x) > 48.0 or at.z <= -90.0 or (at.z < 0.0 and flat.length() < 1.0) or (at.z < -12.0 and flat.z > 10.0):
		_returning = false
	elif at.z >= -10.0:
		_returning = true


func log_position(w) -> Vector3:
	var t := clampf((count.time - Count.COUNT) / TIMBER_TIME, 0.0, 1.0)
	return foot(w) + Vector3(0, 1.0 + Count.STANDS * pow(1.0 - t, 2), Count.RUN * (1.0 - t) - 5.0 * t)


func on_chunk_lost(w, left: int) -> void:
	_log(w, "win" if left == 0 else "chunk")
	riding = false
	misses.hit()
	_tried = -1
	_counted = count.turns
	if left == 0:
		_clear_yard(w)
		if _view != null:
			_view.release(w.world_root, w.fleet.ctx.player, w.fleet.events())
		return
	_recoil = 1.0
	if _view != null:
		_view.knock(w.fleet.ctx.player.body().linear_velocity)
	count.lose_chunk()
	_reset_sheet(w)


# Nothing stands between the player and the fall.
func _clear_yard(w) -> void:
	var ball: Vector3 = w.fleet.ctx.player.shown_position()
	for helper in AttackBudget.nearby_units(ball, CLEARS, w.get_tree()):
		if helper == w or not helper.has_method("knockdown"):
			continue
		var away: Vector3 = helper.global_position - ball
		away.y = 0.0
		if away.length_squared() < 0.01:
			away = Vector3.FORWARD
		helper.knockdown(CLEAR_SECONDS, away.normalized() + Vector3.UP * 0.4, CLEAR_FORCE)


func _reset_sheet(w) -> void:
	_leave(w)
	_struck = false
	timber = count.phase == 2
	_log(w, "reset")


# How far to either side of the middle the water takes a ball.
func _wide() -> float:
	return 42.0 if count.jammed else (12.0 if count.phase == 1 else Count.SPAN)


func _leave(w) -> void:
	if riding:
		_log(w, "miss")
	riding = false


func _pressure(w, delta: float, ball: Vector3, velocity: Vector3) -> void:
	if count.phase == 1:
		return
	var active := vent.remaining > 0.0
	if vent.step(delta, ball):
		_hurt(w, "steam")
	if active and vent.remaining == 0.0 and _view != null:
		_view.burst(vent.centre)
	if vent.cooldown > 0.0 or riding:
		return
	var at := vent.predict(ball, velocity)
	if not _leaves_the_lane(at.x - w.home.x):
		return
	if absf(at.x - w.home.x) > 42.0 or at.z < w.home.z - 90.0 or at.z > w.home.z - 9.0:
		return
	at.y = w.terrain.height(at.x, at.z)
	vent.arm(at)
	if _view != null:
		_view.whistle(at, vent.remaining)
	_log(w, "vent")


# While the eye is open no steam comes up anywhere, and what is on its way has ended before: nobody loses the line to the
# eye to it. From the first lamp on it stays off the lane that carries as well. While all three gates open together that
# is the whole yard. Lamps that hurry count as well.
func _leaves_the_lane(across: float) -> bool:
	if count.time <= -Vent.WARNING:
		return true
	if count.time > Count.COUNT - Vent.WARNING * Count.ASKED_PACE:
		return false
	return not count.jammed and absf(across - count.lane * Count.PITCH) > Count.SPAN + Vent.RADIUS


# A timber pushes down the yard, steam away from its vent.
static func strike_push(kind: String, away: Vector3) -> Vector3:
	return away * 9.0 + Vector3.UP * 4.0 if kind == "steam" else Vector3(0, 3, -9)


func _hurt(w, kind: String) -> void:
	var away: Vector3 = w.fleet.ctx.player.shown_position() - vent.centre
	away.y = 0.0
	_source = kind
	if w.deal_big_hit(strike_push(kind, away.normalized())) and kind != "steam":
		_struck = true
	_source = ""


func _record_hit(amount: float, source: String, w) -> void:
	if not is_instance_valid(w):
		return
	var event := "hit_%s_%.2f" % [_source if _source else source.replace(" ", "-"), amount]
	_log(w, event)
	_after.append({"event": "after_" + event, "at": _clock + 0.12})


func _clunk(w) -> void:
	if _view != null:
		_view.clunk(self, w)
	_log(w, "lamp")


func _log(w, event: String) -> void:
	if not _trace:
		return
	var ball: Vector3 = w.fleet.ctx.player.shown_position()
	var v: Vector3 = w.fleet.ctx.player.body().linear_velocity
	var run = w.fleet.ctx.run
	print("SLUICE %d %.3f %d %s %.2f %.2f %.2f %.2f %.2f %.2f %.2f %.2f %d %.2f %.2f" % [
		Engine.get_process_frames(), _clock, count.phase, event, run.hp, Vector2(v.x, v.z).length(),
		ball.x, ball.y, ball.z, v.x, v.y, v.z, count.lane, count.time, run.max_hp])
