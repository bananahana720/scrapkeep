extends Node3D

# Raw linen sails on the masts at the feet of the high decks. They stay rolled up until the mountain under which the
# Warden hung comes down. Then they open one after another, the near ones first, and stay open for the rest of the run.

const NAME := "DeckSails"
const FACT := "isle_landed"
const WIDE_M := 11.0
const HIGH_M := 17.0
const TOP_M := 22.5
const BELLY_M := 2.2
const ROLLED := 0.07
# Rolled up it is a slim bundle against the mast.
const BUNDLE_M := Vector2(0.34, 0.52)
const OPEN_S := 1.6
# How fast the news of the freed wind runs from deck to deck.
const NEWS_MPS := 160.0
const COLUMNS := 6
const ROWS := 8

var _run
var _shape: ArrayMesh
var _roll := CylinderMesh.new()
var _sails: Array[Dictionary] = []


func _init() -> void:
	name = NAME
	_roll.top_radius = BUNDLE_M.x
	_roll.bottom_radius = BUNDLE_M.y
	_roll.height = HIGH_M
	_roll.radial_segments = 10
	_roll.rings = 1
	set_process(false)


# A sail on this mast. It opens out over the edge, never over the deck.
func hang(foot: Vector3, out: Vector2, cloth: Material) -> void:
	if _shape == null:
		_shape = _cut()
	var sail := MeshInstance3D.new()
	sail.name = "Sail%d" % _sails.size()
	sail.mesh = _shape
	sail.material_override = cloth
	sail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sail.position = foot + Vector3.UP * TOP_M
	sail.rotation.y = atan2(-out.y, out.x)
	add_child(sail)
	var bundle := MeshInstance3D.new()
	bundle.name = "Bundle%d" % _sails.size()
	bundle.mesh = _roll
	bundle.material_override = cloth
	bundle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bundle.position = sail.position + Vector3(out.x, 0.0, out.y) * BUNDLE_M.y + Vector3.DOWN * HIGH_M * 0.5
	add_child(bundle)
	_sails.append({"view": sail, "bundle": bundle, "share": 0.0, "wait": INF})
	_set_share(_sails.back(), 0.0)


func watch(events, run) -> void:
	_run = run
	if not events.world_fact.is_connected(_on_fact):
		events.world_fact.connect(_on_fact)
	settle()


# A stage begins with its sails as the run left them.
func settle() -> void:
	set_process(false)
	for sail in _sails:
		sail.wait = INF
		_set_share(sail, 1.0 if _run != null and _run.sails_out else 0.0)


func open_share() -> float:
	return _sails.reduce(func(least: float, sail: Dictionary) -> float: return minf(least, sail.share), 1.0)


func _on_fact(kind: String, at: Vector3) -> void:
	if kind != FACT or not is_visible_in_tree():
		return
	for sail in _sails:
		sail.wait = at.distance_to(sail.view.global_position) / NEWS_MPS
	set_process(true)


func _process(delta: float) -> void:
	for sail in _sails:
		sail.wait -= delta
		if sail.wait <= 0.0:
			_set_share(sail, minf(1.0, sail.share + delta / OPEN_S))
	if open_share() >= 1.0:
		set_process(false)


static func _set_share(sail: Dictionary, share: float) -> void:
	sail.share = share
	sail.view.visible = share > 0.0
	sail.bundle.visible = share < 0.3
	var out := lerpf(ROLLED, 1.0, ease(share, 0.4))
	sail.view.scale = Vector3(out, 1.0, out)


static func _cut() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in ROWS + 1:
		var down := float(j) / ROWS
		for i in COLUMNS + 1:
			var along := float(i) / COLUMNS
			# It is cut narrower towards the top.
			var width := WIDE_M * (0.55 + 0.45 * down)
			tool.set_uv(Vector2(along * width, -down * HIGH_M))
			tool.set_color(Color(along * 0.7, 0.0, 0.0))
			tool.add_vertex(Vector3(along * width, -down * HIGH_M, sin(PI * along) * sin(PI * minf(down + 0.08, 1.0)) * BELLY_M))
	for j in ROWS:
		for i in COLUMNS:
			var a := j * (COLUMNS + 1) + i
			var b := a + COLUMNS + 1
			for index in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(index)
	tool.generate_normals()
	return tool.commit()
