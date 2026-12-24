extends Node3D

# The hook posts a crew has smeared, because the pilot always comes in on the hook. They stand beside that crew's own
# place, are laid out with the park and shown by how far the machines have got. The hook bites them like any other post.
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Palette := preload("res://src/core/palette.gd")
const Habits := preload("res://src/combat/habit_rows.gd")

# So near its home a crew looks after a post. One post there always stays clean.
const REACH_M := 100.0
const CLEAN := 1
# Nothing is smeared or wiped while the ball is this near.
const UNSEEN_M := 90.0
# The head is what is seen from the rim and what the hook goes for, so that is where they smear.
const CAP_M := 2.8
const COAT_M := 11.0
const THICK_M := 0.3
# The bucket and the puddle are up where the crew stands, this far from the edge.
const IN_M := 4.0
const SKIN_M := 0.7
# In the last step the line slides off after this long, and the ball goes on as it was.
const HOLDS_S := 0.35
const DRAWN_M := 260.0

var _ctx
# {"at", "cap", "shaft", "tall", "home", "view"}, the nearest to the crew first.
var _posts: Array[Dictionary] = []
var _shown := 0
var _want := 0
var _slides := INF


func setup(ctx) -> void:
	name = "GreasedPosts"
	_ctx = ctx
	ctx.events.grapple_fired.connect(_on_hooked)
	ctx.events.grapple_released.connect(func(): _slides = INF)
	ctx.events.habit_stepped.connect(func(_act: String, _step: int, _park: int): _ask())


# `placer` knows where the posts of this park's fields ended up.
func build(map, placer: ParkRecipes.Placer) -> void:
	if placer == null or not "park" in map:
		lay_out([], [], {})
		return
	lay_out(_homes_of(map.park), ParkRecipes.placed_rows(map.park), placer.anchor_fields())


# Where the crews of a park live: at their post, else in the middle of their site.
static func _homes_of(park: Dictionary) -> Array:
	var sites := {}
	for row in park.park_rows:
		sites[row.id] = row.at
	return park.get("home_rows", []).map(func(home: Dictionary) -> Vector2:
		var at: Array = home.post.at if home.get("post") is Dictionary and home.post.has("at") else sites.get(home.site, [INF, INF])
		return Vector2(at[0], at[1]))


func lay_out(homes: Array, rows: Array, fields: Dictionary) -> void:
	for post in _posts:
		post.view.queue_free()
	_posts.clear()
	_shown = 0
	_slides = INF
	var best: Array[Dictionary] = []
	for home: Vector2 in homes:
		var near := _posts_by(home, rows, fields)
		if near.size() > best.size() or (near.size() == best.size() and not near.is_empty() and near[0].far < best[0].far):
			best = near
	for post in best.slice(0, maxi(0, best.size() - CLEAN)):
		if _posts.size() >= _most():
			break
		_posts.append(post)
		_smear(post, _posts.size() == 1)
	_open.call_deferred()


# Once everybody has heard that the park has begun.
func _open() -> void:
	_ask()
	_show_wanted()


func shown() -> int:
	return _shown


# Where the smeared posts stand, on the ground.
func places() -> Array:
	return _posts.slice(0, _shown).map(func(post: Dictionary) -> Vector3: return post.at)


func greased_at(point: Vector3) -> bool:
	for post in _posts.slice(0, _shown):
		var off: Vector3 = point - post.at
		if absf(off.x) <= post.cap.x + SKIN_M and absf(off.z) <= post.cap.y + SKIN_M \
				and off.y >= post.tall - COAT_M - SKIN_M and off.y <= post.tall + SKIN_M:
			return true
	return false


func _most() -> int:
	var most := 0
	for world in Habits.WORLDS:
		for count in Habits.WORLDS[world].posts.values():
			most = maxi(most, count)
	return most


