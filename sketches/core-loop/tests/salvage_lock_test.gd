extends SceneTree

const Radio := preload("res://src/world/radio_cache.gd")
const Rescue := preload("res://src/world/rescue_site.gd")
const Director := preload("res://src/world/event_director.gd")
const EventView := preload("res://src/world/event_view.gd")
const Relay := preload("res://src/world/hold_relay.gd")
const RunState := preload("res://src/core/run_state.gd")
const Stake := preload("res://src/world/stake_devices.gd")
const Altar := preload("res://src/world/ambush_altar.gd")
const Bet := preload("res://src/world/bet_crate.gd")
const T := preload("res://tests/support/t.gd")
const Interact := preload("res://src/world/interact.gd")
const Interactables := preload("res://src/world/interactables.gd")
const Crew := preload("res://src/world/flume_lock.gd")
const Works := preload("res://src/world/salvage_works.gd")
const SignalView := preload("res://src/world/salvage_signal.gd")
const ActivityView := preload("res://src/world/activity_view.gd")
const Scrap := preload("res://src/build/scrap_field.gd")
const Events := preload("res://src/core/game_events.gd")
const Motion := preload("res://src/core/motion_prefs.gd")
const Flash := preload("res://src/core/flash_guard.gd")
const Kit := preload("res://src/presentation/destructible_kit.gd")
const Palette := preload("res://src/core/palette.gd")

var t := T.new("salvage_lock_test")
# A script error drops the rest of its part and nothing else: each part says it reached its end.
var _ran: Array = []


class Ground extends RefCounted:
	var environment: Environment

	func drop_point(x: float, z: float, lift: float) -> Vector3:
		return Vector3(x, lift, z)


class Keeper extends RefCounted:
	var freed := false

	func is_done(_quest: String) -> bool:
		return freed

	func complete(_quest: String) -> void:
		freed = true

	# Never hit open here.
	func wreck_of(_quest: String) -> Variant:
		return null

	# Its cage is the pilot's own.
	func guest_in(_quest: String) -> String:
		return ""

	func who_in(quest: String) -> String:
		return quest


class FieldBuild extends RefCounted:
	var scrap := Scrap.new()
	var dry := false

	func scrapless() -> bool:
		return dry


class Offer extends "res://src/world/device.gd":
	var reads := 0
	var paints := 0

	func ready_now() -> bool:
		reads += 1
		return not spent

	func show_prompt(targeted: bool) -> void:
		paints += 1
		super.show_prompt(targeted)


class Rider extends Node3D:
	var ball := Vector3.ZERO
	var speed := Vector3.ZERO
	var drive_basis := Basis.IDENTITY

	func shown_position() -> Vector3:
		return ball

	func ball_position() -> Vector3:
		return ball

	func view_basis() -> Basis:
		return drive_basis

	func planar_velocity() -> Vector3:
		return speed

	func in_stage() -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var reduced := Motion.reduced_motion
	var guarded := Flash.on
	Motion.reduced_motion = false
	Flash.on = false
	var rows := Interactables.placements_for("park_flume").filter(func(row): return row.device == "salvage_lock")
	if t.eq("one salvage lock in the Flume", rows.size(), 1):
		for side: float in [-1.0, 1.0]:
			_pass(rows[0], side, false)
			_pass(rows[0], side, true)
		_pass(rows[0], 1.0, false, true)
		_pass(rows[0], 1.0, false, false, true)
		for hz in [60, 90, 120]:
			_timing(hz)
			for side: float in [-1.0, 1.0]:
				_reveal(hz, side)
	_signals()
	_prompts()
	_activity()
	_offers()
	_sites()
	_rescue()
	_crate()
	t.eq("every part ran to its end", _ran, ["signals", "prompts", "activity", "offers", "sites", "rescue", "crate"])
	Motion.reduced_motion = reduced
	Flash.on = guarded
	quit(t.verdict())


