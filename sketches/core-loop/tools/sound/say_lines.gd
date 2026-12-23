extends SceneTree
# Writes babble as the game says it: -- <out folder> <speaker>=<line> ... ; a line that starts with ! names a wordless sound.
const VoiceBank := preload("res://src/presentation/voice_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(args[0])
	for i in range(1, args.size()):
		var speaker := args[i].get_slice("=", 0)
		var line := args[i].substr(speaker.length() + 1)
		var started := Time.get_ticks_usec()
		var buf := VoiceBank.sound(speaker, line.substr(1), i) if line.begins_with("!") else VoiceBank.say(speaker, line)
		var took := (Time.get_ticks_usec() - started) / 1000.0
		Synth.to_wav(buf).save_to_wav("%s/%02d_%s.wav" % [args[0], i, speaker])
		print("%02d %s %.2f s, made in %.0f ms: %s" % [i, speaker, buf.size() / 44100.0, took, line])
	quit()
