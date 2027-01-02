extends SceneTree
# Each weapon pushes the pilot in its own way, from the hands through the chest to the head. Constant fire swings about one
# place and never climbs.
# guards: src/presentation/weapon_recoil.gd _kicked
# guards: src/presentation/weapon_recoil.gd step
# guards: src/presentation/pilot_liveliness.gd trigger_shot

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const Glance := preload("res://src/presentation/pilot_glance.gd")
const WeaponRecoil := preload("res://src/presentation/weapon_recoil.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

const STEP_S := 1.0 / 360.0
# The fastest a weapon fires with everything that speeds it up.
const HASTE := 1.6
const BONES := ["spine_01", "spine_02"]

var _t := T.new("weapon_recoil_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var marks: Dictionary[String, Vector4] = {}
	for weapon: String in Weapons.ALL:
		_check(weapon + " has a push of its own", WeaponRecoil.ROWS.has(weapon))
		marks[weapon] = _one_shot(weapon)
		_constant_fire(weapon)
	for a: String in marks:
		for b: String in marks:
			if a < b:
				var gap: float = marks[a].distance_to(marks[b])
				_check("%s and %s feel different" % [a, b], gap > 1.0)
	for card: String in Weapons.CARDS:
		_check(card + " is stamped like the ledger", WeaponRecoil.row(card) == WeaponRecoil.ROWS[Weapons.LEDGER_READER])
	_heavy(marks)
	_aim()
	_on_the_pilot()
	quit(_t.verdict())


func _check(label: String, ok: bool) -> void:
	var _passed := _t.check(label, ok)


# The peaks of the chest in degrees and the time until the pilot sits still again, in tenths of a second.
func _one_shot(weapon: String) -> Vector4:
	var recoil := WeaponRecoil.new()
	recoil.shot(weapon, Vector3.FORWARD)
	var peak := {}
	var high := {}
	var most := Vector3.ZERO
	var still := 0.0
	for i in 1080:
		recoil.step(STEP_S)
		var parts: Dictionary[String, Vector3] = {"hands": recoil.hands, "chest": recoil.chest, "head": recoil.head}
		for part: String in parts:
			var far: float = parts[part].length()
			if far > float(high.get(part, 0.0)):
				high[part] = far
				peak[part] = i
		most = Vector3(maxf(most.x, absf(recoil.chest.x)), maxf(most.y, absf(recoil.chest.y)), maxf(most.z, absf(recoil.chest.z)))
		if recoil.head.length() > deg_to_rad(0.3):
			still = i * STEP_S
	_check(weapon + ": the hands go first, then the chest, then the head", int(peak["hands"]) < int(peak["chest"]) and int(peak["chest"]) < int(peak["head"]))
	_check("%s: the pilot sits still %.2f s after the shot" % [weapon, still], still < 1.2)
	var asked := absf(float(WeaponRecoil.row(weapon)["push"]))
	_check("%s: the hands go as far as its row says (%.2f)" % [weapon, rad_to_deg(float(high["hands"]))], rad_to_deg(float(high["hands"])) > asked * 0.95)
	return Vector4(rad_to_deg(most.x) * signf(float(WeaponRecoil.row(weapon)["push"])), rad_to_deg(most.y), rad_to_deg(most.z), still * 10.0)


func _constant_fire(weapon: String) -> void:
	var once := WeaponRecoil.new()
	once.shot(weapon, Vector3.FORWARD)
	var single := 0.0
	for i in 720:
		once.step(STEP_S)
		single = maxf(single, absf(once.chest.x))
	for haste: float in [1.0, HASTE]:
		var recoil := WeaponRecoil.new()
		var every := 1.0 / (float(Weapons.BASE[weapon]["rate"]) * haste)
		var next := 0.0
		var high := [0.0, 0.0, 0.0]
		var box := AABB()
		for i in 360 * 9:
			if i * STEP_S >= next:
				next += every
				recoil.shot(weapon, Vector3.FORWARD)
			recoil.step(STEP_S)
			var third := floori(i / 1080.0)
			high[third] = maxf(float(high[third]), absf(recoil.chest.x))
			if i == 360 * 6:
				box.position = recoil.chest
			elif third == 2:
				box = box.expand(recoil.chest)
		var tag := "%s at %.1f shots a second" % [weapon, 1.0 / every]
		_check("%s: no further than one and a third single shots (%.2f)" % [tag, float(high[2]) / single], float(high[2]) < single * 1.34)
		_check(tag + ": a loop that does not climb", absf(float(high[2]) - float(high[1])) < single * 0.02)
		_check("%s: every shot still shows (%.2f)" % [tag, box.size.length() / single], box.size.length() > single * 0.12)


func _heavy(marks: Dictionary) -> void:
	var cannon: Vector4 = marks[Weapons.CANNON_LANE]
	var rapid: Vector4 = marks[Weapons.RAPID_LASER]
	_check("the cannon pushes furthest and longest, the rapid laser least and shortest", marks.values().all(func(m: Vector4) -> bool:
		return absf(m.x) <= cannon.x and m.w <= cannon.w and m.w >= rapid.w))
	_check("a charged shot pushes harder than a plain one", WeaponRecoil.strength("charged") > WeaponRecoil.strength("plain"))


func _aim() -> void:
	var recoil := WeaponRecoil.new()
	recoil.shot(Weapons.CANNON_LANE, Vector3.RIGHT)
	for i in 40:
		recoil.step(STEP_S)
	_check("a shot to the right tips the pilot to the left, not back", recoil.hands.z > 0.05 and absf(recoil.hands.x) < 0.01)


func _on_the_pilot() -> void:
	var hero: HeroAssets = HeroAssets.previewing()
	root.add_child(hero)
	for id: String in HeroAssets.PILOTS:
		var pod := Node3D.new()
		pod.name = "HeroPod"
		root.add_child(pod)
		var seat: Dictionary = hero.fit_pilot_into(pod, id, Color.WHITE)
		var glance: Glance = Glance.seat(seat.pilot, id)
		var live: PilotLiveliness = glance.liveliness()
		var skel := glance.get_skeleton()
		var moved := {}
		for hz: int in [60, 90, 120]:
			moved[hz] = _lean_after(live, skel, hz, 0)
		_check("%s leans back with a shot (%.1f degrees)" % [id, rad_to_deg(float(moved[90]))], float(moved[90]) > deg_to_rad(6.0))
		_check(id + " leans as far at every frame rate", absf(float(moved[60]) - float(moved[120])) < deg_to_rad(0.5))
		_check(id + " stays still with reduced motion", _lean_after(live, skel, 90, 1) < 0.001)
		pod.free()
	hero.free()


# How far the spine has turned a fifth of a second after the shot, against the same moment without one.
func _lean_after(live: PilotLiveliness, skel: Skeleton3D, hz: int, reduced: int) -> float:
	live.reduced_motion_override = reduced
	var turns: Array[Quaternion] = []
	for fires: bool in [false, true]:
		live.reset_state()
		if fires:
			live.trigger_shot(Weapons.CANNON_LANE, skel.global_basis * Vector3.FORWARD)
		for i in int(hz * 0.2):
			live.step_motion(1.0 / hz)
		turns.append(_spine(live, skel))
	return turns[0].angle_to(turns[1])


# The spine's turn as it is drawn: the skeleton runs its modifiers once, and puts the bones back after it.
func _spine(live: PilotLiveliness, skel: Skeleton3D) -> Quaternion:
	var seen: Array[Quaternion] = []
	var look := func() -> void:
		var all := Quaternion.IDENTITY
		for bone: String in BONES:
			var at := skel.find_bone(bone)
			if at >= 0:
				all *= skel.get_bone_pose_rotation(at)
		seen.append(all)
	var _linked := live.modification_processed.connect(look)
	skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	skel.reset_bone_poses()
	skel.advance(0.0)
	skel.notification(Skeleton3D.NOTIFICATION_UPDATE_SKELETON)
	live.modification_processed.disconnect(look)
	return seen.back() if not seen.is_empty() else Quaternion.IDENTITY