func _pass(row: Dictionary, side: float, past: bool, stopped := false, dry := false) -> void:
	var system := Interact.new()
	root.add_child(system)
	system.set_physics_process(false)
	var events := Events.new()
	system.add_child(events)
	var rider := Rider.new()
	system.add_child(rider)
	var build := FieldBuild.new()
	build.dry = dry
	var field := build.scrap
	system.add_child(field)
	field.setup()
	var ctx := {"run": {"run_id": "roll-18", "stage": 2}, "rng": {"seed": 7}, "flow": rider,
		"events": events, "player": rider, "build": build}
	system.setup(ctx)
	var lock = Interact.DEVICES[row.device].new()
	system.add_child(lock)
	lock.position = Vector3(row.at.x, 0, row.at.y)
	lock.rotation.y = atan2(row.face.x, row.face.y)
	lock.setup(ctx, system, row)
	system.register(lock)
	var station := lock.get_node("SalvageWorks/PumpCrew") as Node3D
	var boots := station.get_children().filter(func(part): return part.mesh == station.get_node("WorkBoot").mesh)
	t.check("a pair of abandoned boots beside the tools leaves the lane clear", boots.size() == 2
		and boots.all(func(boot): return absf(boot.position.x) > 4 and boot.position.length() < 9)
		and station.has_node("PumpTools"))
	if dry:
		system.fire(lock)
		t.check("no bait or loot in a scrapless run", lock.spent and field.count() == 0 and field.cog_count() == 0
			and not lock.get_node("SalvageWorks/LockSeal").visible and not lock.has_node("SalvageWorks/SalvageShower"))
		system.free()
		return
	var way: Vector3 = -lock.global_basis.z * side
	var pos: Vector3 = lock.reach_point()
	rider.drive_basis = Basis.looking_at(way)
	rider.ball = pos - way * 19.0
	t.check("fresh lock outside reach fails", system.find_target() == null)
	rider.ball = pos - way * 12.0
	t.check("approaching rider can open the lock", system.find_target() == lock)
	lock.show_prompt(true)
	var sign_at: Vector3 = lock.to_local(lock.prompt.anchor_point())
	t.near("the prompt hangs over a lamp rail, clear of the rolling line", sign_at.x, 8.0)
	system.lock = lock
	if past:
		rider.ball = pos + way * 3.0
		t.check("lock survives passing the mouth", system.find_target() == lock)
	var velocity := Vector3.ZERO if stopped else way * 35.0
	rider.speed = velocity
	var fired := []
	events.interact_fired.connect(func(family, id, _at): fired.append([family, id]))
	system.fire(lock)
	system.fire(lock)
	t.eq("a repeated press pays and announces once", fired, [["secret", row.id]])
	t.check("a spent lock stops claiming presses", lock.spent and system.find_target() == null)
	t.eq("opening preserves the rider's velocity", rider.speed, velocity)
	t.eq("four pieces on the field", field.count(), 4)
	t.eq("two cogs on the field", field.cog_value(), 2)
	var from := pos - way * 4.0
	var to := pos + way * 17.0
	t.eq("all pickups are on the exit line", field.pull_along_segment(from, to, 2.5, 0.0), 6)
	t.check("the reversed line misses pickups", field.pull_along_segment(to - way * 34.0, from, 2.5, 0.0) < 6)
	system.free()


func _reveal(hz: int, side: float) -> void:
	var works := Works.new()
	root.add_child(works)
	works.build()
	Crew.mount(works, false)
	var crew := works.get_node("PumpCrew") as Crew
	var right := works.get_node("PressureJaw") as MeshInstance3D
	var left := works.get_node("ReturnJaw") as MeshInstance3D
	var grate := right.get_node("Firebox") as MeshInstance3D
	t.check("closed lock conceals the firebox", not grate.visible)
	works.release(side)
	var spray := works.get_node("SalvageShower") as MeshInstance3D
	for i in int(0.4 * hz):
		works.step(1.0 / hz, INF)
		crew.sync_opening()
	t.check("both jaws swing toward the rider at %d Hz" % hz,
		right.rotation.y * side > 1.0 and left.rotation.y * side < -1.0)
	t.check("lit interior precedes the arc at %d Hz" % hz, grate.visible and grate.get_instance_shader_parameter("lit") > 0.9
		and not spray.visible and not spray.can_process())
	for i in int(0.2 * hz):
		works.step(1.0 / hz, INF)
		crew.sync_opening()
	t.check("spray launches down the exit at %d Hz" % hz, spray.visible and spray.can_process()
		and spray.get_instance_shader_parameter("along") == side)
	works.free()


