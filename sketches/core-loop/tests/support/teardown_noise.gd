extends RefCounted

# quirk: the macOS headless engine prints dummy-renderer RID leaks and resources still in use at exit on runs that end clean on Linux.

const PATTERN := "^ERROR: \\d+ (?:RID allocations of type '\\w*RendererDummy\\w*' were leaked|resources still in use) at exit\\b"

static var _line: RegEx = RegEx.create_from_string(PATTERN)


static func reset_for_tests() -> void:
	_line = null


static func is_noise(line: String) -> bool:
	if _line == null:
		_line = RegEx.create_from_string(PATTERN)
	return OS.get_name() == "macOS" and _line.search(line.strip_edges(false, true)) != null


# text without its teardown-noise lines.
static func strip(text: String) -> String:
	return "\n".join(Array(text.split("\n")).filter(func(line: String) -> bool: return not is_noise(line)))
