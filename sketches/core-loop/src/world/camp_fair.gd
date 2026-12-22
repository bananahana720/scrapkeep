extends "res://src/world/camp_salvage_mesh.gd"

const Layout := preload("res://src/world/camp_fair_layout.gd")
const POPPY := Color("fa5339")
const COPPER := Color("ae4d32")
const SEA := Color("147590")
const FUR := Color("897482")
const SCARVES := [ENAMEL, POPPY, BRASS, SEA, Color("db70ac"), Color("78ad43"), Color("997adf")]
const CHEER_SECONDS := 1.25

var _keepers := {}
var _clock := 0.0


func build(parent: Node3D, root: Node3D) -> void:
	var radio := Layout.station_pose("settings")
	var workshop := Layout.station_pose("moss")
	var track := Layout.place(Layout.TRIAL_AT + Vector3(-16, 0, 8), -PI * 0.5)
	var yard := Layout.place(Layout.SANDBOX_AT + Vector3(21.5, 0, 0), PI * 0.5)
	var lane := Layout.station_pose("skee")
	_begin()
	_gramophone(radio)
	_trophy(Layout.station_pose("achieve"))
	_team_colours(Layout.station_pose("lockers"))
	_sails(Layout.place(Layout.BARGE_AT, deg_to_rad(Layout.BARGE_YAW_DEG)))
	for side: float in [-1.0, 1.0]:
		var post := track.translated_local(Vector3(side * 5.72, 0, 8.6))
		_turned(post.origin, Basis.IDENTITY, [[-0.16, 0.42, INK], [1, 0.28, LEATHER], [1.25, 0.15, BRASS],
			[7.68, 0.11, CREAM], [7.89, 0.22, POPPY], [8.19, 0, BRASS]], 8)
		for band in 6:
			var tip := 7.61 - 0.99 * band
			var front := post * Vector3(0, tip, 0)
			var edge := post * Vector3(side * (2.66 - 0.24 * band), tip - 0.28, 0.42)
			var ink := CREAM if band in [1, 4] else POPPY
			_panel(front + Vector3.DOWN, edge + Vector3.DOWN, edge, front, ink.darkened(0.25), ink)
		var marker := lane * Vector3(side * 4.12, 0, -1.28)
		_turned(marker, Basis.IDENTITY, [[0, 0.66, INK], [1.15, 0.51, ENAMEL], [1.44, 0.62, BRASS], [1.5, 0, LEATHER]], 8)
		_oval(marker + Vector3.UP * 2.03, Vector3.ONE * 0.68, CREAM, 10)
	var spinner := radio.translated_local(Vector3(3.33, 0, 1.85))
	var drummer := yard.translated_local(Vector3(4.14, 0, 0.8))
	var smith := workshop.translated_local(Vector3(-3.86, 0, 3.36))
	for table: Transform3D in [spinner, drummer, smith]:
		var at := table * Vector3(0, 0, 1.17)
		_turned(at, Basis.IDENTITY, [[0, 0.77, INK], [0.13, 0.88, BRASS], [0.3, 0.77, SEA], [1.04, 0.9, POPPY],
			[1.11, 0.96, BRASS], [1.21, 0.96, LEATHER], [1.23, 0, CREAM if table == drummer else INK]], 12)
	for ring in 3:
		var stack := smith * Vector3(-1.88, ring * 0.63, 1.26)
		_turned(stack, Basis.IDENTITY, [[0, 0.73, INK], [0.17, 0.94, SEA], [0.46, 0.94, INK], [0.64, 0.72, LEATHER],
			[0.64, 0.47, BRASS], [0, 0.47, INK]], 10)
	var furniture := _mount(parent, "NightMarket", _finish())
	furniture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_keeper(parent, "Spinner", spinner, POPPY, 3.9)
	_keeper(parent, "Smith", smith, BRASS, 2.6)
	_keeper(parent, "Starter", track.translated_local(Vector3(4.25, 0, 7.58)), CREAM, 2.0)
	_keeper(parent, "Drummer", drummer, ENAMEL, 5.4)
	_keeper(parent, "Scorer", lane.translated_local(Vector3(-4.2, 0, 0.62)), SEA, 2.9)
	for row: Array in [["CampTrial", "lap_started", "Starter"], ["CampSkee", "scored", "Scorer"], ["CampSandbox", "pad_hit", "Drummer"]]:
		var game := root.get_node_or_null(row[0])
		if game != null:
			game.connect(row[1], _cheer.bind(row[2]))
	step(0.0, false)