func _timing(hz: int) -> void:
	var works := Works.new()
	root.add_child(works)
	works.build()
	var right := works.get_node("PressureJaw") as MeshInstance3D
	var seal := works.get_node("LockSeal") as MeshInstance3D
	var left := works.get_node("ReturnJaw") as MeshInstance3D
	t.check("closed jaws meet under the seal", seal.visible and is_zero_approx(right.position.x))
	var rest := seal.scale.x
	for i in int(0.5 * hz):
		works.step(1.0 / hz, 37.0 * 37.0)
	t.check("key turns a quarter turn at %d Hz" % hz, seal.scale.x > rest and is_equal_approx(seal.rotation.z, PI / 2.0))
	works.step(1.0, 41.0 * 41.0)
	t.check("approach holds through the return band", seal.scale.x > rest)
	works.step(1.0, 45.0 * 45.0)
	works.step(1.0, 41.0 * 41.0)
	t.near("a distant key stays at rest", seal.scale.x, rest)
	works.release(1.0)
	for i in int(0.3 * hz):
		works.step(1.0 / hz, INF)
	t.check("seal breaks before jaws part at %d Hz" % hz, not seal.visible and right.position.x > 1.5 and right.position.x < 3.0)
	for i in int(0.3 * hz):
		works.step(1.0 / hz, INF)
	t.near("exit fully opens at %d Hz" % hz, right.position.x, 4.8)
	t.near("the other jaw clears the opposite side", left.position.x, -right.position.x)
	for i in hz:
		works.step(1.0 / hz, INF)
	t.check("open lock stays open and dark at %d Hz" % hz, not seal.visible and right.position.x > 4.7
		and right.get_instance_shader_parameter("lit") < 0.05)
	works.free()


func _signals() -> void:
	var stand := Node3D.new()
	root.add_child(stand)
	var profiles := {}
	var original: Mesh
	for shape in ["cross", "star", "diamond", "ring", "chevron", "radio"]:
		var signal_view := SignalView.mount(stand, Vector3.UP, shape)
		var body := signal_view.get_child(0) as MeshInstance3D
		profiles[hash(body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])] = true
		if shape == "diamond":
			original = body.mesh
		signal_view.available(false)
		t.check("unavailable %s contracts and stops" % shape, body.scale.x < 0.8 and body.get_instance_shader_parameter("motion") == 0.0)
		signal_view.available(true)
		t.check("ready %s returns to full size" % shape, body.scale.x == 1.0 and body.get_instance_shader_parameter("motion") == 1.0)
		signal_view.finish(false)
		signal_view.finish(true)
	t.eq("six distinct shapes", profiles.size(), 6)
	t.check("an expired offer cannot shower", not stand.has_node("SalvageShower"))
	Flash.on = true
	var reward := SignalView.mount(stand, Vector3.UP, "diamond")
	var again := reward.get_child(0) as MeshInstance3D
	t.check("flash protection holds the light steady and reuses the seal", again.get_instance_shader_parameter("motion") == 0.0 and again.mesh == original)
	reward.finish(true)
	reward.finish(true)
	var shower := stand.get_node("SalvageShower") as MeshInstance3D
	t.check("one guarded shower on a win", stand.get_child_count() == 8 and shower.get_instance_shader_parameter("opacity") == Flash.alpha(1.0))
	var colours = shower.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var amber := false
	var mint := false
	if colours != null:
		for tint: Color in colours:
			amber = amber or (tint.r > 0.9 and tint.b < 0.3)
			mint = mint or (tint.r < 0.3 and tint.g > 0.9)
	t.check("sparks carry amber and mint in one surface", amber and mint and shower.mesh.get_surface_count() == 1)
	Flash.on = false
	stand.free()
	Motion.reduced_motion = true
	var works := Works.new()
	root.add_child(works)
	works.build()
	works.release(-1.0)
	t.check("the arch reuses the field diamond", works.get_node("LockSeal").mesh == original)
	t.check("reduced motion opens immediately without projectiles", not works.has_node("SalvageShower")
		and works.get_node("PressureJaw").position.x > 4.7 and not works.get_node("LockSeal").visible)
	works.free()
	Motion.reduced_motion = false
	_ran.append("signals")