func _posts_by(home: Vector2, rows: Array, fields: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in fields:
		var row: Dictionary = rows[i]
		var boxes := ParkRecipes.anchor_fit_boxes(row)
		if boxes.is_empty() or float(row.size[1]) < COAT_M * 1.5:
			continue
		for k in fields[i].size():
			var at: Vector2 = fields[i][k]
			if at.distance_to(home) > REACH_M:
				continue
			var odd := ParkRecipes.anchor_quarters(row, k) % 2 == 1
			out.append({"at": Vector3(at.x, _ctx.terrain.height(at.x, at.y), at.y), "tall": float(row.size[1]), "home": home,
				"cap": Vector2.ONE * _widest(boxes), "shaft": _half_at(boxes, float(row.size[1]) - COAT_M, odd),
				"far": at.distance_to(home)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.far < b.far)
	return out


# The cap is drawn wider than what the ball meets there, as wide as the post gets anywhere.
static func _widest(boxes: Array) -> float:
	return boxes.reduce(func(most: float, box: Dictionary) -> float: return maxf(most, maxf(box.x[1], box.z[1])), 0.0)


# Half as wide as the post is at this height.
static func _half_at(boxes: Array, height: float, odd: bool) -> Vector2:
	for box in boxes:
		if height >= box.h[0] and height < box.h[1]:
			var half := Vector2(maxf(-box.x[0], box.x[1]), maxf(-box.z[0], box.z[1]))
			return Vector2(half.y, half.x) if odd else half
	return Vector2.ONE * 2.0


func _ask() -> void:
	var fleet = _ctx.spawner.fleet if _ctx.spawner != null else null
	_want = mini(fleet.habits.prepares(Habits.HOOK), _posts.size()) if fleet != null else 0


func _show_wanted() -> void:
	_shown = _want
	for i in _posts.size():
		_posts[i].view.visible = i < _shown


func _physics_process(delta: float) -> void:
	if _slides < INF:
		_slides -= delta
		if _slides <= 0.0:
			_slides = INF
			_ctx.player.cut_line("grease")
	if _want != _shown:
		var ball: Vector3 = _ctx.player.shown_position()
		if _posts.all(func(post: Dictionary) -> bool: return ball.distance_to(post.at) > UNSEEN_M):
			_show_wanted()


func _on_hooked(point: Vector3) -> void:
	_slides = INF
	if greased_at(point) and _ctx.spawner.fleet.habits.step_of(Habits.HOOK) == Habits.HOLE:
		_slides = HOLDS_S


# The coat and its drips. By the first post stand the bucket they left and the puddle round it.
func _smear(post: Dictionary, bucket: bool) -> void:
	var key := "grease/%s_%s" % [post.cap, post.shaft]
	post.view = _part("Grease", key, _build.bind(post.cap, post.shaft), self)
	post.view.visible = false
	post.view.global_position = post.at + Vector3.UP * post.tall
	if not bucket:
		return
	var spot := _rim_by(post)
	var up := Vector3(_ctx.terrain.height(spot.x - 1.5, spot.z) - _ctx.terrain.height(spot.x + 1.5, spot.z), 3.0,
		_ctx.terrain.height(spot.x, spot.z - 1.5) - _ctx.terrain.height(spot.x, spot.z + 1.5)).normalized()
	_part("Puddle", "grease/pool", _build_pool, post.view).global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), spot + up * 0.04)


func _part(part_name: String, key: String, builder: Callable, parent: Node3D) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = part_name
	view.mesh = PropMeshes.cached_mesh(key, builder)
	view.material_override = _gloss()
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = DRAWN_M
	parent.add_child(view)
	return view


# From the post towards the crew, to the first ground as high up as they are. A post on level ground has it at its foot.
func _rim_by(post: Dictionary) -> Vector3:
	var home: Vector2 = post.home
	var from := Vector2(post.at.x, post.at.z)
	var way := (home - from).normalized()
	var level: float = _ctx.terrain.height(home.x, home.y) - 3.0
	var out: float = post.cap.length() + 1.0
	while out < from.distance_to(home) - IN_M and _ctx.terrain.height(from.x + way.x * out, from.y + way.y * out) < level:
		out += 1.0
	var spot := from + way * (out + IN_M)
	return Vector3(spot.x, _ctx.terrain.height(spot.x, spot.y), spot.y)


func _gloss() -> Material:
	return EnemyModelKit.shared_archetype_material("post_grease", {
		"use_vertex_color": true, "use_painted_tex": false, "metallic": 0.0, "roughness": 0.06, "specular": 0.9})


static func _butter() -> Color:
	return Palette.LEDGER.lerp(Palette.BRASS, 0.22)


# A streak of light painted onto the grease: it says wet from afar, in the shade too.
static func _shine(st: SurfaceTool, out: Vector3, at: Vector3, long: float, thick: float) -> void:
	st.set_color(Palette.CUT_HOT.srgb_to_linear())
	var facing := Basis(Vector3(out.z, 0, -out.x), Vector3.UP, out) * Basis(Vector3.BACK, -0.5)
	PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(thick, long, 0.12), 0.05, 0.5, Transform3D(facing, at))


