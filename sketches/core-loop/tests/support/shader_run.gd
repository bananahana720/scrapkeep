extends RefCounted

# Works out a piece of a shader for one point, on the processor: what it would draw there. It knows what the effects' shaders
# use: numbers, vectors, if and else, discard, and the plain functions below. A piece it does not know is null, so that a
# test says so and does not pass.

const HEAD := """extends RefCounted
const NOTHING := {"discard": true}
func mix(a, b, k): return a + (b - a) * k
func fwidth(_a): return 0.004
func step(edge, a): return 1.0 if a >= edge else 0.0
func vec2(x, y = null): return Vector2(x, x if y == null else y)
func vec3(x, y = null, z = null): return Vector3(x, x, x) if y == null else (Vector3(x.x, x.y, y) if x is Vector2 else Vector3(x, y, z))
func length(a): return a.length()
func dot(a, b): return a.dot(b)
func normalize(a): return a.normalized()
func acos_(a): return acos(clampf(a, -1.0, 1.0))
func horde_coverage(_a, _b): return 1.0
func run(given: Dictionary):
"""


# `names` are what the piece reads, `wants` what is asked back. {"discard": true} where the piece draws nothing.
static func of(piece: String, names: Dictionary, wants: Array) -> Callable:
	var body := ""
	for name: String in names:
		body += "\tvar %s = given.%s\n" % [name, name]
	for want: String in wants:
		if not names.has(want) and RegEx.create_from_string("(?:float|vec\\d) %s =" % want).search(piece) == null:
			body += "\tvar %s = null\n" % want
	var depth := 1
	var clean := RegEx.create_from_string("//[^\n]*").sub(piece, "", true).replace("discard;", "return NOTHING;")
	clean = RegEx.create_from_string("\\s+").sub(clean, " ", true).replace("; }", ";}")
	var word := ""
	var round_ := 0
	for at in clean.length():
		var c := clean[at]
		round_ += int(c == "(") - int(c == ")")
		if c == ";" and round_ == 0:
			body += "\t".repeat(depth) + _line(word.strip_edges()) + "\n"
			word = ""
		elif c == "{":
			body += "\t".repeat(depth) + _line(word.strip_edges()).trim_suffix(":") + ":\n"
			depth += 1
			body += "\t".repeat(depth) + "pass\n"
			word = ""
		elif c == "}":
			depth -= 1
			word = ""
		else:
			word += c
	var back := ", ".join(wants.map(func(want: String) -> String: return "\"%s\": %s" % [want, want]))
	var script := GDScript.new()
	script.source_code = HEAD + body + "\treturn {%s}\n" % back
	if depth != 1 or script.reload() != OK:
		return Callable()
	# The function keeps the worker: a Callable to its method would not.
	var worker: RefCounted = script.new()
	return func(given: Dictionary) -> Dictionary: return worker.run(given)


static func _line(text: String) -> String:
	var line := RegEx.create_from_string("^(?:const )?(?:float|vec2|vec3|vec4|int|bool) (\\w+) =").sub(text, "var $1 =")
	line = RegEx.create_from_string("\\bacos\\(").sub(line, "acos_(", true)
	line = line.replace("&&", " and ").replace("||", " or ").replace(".rgb", "").replace("VERTEX.xy", "VERTEX")
	if line.begins_with("else if"):
		return "elif" + line.trim_prefix("else if")
	return line
