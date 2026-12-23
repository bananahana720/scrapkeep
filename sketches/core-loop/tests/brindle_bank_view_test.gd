extends SceneTree
# The bowl's floor and bank stay in the picture. The see-through hole round the ball leaves them out
# by the same curve the ball rides on, and the lens always ends on the playing side of the bank.
# PLANT --plant-flat-curve -> [the shader's bowl is the bowl the ball rides on]
# PLANT --plant-sunk-lens -> [the lens stays above the bank]
# PLANT --plant-shut-lip -> [the bank never hides a ball at the rim]
# PLANT --plant-blind-deck -> [everything behind the rim opens for a lens out there]
# PLANT --plant-blind-pillars -> [no post on the rim stands before the lens with the ball's back to the wall]
# PLANT --plant-blind-outlets -> [no post on the rim stands before the lens with the ball's back to the wall]
# PLANT --plant-narrow-lip -> [no post on the rim stands before the lens with the ball's back to the wall]
# PLANT --plant-inset-back -> [a column 1.5 m inside the lip opens for a lens outside it]
# PLANT --plant-wide-default -> [a paint that asks for nothing opens 0.4 m inside the lip, as before]
# PLANT --plant-changed-formula -> [the formula copied here is the shader's own]
# PLANT --plant-warning-at-the-rim -> [only the bowl's own dressing wears the wider opening near the rim]
# PLANT --plant-jumpy-lip -> [no post flickers when it is passed at 30 m/s]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")
const Polar := preload("res://src/presentation/brindle_polar.gd")
const Dress := preload("res://src/presentation/arena_bowl_dress.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const SHARED := "res://assets/shaders/chase_clearance.gdshaderinc"
const ASK := "#define CHASE_LIP_INSET "
# The text of chase_beyond_lip that _kept() copies. When it changes, bring _kept() up to date and then this.
const FORMULA := "b7ac8a3ed16aab94d889b4f29c825c36"

var _t := T.new("brindle_bank_view_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	var boss = _game.boss
	boss.set_physics_process(false)
	var arena = boss.arena
	var curve: Dictionary = arena.ground_curve()
	if T.plant_active("--plant-flat-curve"):
		curve.rise = 0.0
	var off := 0.0
	for r in range(0, 60, 2):
		var at: Vector3 = arena.point_at(r * 0.7, r)
		var run := maxf(Vector2(at.x - curve.flat.x, at.z - curve.flat.z).length() - curve.flat.w, 0.0)
		off = maxf(off, absf(curve.flat.y + curve.rise * run * run - arena.ground(at)))
	_t.check("the shader's bowl is the bowl the ball rides on", off < 0.05, "worst %.3f m" % off)
	_lens(boss)
	_rim(boss)
	_beyond(boss)
	_columns(boss)
	_inside(boss)
	_wearers(boss)
	_game.free()
	quit(_t.verdict())


func _lens(boss) -> void:
	var view = boss.works.get_node("Sightline")
	var arena = boss.arena
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var worst := INF
	var where := ""
	var views := 0
	for r in [30.0, 44.0, 49.0, 54.0, 58.0]:
		var ball: Vector3 = arena.point_at(0.8, r, 1.05)
		for turn in range(0, 360, 20):
			for pitch in [-35.0, -12.0, 0.0, 15.0]:
				lens.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(turn), 0.0))
				lens.global_position = ball + lens.global_basis.z * 8.5
				view.clear_view(lens, ball)
				if T.plant_active("--plant-sunk-lens"):
					lens.global_position.y -= 0.6
				var gap: float = lens.global_position.y - arena.ground(lens.global_position)
				views += 1
				if gap < worst:
					worst = gap
					where = "r %.0f turn %d pitch %.0f" % [r, turn, pitch]
	_t.check("the lens stays above the bank", worst > 0.3, "%d views, lowest %.2f m at %s" % [views, worst, where])
	lens.free()