func _prompts() -> void:
	var system := Interact.new()
	root.add_child(system)
	system.set_physics_process(false)
	var rider := Rider.new()
	system.add_child(rider)
	var events := Events.new()
	system.add_child(events)
	var ctx := {"player": rider, "flow": rider, "events": events}
	system.setup(ctx)
	var offer := Offer.new()
	system.add_child(offer)
	offer.setup(ctx, system, {"id": "off_axis"})
	system.register(offer)
	offer.prompt.offset = Vector3.RIGHT * 8.0
	var sign: Vector3 = offer.reach_point() + Vector3.UP * 2.2 + offer.prompt.offset
	var signs: Array[bool] = []
	for metres: float in [37.0, 34.0, 37.0, 41.0, 37.0]:
		rider.ball = sign + Vector3.RIGHT * metres
		system.find_target()
		offer.refresh_prompt(rider.shown_position(), false)
		signs.append(not offer.prompt.is_empty())
	t.eq("the offset sign wakes before the HUD needs it and holds on exit", signs, [false, true, true, false, false])
	t.eq("distant offers skip price checks and label rebuilds", [offer.reads, offer.paints], [2, 2])
	rider.ball = offer.reach_point()
	offer.refresh_prompt(rider.shown_position(), system.find_target() == offer)
	t.check("a warp into reach immediately restores the key", offer.prompt.keycap != "")
	rider.ball = Vector3.RIGHT * 200.0
	offer.refresh_prompt(rider.shown_position(), false)
	t.check("a warp out clears the old key", offer.prompt.is_empty() and offer.prompt.keycap == "")
	offer.spent = true
	offer.refresh_prompt(sign, false)
	t.eq("the empty stall stays asleep up close", offer.paints, 3)
	system.free()
	_ran.append("prompts")


func _offers() -> void:
	var preview := Altar.new()
	preview.build()
	t.check("a preview altar stays dormant without a stage", not preview.ready_now()
		and preview.get_node("SalvageSignal").get_child(0).scale.x < 0.8)
	preview.free()
	var system := Interact.new()
	root.add_child(system)
	system.set_physics_process(false)
	var events := Events.new()
	system.add_child(events)
	var run := RunState.new(events, 7)
	var ctx := {"run": run, "rng": {"seed": 7}, "tuning": null, "events": events, "spawner": null, "calm": true}
	system.setup(ctx)
	var altar := Altar.new()
	system.add_child(altar)
	altar.setup(ctx, system, {"id": "quiet"})
	var crest := altar.get_node("SalvageSignal").get_child(0) as MeshInstance3D
	t.check("a dormant altar cannot invite a fight", not altar.ready_now() and crest.scale.x < 0.8)
	var chest := Stake.new()
	system.add_child(chest)
	chest.setup(ctx, system, {"id": "trade", "device": "trade_chest", "pay": "cogs"})
	var lid := chest.get_node("ChestLid") as MeshInstance3D
	var marker := chest.get_node("SalvageSignal") as Node3D
	run.cogs = 0
	chest.tick(1.0 / 90.0)
	var badge := marker.get_child(0) as MeshInstance3D
	t.check("the distant chest dims before the price is visible", badge.scale.x < 0.8 and chest.prompt.is_empty())
	t.check("an unpaid offer stays closed and marked", not chest.fire() and marker.visible and is_zero_approx(lid.rotation.x)
		and not chest.has_node("SalvageShower"))
	run.cogs = chest.offer.cost
	chest.tick(1.0 / 90.0)
	t.check("a distant chest lights when it becomes affordable", badge.scale.x == 1.0 and chest.prompt.is_empty())
	Motion.reduced_motion = true
	t.check("a paid chest tips its lid back and retires its seal", chest.fire() and not marker.visible
		and lid.rotation.x < -1.4 and lid.position.y > 2.0 and not chest.has_node("SalvageShower"))
	Motion.reduced_motion = false
	for win in [true, false]:
		run.bonus_cores = 2
		var bet := Bet.new()
		system.add_child(bet)
		bet.setup(ctx, system, {"id": "bet_%s" % win})
		bet.fire()
		bet.outcome = win
		bet.tick(Bet.SPIN)
		t.check("needle landing alone cannot pay", not bet.has_node("SalvageShower"))
		bet.tick(Bet.LAND + 0.01)
		t.check("only a winning bet releases the shower", bet.spent and not bet.get_node("SalvageSignal").visible
			and bet.has_node("SalvageShower") == win)
	system.free()
	_ran.append("offers")


