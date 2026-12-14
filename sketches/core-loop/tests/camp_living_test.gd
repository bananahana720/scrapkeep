extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CampLayout := preload("res://src/world/camp_layout.gd")
const Banks := preload("res://src/world/camp_banks.gd")
const Crossing := preload("res://src/world/camp_crossing.gd")
const Airmail := preload("res://src/world/camp_airmail.gd")
const Delivery := preload("res://src/world/camp_delivery.gd")
const Fetch := preload("res://src/world/camp_fetch.gd")
const Pastimes := preload("res://src/world/camp_pastimes.gd")
const Trial := preload("res://src/world/camp_trial.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const TuneRows := preload("res://src/core/tune_rows.gd")
const T := preload("res://tests/support/t.gd")

# The living camp (W46-14, camp_hub.gd), on the real title's walk:
#   - every freed pilot but the one the gate launches stands round the fire pit, and nobody else does: a pilot the
#     profile has not freed is not there, and the gate's own pilot is the ball;
#   - a standing pilot is drawn only: no collider, no body, no area of their own, never in a target group, and the
#     camp's colliders are the ones it had before the crew came;
#   - each stands on the plaza, at their own spot;
#   - the ball rolling up to one puts their line on the caller plate (caller id and words from LoreRows.CAMP_QUIPS)
#     and sends pilot_quipped once a walk, however often the ball comes back; the next walk they speak again;
#   - the pilot who speaks turns their face (the model's -Z) to the ball; a new walk stands everyone facing the fire, and
#     a pilot not standing has a quip zone that does not listen;
#   - the B-sides the profile has found, and only those, stand as sleeves in the record bin by the jukebox, in the
#     order they were found, drawn as one MultiMesh each for the bins and the sleeves, from code-built meshes;
#   - a new walk picks up a change of gate pilot and a new B-side.

var _t := T.new("camp_living_test")
var _game
var _hub
var _said: Array = []


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _put(at: Vector3) -> void:
	_game.player.reset_to(at)
	_game.player.body().global_position = at
	await _physics(4)


# The ball set down 2.5 m from a pilot, on the plaza side.
func _beside(class_id: String) -> void:
	var figure: Node3D = _hub.crew_figure(class_id)
	var toward: Vector3 = _hub.root.global_position - figure.global_position
	toward.y = 0.0
	await _put(figure.global_position + toward.normalized() * 2.5 + Vector3.UP * 1.3)


# How square a figure faces a point once its turn has run out: the figure's face (-Z) against the way to the point, on
# the ground, 1 for dead on, -1 for its back.
func _faces(figure: Node3D, at: Vector3) -> float:
	var turn = figure.get_meta("turn") if figure.has_meta("turn") else null
	if turn is Tween and (turn as Tween).is_valid():
		(turn as Tween).custom_step(1.0)
	var face := -figure.global_basis.z
	var to := at - figure.global_position
	return Vector2(face.x, face.z).normalized().dot(Vector2(to.x, to.z).normalized())


func _away() -> void:
	await _put(_hub.spawn_position())


func _b_sides(count: int, skip := 0) -> Array:
	var out: Array = []
	for id in TuneRows.ids() + RadioTakes.take_ids():
		if String(RadioTakes.track(String(id)).get("tier", "")) == "b-side":
			if skip > 0:
				skip -= 1
				continue
			out.append(String(id))
			if out.size() == count:
				break
	return out


func _not_b_side() -> String:
	for id in TuneRows.ids() + RadioTakes.take_ids():
		if String(RadioTakes.track(String(id)).get("tier", "")) == "take":
			return String(id)
	return ""


func _check_gardens(gardens: Node3D) -> void:
	var solids := gardens.find_children("*", "CollisionObject3D", true, false) + gardens.find_children("*", "CollisionShape3D", true, false)
	_t.check("the ball rolls through beds, fans and gardeners", solids.is_empty(), str(solids))
	var counts := {}
	for view: MultiMeshInstance3D in gardens.find_children("*", "MultiMeshInstance3D", true, false):
		counts[String(view.name)] = view.multimesh.instance_count
		_t.eq("%s shares one mesh surface" % view.name, view.multimesh.mesh.get_surface_count(), 1)
	_t.eq("one bed per garden", counts.FlowerBeds, CampLayout.GARDENS.size())
	_t.eq("every windflower has a rotor", counts.Windflowers, CampLayout.WIND_FLOWERS.size())
	var residents := CampLayout.TENDERS.size() + CampLayout.PEN_CATCH.size()
	_t.eq("both crews tend the gardens and play catch", counts.Tinkers + counts.Pickers, residents)
	_t.eq("each resident has an animated arm", counts.Mittens, residents)
	var pickers := gardens.find_children("TeaPicker*", "MeshInstance3D", false, false)
	_t.eq("each hillside garden has a picker", pickers.size(), Banks.tea_gardens().size())
	for picker: MeshInstance3D in pickers:
		_t.check("distant tea pickers and mittens cull together", picker.visibility_range_end > 0.0 and
			picker.visibility_range_end == (picker.get_node("Mitten") as MeshInstance3D).visibility_range_end)
	var disc := gardens.get_node("FlyingDisc") as MeshInstance3D
	var skewer := gardens.get_node("Cook/Skewer") as MeshInstance3D
	var supper := gardens.get_node("FlyingSupper") as MeshInstance3D
	var silk := gardens.get_node("Rider1/Streamers") as MeshInstance3D
	_t.eq("three riders race on the bank", counts.BoardRace, 3)
	_t.eq("two cubs trade jumps", counts.Tumblers, 2)
	_t.eq("a bear on each picnic rug", counts.Dozers, counts.PicnicRugs)
	_t.eq("only the cook has a dozing guest", counts.Dozers, 1)
	_t.eq("ducklings follow the goose, nap, swim and referee", counts.Ducklings, 10)
	_t.eq("the bath has a single batch of splashes", counts.Spray, 15)
	_t.eq("each landing casts a trailing ring", counts.Ripples, 6)
	var waves := gardens.get_node("Ripples") as MultiMeshInstance3D
	var steam := gardens.get_node("Steam") as MultiMeshInstance3D
	var board := gardens.get_node("Springboard") as MeshInstance3D
	gardens.step(0.0, false)
	var rest := disc.position
	var cook_rest := skewer.transform
	var meal_rest := supper.transform
	var scarf_rest := silk.transform
	gardens.step(0.5, true)
	_t.eq("lapping rings follow moving swimmers", waves.multimesh.visible_instance_count, -1)
	_t.eq("the tea kettle steams", steam.multimesh.visible_instance_count, -1)
	_t.check("the cubs launch one another without a visitor", board.rotation.z > 0.2)
	_t.check("the disc arcs above the players", disc.position.y > rest.y + 1.0, str(disc.position))
	_t.check("the cook turns the skewer", skewer.transform != cook_rest)
	_t.check("the cook flips the catch above the spit", supper.position.y > meal_rest.origin.y + 1.0 and supper.basis.y.y < -0.5)
	_t.check("the silk trails the spinning hare", not silk.transform.is_equal_approx(scarf_rest))
	gardens.step(0.94, true)
	_t.check("the board tips to the other side", board.rotation.z < -0.1)
	_t.check("the other player catches the disc", disc.position.distance_to(rest) > 2.0 and disc.position.y < rest.y + 0.4, str(disc.position))
	gardens.step(0.94, false)
	_t.check("reduced motion parks the board", is_zero_approx(board.rotation.z))
	_t.eq("reduced motion settles the water", waves.multimesh.visible_instance_count, 0)
	_t.eq("reduced motion rests the kettle", steam.multimesh.visible_instance_count, 0)
	_t.check("reduced motion rests the disc and skewer", disc.position.is_equal_approx(rest) and skewer.transform.is_equal_approx(cook_rest))
	_t.check("reduced motion settles the scarf and supper", silk.transform.is_equal_approx(scarf_rest) and supper.transform.is_equal_approx(meal_rest))
	_check_crossing(gardens)
	_check_trades(gardens)
	_check_relay(gardens)
	_check_home(gardens)
	_check_skates(gardens)


func _check_crossing(gardens: Node3D) -> void:
	var local := CampLayout.ridge().affine_inverse()
	var porters := gardens.find_children("Porter*", "MeshInstance3D", true, false)
	_t.eq("five workers share the footpath", porters.size(), 5)
	for worker: MeshInstance3D in porters:
		var rest := worker.transform
		var travel := AABB(local * worker.position, Vector3.ZERO)
		for beat in 55:
			gardens.step(beat * 0.5, true)
			travel = travel.expand(local * worker.position)
		_t.check("%s crosses the plaza or carries letters over the ridge" % worker.name,
			(travel.position.x < -7 and travel.end.x > 13 and travel.end.z > 16) or
			(travel.position.z < -12 and travel.end.z > 22 and travel.end.y > 1.8), str(travel))
		gardens.step(28.0, false)
		_t.check("reduced motion parks %s" % worker.name, worker.transform.is_equal_approx(rest))


func _check_trades(gardens: Node3D) -> void:
	var routes := Crossing.CREW + Crossing.DEPOTS
	var stops := [CampLayout.ridge() * Crossing.KENNEL, (gardens.get_node("Cook") as Node3D).position,
		CampLayout.POST + Crossing.CLERK, CampLayout.QUAY + Crossing.CLERK, CampLayout.station_pose("moss") * Vector3(-1.4, 0, -1.17)]
	var hosts := [gardens.get_node("KennelTailor"), gardens.get_node("Cook")]
	var station := 0
	for index in routes.size():
		var row: Dictionary = routes[index]
		if not row.has("arrival"):
			continue
		var label := ("Porter" if index < Crossing.CREW.size() else "Runner") + str(index)
		var worker := gardens.get_node(label) as Node3D
		var parcel := gardens.get_node("Cargo" + str(index)) as MeshInstance3D
		var reply := gardens.get_node("Reply" + str(index)) as MeshInstance3D
		var parked := parcel.transform
		for hz: int in [60, 90, 120]:
			var start := ceili(row.arrival * hz)
			gardens.step(float(start) / hz, true)
			var feet := worker.position
			var home := reply.position
			var greeting: Basis = hosts[station].basis if station < hosts.size() else Basis.IDENTITY
			var peak := 0.0
			var still := true
			for tick in range(1, 2 * hz + 1):
				gardens.step(float(start + tick) / hz, true)
				peak = maxf(peak, parcel.position.y)
				still = still and feet.is_equal_approx(worker.position)
				if station < hosts.size() and tick == roundi(1.5 * hz):
					_t.check("%s gets a nod at %d Hz" % [label, hz], greeting.y.dot(hosts[station].basis.y) < 0.985)
			_t.check("%s stops and trades at %d Hz" % [label, hz], still and peak > home.y + 1.2 and
				parcel.mesh != reply.mesh and parcel.position.distance_to(stops[station]) < 1.9 and
				parcel.position.distance_to(home) < 0.5 and reply.position.distance_to(feet) < 1.45, str([feet, home, peak, parcel.position]))
			gardens.step(row.arrival + 5.0, true)
			_t.check("%s leaves with the reply" % label, worker.position.distance_to(feet) > 1.0 and
				reply.position.distance_to(worker.position) < 1.45 and parcel.position.distance_to(stops[station]) < 1.9)
			gardens.step(row.arrival + Crossing.VISIT + TAU / absf(row.rate), true)
			_t.check("%s keeps the same cargo across the loop" % label, parcel.position.distance_to(home) < 0.5 and reply.position.distance_to(feet) < 1.45)
			gardens.step(19.0, false)
			_t.check("reduced motion parks %s and its load" % label, parcel.transform.is_equal_approx(parked))
		station += 1
	_t.eq("the kitchen, kennel, balloon, quay and Moss trade supplies", station, stops.size())


func _check_relay(gardens: Node3D) -> void:
	var porter := gardens.get_node("Porter3") as Node3D
	var bundle := gardens.get_node("Cargo3") as MeshInstance3D
	var tailor := gardens.get_node("KennelTailor") as Node3D
	var tail := tailor.get_node("RingTail") as Node3D
	var line := gardens.get_node("StitchedLine") as MeshInstance3D
	var pennant := gardens.get_node("PawPennant") as MeshInstance3D
	var thread := (gardens.get_node("GoldThread") as MultiMeshInstance3D).multimesh
	var parked := bundle.transform
	for hz: int in [60, 90, 120]:
		gardens.step(7.9, true)
		var start := porter.position + Vector3.UP
		var stop := tailor.position + Vector3.UP
		gardens.step(7.95, true, porter.position + Vector3.UP * 3.2)
		gardens.step(7.99, true, porter.position + Vector3.UP * 3.2)
		_t.check("flying over the porter skips pickup at %d Hz" % hz, thread.visible_instance_count == 0 and bundle.position.distance_to(porter.position) < 1.4)
		var peak := 0.0
		var hop := 0.0
		var send := false
		var swish := tail.rotation.z
		for tick in 3 * hz + 1:
			var seconds := float(tick) / hz
			var visitor := start.lerp(stop, seconds * 0.5)
			gardens.step(8.0 + seconds, true, visitor)
			if seconds < 0.5:
				peak = maxf(peak, bundle.position.y)
			elif tick == hz:
				_t.check("a moving visitor carries the same parcel at %d Hz" % hz, bundle.visible and bundle.position.distance_to(visitor) < 2.2 and
					bundle.position.distance_to(porter.position) > 6 and not pennant.visible and not line.visible)
			elif seconds > 1.0 and bundle.visible and thread.visible_instance_count > 0:
				send = send or (bundle.position.y > 3 and bundle.position.distance_to(tailor.position) < 8)
			if pennant.visible:
				hop = maxf(hop, tailor.position.y - stop.y + 1.0)
		_t.check("both throws arc at %d Hz" % hz, peak > start.y + 1.3 and send, str([peak, start, send]))
		_t.check("the tailor catches, hops and waves the finished patch at %d Hz" % hz,
			pennant.visible and not bundle.visible and pennant.basis.x.length() > 0.9 and hop > 0.4 and
			pennant.position.distance_to(tailor.position) < 2.3 and absf(tail.rotation.z - swish) > 0.1, str([hop, pennant.position]))
		gardens.step(16.0, true, porter.position)
		gardens.step(16.2, true, stop)
		_t.check("the courier restocks after departure", not pennant.visible and bundle.visible and bundle.position.distance_to(porter.position) < 1.4)
		_t.check("the stitched line stays up after restock at %d Hz" % hz, line.visible and line.position.y > 5.9 and
			line.mesh.get_aabb().size.x > 12.0 and line.scale.y > 0.99)
		gardens.step(16.3, true, porter.position)
		gardens.step(16.5, true, porter.position)
		_t.check("the same walk supports another relay", thread.visible_instance_count > 0)
		gardens.step(16.6, false, porter.position)
		_t.check("leaving camp returns the bundle and clears the relay", bundle.visible and bundle.transform.is_equal_approx(parked) and
			not pennant.visible and not line.visible and thread.visible_instance_count == 0)


func _check_home(gardens: Node3D) -> void:
	var lamp := gardens.get_node("WelcomeLantern") as MeshInstance3D
	var glow := lamp.material_override as StandardMaterial3D
	var steam := gardens.get_node("IronSupper/Aroma0") as Node3D
	var cargo := gardens.get_node("SalvageCrate") as Node3D
	var stage := gardens.get_node("LoadingStage") as MeshInstance3D
	var crank := stage.get_node("HandCrank") as Node3D
	var gate := CampLayout.station_pose("gate")
	var deck := CampLayout.place(CampLayout.BARGE_AT, deg_to_rad(CampLayout.BARGE_YAW_DEG))
	for hz: int in [60, 90, 120]:
		gardens.step(0.0, false)
		_t.check("reduced motion parks the welcome and steam", not lamp.visible and not steam.visible)
		var peak := 0.0
		var rise := 0.0
		for tick in hz + 1:
			var age := float(tick) / hz
			gardens.step(age, true, gate * Vector3(0, 1, 13 if tick == 0 else 15))
			peak = maxf(peak, glow.emission_energy_multiplier)
			rise = maxf(rise, steam.position.y)
		_t.check("welcome pulses and holds across the edge at %d Hz" % hz, lamp.visible and peak > glow.emission_energy_multiplier * 2.0)
		_t.check("fragrant steam rises at %d Hz" % hz, steam.visible and rise > 1.5)
		gardens.step(1.1, true, gate * Vector3(0, 1, 18))
		_t.check("welcome fades away beyond the exit radius", not lamp.visible)
		var arrival: float = Crossing.DEPOTS[1].arrival
		gardens.step(arrival, true, CampLayout.QUAY)
		var pickup := cargo.position
		var handle := crank.basis
		var high := 0.0
		for tick in 11 * hz:
			gardens.step(arrival + float(tick) / hz, true, CampLayout.QUAY)
			high = maxf(high, cargo.position.y)
		var landed := deck.affine_inverse() * cargo.position
		_t.check("crank lifts quay salvage and leaves it on deck at %d Hz" % hz, pickup.distance_to(CampLayout.QUAY) < 0.3 and
			high > cargo.position.y + 1.4 and not crank.basis.is_equal_approx(handle) and is_equal_approx(landed.y, 4.0) and
			stage.mesh.get_aabb().grow(0.01).has_point(stage.transform.affine_inverse() * cargo.position), str([pickup, high, landed]))
	gardens.step(0.0, false)


func _check_skates(gardens: Node3D) -> void:
	var riders := gardens.find_children("Rider*", "MeshInstance3D", true, false)
	_t.eq("each deck has a rider", riders.size(), 3)
	for hz: int in [60, 90, 120]:
		var peaks := {}
		var landed := {}
		var recovered := {}
		for tick in 3 * hz:
			gardens.step(float(tick) / hz, true)
			for rider: MeshInstance3D in riders:
				var height := rider.position.y - CampLayout.TRACK.y
				if height > 1.2:
					peaks[rider.name] = maxf(height, peaks.get(rider.name, 0.0))
				elif peaks.has(rider.name) and rider.basis.y.length() < 0.68:
					landed[rider.name] = true
				elif landed.has(rider.name) and rider.basis.y.length() > 0.91:
					recovered[rider.name] = true
		_t.check("two high tricks and a low wheelie at %d Hz" % hz, peaks.size() == 3 and
			peaks.Rider0 > 2.4 and peaks.Rider1 > 2.4 and peaks.Rider2 < 1.7, str(peaks))
		_t.eq("all three compress and recover after landing at %d Hz" % hz, recovered.size(), 3)
		gardens.step(3.0, false)
		for rider: MeshInstance3D in riders:
			_t.check("reduced motion grounds %s" % rider.name, rider.position.y < CampLayout.TRACK.y + 0.5)


func _check_rally(gardens: Node3D) -> void:
	var wheels := (gardens.get_node("WheelSparks") as MultiMeshInstance3D).multimesh
	var spring := (gardens.get_node("SpringSparks") as MultiMeshInstance3D).multimesh
	var board := gardens.get_node("Springboard") as MeshInstance3D
	var ridge := CampLayout.ridge()
	var line := ridge * (CampLayout.START_LINE + Vector3.UP)
	var track := ridge * (CampLayout.TRACK + Vector3.UP)
	var seat := ridge * (CampLayout.SPRING + Vector3(2.35, 1.0, 0))
	for hz: int in [60, 90, 120]:
		gardens.step(0.0, true, line + Vector3.UP * 8.0)
		_t.eq("flying over the start skips the games", wheels.visible_instance_count + spring.visible_instance_count, 0)
		gardens.step(0.0, true, line)
		_t.check("the stripe starts both games at %d Hz" % hz, wheels.visible_instance_count > 0 and spring.visible_instance_count > 0)
		var tilt := 0.0
		for tick in range(1, 2 * hz + 1):
			var clock := float(tick) / hz
			gardens.step(clock, true, line + ridge.basis.z * (1.41 + sin(13.0 * clock) * 0.25))
			tilt = maxf(tilt, absf(board.rotation.z))
		_t.check("a stronger launch at %d Hz" % hz, tilt > 0.34, str(tilt))
		_t.eq("hovering at the line never repeats a rally", wheels.visible_instance_count + spring.visible_instance_count, 0)
		gardens.step(2.05, true, ridge.origin)
		gardens.step(2.1, true, track)
		_t.check("riding into the circuit starts just the race", wheels.visible_instance_count > 0 and spring.visible_instance_count == 0)
		gardens.step(4.1, true, seat)
		_t.check("rolling over a seat launches just the cubs", wheels.visible_instance_count == 0 and spring.visible_instance_count > 0)
		gardens.step(4.2, false, seat)
		_t.check("reduced motion cancels a rally", is_zero_approx(board.rotation.z) and spring.visible_instance_count == 0)


func _check_landmarks() -> void:
	var signs := {"camp_pet_pen": "BoneCanopy", "camp_launch_gate": "LaunchWings", "camp_fire_pit": "Stockpot"}
	for station in signs:
		var view := _hub.piece(station).get_node(signs[station]) as MeshInstance3D
		_t.check("%s has a single drawn landmark without new solids" % station,
			view.mesh.get_surface_count() == 1 and view.get_child_count() == 0)
	var hull := _hub.root.get_node("SleepingEngine") as StaticBody3D
	var ridge := _hub.root.get_node("PlayRidge") as StaticBody3D
	var circuit := _hub.root.get_node("OuterCircuit") as StaticBody3D
	_check_surface(hull)
	_check_surface(ridge)
	_check_surface(circuit)
	var bank := CampLayout.ridge().affine_inverse() * Transform3D(Basis.IDENTITY, CampLayout.FERN_BANK)
	for direction in [1.0, -1.0]:
		await _cross(hull, direction, 0.0, 26.0, 18.0)
		await _cross(ridge, direction, 0.0, 13.5, 2.5)
		for crown: Vector3 in [CampLayout.TRACK, CampLayout.SPRING]:
			await _cross(ridge, direction, crown.x, 13.5, crown.y + 0.7, Transform3D(Basis.IDENTITY, Vector3.BACK * crown.z))
		await _cross(ridge, direction, 0.0, 16.0, 6.7, bank)
		await _cross(circuit, direction, 0.0, 29.0, 7.2, Transform3D(Basis.IDENTITY, Vector3(0, 0, 218)))


func _check_crew() -> void:
	_game.screen_key(KEY_K)
	await _frames(5)
	for pilot in _game.flow.classes:
		_game.ctx.profile.unlock_pilot(String(pilot.id))
	_game.screen_key(KEY_K)
	await _frames(5)
	_t.eq("all unlocked pilots except the player have a place", _hub.crew_standing().size(), _game.flow.classes.size() - 1)
	var poses := {}
	for pilot in _game.flow.classes:
		var figure: Node3D = _hub.crew_figure(String(pilot.id))
		var kit: Node3D = figure.get_node_or_null(Pastimes.KITS[pilot.id][0]) if figure != null else null
		_t.check("%s has a personal pastime" % pilot.id, kit != null)
		if kit != null and figure.visible:
			poses[kit] = kit.transform
	for job in ["Spinner", "Smith", "Starter", "Scorer", "Drummer"]:
		var tool: Node3D = _hub.root.get_node("Evening/%s/Kit" % job)
		poses[tool] = tool.transform
	var waiting := poses.keys()
	for sample in 12:
		await _physics(roundi(Engine.physics_ticks_per_second * 0.25))
		for kit: Node3D in waiting.duplicate():
			if not kit.transform.is_equal_approx(poses[kit]):
				waiting.erase(kit)
		if waiting.is_empty():
			break
	for kit: Node3D in poses:
		_t.check("%s works away from the ball" % kit.get_parent().name, not waiting.has(kit))


func _check_entries() -> void:
	var lane = _hub.root.get_node("CampSkee")
	var trial = _hub.root.get_node("CampTrial")
	var yard = _hub.root.get_node("CampSandbox")
	var evening: Node3D = _hub.root.get_node("Evening")
	var initial_hz := Engine.physics_ticks_per_second
	_game.player.source.hold = {"move": Vector2(0, 1)}
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var post: Vector3 = _hub.root.to_global(CampLayout.POST + Vector3(0, 1.05, 5.8))
		_game.camera.snap(Vector3.FORWARD)
		_game.player.reset_to(post, Vector3.FORWARD * 18.0)
		await _physics(roundi(hz * 0.32))
		_t.check("collecting mail at %d Hz keeps the ball rolling" % hz,
			evening.get_node("MailRun/Satchel").visible and _game.player.planar_velocity().dot(Vector3.FORWARD) > 12.0)
		var heading: Vector3 = -_hub.piece("camp_skee_lane").global_basis.z
		_game.camera.snap(heading)
		_game.player.reset_to(_hub.socket("camp_skee_lane", "interact").origin, heading * 14.0)
		await _physics(3)
		lane.start_game()
		await _physics(3)
		_t.check("rolling serve at %d Hz" % hz, _game.player.planar_velocity().dot(heading) > 10.0)
		lane.land("cup_20")
		await _physics(4)
		_t.check("a cup lifts the juggler", evening.get_node("Scorer").position.y > 0.1)
		lane.end_game(true)
		heading = -_hub.piece("camp_trial_track").global_basis.z
		_game.camera.snap(heading)
		_game.player.reset_to(_hub.socket("camp_trial_track", "start").origin - heading * 2.5, heading * 14.0)
		await _physics(3)
		trial.arm()
		await _physics(3)
		_t.check("rolling trial at %d Hz" % hz, _game.player.planar_velocity().dot(heading) > 10.0 and trial.run.state == Trial.State.ARMED)
		await _physics(roundi(hz * 0.3))
		_t.check("crossing the line starts the lap and lifts the starter", trial.run.state == Trial.State.RUNNING and evening.get_node("Starter").position.y > 0.1)
		trial.abort()
		yard.trigger_pad("verb_switch_shield")
		await _physics(4)
		_t.check("hitting a pad starts a drum solo", evening.get_node("Drummer").position.y > 0.1)
	_game.player.source.hold = {}
	Engine.physics_ticks_per_second = initial_hz


func _check_surface(hull: StaticBody3D) -> void:
	var shapes := hull.find_children("*", "CollisionShape3D", true, false)
	_t.eq("%s has no extra colliders on its decorations" % hull.name, shapes.size(), 1)
	var shell := hull.get_node("RollableShell") as MeshInstance3D
	var faces := (shapes[0].shape as ConcavePolygonShape3D).get_faces()
	_t.check("the ball rides the drawn surface of %s" % hull.name, faces == shell.mesh.get_faces())
	var least_up := 1.0
	for index in range(0, faces.size(), 3):
		var across := faces[index + 1] - faces[index]
		var forward := faces[index + 2] - faces[index]
		least_up = minf(least_up, forward.cross(across).normalized().y)
	_t.check("no wall, lip or inverted plate on %s" % hull.name, least_up > 0.35, str(least_up))


func _cross(hull: StaticBody3D, direction: float, lane: float, reach: float, climb: float, offset := Transform3D.IDENTITY) -> void:
	var course := hull.global_transform * offset
	var heading := course.basis.z * direction
	var entry_speed: float = _game.player.tuning.f("cruise")
	_game.camera.snap(heading)
	_game.player.source.hold = {"move": Vector2(0, 1)}
	_game.player.reset_to(course * Vector3(lane, 1.05, -reach * direction), heading * entry_speed)
	var highest := 0.0
	var position := Vector3.ZERO
	for tick in 6 * Engine.physics_ticks_per_second:
		await physics_frame
		position = course.affine_inverse() * _game.player.shown_position()
		highest = maxf(highest, position.y)
		if position.z * direction > reach - 1.0:
			break
	_game.player.source.hold = {}
	var speed: float = _game.player.planar_velocity().dot(heading)
	var route := "%s at %.1f from %s" % [hull.name, lane, heading]
	_t.check("a rolling approach climbs %s" % route, highest > climb, str(highest))
	_t.check("the far side carries momentum: %s" % route, position.z * direction > reach - 1.0 and speed > 8.0, "%s at %.1f m/s" % [position, speed])


func _check_fetch() -> void:
	var pen: Transform3D = _hub.piece("camp_pet_pen").transform
	var yard := Node3D.new()
	var dog: Node3D = _hub.piece("camp_pet").duplicate()
	var toy: Node3D = _hub.piece("camp_toy_ball").duplicate()
	yard.add_child(dog)
	yard.add_child(toy)
	var fetch := Fetch.new(pen, dog, toy)
	var bubble := yard.get_node("PlayFetch") as MeshInstance3D
	var paper := bubble.material_override as StandardMaterial3D
	_t.check("the billboard preserves a small throw icon", paper.billboard_keep_scale and bubble.scale.x < 0.7)
	var ground := _hub.piece("camp_pet_pen").get_node("FetchYard") as MeshInstance3D
	_t.check("the yard and sill are a single painted surface", ground.mesh.get_surface_count() == 1 and ground.get_child_count() == 0)
	var home := dog.transform
	var parked := toy.position
	var mouth := dog.get_node("Sockets/mouth") as Node3D
	for piece in [dog, toy, _hub.piece("camp_toy_wrench"), _hub.piece("camp_toy_tire")]:
		_t.check("%s never snags a ball" % piece.name, piece.find_children("*", "CollisionShape3D", true, false).is_empty())
	for hz in [60, 90, 120]:
		var highest := 0.0
		var visitor := pen * Vector3(0, 1, 2)
		for tick in hz:
			fetch.step(1.0 / hz, float(tick) / hz, visitor, true)
			highest = maxf(highest, dog.position.y)
		var beside := pen.affine_inverse() * dog.position
		_t.check("the dog bounds alongside at %d Hz" % hz, highest > 0.62 and absf(beside.x) > 2.5 and absf(beside.z - 2.0) < 1.5, str(beside))
		_t.check("the toy follows the muzzle", toy.position.distance_to(dog.transform * mouth.position) < 0.35)
		var held := true
		for tick in 3 * hz:
			fetch.step(1.0 / hz, 1.0 + float(tick) / hz, visitor, true)
			held = held and bubble.visible and not fetch.fetching() and toy.position.distance_to(dog.transform * mouth.position) < 0.35
		_t.check("the invitation waits for input at %d Hz" % hz, held and dog.basis.z.normalized().dot(dog.position.direction_to(visitor)) > 0.9)
		var cue := pen.affine_inverse() * bubble.position
		_t.check("the throw icon sits outside the dog, away from the door", absf(cue.x) > absf(beside.x) + 0.9 and cue.x * beside.x > 0.0)
		fetch.throw_ball(visitor)
		_t.check("the bubble clears on a throw", fetch.fetching() and not bubble.visible)
		var leap := 0.0
		var gap := 0.0
		var reach := 0.0
		var handoff := INF
		for tick in 2 * hz:
			fetch.step(1.0 / hz, 4.0 + float(tick) / hz, visitor, true)
			if tick == hz:
				fetch.throw_ball(visitor)
			handoff = minf(handoff, toy.position.distance_to(visitor + Vector3.UP * 1.35))
			leap = maxf(leap, dog.position.y - home.origin.y)
			gap = maxf(gap, toy.position.distance_to(dog.transform * mouth.position))
			reach = maxf(reach, absf((pen.affine_inverse() * dog.position).x))
		_t.check("the dog catches the toy inside the fence at %d Hz" % hz, gap > 2.0 and leap > 1.0 and reach > 5.0 and reach < 5.6, str([gap, leap, reach]))
		_t.check("the throw starts at the player", handoff < 0.13, str(handoff))
		_t.check("the dog returns the toy at %d Hz" % hz, bubble.visible and toy.position.distance_to(dog.transform * mouth.position) < 0.35
			and dog.position.distance_to(pen * beside) < 0.3)
		fetch.step(0.1, 6.1, pen * Vector3(0, 1, 12), true)
		_t.check("the offer holds at the approach boundary", bubble.visible)
		fetch.step(1, 4.0, pen * Vector3(0, 1, 21), true)
		_t.check("the bubble goes away before the dog heads home", not bubble.visible and not toy.position.is_equal_approx(parked))
		fetch.step(1, 5.0, pen * Vector3(0, 1, 24), true)
		_t.check("leaving returns both to their starting spots", dog.position.is_equal_approx(home.origin) and toy.position.is_equal_approx(parked))
		fetch.step(1, 6.0, visitor, true)
		fetch.throw_ball(visitor)
		fetch.step(0.1, 6.1, visitor, true)
		fetch.step(0.32, 6.42, visitor, true)
		fetch.step(0, 6.42, visitor, false)
		_t.check("reduced motion rests the dog and toy", dog.transform.is_equal_approx(home) and toy.position.is_equal_approx(parked))
	yard.free()


func _check_post() -> void:
	var post := Airmail.new()
	var yard := Node3D.new()
	post.build(yard)
	var basket := yard.get_node("AirPost") as Node3D
	var home := basket.transform
	for hz: int in [60, 90, 120]:
		for tick in 2 * hz:
			post.step(1.0 / hz, float(tick) / hz, CampLayout.POST, true)
		_t.check("the basket lifts clear at %d Hz" % hz, basket.position.y > home.origin.y + 6.0, str(basket.position))
		for tick in 2 * hz:
			post.step(1.0 / hz, 2.0 + float(tick) / hz, Vector3.ZERO, true)
		post.step(0.0, 0.0, Vector3.ZERO, true)
		_t.check("the post settles back at %d Hz" % hz, basket.transform.is_equal_approx(home))
		post.step(2.0, 2.0, CampLayout.POST, true)
		post.step(0.0, 2.0, CampLayout.POST, false)
		_t.check("reduced motion parks the basket", basket.transform.is_equal_approx(home))
	yard.free()


func _check_delivery() -> void:
	var yard := Node3D.new()
	var delivery := Delivery.new()
	delivery.build(yard)
	var mail := yard.get_node("MailRun")
	var packet := mail.get_node("Satchel") as MeshInstance3D
	var arrow := mail.get_node("MailArrow") as MeshInstance3D
	var stars := (mail.get_node("Postmark") as MultiMeshInstance3D).multimesh
	var cart := mail.get_node("Sled") as MeshInstance3D
	var rest := cart.transform
	var stops := [CampLayout.POST, CampLayout.QUAY, CampLayout.MARKET]
	_t.check("nothing along the post road snags a ball", mail.find_children("*", "CollisionObject3D", true, false).is_empty())
	for start in stops.size():
		var hz: int = [60, 90, 120][start]
		delivery.reset()
		var at: Vector3 = stops[start] + Vector3.UP
		var goal: Vector3 = stops[(start + 1) % stops.size()]
		var wrong: Vector3 = stops[(start + 2) % stops.size()] + Vector3.UP
		delivery.step(0.0, at + Vector3.UP * 6.0, true)
		_t.check("flying over a stop cannot collect a parcel", not packet.visible)
		for tick in hz:
			delivery.step(float(tick) / hz, at + Vector3.RIGHT * (30.0 * tick / hz - 12.0), true)
		_t.check("a fast pass starts the route at %d Hz" % hz, packet.visible and arrow.visible and cart.transform != rest)
		delivery.step(1.0, wrong, true)
		_t.check("a skipped stop never signs for another's parcel", arrow.basis.z.dot(wrong.direction_to(goal)) > 0.99)
		delivery.step(2.0, goal + Vector3.UP, false)
		_t.check("reduced motion keeps the objective but rests the crews", packet.visible and stars.visible_instance_count == 0 and cart.transform == rest)
		delivery.step(3.0, wrong, true)
		delivery.step(4.0, at, true)
		_t.check("a round trip signs off with a full burst", not packet.visible and not arrow.visible and stars.visible_instance_count == stars.instance_count)
		for tick in 2 * hz:
			delivery.step(4.0 + float(tick) / hz, at + Vector3.RIGHT * (3.8 + 0.32 * sin(tick)), true)
		_t.check("hovering on the lip cannot rearm mail", not packet.visible and stars.visible_instance_count == 0)
		delivery.step(6.1, at + Vector3.RIGHT * 7, true)
		delivery.step(6.2, at, true)
		_t.check("a new pass starts another delivery", packet.visible)
	delivery.reset()
	_t.check("leaving camp clears the carried letter", not packet.visible and not arrow.visible and stars.visible_instance_count == 0)
	yard.free()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	await _frames(5)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_hub = _game.camp_hub
	var profile = _game.ctx.profile
	profile.unlock_pilot("runner_gunner")
	profile.unlock_pilot("tally")
	var found := _b_sides(3)
	var other := _not_b_side()
	_t.check("the catalogue has b-sides and a take to plant", found.size() == 3 and other != "", "%s / %s" % [found, other])
	profile.hear_tune(found[0])
	profile.hear_tune(other)
	profile.hear_tune(found[1])
	profile.hear_tune(found[2])
	_hub.pilot_quipped.connect(func(speaker: String, row_id: String, words: String): _said.append([speaker, row_id, words]))

	_game.screen_key(KEY_K)
	await _frames(5)
	_t.check("K enters the walk", _hub.walking and _hub.built, "")
	var gardens: Node3D = _hub.root.get_node("WindGardens")
	_check_gardens(gardens)
	_check_rally(gardens)
	var evening: Node3D = _hub.root.get_node("Evening")
	var lights: int = _hub.light_count
	_t.check("the trial road has an air post and a running spillway", evening.has_node("AirPost/Silk") and evening.has_node("Spillway"))
	_t.check("the skyline and starting line are scenery only", evening.find_children("*", "CollisionObject3D", true, false).is_empty())
	for station in ["Race", "Flight", "Pool", "Picnic", "Porch", "Supper"]:
		var light := evening.get_node_or_null(station) as OmniLight3D
		_t.check("%s has its own pool of light" % station, light != null and light.is_visible_in_tree() and not light.shadow_enabled)
	_t.check("the evening keeps the light budget", lights <= _hub.MAX_LIGHTS, str(lights))
	_check_fetch()
	_check_post()
	_check_delivery()
	var flying = _game.gate_pilot()
	_t.eq("the gate launches Sable on this profile", String(flying.id), "pylon_engineer")
	var standing: Array = _hub.crew_standing()
	standing.sort()
	_t.eq("the freed pilots stand, and not the one the gate launches", standing, ["runner_gunner", "tally"])
	_t.check("a pilot not yet freed is not built", _hub.crew_figure("demolitions_caster") == null and not _hub.zone_ids().has("crew_demolitions_caster"), "")

	# Drawn only: no collider, no body, no area under a figure; no target group; the camp's colliders are its own.
	for id in ["runner_gunner", "tally"]:
		var figure: Node3D = _hub.crew_figure(id)
		var solids := figure.find_children("*", "CollisionObject3D", true, false) + figure.find_children("*", "CollisionShape3D", true, false)
		_t.check("%s has no collider, body or area" % id, solids.is_empty(), str(solids))
		var grouped := ([figure] + figure.find_children("*", "", true, false)).filter(func(n: Node): return not n.get_groups().is_empty())
		_t.check("%s is in no group (never a target)" % id, grouped.is_empty(), str(grouped.map(func(n): return n.get_groups())))
		var to_hub: Transform3D = _hub.root.global_transform.affine_inverse()
		var foot := INF
		for view: MeshInstance3D in figure.find_children("*", "MeshInstance3D", true, false):
			foot = minf(foot, (to_hub * view.global_transform * view.mesh.get_aabb()).position.y)
		var top: float = _hub.plaza_top(Vector2(figure.position.x, figure.position.z))
		_t.check("%s stands on the plaza" % id, absf(foot - top) < 0.02, "foot %.3f, plaza %.3f" % [foot, top])
		var index: int = _game.flow.classes.map(func(d): return String(d.id)).find(id)
		var spot: Vector3 = _hub.crew_spot(index)
		_t.check("%s stands at their own spot" % id, Vector2(figure.position.x, figure.position.z).distance_to(Vector2(spot.x, spot.z)) < 0.01, str(figure.position))
	for shape: CollisionShape3D in _hub.root.find_children("*", "CollisionShape3D", true, false):
		var path := String(_hub.root.get_path_to(shape))
		if path.begins_with("Crew_") or path.contains("Records"):
			_t.check("no collider under the crew or the records", false, path)

	# The quip: the ball rolls up to Rivet.
	await _beside("runner_gunner")
	await _frames(2)
	var rivet := LoreRows.camp_quip("runner_gunner")
	_t.eq("Rivet's caller id is on the plate", _hub.quip_caller(), "rivet")
	_t.eq("the plate shows Rivet's line for this walk", _hub.quip_words(), LoreRows.camp_quip_text(rivet, _hub.walks))
	_t.check("the line is one of Rivet's", (rivet["text"] as Array).has(_hub.quip_words()), _hub.quip_words())
	_t.eq("pilot_quipped hands out the caller id, the row and the words", _said, [["rivet", "camp.quip.rivet", _hub.quip_words()]])
	_t.check("the plate is the caller plate, in Rivet's colour", _hub._quip_tile.speaker == "rivet" and _hub._quip_tile.visible, "")
	_t.check("Rivet turns to face the ball (a pilot model's face is its -Z)", _faces(_hub.crew_figure("runner_gunner"), _game.player.body().global_position) > 0.99,
		"%.3f" % _faces(_hub.crew_figure("runner_gunner"), _game.player.body().global_position))
	await _away()
	await _beside("runner_gunner")
	_t.eq("once a walk: coming back says nothing new", _said.size(), 1)
	await _beside("tally")
	_t.eq("Tally speaks too", _said.size() == 2 and _said[1][0] == "tally", true)
	var fire: Vector3 = _hub.root.global_transform * CampLayout.at(_hub.CREW_FIRE[0], _hub.CREW_FIRE[1])
	_t.check("Tally faces the ball, not the fire, after the turn", _faces(_hub.crew_figure("tally"), _game.player.body().global_position) > 0.99, "")
	_hub._process(30.0)
	if _hub._quip_tween != null and _hub._quip_tween.is_valid():
		_hub._quip_tween.custom_step(_hub.QUIP_FADE_S + 0.1)
	await _frames(1)
	_t.eq("the plate goes after its time", _hub.quip_words(), "")

	# The records.
	_t.eq("the bin holds the found b-sides, in the order found, and no take", _hub.shelved_records(), found)
	var records: Node3D = _hub.piece("moss_jukebox").get_node("Records")
	var sleeves := records.get_node("Sleeves") as MultiMeshInstance3D
	var bins := records.get_node("Bins") as MultiMeshInstance3D
	_t.eq("one sleeve a b-side, in one MultiMesh", sleeves.multimesh.instance_count, 3)
	_t.eq("one bin", bins.multimesh.instance_count, 1)
	_t.check("sleeve and bin are code-built meshes, not primitives", sleeves.multimesh.mesh is ArrayMesh and bins.multimesh.mesh is ArrayMesh, "")
	# A headless run keeps no MultiMesh colours, so the inks are read where the hub picks them.
	for ink: Color in _hub.SLEEVE_INKS:
		_t.check("a sleeve ink is no purple (ruling ci)", ink.s < 0.15 or ink.h * 360.0 < 300.0 or ink.h * 360.0 > 330.0, ink.to_html())
	var inked := true
	for id in found:
		inked = inked and _hub.SLEEVE_INKS.has(_hub.sleeve_ink(id)) and _hub.sleeve_ink(id) == _hub.sleeve_ink(String(id) + "")
	_t.check("a sleeve's colour is its id's pick of the inks, the same every time", inked, "")

	# A new walk: Rivet flew last, so the gate launches Rivet and Sable stands; a new b-side joins the bin.
	_game.screen_key(KEY_K)
	await _frames(3)
	_t.check("K leaves the walk", not _hub.walking, "")
	_t.check("evening lights and skyline stay out of the title", not evening.visible)
	profile.set_last_pilot("runner_gunner")
	var fourth: String = _b_sides(1, 3)[0]
	profile.hear_tune(fourth)
	var walks_before: int = _hub.walks
	_game.screen_key(KEY_K)
	await _frames(5)
	_t.check("the second walk reuses the lights", evening.is_visible_in_tree() and _hub.light_count == lights)
	standing = _hub.crew_standing()
	standing.sort()
	_t.eq("the next walk stands the crew round the new gate pilot", standing, ["pylon_engineer", "tally"])
	_t.check("a new walk starts with the crew facing the fire again", _faces(_hub.crew_figure("tally"), fire) > 0.99
		and _faces(_hub.crew_figure("pylon_engineer"), fire) > 0.99, "%.3f" % _faces(_hub.crew_figure("tally"), fire))
	_t.check("the hidden pilot's quip zone stops listening, the standing ones listen",
		not (_hub._zones["crew_runner_gunner"]["area"] as Area3D).monitoring and (_hub._zones["crew_tally"]["area"] as Area3D).monitoring
		and (_hub._zones["crew_pylon_engineer"]["area"] as Area3D).monitoring, "")
	_t.eq("the walk count steps", _hub.walks, walks_before + 1)
	_t.eq("the next walk reuses the same gardens", _hub.root.get_node("WindGardens"), gardens)
	_t.eq("the new b-side joins the bin", _hub.shelved_records(), found + [fourth])
	_t.eq("four sleeves", sleeves.multimesh.instance_count, 4)
	await _beside("tally")
	_t.check("a new walk, a new line", _said.size() == 3 and _said[2][0] == "tally"
		and _said[2][2] == LoreRows.camp_quip_text(LoreRows.camp_quip("tally"), _hub.walks), str(_said))
	await _check_crew()
	await _check_entries()
	await _check_landmarks()
	quit(_t.verdict())
