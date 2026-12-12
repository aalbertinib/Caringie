class_name Sfx
extends Node
## Interface sound effects, synthesised here at first play (no file),
## and the recorded voices of assets/sounds (play_voice). Display only:
## game.gd knows nothing about it.
## Setting « Volume des sons »: `sound_volume` (0: muted).
## Setting « Volume de la musique »: `music_volume` (0: muted).

const RATE := 22050
const VOICES := 10

## Music volume: applied at once to the current track (0: paused).
var music_volume := 0.5:
	set(v):
		music_volume = v
		_music_level()
var sound_volume := 0.7
var _streams := {}
var _players: Array = []
var _last := {}          # sound -> ms of the last play (anti-burst)
var _next := 0
var _off := false        # no screen: no sound

## Sound -> [gain in dB, minimum interval in ms].
const MIX := {
	"hover": [-20.0, 45], "click": [-10.0, 30], "toggle": [-12.0, 30], "open": [-12.0, 60],
	"close": [-14.0, 60], "select": [-11.0, 40], "confirm": [-8.0, 80], "error": [-9.0, 120],
	"coin": [-9.0, 80], "march": [-8.0, 120], "battle": [-5.0, 150], "conquest": [-7.0, 200],
	"turn": [-7.0, 400], "notify": [-11.0, 120], "victory": [-5.0, 1000], "defeat": [-6.0, 1000],
	"copy": [-10.0, 100], "page": [-14.0, 60], "undo": [-11.0, 80],
	"dice": [-9.0, 40], "dice_land": [-7.0, 40], "clock": [-6.0, 1500],
}


func _ready() -> void:
	# no screen (--headless tests): no sound; the dummy audio driver does not free
	# a playback in progress at shutdown (leak reported by Godot)
	_off = DisplayServer.get_name() == "headless"
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## Plays the background music: the tracks (res:// paths) in turn from a random one,
## each crossfading into the next MUSIC_FADE s before its end; a single track loops
## by its import. The same list already started continues without restarting.
## Volume at 0: paused, it resumes when the volume goes back up.
func play_music(paths: PackedStringArray) -> void:
	if _off or paths.is_empty():
		return
	if _music_mp.is_empty():
		for i in 2:
			var p := AudioStreamPlayer.new()
			add_child(p)
			_players.append(p)   # stopped with the others at shutdown
			_music_mp.append(p)
	if _music_list == paths and _music_mp[_music_cur].stream != null:
		_music_level()
		return
	stop_music()
	_music_list = paths
	_music_i = randi() % paths.size()
	_music_switch(0.0)


## Stops the background music.
func stop_music() -> void:
	_music_list = PackedStringArray()
	if _music_tween != null:
		_music_tween.kill()
	for p in _music_mp:
		p.stop()
		p.stream = null


const MUSIC_FADE := 4.0   # seconds of crossfade between two tracks
var _music_mp: Array[AudioStreamPlayer] = []   # two players, one per side of a crossfade
var _music_fade := [0.0, 0.0]   # fade gain of each player, times music_volume
var _music_cur := 0             # player of the track now playing
var _music_list := PackedStringArray()
var _music_i := 0               # its index in _music_list
var _music_tween: Tween


## Starts track _music_i on the idle player, fading it in over `fade` s while the
## current one fades out (fade 0: cut).
func _music_switch(fade: float) -> void:
	var st := load(_music_list[_music_i]) as AudioStream
	if st == null:
		push_warning("Musique introuvable : " + _music_list[_music_i])
		return
	var old := _music_cur
	_music_cur = 1 - old
	_music_mp[_music_cur].stream = st
	_music_mp[_music_cur].play()
	if _music_tween != null:
		_music_tween.kill()
	if fade <= 0.0:
		_music_fade = [0.0, 0.0]
		_music_fade[_music_cur] = 1.0
		_music_mp[old].stop()
		_music_level()
		return
	var from_old: float = _music_fade[old]
	var cur := _music_cur
	_music_tween = create_tween()
	_music_tween.tween_method(func(t: float) -> void:
		_music_fade[cur] = t
		_music_fade[old] = from_old * (1.0 - t)
		_music_level(), 0.0, 1.0, fade)
	_music_tween.tween_callback(_music_mp[old].stop)


