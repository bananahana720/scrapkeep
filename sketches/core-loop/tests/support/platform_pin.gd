extends RefCounted


static func pick(linux: Variant, mac: Variant) -> Variant:
	return mac if OS.get_name() == "macOS" else linux
