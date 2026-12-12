extends SceneTree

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
				run.hp = 1.0
				interact.fire(device)
				_t.check("Refusing a fatal price leaves the altar intact", not device.spent and run.bonus_cores == cores)
				run.hp = run.max_hp
				interact.fire(device)
				_t.check("The altar was paid for", device.spent and run.hp < run.max_hp)
			else:
				device.crumble()
				interact.fire(device)
				_t.eq("Opening the lid leaves the choice open", run.bonus_cores, cores)
				_t.eq("Looking at the choices cannot give equipment", Gear.active(run), gear_before)
				device.take(0)
				var parts: int = run.parts.size()
				device.take(0)
				_t.eq("Another contact cannot take the same part", run.parts.size(), parts)
			_t.check("Camp keeps the recovered tool from " + origin, Gear.recovered(profile, tool))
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