# High on the bank there is no room behind the ball. The lens may stand outside the rim there, and
# then the lip opens like a mast; from inside, no bank lies between the lens and the ball.
func _rim(boss) -> void:
	var view = boss.works.get_node("Sightline")
	var arena = boss.arena
	var bank: MeshInstance3D = arena.find_child("Bank", true, false)
	var mesh: TriangleMesh = bank.mesh.generate_triangle_mesh()
	var to_bank := bank.global_transform.affine_inverse()
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var hidden := 0
	var opened := 0
	var views := 0
	for r in [50.0, 54.0, 56.0, 58.0, 59.0]:
		var ball: Vector3 = arena.point_at(2.0, r, 1.05)
		for turn in range(0, 360, 20):
			for pitch in [-25.0, -12.0, 0.0]:
				lens.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(turn), 0.0))
				lens.global_position = ball + lens.global_basis.z * 8.5
				view.clear_view(lens, ball)
				views += 1
				var crossed: bool = not mesh.intersect_segment(to_bank * lens.global_position,
					to_bank * ball.lerp(lens.global_position, 0.15)).is_empty()
				if crossed and view.looking_in() and not T.plant_active("--plant-shut-lip"):
					opened += 1
				elif crossed:
					hidden += 1
	_t.check("the bank never hides a ball at the rim", hidden == 0 and opened > 0,
		"%d views, %d hidden, %d through the open lip" % [views, hidden, opened])
	lens.global_position = arena.point_at(2.0, 40.0, 6.0)
	view.clear_view(lens, arena.point_at(2.0, 34.0, 1.05))
	_t.check("the bank is whole again once the lens is back inside", not view.looking_in(), "")
	lens.free()


# A lens outside the rim may stand below the yard deck or behind a stand. Whatever cuts its line to the
# ball there has to wear the shared see-through paint, or the picture goes black.
func _beyond(boss) -> void:
	var arena = boss.arena
	var deck: Node = arena.get_node_or_null("ArenaBowlDress/FleetYard/YardDeck")
	if T.plant_active("--plant-blind-deck") and deck != null:
		for i in deck.mesh.get_surface_count():
			deck.set_surface_override_material(i, StandardMaterial3D.new())
	var near := _standing(boss)
	var view = boss.works.get_node("Sightline")
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var views := 0
	var under := 0
	var blind := {}
	for degrees in range(0, 360, 10):
		var angle := deg_to_rad(degrees)
		var out: Vector3 = arena.dir(angle)
		for lift in [1.05, 3.0, 5.0]:
			var ball: Vector3 = arena.point_at(angle, 58.8, lift)
			for turn in [-45.0, 0.0, 45.0]:
				for pitch in [-22.0, -8.0, 0.0, 12.0]:
					lens.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch), atan2(out.x, out.z) + deg_to_rad(turn), 0.0))
					lens.global_position = ball + lens.global_basis.z * 8.5
					view.clear_view(lens, ball)
					if arena.radius_of(lens.global_position) < arena.BANK_R:
						continue
					views += 1
					var crossed := false
					for row in near:
						if row.tris.intersect_segment(row.to * lens.global_position, row.to * ball.lerp(lens.global_position, 0.15)).is_empty():
							continue
						crossed = crossed or row.part == deck
						if not row.opens:
							blind[String(row.part.name)] = blind.get(String(row.part.name), 0) + 1
					under += int(crossed)
	_t.check("everything behind the rim opens for a lens out there", blind.is_empty() and under > 0,
		"%d views, %d through the deck, blind: %s" % [views, under, blind])
	lens.free()


# Every drawn thing that reaches above the bank. The rail's pillars and the outlets' housings are batches and
# count piece by piece. A headless renderer keeps no places of a batch, so they come from the function that sets them.
func _standing(boss) -> Array:
	var arena = boss.arena
	var out := []
	var batches := {&"Pillars": Polar.pillars(), &"OutletHousings": Dress.SlagBowlPhaseRim.outlets()}
	var home: Transform3D = arena.global_transform.affine_inverse()
	for part: GeometryInstance3D in arena.find_children("*", "GeometryInstance3D", true, false):
		if not part.is_visible_in_tree() or boss.ship.is_ancestor_of(part):
			continue
		var poses: Array[Transform3D] = []
		var mesh: Mesh
		if part is MeshInstance3D:
			mesh = part.mesh
			poses.append(part.global_transform)
		elif part.name in batches:
			mesh = part.multimesh.mesh
			for pose in batches[part.name]:
				poses.append(part.global_transform * pose)
		if mesh == null:
			continue
		var tris: TriangleMesh
		for pose in poses:
			var box: AABB = home * pose * mesh.get_aabb()
			if box.end.y <= arena.BANK_H or box.size == Vector3.ZERO:
				continue
			tris = mesh.generate_triangle_mesh() if tris == null else tris
			if tris != null:
				out.append({"part": part, "tris": tris, "to": pose.affine_inverse(), "opens": _opens(part, mesh), "inset": _inset(part, mesh), "box": pose * mesh.get_aabb()})
	return out


