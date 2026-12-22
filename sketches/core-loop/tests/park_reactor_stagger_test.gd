extends SceneTree

const Dam := preload("res://src/combat/warden_dam.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("park_reactor_stagger_test")


func _initialize() -> void:
	for heft in [1.0, 1.5, 5.0]:
		var posture := Dam.GatePosture.new()
		posture.chunks = 3
		for i in 3:
			for kind in ["ram", "stomp", "shot", "ram", "ram"]:
				var hit := {"kind": kind, "punch": heft * 90.0, "plating": 40.0, "frame": i,
					"hp": 300.0, "max_hp": 300.0, "point": "core", "heft": heft}
				var before := posture.chunks
				var contact: bool = kind == "ram" and posture.contact
				var result := posture.judge(hit)
				posture.apply(result, i)
				t.eq("no guard to fill", posture.posture, 0.0)
				t.eq("a single contact pays once", posture.chunks, before - int(contact))
				if kind == "shot":
					posture.contact = true
		t.eq("three rides at heft %.1f" % heft, posture.chunks, 0)
	quit(t.verdict())
