extends SceneTree

const Cache := preload("res://src/world/cracked_cache.gd")
const Interactables := preload("res://src/world/interactables.gd")
const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const Board := preload("res://src/core/shift_board.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const Gear := preload("res://src/core/field_tools.gd")
const Intent := preload("res://src/movement/intent.gd")
const Profile := preload("res://src/core/profile.gd")
const Run := preload("res://src/core/run_state.gd")
const Shifts := preload("res://src/core/shift_variants.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("field_recovery_test")


func _initialize() -> void:
	_check_snapshots()
	_run.call_deferred()


func _check_snapshots() -> void:
	var run := Run.new()
	run.begin(ClassDef.by_id("pylon_engineer"))
	run.enter_stage(1)
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	_t.eq("An old run needs no tools field", Gear.active(run), [])
	_t.check("An unknown tool cannot be equipped", not Gear.fit(run, "bogus"))
	_t.check("A valid tool fits", Gear.fit(run, Gear.RELAY))
	run.enter_stage(3)
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	Gear.fit(run, Gear.BELLOWS)
	run.restore()
	_t.eq("Retry keeps earlier recoveries and rewinds the current claim", Gear.active(run), [Gear.RELAY])
	var resume := Run.new()
	_t.check("Tool state serializes with the stage", resume.from_entrance_doc(JSON.parse_string(JSON.stringify(run.to_entrance_doc()))))
	_t.eq("Continue carries equipped gear", Gear.active(resume), [Gear.RELAY])
	run.extra[Gear.RUN_KEY] = "pump_relay"
	_t.eq("Invalid tool data cannot issue a tool", Gear.active(run), [])


func _run() -> void:
	var game := Game.new()
	game.table = "park"
	game.test_mode = true
	root.add_child(game)
	await process_frame
	game.bot_driven = false
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	var profile = game.ctx.profile
	var interact = game.world.interact
	var run = game.run
	_t.check("Launch a fresh shift", game.flow.launch_from_title(ClassDef.by_id("pylon_engineer")))
	game.flow.take_start_pick(0)
	await physics_frame
	game.events.field_tool.emit(Gear.RELAY, "fit", Vector3.ZERO)
	_t.check("A sound alone cannot earn equipment", not Gear.recovered(profile, Gear.RELAY))
	game.bot_driven = true
	Gear.fit(run, Gear.RELAY)
	game.events.field_tool.emit(Gear.RELAY, "fit", Vector3.ZERO)
	_t.check("Bot equipment stays in the simulation", not Gear.recovered(profile, Gear.RELAY))
	Gear.restore(run, [])
	game.bot_driven = false
	var sounds := []
	game.events.field_tool.connect(func(id, phase, _at): sounds.append([id, phase]))
	var completed := 0
	for stage in range(1, 7):
		if stage != 1:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
		for frame in 4:
			await physics_frame
		var risks: Array = interact.devices.filter(func(d): return is_instance_valid(d) and "spec" in d and d.spec.has("risk"))
		_t.eq("Reachable high-value devices in stage %d" % stage, risks.size(), 2 if stage == 3 else 1)
		var world: int = game.ctx.stages.world_of(stage)
		var tool := Gear.for_world(world)
		for device in risks:
			var origin := String(device.id)
			var payload: Dictionary = device.spec.risk
			var cores := int(run.bonus_cores)
			var seat := Vector2(device.global_position.x, device.global_position.z)
			_t.check("The prize is on its marked site " + origin, seat.distance_to(payload.at) <= 0.01, str(seat))
			var gear_before := Gear.active(run)
			var new_tool := tool not in gear_before
			var picture = device.get_node_or_null("FieldTool")
			_t.eq("Only unfitted hardware is on display at " + origin, picture != null and picture.visible, new_tool)
			if new_tool and picture != null:
				var paint_count := 0
				for mesh in picture.find_children("*", "MeshInstance3D", true, false):
					for surface in mesh.mesh.get_surface_count():
						var mat = mesh.get_active_material(surface)
						if mat is StandardMaterial3D and not mat.emission_enabled:
							paint_count += 1
							_t.check("The paint survives import on " + tool, mat.vertex_color_use_as_albedo)
				_t.check("The fitted tool has a painted body", paint_count > 0)
			var front: Vector3 = device.global_basis.z
			game.player.reset_to(device.global_position + front * 38.0 + Vector3.UP)
			for tick in 3:
				device.show_prompt(false)
			if new_tool:
				_t.eq("The first pass names the prize", device.prompt.parts().title, Gear.ROWS[tool].name)
				_t.eq("One audible invitation each", sounds.count([tool, "find"]), 1)
				_t.check("The tool is visible before the turn", device.prompt.reach > 38.0)
			device.show_prompt(true)
			if payload.kind == "cursed_altar":
				var cost = "%d HP" % device.offer.cost
				_t.check("A hold cannot look like a tap", "Hold" in device.prompt.parts().title)
				var price: String = device.prompt.parts().title
				_t.check("The deal names both costs before payment", price.contains(cost) and price.to_lower().contains("curse"), price)
			if new_tool:
				_t.check("The move is explained at the device", String(device.prompt.parts().detail).contains(Gear.ROWS[tool].action))
			device.prompt.near = true
			_t.check("All offer lines fit the plate", device.prompt.text_width() <= device.prompt.shown_extent().x)
			interact.fired(device)
			_t.eq("Hearing a signal alone never pays " + origin, run.bonus_cores, cores)
			_t.eq("No gear before a decision at " + origin, Gear.active(run), gear_before)
			if payload.kind == "cursed_altar":
				game.player.reset_to(device.reach_point() + front * (Interactables.LOCK_REACH - 1.0))
				var need := int(device.offer.cost) + int(device.offer.floor)
				run.hp = need - 0.01
				device.show_prompt(interact.find_target() == device)
				_t.eq("At the altar the pilot sees how much hull is needed", device.prompt.parts().title, "Need %d HP" % need)
				_t.eq("No key offered below the hull limit", device.prompt.keycap, "")
				interact.fire(device)
				_t.check("Refusing a fatal price leaves the altar intact", not device.spent and run.bonus_cores == cores)
				game.player.reset_to(device.reach_point() + front)
				run.hp = need
				device.show_prompt(interact.find_target() == device)
				_t.check("At the exact minimum the hold is offered again", device.prompt.keycap != "" and device.ready_now())
				run.hp = run.max_hp
				var curses := int(run.curse_stacks())
				if stage == 1:
					await _ride_apron(game, device)
				else:
					_approach(game, device, 3.0)
					await _press(game, device)
				_t.check("The altar was paid for", device.spent and run.hp < run.max_hp)
				_t.eq("The curse lands once", run.curse_stacks(), curses + 1)
			else:
				await _open(game, device, payload)
				if device.offers.is_empty():
					_t.check("A player input opens " + origin, false)
					continue
				_t.eq("Opening the lid leaves the choice open", run.bonus_cores, cores)
				_t.eq("Looking at the choices cannot give equipment", Gear.active(run), gear_before)
				await _choice_labels(game, device, true)
				await _choice_labels(game, device, false)
				var left: Vector3 = device.to_global(Cache.PEDESTALS.front())
				left.y = game.ctx.terrain.height(left.x, left.z) + 1.03
				game.player.reset_to(left)
				for tick in 4:
					await physics_frame
				_t.check("Rolling over the left stand grants its part", device.spent and device.taken == device.offers[0] and device.taken in run.parts)
				game.hud.place_prompts(root.get_visible_rect().size, true)
				_t.check("Claiming clears the whole display", not game.hud.prompt_rects.keys().any(device.is_ancestor_of))
				if payload.kind == "double_core_cache":
					await _through(game, device)
				var parts: int = run.parts.size()
				device.take(0)
				_t.eq("Another contact cannot take the same part", run.parts.size(), parts)
			_t.check("Camp keeps the recovered tool from " + origin, Gear.recovered(profile, tool))
			if new_tool:
				game.progress.flush_pending_io()
				var reopened := Profile.new(profile.path)
				_t.check("A fresh boot remembers " + tool, reopened.load_profile() and Gear.recovered(reopened, tool))
			_t.eq("Only one tool per world after " + origin, Gear.active(run).size(), world)
			_t.check("The right tool works immediately at " + origin, Gear.fitted(run, tool))
			_t.eq("The paid action grants its core payload", run.bonus_cores, cores + int(payload.cores))
			interact.fired(device)
			_t.eq("Duplicate signals cannot farm cores", run.bonus_cores, cores + int(payload.cores))
			_t.eq("One answer for each new tool", sounds.count([tool, "fit"]), 1)
			for site in risks:
				var display = site.get_node_or_null("FieldTool")
				_t.check("A fitted tool disappears at every site", display == null or not display.visible)
			completed += 1
	_t.eq("All seven recoveries can complete in one run", completed, 7)
	_t.eq("All three tool identities fit", Gear.active(run), [Gear.RELAY, Gear.BELLOWS, Gear.REEL])
	game.flow.new_run()
	await physics_frame
	_t.eq("An unsigned new run starts without gear", Gear.active(run), [])
	profile.earn("waking_stilled", 1.0)
	profile.earn("highdraft_reached", 2.0)
	for row in Board.contract_offers():
		var id := Gear.for_world(row.world)
		_t.check("The shift can be signed for " + id, bool(game.sign_shift_contract(row.id).ok))
		var departure := Run.new()
		departure.begin(ClassDef.by_id("line_splicer"))
		Shifts.attach_run(departure, profile)
		_t.eq("Only the signed tool travels with another pilot", Gear.active(departure), [id])
		_t.eq("The signature is spent", Board.next_contract(profile), {})
	var signed: Dictionary = Board.contract_offers()[1]
	_t.check("Sign a Dig trip before the next departure", game.sign_shift_contract(signed.id).ok)
	game.flow.new_run()
	await physics_frame
	_t.eq("A real departure attaches the promised loan", Gear.active(run), [Gear.BELLOWS])
	_t.check("The loan travels with its weather", Shifts.has(run, signed.variant))
	game.flow.new_run()
	await physics_frame
	_t.eq("Borrowing does not grant permanent power", Gear.active(run), [])
	_t.eq("A new profile has a clean workshop", Gear.ROWS.keys().filter(func(id): return Gear.recovered(Profile.new(), id)), [])
	game.free()
	await process_frame
	quit(_t.verdict())


# Approach between the pool and east wall, independent of where the altar is placed.
func _ride_apron(game, device) -> void:
	var player = game.player
	var hz := Engine.physics_ticks_per_second
	player.reset_to(game.ctx.terrain.drop_point(38, 440, 1.07), Vector3.BACK * 26.0)
	game.camera.snap(Vector3.BACK)
	player.source.hold = {"move": Vector2.DOWN}
	var press := -1
	for tick in 3 * hz:
		await physics_frame
		if press < 0 and game.world.interact.target == device:
			press = tick + ceili(0.30 * hz)
		if tick == press:
			player.source.press = {"mount_pressed": true}
			player.source.hold.mount_held = true
		if player.shown_position().z >= 490.0:
			break
	player.source.hold.clear()
	_t.check("A moving hold fits the relay and clears the apron at speed",
		device.spent and player.shown_position().z >= 490.0 and player.planar_velocity().z > 18.0,
		"press %d, at %s, velocity %s" % [press, player.shown_position(), player.planar_velocity()])


func _through(game, device) -> void:
	var shell := device.get_node("CacheShell") as MeshInstance3D
	var shutter := shell.find_blend_shape_by_name("Open")
	_t.check("The painted back drops with its collider", shutter >= 0 and is_equal_approx(shell.get_blend_shape_value(shutter), 1.0))
	var axis: Vector3 = device.global_basis.z
	for pedestal in Cache.PEDESTALS:
		var start: Vector3 = device.to_global(Vector3(pedestal.x, 0.0, 20.0))
		start.y = game.ctx.terrain.height(start.x, start.z) + 1.03
		game.player.reset_to(start, -axis * 26.0)
		game.camera.snap(-axis)
		var speed := -1.0
		var progress := -20.0
		for tick in ceili(2.0 * Engine.physics_ticks_per_second):
			await physics_frame
			progress = -device.to_local(game.player.shown_position()).z
			if progress >= 8.0 and speed < 0:
				speed = -game.player.state.velocity.dot(axis)
			if progress >= 20.0:
				break
		_t.check("Keep rolling through %s lane %.0f" % [device.id, pedestal.x], speed >= 26.0 * 0.90 and progress >= 20.0,
			"Exit %.2f m/s, travelled %.2f m past the case" % [speed, progress])


func _choice_labels(game, device, front: bool) -> void:
	var heading: Vector3 = device.global_basis.z
	_approach(game, device, 6.0 if front else -10.0)
	game.camera.snap(-heading if front else heading, -0.18)
	for tick in 3:
		await physics_frame
	await process_frame
	game.hud.place_prompts(root.get_visible_rect().size, true)
	var labels := []
	for prompt in game.hud.prompt_rects:
		if device.is_ancestor_of(prompt):
			labels.append(prompt)
	labels.sort_custom(func(a, b): return a.position.x < b.position.x)
	var names: Array = labels.map(func(p): return p.parts().title)
	var expected: Array = device.offers.map(Parts.display_name)
	if not front:
		expected.reverse()
	var view := "%s from %s" % [device.id, "front" if front else "behind"]
	_t.eq("Read all three parts in shelf order at " + view, names, expected)
	for i in labels.size():
		var prompt = labels[i]
		var pick: String = device.offers[i if front else 2 - i]
		var action: String = Parts.offer_def(pick, game.run.parts).verb
		_t.check("See what the part does at " + view, action != "" and action in prompt.shown_lines(), str(prompt.shown_lines()))
		_t.check("The letters fit the case at " + view, prompt.text_width() <= prompt.size.x)
		if i > 0:
			_t.check("Painted edges clear each other at " + view, labels[i - 1].get_rect().end.x + 24.0 <= prompt.position.x)


func _approach(game, device, advance: float, speed := 0.0) -> void:
	var front: Vector3 = device.global_basis.z
	var at: Vector3 = device.global_position + front * advance
	at.y = game.ctx.terrain.height(at.x, at.z) + 1.03
	game.player.reset_to(at, -front * speed)
	game.camera.snap(-front)


func _press(game, device) -> void:
	game.player.source.hold["mount_held"] = true
	game.player.source.press["interact_pressed"] = true
	for tick in ceili(Interactables.HOLD_SECONDS * Engine.physics_ticks_per_second) + 3:
		await physics_frame
		if device.spent or ("offers" in device and not device.offers.is_empty()):
			break
	game.player.source.hold.clear()


func _open(game, device, payload: Dictionary) -> void:
	var player = game.player
	if payload.kind == "relic_vault":
		_approach(game, device, 28.0)
		await physics_frame
		var buoy = device.get_node_or_null("AnchorFlareBalloon")
		if not _t.check("%s can be opened from below" % device.id, buoy != null):
			return
		var camera = game.camera
		# A hand keeps the mark on the latch for a moment before it fires, while the sight settles after the turn up.
		var hold := ceili(0.1 * Engine.physics_ticks_per_second)
		var steady := 0
		for frame in 12 + hold:
			await process_frame
			var dir: Vector3 = camera.aim_origin().direction_to(buoy.global_position)
			camera.look(Vector2(0, (camera.pitch - asin(dir.y)) / camera.mouse_sensitivity))
			await physics_frame
			steady = steady + 1 if player.kit.aim.get("body") == buoy else 0
			if steady >= hold:
				break
		if not _t.check("%s has a clear shot up to the latch" % device.id, steady >= hold,
				"pitch %.1f° from %s to %s, saw %s" % [rad_to_deg(camera.pitch), camera.aim_origin(), buoy.global_position, player.kit.aim.get("body")]):
			return
		var tool := Gear.for_world(game.run.world)
		if not Gear.fitted(game.run, tool):
			game.hud.place_prompts(root.get_visible_rect().size, true)
			var lines: PackedStringArray = device.prompt.drawn_words()
			_t.check("Read the move before hooking " + device.id, Gear.ROWS[tool].action in lines, str(lines))
		player.source.press["harpoon_pressed"] = true
		player.source.hold["harpoon_held"] = true
		for tick in 4:
			await physics_frame
		player.source.hold.clear()
		player.release_grapple()
	else:
		_approach(game, device, 15.0, 26.0)
		for tick in ceili(0.6 * Engine.physics_ticks_per_second):
			await physics_frame
			if device.ready_now():
				break
		if not _t.check("%s has a clear run at the wall" % device.id, device.ready_now(), str(device.to_local(player.shown_position()))):
			return
		await _press(game, device)
		for tick in ceili(0.25 * Engine.physics_ticks_per_second):
			if device.to_local(player.shown_position()).z <= Cache.HALF_D - 1.0:
				break
			await physics_frame
		_t.check("Taking the entrance keeps the ball rolling", -player.state.velocity.dot(device.global_basis.z) >= 23.4)
	var picks: Array = device.offers
	_t.eq("Pick one of three at " + device.id, picks.size(), 3)
	_t.check("All three rewards change the build at " + device.id, picks.all(func(part): return Parts.is_high_impact(part)), str(picks))
	var relics := picks.filter(func(part): return Relics.is_relic(part))
	_t.eq("A usable pilot relic belongs to each vault", relics.size(), 1 if payload.kind == "relic_vault" else 0)
	_t.check("Every other choice is rare", picks.all(func(part): return Relics.is_relic(part) or Parts.rarity_of(part) == "rare"), str(picks))