# Three flat rounds run into one another.
static func _build_pool() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(_butter().srgb_to_linear())
	for round in [[0.0, 0.0, 2.6], [2.3, 0.9, 1.5], [-2.0, 1.1, 1.8]]:
		PropMeshes.bevel_cyl(st, Vector3(round[0], 0, round[1]), round[2], round[2] - 0.1, 0.12, 20, 0.04)
	PropMeshes.bevel_cyl(st, Vector3(0.4, 1.95, -0.6), 0.98, 0.9, 0.24, 14, 0.1)
	for drip in [[1.0, 0.1, 1.0], [-0.1, 0.42, 0.6]]:
		PropMeshes.bevel_cyl(st, Vector3(0.4 + drip[0], 1.9 - drip[2] * 0.5, -0.6 + drip[1]), 0.16, 0.2, drip[2], 8, 0.05)
	st.set_color(Palette.CHARCOAL.srgb_to_linear())
	PropMeshes.bevel_cyl(st, Vector3(0.4, 0.95, -0.6), 0.72, 1.02, 1.9, 14, 0.04)
	PropMeshes.bevel_box(st, Vector3(-0.75, 1.1, -0.6), Vector3(0.12, 2.6, 0.3), 0.03, 0.5, Transform3D(Basis(Vector3.BACK, 0.35), Vector3(0.1, 0.3, 0)))
	st.index()
	return st.commit()


# From the top of the post down: over its cap, on down the shaft, and drips of every length off the edge of the cap.
static func _build(cap: Vector2, shaft: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(_butter().srgb_to_linear())
	PropMeshes.bevel_box(st, Vector3(0, THICK_M - CAP_M * 0.5, 0), Vector3((cap.x + THICK_M) * 2.0, CAP_M, (cap.y + THICK_M) * 2.0), 0.95)
	PropMeshes.bevel_box(st, Vector3(0, -(CAP_M + COAT_M) * 0.5, 0),
		Vector3((shaft.x + THICK_M) * 2.0, COAT_M - CAP_M + 1.0, (shaft.y + THICK_M) * 2.0), 0.6)
	for side in 4:
		var out := Vector3.RIGHT.rotated(Vector3.UP, side * PI * 0.5)
		var along := Vector3(-out.z, 0, out.x)
		_sag(st, out, along, cap, side)
		for i in 5:
			var luck := fposmod(sin(side * 7.3 + i * 3.1) * 43.7, 1.0)
			_drip(st, out, along, cap, -0.86 + 0.43 * i, THICK_M - CAP_M + 0.2, 1.0 + 3.6 * luck * luck, 0.42)
		for i in 3:
			var luck := fposmod(sin(side * 3.7 + i * 5.3) * 27.1, 1.0)
			_drip(st, out, along, shaft, -0.7 + 0.7 * i, -COAT_M, 0.8 + 2.4 * luck, 0.34)
	for side in 4:
		var out := Vector3.RIGHT.rotated(Vector3.UP, side * PI * 0.5)
		var along := Vector3(-out.z, 0, out.x)
		var face := out * (cap.x + THICK_M)
		_shine(st, out, face + along * cap.x * 0.45 + Vector3.UP * -0.9, 1.5, 0.42)
		_shine(st, out, face + along * cap.x * 0.2 + Vector3.UP * -1.0, 0.9, 0.2)
		_shine(st, out, out * (shaft.x + THICK_M) + along * shaft.x * 0.3 + Vector3.UP * -(CAP_M + 3.6), 2.6, 0.34)
	st.index()
	return st.commit()


# Fat bulges where the coat has slid down to the edge of the cap.
static func _sag(st: SurfaceTool, out: Vector3, along: Vector3, cap: Vector2, side: int) -> void:
	for i in 3:
		var wide := 1.0 + 0.5 * fposmod(sin(side * 2.9 + i * 4.7) * 31.3, 1.0)
		var at := out * (cap.x - wide * 0.45) + along * cap.x * (-0.62 + 0.62 * i) + Vector3.UP * (THICK_M - CAP_M + 0.1 - 0.25 * (i % 2))
		PropMeshes.bevel_cyl(st, at, wide * 0.7, wide, 1.3, 12, 0.35)


static func _drip(st: SurfaceTool, out: Vector3, along: Vector3, half: Vector2, share: float, from: float, long: float, thick: float) -> void:
	var at := out * (absf(out.x) * half.x + absf(out.z) * half.y + THICK_M * 0.4) + along * (absf(along.x) * half.x + absf(along.z) * half.y) * share
	PropMeshes.bevel_cyl(st, at + Vector3.UP * (from - long * 0.5), thick * 0.55, thick, long, 8, 0.04)
	PropMeshes.bevel_cyl(st, at + Vector3.UP * (from - long), thick * 0.95, thick * 0.7, thick * 1.6, 8, thick * 0.35)