func _gramophone(pose: Transform3D) -> void:
	var base := pose * Vector3(-2.8, 0, -0.26)
	_turned(base, Basis.IDENTITY, [[-0.15, 1.21, LEATHER], [0.22, 1.38, BRASS], [0.49, 1.18, COPPER],
		[1.36, 1.12, LEATHER], [1.44, 1.19, BRASS], [1.5, 0.48, SEA], [2.1, 0.39, ENAMEL]], 10)
	var horn := pose.basis * Basis(Vector3.BACK, 0.55) * Basis(Vector3.RIGHT, 0.86)
	_turned(base + Vector3.UP * 2.0, horn, [[-0.26, 0.37, SEA], [0.57, 0.57, BRASS], [1.71, 0.79, COPPER],
		[2.53, 1.42, BRASS], [3.12, 2.33, COPPER], [3.29, 2.44, BRASS], [3.41, 2.34, CREAM], [3.29, 2.17, BRASS],
		[2.41, 1.17, POPPY], [1.39, 0.52, LEATHER], [1.14, 0, INK]], 12)


func _trophy(pose: Transform3D) -> void:
	var base := pose * Vector3(0, 6.32, -0.26)
	_turned(base, Basis.IDENTITY, [[-0.32, 1.41, LEATHER], [0.35, 1.12, BRASS], [0.56, 0.41, COPPER],
		[1.31, 0.4, BRASS], [1.54, 1.28, COPPER], [2.68, 1.89, BRASS], [3.57, 2.04, CREAM], [3.71, 2.19, BRASS],
		[3.85, 2.12, CREAM], [3.82, 1.87, COPPER], [2.51, 1.48, LEATHER], [1.62, 0, INK]], 12)
	for side: float in [-1.0, 1.0]:
		var handle := base + pose.basis * Vector3(side * 1.93, 2.52, 0)
		_turned(handle, pose.basis * Basis(Vector3.RIGHT, PI * 0.5), [[-0.17, 1.07, COPPER], [0.17, 1.07, BRASS],
			[0.17, 0.74, CREAM], [-0.17, 0.74, COPPER], [-0.17, 1.07, BRASS]], 10)


func _team_colours(pose: Transform3D) -> void:
	for slot in SCARVES.size():
		var angle := (slot - 3) * 3.4 / 30.0
		var top := pose * Vector3(27.25 * sin(angle), 4.79, 30 - 27.25 * cos(angle))
		var width := pose.basis.x.rotated(Vector3.UP, -angle) * 0.87
		var ink: Color = SCARVES[slot]
		var stripe := top + Vector3.DOWN * 1.18
		_panel(top - width, top + width, stripe + width, stripe - width, ink, ink.darkened(0.15))
		for mark in 1 + slot % 3:
			var first := top + Vector3.DOWN * (0.25 + 0.28 * mark) + pose.basis.z * 0.03
			var end := first + Vector3.DOWN * 0.13
			_panel(first - width, first + width, end + width, end - width, CREAM, BRASS)
		var tip := stripe + Vector3.DOWN * (0.84 if slot % 2 else 0.55) + pose.basis.z * 0.27
		_panel(stripe - width, stripe + width, tip, tip, ink.darkened(0.15), ink)


func _sails(deck: Transform3D) -> void:
	_turned(deck.origin, Basis.IDENTITY, [[1, 0.74, INK], [17.62, 0.28, LEATHER], [18.26, 0, BRASS]], 8)
	for side: float in [-1.0, 1.0]:
		for index in 6:
			var tip := deck * Vector3(side * 0.51, 17.1, 0)
			var low := deck * Vector3(side * (0.51 + index * 3), 5.37, sin(index * 0.51) * 3.2)
			var high := deck * Vector3(side * (0.51 + (index + 1) * 3), 5.37, sin((index + 1) * 0.51) * 3.2)
			var shade := CREAM if index % 3 == 1 else POPPY if side > 0 else SEA
			_panel(low, high, tip, tip, shade.darkened(0.13), shade)