# The ball on the bank with its back to the wall, before each of the 36 columns. Posts, catwalk and ladders
# stand between it and the lens there, and none of them may cover the middle of the picture.
func _columns(boss) -> void:
	var arena = boss.arena
	if T.plant_active("--plant-blind-pillars"):
		arena.find_child("Pillars", true, false).material_override = StandardMaterial3D.new()
	if T.plant_active("--plant-blind-outlets"):
		arena.find_child("OutletHousings", true, false).material_override = StandardMaterial3D.new()
	var posts := _standing(boss).filter(func(row): return not row.part.get_meta("bowl_surface", "") in ["RimWall", "Bank"])
	var view = boss.works.get_node("Sightline")
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var worst := 0.0
	var where := ""
	# The outlets stand between the columns, so each gets a look of its own.
	var angles := range(36).map(func(column): return TAU * column / 36.0)
	for outlet: Transform3D in Dress.SlagBowlPhaseRim.outlets():
		angles.append(atan2(outlet.origin.z, outlet.origin.x))
	for column in angles.size():
		for r in [56.0, 58.0]:
			for pitch in [-10.0, 0.0, 7.0]:
				var ball := _stand(view, lens, arena, angles[column], r, pitch)
				var shut := _shut(arena, lens, ball, posts)
				if shut.share > worst:
					worst = shut.share
					where = "column %d, ball at %.0f m, pitch %.0f: %s" % [column, r, pitch, shut.by]
	_t.check("no post on the rim stands before the lens with the ball's back to the wall", worst <= 0.05,
		"36 columns and 8 outlets, at worst %.0f %% of the middle of the picture, %s" % [worst * 100.0, where])
	# Along the bank at 30 m/s: across it, so that the lens goes out over the lip and back in, and then with
	# the lens on the lip itself, shaken a little. A post that opens and shuts again at once flickers.
	var on_lip := 50.0
	for i in 90:
		_stand(view, lens, arena, 0.0, 50.0 + i * 0.1, 0.0, 55.0)
		if absf(arena.radius_of(lens.global_position) - arena.BANK_R - 0.2) < 0.1:
			on_lip = 50.0 + i * 0.1
	var flickers := 0
	var changes := 0
	var crossings := 0
	for hz in [60, 90, 120]:
		for ride in ["across", "on the lip"]:
			var was := {}
			var since := {}
			var was_out := false
			var angle := 0.0
			for i in 4 * hz:
				var t: float = float(i) / hz
				var r: float = 52.0 + 5.0 * sin(PI * t) if ride == "across" else on_lip + 0.05 * sin(TAU * 5.0 * t)
				angle += 30.0 / r / hz
				var ball := _stand(view, lens, arena, angle, r, 0.0, 55.0)
				var out: bool = arena.radius_of(lens.global_position) > arena.BANK_R
				crossings += int(out != was_out)
				was_out = out
				for spot in 36 * 5:
					var post: Vector3 = arena.global_position + arena.dir(TAU * (spot / 5) / 36.0) * (arena.BANK_R - 0.25) + Vector3.UP * (arena.BANK_H + 1.0 + spot % 5)
					if not lens.is_position_in_frustum(post) or post.distance_to(lens.global_position) > 25.0:
						was.erase(spot)
						since.erase(spot)
						continue
					var kept := _kept(arena, lens, ball, post, _asked(ClearViewProps.PAINT.code))
					var now: bool = was.get(spot, kept > 0.5)
					now = true if kept > 0.7 else (false if kept < 0.3 else now)
					if was.has(spot) and now != was[spot]:
						changes += 1
						flickers += int(since.has(spot) and t - since[spot] < 0.4)
						since[spot] = t
					was[spot] = now
	_t.check("no post flickers when it is passed at 30 m/s", flickers == 0 and changes > 30 and crossings >= 12,
		"%d changes, %d of them back within 0.4 s, %d times over the lip" % [changes, flickers, crossings])
	lens.free()