## Next track MUSIC_FADE s before the end of the current one (its position does not
## move while paused). Tracks shorter than two fades just loop.
func _process(_delta: float) -> void:
	if _music_list.size() < 2:
		return
	var p := _music_mp[_music_cur]
	if p.stream == null or p.stream_paused or p.stream.get_length() < MUSIC_FADE * 2:
		return
	if p.get_playback_position() >= p.stream.get_length() - MUSIC_FADE:
		_music_i = (_music_i + 1) % _music_list.size()
		_music_switch(MUSIC_FADE)


func _music_level() -> void:
	for i in _music_mp.size():
		_music_mp[i].volume_db = linear_to_db(maxf(music_volume * _music_fade[i], 0.0001))
		_music_mp[i].stream_paused = music_volume <= 0.001


## A sound still playing at game shutdown would leak (audio server playback).
func _exit_tree() -> void:
	for p in _players:
		p.stop()
		p.stream = null
	_streams.clear()


## Plays a sound (name from MIX). pitch: 1 = normal pitch.
func play(sound_name: String, pitch := 1.0) -> void:
	if _off or sound_volume <= 0.001 or not MIX.has(sound_name):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(sound_name, -100000)) < int(MIX[sound_name][1]):
		return
	_last[sound_name] = now
	if not _streams.has(sound_name):
		_streams[sound_name] = _make(sound_name)
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[sound_name]
	p.pitch_scale = pitch
	p.volume_db = linear_to_db(sound_volume) + float(MIX[sound_name][0])
	p.play()

## Recorded voice (assets/sounds, the only sounds from a file): its own player,
## one voice at a time, at the sound volume.
var _voice: AudioStreamPlayer
func play_voice(stream: AudioStream) -> void:
	if _off or sound_volume <= 0.001 or stream == null:
		return
	if _voice == null:
		_voice = AudioStreamPlayer.new()
		add_child(_voice)
		_players.append(_voice)   # stopped with the others at shutdown
	_voice.stream = stream
	_voice.volume_db = linear_to_db(sound_volume) - 4.0
	_voice.play()


# --- Synthesis ----------------------------------------------------------------

func _buf(dur: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(dur * RATE))
	return b


## Note: frequency f0 -> f1, linear attack envelope then exponential
## decay (k per second); partials: [multiple, gain] added.
func _note(b: PackedFloat32Array, at: float, dur: float, f0: float, f1: float, amp: float, k: float,
		partials := [[1.0, 1.0]], attack := 0.004, wave := "sine") -> void:
	var start := int(at * RATE)
	var n := int(dur * RATE)
	var ph := []
	for _p in partials:
		ph.append(0.0)
	for i in n:
		var j := start + i
		if j >= b.size():
			break
		var t := float(i) / RATE
		var f := lerpf(f0, f1, t / dur)
		var env := (t / attack if t < attack else exp(-k * (t - attack))) * amp
		var s := 0.0
		for q in partials.size():
			ph[q] += TAU * f * partials[q][0] / RATE
			var x: float = ph[q]
			match wave:
				"tri":
					s += (2.0 / PI) * asin(sin(x)) * partials[q][1]
				"saw":
					s += (fmod(x / TAU, 1.0) * 2.0 - 1.0) * partials[q][1] * 0.6
				_:
					s += sin(x) * partials[q][1]
		b[j] += s * env