func _keeper(parent: Node3D, job: String, pose: Transform3D, ink: Color, rate: float) -> void:
	var coat := COPPER if job in ["Smith", "Drummer"] else FUR
	_begin()
	_oval(Vector3.UP * 0.96, Vector3(0.69, 0.87, 0.58), ink, 9)
	_oval(Vector3.UP * 1.94, Vector3(0.97, 0.81, 0.83), coat, 9)
	for side: float in [-1.0, 1.0]:
		_oval(Vector3(side * 0.41, 0.19, 0.15), Vector3(0.23, 0.19, 0.33), INK)
		_oval(Vector3(side * 0.6, 1.16, 0.41), Vector3(0.21, 0.38, 0.32), INK, 6, side * 0.29)
		_oval(Vector3(side * 0.63, 2.53, 0), Vector3(0.34, 0.49, 0.29), coat, 6, -side * 0.5)
		_oval(Vector3(side * 0.67, 2.54, 0.16), Vector3(0.21, 0.32, 0.17), INK, 6, -side * 0.48)
		_oval(Vector3(side * 0.41, 1.97, 0.61), Vector3(0.48, 0.31, 0.23), INK, 7, side * 0.28)
		_oval(Vector3(side * 0.31, 2.04, 0.83), Vector3(0.071, 0.13, 0.061), CREAM)
		if job == "Spinner":
			_oval(Vector3(side * 0.96, 2.15, 0.09), Vector3(0.24, 0.48, 0.51), BRASS)
	_oval(Vector3(0, 1.74, 0.73), Vector3(0.37, 0.21, 0.24), CREAM)
	_oval(Vector3(0, 1.85, 0.94), Vector3(0.14, 0.09, 0.09), INK)
	for stripe in 6:
		var tail := Vector3(-0.65 - 0.17 * stripe, 0.48 + 0.066 * stripe * stripe, -0.36 - stripe * 0.1)
		_oval(tail, Vector3(0.37, 0.42, 0.41), coat if stripe % 2 else INK)
	if job == "Smith":
		_oval(Vector3.UP * 2.59, Vector3(1.02, 0.43, 0.95), BRASS, 9)
		_oval(Vector3(0, 2.52, 0.6), Vector3(0.97, 0.09, 0.68), COPPER)
	var keeper := _mount(parent, job, _finish())
	keeper.transform = pose
	_begin()
	var pivot := Vector3(0.53, 1.26, 0.55)
	match job:
		"Starter":
			_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.24, 0.08, LEATHER], [2.8, 0.07, BRASS]], 6)
			for row in 3:
				for column in 5:
					var at := Vector3(column * 0.47, 1.36 + row * 0.47, 0)
					var colour := INK if (column + row) % 2 else CREAM
					_panel(at, at + Vector3.RIGHT * 0.47, at + Vector3(0.47, 0.47, 0), at + Vector3.UP * 0.47, colour, colour)
		"Spinner":
			pivot = Vector3(0, 1.28, 1.17)
			_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.04, 0.81, INK], [0.04, 0.82, SEA], [0.04, 0.27, INK], [0.06, 0, POPPY]], 14)
			_oval(Vector3(0.58, 0.054, 0), Vector3(0.12, 0.02, 0.07), BRASS)
		"Drummer", "Smith":
			_turned(Vector3.ZERO, Basis(Vector3.RIGHT, 1.04), [[-0.17, 0.065, INK], [0.97, 0.078, BRASS]], 6)
			_oval(Vector3(0, 0.49, 0.83), Vector3(0.27, 0.24, 0.24), CREAM if job == "Drummer" else LEATHER)
		"Scorer":
			_oval(Vector3.ZERO, Vector3(0.48, 0.49, 0.48), BRASS, 9)
			_oval(Vector3.ZERO, Vector3(0.52, 0.14, 0.51), CREAM, 10)
	var tool := _mount(keeper, "Kit", _finish())
	tool.position = pivot
	for item: MeshInstance3D in [keeper, tool]:
		item.visibility_range_end = 78.0
		item.visibility_range_end_margin = 7.0
	_keepers[job] = {"body": keeper, "kit": tool, "rest": pose, "rate": rate, "until": 0.0}


func _cheer(job: String) -> void:
	_keepers[job].until = _clock + CHEER_SECONDS


func step(time: float, motion: bool) -> void:
	_clock = time if motion else 0.0
	for job in _keepers:
		var keeper: Dictionary = _keepers[job]
		if not motion:
			keeper.until = 0.0
		var cheer := clampf((keeper.until - _clock) / CHEER_SECONDS, 0.0, 1.0)
		var phase: float = _clock * keeper.rate
		var beat := sin(phase)
		var body: Node3D = keeper.body
		var tool: Node3D = keeper.kit
		body.transform = keeper.rest.rotated_local(Vector3.BACK, beat * (0.09 + 0.24 * cheer))
		body.position.y += cheer * (0.52 + 0.38 * cos(cheer * TAU * 2.0))
		match job:
			"Starter":
				tool.rotation.z = -0.54 + beat * 0.26 + cheer * sin(cheer * TAU * 2.0) * 1.14
			"Spinner":
				tool.rotation.y = phase + 0.91 * sin(phase * 2.0)
			"Drummer", "Smith":
				tool.rotation.x = 0.31 - absf(sin(phase + 9.0 * cheer)) * (1.05 + cheer)
			"Scorer":
				tool.position = Vector3(0.67 * cos(phase), 1.46 + absf(beat) * (2.26 + cheer * 3.3), 0.92)
				tool.rotation.z = phase * 2.67