# A column that leans in over the lip opens with the wall behind it, but only for the paint that asks for it.
func _inside(boss) -> void:
	var arena = boss.arena
	var code := ClearViewProps.PAINT.code
	var shared := (load(SHARED) as ShaderInclude).code
	var wide := _asked(code)
	var usual := _asked(shared)
	var from := shared.find("float chase_beyond_lip(")
	var formula := shared.substr(from, shared.find("\n}\n", from) + 3 - from)
	if T.plant_active("--plant-changed-formula"):
		formula = formula.replace("0.88", "0.80")
	_t.eq("the formula copied here is the shader's own", formula.md5_text(), FORMULA)
	if T.plant_active("--plant-inset-back"):
		wide = 0.4
	if T.plant_active("--plant-wide-default"):
		usual = 1.8
	var view = boss.works.get_node("Sightline")
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var most_wide := 0.0
	var least_usual := 1.0
	var least_deep := 1.0
	for column in 36:
		var angle := TAU * column / 36.0
		var ball := _stand(view, lens, arena, angle, 56.0, 0.0)
		# High over the line of sight, where the round hole at the ball does not reach.
		for up in [6.0, 7.0, 8.0]:
			var post: Vector3 = arena.global_position + arena.dir(angle) * (arena.BANK_R - 1.5) + Vector3.UP * (arena.BANK_H + up)
			most_wide = maxf(most_wide, _kept(arena, lens, ball, post, wide))
			least_usual = minf(least_usual, _kept(arena, lens, ball, post, usual))
			least_deep = minf(least_deep, _kept(arena, lens, ball, post - arena.dir(angle) * 0.5, wide))
	lens.free()
	_t.check("a column 1.5 m inside the lip opens for a lens outside it", wide == 1.8 and most_wide < 0.05 and least_deep > 0.95
		and code.find(ASK) >= 0 and code.find(ASK) < code.find("#include"),
		"%.1f m asked, %.2f of it stays, 2 m inside %.2f" % [wide, most_wide, least_deep])
	_t.check("a paint that asks for nothing opens 0.4 m inside the lip, as before", usual == 0.4 and least_usual > 0.95,
		"%.1f m, %.2f of the same column stays" % [usual, least_usual])


# What attacks or warns must never open early. So nothing but the bowl's own standing parts may wear this paint here.
func _wearers(boss) -> void:
	var arena = boss.arena
	if T.plant_active("--plant-warning-at-the-rim"):
		var sign := MeshInstance3D.new()
		sign.name = "PlantedSign"
		sign.mesh = BoxMesh.new()
		sign.material_override = ClearViewProps.material(StandardMaterial3D.new())
		_game.add_child(sign)
		sign.global_position = arena.point_at(0.0, arena.BANK_R - 1.0, 1.0)
	var home: Transform3D = arena.global_transform.affine_inverse()
	var worn := 0
	var strangers := {}
	var outside := INF
	for phase in [1, 2, 3]:
		boss.jump_to_phase(phase)
		for part: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
			var mesh: Mesh = part.mesh if part is MeshInstance3D else (part.multimesh.mesh if part is MultiMeshInstance3D and part.multimesh != null else null)
			if mesh == null or mesh.get_surface_count() == 0:
				continue
			var paint := _paint(part, mesh, 0)
			if paint == null or paint.shader != ClearViewProps.PAINT:
				continue
			var owner: Node = part
			while owner != null and owner.get_parent() != arena:
				owner = owner.get_parent()
			if owner != null and (owner.has_meta("bowl_surface") or String(owner.name) in ["ArenaBowlDress", "RiverIntake"]
					or String(owner.name).begins_with("KickerWedge") or String(owner.name).begins_with("VentNozzle_")):
				worn += 1
				continue
			# Only the strip that opens at 1.8 m and not at 0.4 m counts, above the lip's own height.
			var box: AABB = home * part.global_transform * mesh.get_aabb()
			var near := Vector2(clampf(0.0, box.position.x, box.end.x), clampf(0.0, box.position.z, box.end.z)).length()
			outside = minf(outside, near)
			var far := 0.0
			for corner in 8:
				far = maxf(far, Vector2(box.get_endpoint(corner).x, box.get_endpoint(corner).z).length())
			if near < arena.BANK_R - 0.4 and far > arena.BANK_R - 1.8 and box.end.y > arena.BANK_H:
				strangers[String(part.get_path())] = "%.1f to %.1f m, up to %.1f m" % [near, far, box.end.y]
	_t.check("only the bowl's own dressing wears the wider opening near the rim", strangers.is_empty() and worn > 0,
		"%d worn by the bowl in three phases, the nearest other wearer %.1f m from the middle, in the strip: %s" % [worn, outside, strangers])


