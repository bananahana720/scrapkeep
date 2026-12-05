extends RefCounted

const RECORDED_ON := "macOS arm64"
const OTHER_PLATFORMS: Array[String] = ["Linux x86_64"]


static func platform() -> String:
	return "%s %s" % [OS.get_name(), Engine.get_architecture_name()]


static func pick(linux: Variant, mac: Variant) -> Variant:
	return mac if OS.get_name() == "macOS" else linux
