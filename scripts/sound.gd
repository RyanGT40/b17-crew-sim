## The engines, the guns, the rain, thunder and the radio in the headphones, made as the
## game runs rather than played from files.

var g
const ENG_MULT := [1.0, 1.042, 1.52, 2.02]
var _eng_pb: AudioStreamGeneratorPlayback
var _gun: AudioStreamPlayer
var _phase = [0.0, 0.0, 0.0, 0.0]
var _lp := 0.0
var _boom := 0.0


func setup() -> void:
	var gen = AudioStreamGenerator.new()
	gen.mix_rate = 22050
	gen.buffer_length = 0.15
	var ep = AudioStreamPlayer.new()
	ep.stream = gen
	ep.volume_db = -16.0
	g.add_child(ep)
	ep.play()
	_eng_pb = ep.get_stream_playback()
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var n = int(22050 * 0.07)
	var data = PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v = randf_range(-1, 1) * pow(1.0 - float(i) / n, 3.0)
		data.encode_s16(i * 2, int(v * 26000))
	wav.data = data
	_gun = AudioStreamPlayer.new()
	_gun.stream = wav
	_gun.max_polyphony = 8
	_gun.volume_db = -8.0
	g.add_child(_gun)


func fill() -> void:
	if _eng_pb == null:
		return
	var base = 54.0 * (0.75 + g.bomber.throttle * 0.45) * (0.6 + g.bomber.engines_alive() / 4.0 * 0.4)
	var frames = _eng_pb.get_frames_available()
	var loud: float = g.bomber.engines_alive() / 4.0 * 0.6 + (0.4 if g.bomber.engines_alive() else 0.0)
	var rain := 0.0
	var thunder := 0.0
	if g.storm.visible:
		rain = g.weather.rain(g.here(), g.bomber._t) * lerpf(0.012, 0.04, clampf(g.bomber.speed / 85.0, 0.0, 1.0)) * (0.6 if g.outside() else 1.0)
		thunder = g.weather.thunder(g.here(), g.bomber._t) * 0.05
	var phones := PackedFloat32Array()
	if g.started and not g.dead and g.radio.power and (g.mode == "radio" or g.mode == "gun" and g.cur == g.HATCH):
		phones = g.radio.audio(g.air_tick(), frames)
	elif g.seat() == "compass" and g.finder.way != g.finder.OFF:
		phones = g.finder.sound(g.air_tick(), frames)
	for i in frames:
		var s = 0.0
		for k in 4:
			_phase[k] = fmod(_phase[k] + base * ENG_MULT[k] / 22050.0, 1.0)
			s += _phase[k] * 2.0 - 1.0
		_lp += (s * 0.25 * loud - _lp) * 0.09
		if g._rumble > 0.0:
			_lp += randf_range(-0.05, 0.05) * g._rumble
		_boom -= _boom * 0.045
		if thunder > 0.0:
			_boom += randf_range(-thunder, thunder)
		var sound: float = _lp + _boom
		if rain > 0.0:
			sound += randf_range(-rain, rain)
		if not phones.is_empty():
			sound = sound * 0.36 + phones[i]
		_eng_pb.push_frame(Vector2(sound, sound))


func gunfire() -> void:
	if _gun:
		_gun.play()