func _stand(view, lens: Camera3D, arena, angle: float, r: float, pitch: float, turn := 0.0) -> Vector3:
	var out: Vector3 = arena.dir(angle)
	var ball: Vector3 = arena.point_at(angle, r, 1.05)
	lens.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch), atan2(out.x, out.z) + deg_to_rad(turn), 0.0))
	lens.global_position = ball + lens.global_basis.z * 8.5
	view.clear_view(lens, ball)
	return ball


# How much of the middle of the picture is covered by things nearer than the ball that did not open.
func _shut(arena, lens: Camera3D, ball: Vector3, posts: Array) -> Dictionary:
	var rays := 0
	var shut := 0
	var by := {}
	for x in range(-4, 5):
		for y in range(-3, 6):
			var to: Vector3 = lens.global_transform * (Vector3(x * 0.1, y * 0.1, -1.0) * 7.0)
			rays += 1
			for row in posts:
				if not row.box.intersects_segment(lens.global_position, to):
					continue
				var from := lens.global_position
				var covered := false
				for depth in 6:
					var hit: Dictionary = row.tris.intersect_segment(row.to * from, row.to * to)
					if hit.is_empty():
						break
					var at: Vector3 = (row.to as Transform3D).affine_inverse() * (hit.position as Vector3)
					covered = not row.opens or _kept(arena, lens, ball, at, row.inset) > 0.5
					if covered:
						break
					from = at + from.direction_to(to) * 0.02
				if covered:
					shut += 1
					by[String(row.part.name)] = by.get(String(row.part.name), 0) + 1
					break
	return {"share": float(shut) / rays, "by": by}


# What chase_clearance.gdshaderinc leaves standing at a point: 0 is open, 1 is whole.
func _kept(arena, lens: Camera3D, ball: Vector3, point: Vector3, inset: float) -> float:
	if T.plant_active("--plant-narrow-lip"):
		inset = 0.4
	var eyes := lens.global_transform.affine_inverse()
	var eye := eyes * point
	var goal := eyes * ball
	var up := eyes.basis * Vector3.UP
	var share := eye.z / goal.z
	var lip: Vector3 = arena.global_position + Vector3.UP * arena.surface_height(arena.BANK_R)
	var eye_out := (lens.global_position - lip) * Vector3(1, 0, 1)
	var at := point - lip
	var flat := at * Vector3(1, 0, 1)
	var beyond := smoothstep(arena.BANK_R - 0.3, arena.BANK_R + 0.7, eye_out.length())
	if T.plant_active("--plant-jumpy-lip"):
		beyond = roundf(beyond)
	if at.y < 0.1 or flat.length() < arena.BANK_R - inset:
		beyond = 0.0
	var over := (eye - goal * share).dot(up)
	var outer := smoothstep(-0.6, 0.6, flat.normalized().dot(eye_out - flat))
	var kept := 1.0 - beyond * smoothstep(-1.4, -0.8, over) * maxf(1.0 - smoothstep(0.88, 1.0, share), outer)
	if eye.z <= goal.z:
		return kept
	var aperture := lerpf(3.8, 1.18, share)
	var off := Vector2(eye.x - goal.x * share, eye.y - goal.y * share).length()
	var seen := smoothstep(0.85, 2.6, -eye.z) * lerpf(smoothstep(aperture, aperture + 1.35, off), 1.0, smoothstep(0.88, 1.0, share))
	var deck := -0.95 + 0.6 * maxf(0.95 - goal.dot(up), 0.0) * (1.0 - share)
	return minf(lerpf(1.0, seen, smoothstep(deck, deck + 0.5, (eye - goal).dot(up))), kept)


func _paint(part: GeometryInstance3D, mesh: Mesh, surface: int) -> ShaderMaterial:
	if part.material_override != null:
		return part.material_override as ShaderMaterial
	return (part.get_active_material(surface) if part is MeshInstance3D else mesh.surface_get_material(surface)) as ShaderMaterial


func _opens(part: GeometryInstance3D, mesh: Mesh) -> bool:
	for i in mesh.get_surface_count():
		var paint := _paint(part, mesh, i)
		if paint == null or not "chase_clearance" in paint.shader.code:
			return false
	return true


# How far inside the lip this paint already opens. The include says 0.4 m unless the shader asks for more.
func _inset(part: GeometryInstance3D, mesh: Mesh) -> float:
	var paint := _paint(part, mesh, 0)
	return _asked(paint.shader.code if paint != null else "")


func _asked(code: String) -> float:
	var at := code.find(ASK)
	return code.substr(at + ASK.length()).get_slice("\n", 0).to_float() if at >= 0 else 0.4