## Filtered noise (one-pole low-pass, coefficient lp0 -> lp1), decay k.
func _noise(b: PackedFloat32Array, at: float, dur: float, amp: float, k: float, lp0 := 0.3, lp1 := 0.3) -> void:
	var start := int(at * RATE)
	var n := int(dur * RATE)
	var y := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		var j := start + i
		if j >= b.size():
			break
		var t := float(i) / RATE
		y += lerpf(lp0, lp1, t / dur) * (rng.randf_range(-1.0, 1.0) - y)
		b[j] += y * amp * exp(-k * t)


func _make(sound_name: String) -> AudioStreamWAV:
	var b: PackedFloat32Array
	match sound_name:
		"hover":
			b = _buf(0.04)
			_note(b, 0, 0.04, 2300, 2200, 0.5, 120)
		"click":
			b = _buf(0.07)
			_note(b, 0, 0.07, 1250, 700, 0.6, 70)
			_noise(b, 0, 0.012, 0.4, 300, 0.8, 0.8)
		"toggle":
			b = _buf(0.06)
			_note(b, 0, 0.06, 1500, 1400, 0.55, 80)
		"open":
			b = _buf(0.16)
			_note(b, 0, 0.16, 420, 780, 0.5, 18, [[1.0, 1.0], [2.0, 0.25]], 0.01)
		"close":
			b = _buf(0.13)
			_note(b, 0, 0.13, 760, 420, 0.45, 22, [[1.0, 1.0], [2.0, 0.2]], 0.006)
		"select":
			b = _buf(0.16)
			_note(b, 0, 0.1, 660, 660, 0.45, 30, [[1.0, 1.0], [3.0, 0.15]])
			_note(b, 0.05, 0.11, 990, 990, 0.4, 30, [[1.0, 1.0], [3.0, 0.15]])
		"confirm":
			b = _buf(0.5)
			_note(b, 0, 0.4, 1046.5, 1046.5, 0.4, 9, [[1.0, 1.0], [2.76, 0.18], [5.4, 0.06]])
			_note(b, 0.08, 0.42, 1568, 1568, 0.38, 8, [[1.0, 1.0], [2.76, 0.18], [5.4, 0.06]])
		"error":
			b = _buf(0.26)
			_note(b, 0, 0.11, 230, 190, 0.5, 14, [[1.0, 1.0], [3.0, 0.35], [5.0, 0.15]], 0.004)
			_note(b, 0.12, 0.13, 200, 160, 0.5, 14, [[1.0, 1.0], [3.0, 0.35], [5.0, 0.15]], 0.004)
		"coin":
			b = _buf(0.38)
			_note(b, 0, 0.3, 2093, 2093, 0.3, 14, [[1.0, 1.0], [1.5, 0.5], [2.0, 0.25]], 0.002)
			_note(b, 0.06, 0.32, 3136, 3136, 0.25, 12, [[1.0, 1.0], [1.5, 0.4]], 0.002)
		"march":
			b = _buf(0.34)
			for t0 in [0.0, 0.15]:
				_note(b, t0, 0.15, 120, 55, 0.9, 22)
				_noise(b, t0, 0.07, 0.35, 50, 0.12, 0.05)
		"battle":
			b = _buf(0.8)
			_note(b, 0, 0.6, 85, 38, 1.0, 6)
			_noise(b, 0, 0.7, 0.6, 5, 0.5, 0.04)
			_note(b, 0.02, 0.35, 1220, 1180, 0.22, 10, [[1.0, 1.0], [1.52, 0.6], [2.3, 0.3]], 0.001)
		"conquest":
			b = _buf(0.75)
			_note(b, 0, 0.3, 392, 392, 0.35, 4, [[1.0, 1.0], [2.0, 0.4], [3.0, 0.2]], 0.03, "saw")
			_note(b, 0.22, 0.5, 523.3, 523.3, 0.35, 4, [[1.0, 1.0], [2.0, 0.4], [3.0, 0.2]], 0.03, "saw")
			_lowpass(b, 0.25)
		"turn":
			b = _buf(1.0)
			var nt := [659.3, 784.0, 987.8]
			for i in nt.size():
				_note(b, i * 0.1, 0.8, nt[i], nt[i], 0.3, 5, [[1.0, 1.0], [2.0, 0.2], [3.0, 0.08]], 0.005)
		"notify":
			b = _buf(0.3)
			_note(b, 0, 0.25, 880, 880, 0.35, 14, [[1.0, 1.0], [2.0, 0.2]])
			_note(b, 0.06, 0.24, 1318.5, 1318.5, 0.3, 14, [[1.0, 1.0], [2.0, 0.2]])
		"victory":
			b = _buf(1.6)
			var fan := [523.3, 659.3, 784.0, 1046.5]
			for i in fan.size():
				var long := i == fan.size() - 1
				_note(b, i * 0.16, 0.9 if long else 0.2, fan[i], fan[i], 0.4, 2.5 if long else 9.0, [[1.0, 1.0], [2.0, 0.35], [3.0, 0.15]], 0.01, "tri")
		"defeat":
			b = _buf(1.5)
			var dn := [392.0, 311.1, 261.6]
			for i in dn.size():
				_note(b, i * 0.32, 0.9, dn[i], dn[i] * 0.98, 0.38, 3.5, [[1.0, 1.0], [2.0, 0.25]], 0.02, "tri")
		"copy":
			b = _buf(0.14)
			_note(b, 0, 0.05, 1500, 1500, 0.4, 50)
			_note(b, 0.06, 0.06, 2000, 2000, 0.4, 50)
		"page":
			b = _buf(0.18)
			_noise(b, 0, 0.18, 0.5, 14, 0.05, 0.4)
		"clock":   # pendulum: tick, tock, tick, tock
			b = _buf(1.7)
			for i in 4:
				_note(b, i * 0.42, 0.08, 1800.0 if i % 2 == 0 else 1350.0, 1600.0 if i % 2 == 0 else 1200.0, 0.55, 60, [[1.0, 1.0], [2.7, 0.3]], 0.001)
				_noise(b, i * 0.42, 0.02, 0.3, 120, 0.6, 0.6)
		"undo":
			b = _buf(0.15)
			_note(b, 0, 0.15, 900, 500, 0.4, 20, [[1.0, 1.0], [2.0, 0.2]])
		"dice":   # rolling die: wooden knocks more and more spaced out
			b = _buf(0.62)
			var t0 := 0.0
			var gap := 0.045
			for i in 8:
				_note(b, t0, 0.05, 1700 - i * 90, 1100 - i * 60, 0.32 - i * 0.025, 60, [[1.0, 1.0], [2.3, 0.4]], 0.001)
				_noise(b, t0, 0.025, 0.3 - i * 0.02, 900, 0.9, 0.6)
				t0 += gap
				gap *= 1.28
		"dice_land":   # the die lands: a dull knock, then a small clack
			b = _buf(0.22)
			_note(b, 0, 0.16, 260, 170, 0.7, 26)
			_noise(b, 0, 0.03, 0.45, 600, 0.9, 0.5)
			_note(b, 0.05, 0.05, 1500, 1300, 0.25, 70)
		_:
			b = _buf(0.05)
	return _wav(b)


func _lowpass(b: PackedFloat32Array, a: float) -> void:
	var y := 0.0
	for i in b.size():
		y += a * (b[i] - y)
		b[i] = y


## Samples -> 16-bit mono AudioStreamWAV, with a 5 ms fade-out.
func _wav(b: PackedFloat32Array) -> AudioStreamWAV:
	var fade := mini(int(0.005 * RATE), b.size())
	for i in fade:
		b[b.size() - 1 - i] *= float(i) / fade
	var bytes := PackedByteArray()
	bytes.resize(b.size() * 2)
	for i in b.size():
		bytes.encode_s16(i * 2, int(clampf(b[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w