func _activity() -> void:
	var view := ActivityView.new()
	root.add_child(view)
	view.build("cracked_cache", 6.0)
	view.spill_on_win(Vector3.UP * 5.4, 1.05)
	var speaking := []
	for distance in [32.0, 29.9, 32.0, 34.1, 32.0]:
		view.near(Vector3(distance, 0.0, 0.0))
		speaking.append(view.speaking)
	t.eq("the line holds through the return band", speaking, [false, true, true, false, false])
	view.finish(true)
	view.near(Vector3.ZERO)
	t.check("finished activity puts its lamp out and falls silent", not view.speaking and not view.lit() and not view.sign_post.lamp_lit())
	t.check("successful activity releases its shower", view.has_node("SalvageShower"))
	view.free()
	_ran.append("activity")


func _sites() -> void:
	var view := EventView.new()
	root.add_child(view)
	view.setup(Ground.new())
	var vault := view.find_child("Seal_diamond", true, false) as MeshInstance3D
	if not t.check("vault has a diamond", vault != null):
		view.free()
		return
	t.check("a dormant vault stays dark", not vault.is_visible_in_tree())
	view.set_vault(Vector3(5, 0, 8), true)
	t.check("the seal marks the standing vault", vault.is_visible_in_tree() and is_equal_approx(vault.global_position.x, 5.0))
	view.set_vault(Vector3.ZERO, false)
	t.check("a fallen vault retires the seal", not vault.is_visible_in_tree())
	var director := Director.new(7, {}, {}, 20.0, Callable())
	var model := Relay.new({"ring": Vector2(8.0, 0.0), "relay": Vector2.ZERO}, 0.0)
	var offer := {"id": model.id, "model": model, "phase": Director.WAITING}
	director.offers.append(offer)
	view.rebuild(director)
	var emblem := view.find_child("Seal_radio", true, false) as MeshInstance3D
	if not t.check("relay has the radio waves of its mast", emblem != null):
		view.free()
		return
	t.check("waiting events do not advertise", not emblem.is_visible_in_tree())
	for phase in [Director.ANNOUNCED, Director.ARMED, Director.LIVE, Director.COOLDOWN, Director.ARMED]:
		offer.phase = phase
		view.notification(Node.NOTIFICATION_PROCESS)
		var offered: bool = phase in [Director.ANNOUNCED, Director.ARMED]
		t.eq("event invitation in %s" % Director.PHASE_NAMES[phase], emblem.is_visible_in_tree(), offered)
		if offered:
			t.eq("only an armed entry inflates the signal", emblem.scale.x > 0.9, phase == Director.ARMED)
	view.free()
	var radio := Radio.new()
	root.add_child(radio)
	t.check("a radio mast carries its broadcast symbol", radio.find_child("Seal_radio", true, false) != null)
	radio.free()
	_ran.append("sites")


func _rescue() -> void:
	var system := Interact.new()
	root.add_child(system)
	system.set_physics_process(false)
	var events := Events.new()
	system.add_child(events)
	var ctx := {"run": {}, "events": events}
	system.setup(ctx)
	var keeper := Keeper.new()
	var cage := Rescue.Cage.new()
	system.add_child(cage)
	cage.owner_site = keeper
	cage.setup(ctx, system, {"id": "rescue", "quest": "runner"})
	cage.fire()
	cage.tick(Rescue.BREAK_SECONDS - 0.05)
	t.check("lifting the gate cannot celebrate early", not cage.has_node("SalvageShower") and not keeper.freed)
	cage.tick(0.06)
	t.check("rescue breaks the ring when the gate opens", keeper.freed and not cage.get_node("SalvageSignal").visible
		and cage.has_node("SalvageShower"))
	var empty := Rescue.Cage.new()
	system.add_child(empty)
	empty.owner_site = keeper
	empty.setup(ctx, system, {"id": "rescued", "quest": "runner"})
	t.check("restored empty cage cannot advertise or replay the rescue",
		empty.spent and not empty.has_node("SalvageSignal") and not empty.has_node("SalvageShower"))
	system.free()
	_ran.append("rescue")


func _crate() -> void:
	var mesh := Kit.piece_mesh(1, Vector3(1.4, 1.2, 1.8))
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var faces := {}
	for i in verts.size():
		if Kit.color_distance(colors[i], Palette.LEDGER_CREAM) < 0.01:
			var point := verts[i]
			if absf(point.x) > 0.65:
				faces[Vector3.RIGHT * signf(point.x)] = true
			if absf(point.z) > 0.85:
				faces[Vector3.BACK * signf(point.z)] = true
	t.eq("pressed plates read from every side of an oblong crate", faces.size(), 4)
	_ran.append("crate")
