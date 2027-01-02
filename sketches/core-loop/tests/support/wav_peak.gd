extends RefCounted


# How loud the loudest sample of a 16 bit sound is, from 0 to 1.
static func of(wav: AudioStreamWAV) -> float:
	var data := wav.data
	var top := 0
	for i in range(0, data.size() - 1, 2):
		top = maxi(top, absi(data.decode_s16(i)))
	return top / 32767.0
