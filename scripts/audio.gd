extends Node
## Procedural audio (autoload "Sfx").
## Every sound effect and the background music loop are synthesised at start-up,
## so the project needs no external audio assets. Generation is spread across
## frames (one sound per frame) so low-end devices never freeze.

const RATE := 22050
const MUSIC_RATE := 8000
const POOL_SIZE := 14

var sounds := {}
var is_ready := false
var progress := 0.0
var listener := Vector2.ZERO
var rng := RandomNumberGenerator.new()

var _pool: Array = []
var _next := 0
var _queue: Array = []
var _total := 1
var _music: AudioStreamPlayer
var _music_started := false

func _ready() -> void:
	rng.seed = 20240607
	call_deferred("_warm_tts")
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	add_child(_music)
	_queue = [
		"shot_pistol", "shot_deagle", "shot_smg", "shot_rifle", "shot_shotgun", "shot_awp",
		"knife", "reload", "empty", "hit", "hurt", "death", "explosion", "beep", "plant",
		"defuse", "step", "ui_click", "ui_confirm", "buy", "round_start", "round_win",
		"round_lose", "radio", "kill", "headshot", "double", "triple", "multi", "elim", "music",
	]
	_total = _queue.size()

func _process(_delta: float) -> void:
	if _queue.is_empty():
		if not is_ready:
			is_ready = true
			progress = 1.0
		_update_music()
		return
	var sname: String = _queue.pop_front()
	sounds[sname] = _build(sname)
	progress = 1.0 - float(_queue.size()) / float(_total)

func _update_music() -> void:
	if not sounds.has("music"):
		return
	_music.volume_db = linear_to_db(maxf(Global.music_volume * 0.55, 0.0001))
	if not _music_started:
		_music_started = true
		_music.stream = sounds["music"]
		_music.play()
	elif not _music.playing and Global.music_volume > 0.0:
		_music.play()

# ---------------------------------------------------------------- voice
var _voice_id := ""
var _voice_tried := false

## The English voice, looked up once. Listing the voices on every kill is a slow call on the
## main thread (it made the game stall and delayed the callout), so it runs at start-up instead.
func _tts_voice() -> String:
	if _voice_tried:
		return _voice_id
	_voice_tried = true
	var voices := DisplayServer.tts_get_voices()
	for v in voices:
		if str(v.get("language", "")).begins_with("en"):
			_voice_id = str(v["id"])
			break
	if _voice_id == "" and not voices.is_empty():
		_voice_id = str(voices[0]["id"])
	return _voice_id

func _warm_tts() -> void:
	if DisplayServer.get_name() != "headless":
		_tts_voice()

## Speaks a short callout with the system text-to-speech voice (no audio assets needed).
## Returns false when voice is off or the platform has no TTS voice, so the caller can
## rely on the normal chime instead.
func announce(text: String) -> bool:
	if text == "" or not Global.kill_voice or DisplayServer.get_name() == "headless":
		return false
	var vid := _tts_voice()
	if vid == "":
		return false
	DisplayServer.tts_speak(text, vid, clampi(int(Global.sfx_volume * 100.0), 0, 100), 1.0, 1.15, 0, true)
	return true

# ---------------------------------------------------------------- playback
## Custom sound files override the built-in sounds. The file is looked up by sound id,
## e.g. res://assets/sounds/go_go_go.ogg. When no file exists, the built-in sound is used.
const CUSTOM_SOUND_DIR := "res://assets/sounds/"
func _load_custom(sname: String):
	if sounds.has(sname):
		return sounds[sname]
	for ext in ["ogg", "wav", "mp3"]:
		var path: String = CUSTOM_SOUND_DIR + sname + "." + str(ext)
		if ResourceLoader.exists(path):
			var st = load(path)
			if st != null:
				sounds[sname] = st
				return st
	return null

func play(sname: String, vol: float = 1.0, pitch: float = 1.0) -> void:
	_load_custom(sname)
	if not sounds.has(sname):
		return
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = sounds[sname]
	p.volume_db = linear_to_db(maxf(vol * Global.sfx_volume, 0.0001))
	p.pitch_scale = pitch
	p.play()

func play_at(sname: String, pos: Vector2, vol: float = 1.0, pitch: float = 1.0) -> void:
	_load_custom(sname)
	var d := pos.distance_to(listener)
	if d > 1500.0:
		return
	var att := clampf(1.0 - d / 1500.0, 0.0, 1.0)
	att = att * att
	if att < 0.02:
		return
	play(sname, vol * att, pitch * randf_range(0.96, 1.04))

# --------------------------------------------------------------- synthesis
func _build(sname: String) -> AudioStreamWAV:
	match sname:
		"shot_pistol": return _gun(0.22, 22.0, 220.0, 90.0, 0.55, 0.7, 0.45)
		"shot_deagle": return _gun(0.34, 15.0, 160.0, 55.0, 0.9, 0.65, 0.35)
		"shot_smg": return _gun(0.16, 30.0, 260.0, 110.0, 0.4, 0.75, 0.5)
		"shot_rifle": return _gun(0.30, 17.0, 180.0, 60.0, 0.75, 0.6, 0.38)
		"shot_shotgun": return _gun(0.48, 11.0, 130.0, 40.0, 1.0, 0.45, 0.25)
		"shot_awp": return _gun(0.85, 6.5, 120.0, 32.0, 1.0, 0.8, 0.22)
		"knife": return _swoosh(0.2)
		"reload": return _reload()
		"empty": return _click(0.06, 1400.0, 0.5)
		"hit": return _thud(0.1, 380.0, 0.8)
		"hurt": return _thud(0.16, 160.0, 1.0)
		"death": return _sweep(0.5, 320.0, 70.0, 0.6, 5.0)
		"explosion": return _explosion()
		"beep": return _tone(0.09, 1900.0, 0.5, 0)
		"plant": return _arp([523.0, 659.0, 784.0, 1046.0], 0.09, 0.45)
		"defuse": return _arp([1046.0, 784.0, 659.0, 523.0, 784.0, 1046.0], 0.08, 0.45)
		"step": return _thud(0.06, 110.0, 0.35)
		"ui_click": return _click(0.05, 900.0, 0.45)
		"ui_confirm": return _arp([660.0, 880.0], 0.07, 0.4)
		"buy": return _arp([1318.0, 1760.0, 2093.0], 0.05, 0.35)
		"round_start": return _arp([392.0, 523.0, 659.0, 784.0], 0.11, 0.45)
		"round_win": return _arp([523.0, 659.0, 784.0, 1046.0, 1318.0], 0.12, 0.5)
		"round_lose": return _arp([392.0, 330.0, 262.0, 196.0], 0.16, 0.5)
		"radio": return _arp([1200.0, 900.0], 0.04, 0.3)
		"kill": return _arp([880.0, 1320.0], 0.05, 0.4)
		"headshot": return _arp([1320.0, 1760.0, 2640.0], 0.04, 0.45)
		"double": return _arp([660.0, 880.0, 990.0], 0.05, 0.45)
		"triple": return _arp([523.0, 784.0, 1046.0, 1318.0], 0.05, 0.5)
		"multi": return _arp([392.0, 587.0, 784.0, 1175.0, 1568.0], 0.05, 0.55)
		"elim": return _arp([523.0, 659.0, 784.0, 1046.0, 1318.0, 1568.0], 0.07, 0.55)
		"music": return _music_loop()
	return _click(0.05, 800.0, 0.3)

func _to_wav(f: PackedFloat32Array, rate: int, loop: bool = false) -> AudioStreamWAV:
	var n := f.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		bytes.encode_s16(i * 2, int(clampf(f[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w

func _gun(dur: float, decay: float, f0: float, f1: float, thump: float, crack: float, lp: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lpv := 0.0
	var prev := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var env := exp(-t * decay)
		var nz := rng.randf_range(-1.0, 1.0)
		lpv += (nz - lpv) * lp
		var hp := nz - prev
		prev = nz
		var f := lerpf(f0, f1, clampf(t / dur, 0.0, 1.0))
		phase += TAU * f / RATE
		var s := (lpv * (1.0 - crack) + hp * 0.5 * crack) * env * 1.6
		s += sin(phase) * thump * exp(-t * decay * 0.55)
		out[i] = tanh(s * 1.2) * 0.9
	return _to_wav(out, RATE)

func _swoosh(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lpv := 0.0
	for i in range(n):
		var t := float(i) / n
		var env := sin(t * PI)
		var k := lerpf(0.05, 0.5, t)
		lpv += (rng.randf_range(-1.0, 1.0) - lpv) * k
		out[i] = lpv * env * 0.9
	return _to_wav(out, RATE)

func _click(dur: float, freq: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / RATE
		var env := exp(-t * 90.0)
		out[i] = (sin(TAU * freq * t) * 0.6 + rng.randf_range(-1.0, 1.0) * 0.4) * env * amp
	return _to_wav(out, RATE)

func _reload() -> AudioStreamWAV:
	var n := int(0.6 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var hits := [0.0, 0.32]
	var freqs := [700.0, 1100.0]
	for h in range(2):
		var start := int(float(hits[h]) * RATE)
		var fr: float = freqs[h]
		for i in range(int(0.1 * RATE)):
			var idx := start + i
			if idx >= n:
				break
			var t := float(i) / RATE
			var env := exp(-t * 55.0)
			out[idx] += (sin(TAU * fr * t) * 0.5 + rng.randf_range(-1.0, 1.0) * 0.5) * env * 0.7
	return _to_wav(out, RATE)

func _thud(dur: float, freq: float, amp: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lpv := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var env := exp(-t * (6.0 / dur))
		lpv += (rng.randf_range(-1.0, 1.0) - lpv) * 0.3
		out[i] = (sin(TAU * freq * t) * 0.7 + lpv * 0.5) * env * amp
	return _to_wav(out, RATE)

func _sweep(dur: float, f0: float, f1: float, amp: float, decay: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in range(n):
		var t := float(i) / n
		phase += TAU * lerpf(f0, f1, t) / RATE
		var saw := fmod(phase / TAU, 1.0) * 2.0 - 1.0
		out[i] = (saw * 0.5 + sin(phase) * 0.5) * exp(-t * decay) * amp
	return _to_wav(out, RATE)

func _tone(dur: float, freq: float, amp: float, wave: int) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var t := float(i) / RATE
		var env := minf(1.0, float(n - i) / (RATE * 0.01)) * minf(1.0, float(i) / (RATE * 0.004))
		var s := sin(TAU * freq * t)
		if wave == 1:
			s = 1.0 if s > 0.0 else -1.0
		out[i] = s * env * amp
	return _to_wav(out, RATE)

func _arp(notes: Array, note_dur: float, amp: float) -> AudioStreamWAV:
	var per := int(note_dur * RATE)
	var n := per * notes.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for k in range(notes.size()):
		var fr: float = notes[k]
		for i in range(per):
			var t := float(i) / RATE
			var env := exp(-t * 11.0)
			var s := sin(TAU * fr * t) + 0.35 * sin(TAU * fr * 2.0 * t)
			out[k * per + i] = s * env * amp * 0.7
	return _to_wav(out, RATE)

func _explosion() -> AudioStreamWAV:
	var dur := 1.7
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lpv := 0.0
	var phase := 0.0
	for i in range(n):
		var t := float(i) / RATE
		var env := exp(-t * 2.6)
		lpv += (rng.randf_range(-1.0, 1.0) - lpv) * lerpf(0.5, 0.04, clampf(t / 0.9, 0.0, 1.0))
		phase += TAU * lerpf(70.0, 24.0, clampf(t / dur, 0.0, 1.0)) / RATE
		var s := lpv * env * 2.2 + sin(phase) * exp(-t * 1.6) * 0.9
		out[i] = tanh(s) * 0.95
	return _to_wav(out, RATE)

# ------------------------------------------------------------------ music
func _music_loop() -> AudioStreamWAV:
	var bpm := 104.0
	var beat := 60.0 / bpm
	var beats := 16
	var n := int(beat * beats * MUSIC_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var r := MUSIC_RATE
	# Chord progression (Am - F - G - Em), one chord per bar.
	var roots := [110.0, 87.31, 98.0, 82.41]
	var chords := [
		[220.0, 261.63, 329.63, 440.0],
		[174.61, 220.0, 261.63, 349.23],
		[196.0, 246.94, 293.66, 392.0],
		[164.81, 196.0, 246.94, 329.63],
	]
	# Bass: eighth notes
	var eighth := int(beat * 0.5 * r)
	for k in range(beats * 2):
		var bar := (k / 8) % 4
		var fr: float = roots[bar]
		if k % 4 == 3:
			fr *= 1.5
		var start := k * eighth
		for i in range(eighth):
			var idx := start + i
			if idx >= n:
				break
			var t := float(i) / r
			var env := exp(-t * 7.0)
			var ph := fmod(t * fr, 1.0)
			var saw := ph * 2.0 - 1.0
			out[idx] += (saw * 0.35 + sin(TAU * t * fr) * 0.4) * env * 0.5
	# Arpeggio: sixteenth notes
	var sixteenth := int(beat * 0.25 * r)
	var pattern := [0, 2, 1, 3, 2, 1, 3, 2]
	for k in range(beats * 4):
		var bar := (k / 16) % 4
		var ch: Array = chords[bar]
		var fr: float = ch[pattern[k % 8]]
		if (k % 16) >= 8:
			fr *= 2.0
		var start := k * sixteenth
		for i in range(sixteenth):
			var idx := start + i
			if idx >= n:
				break
			var t := float(i) / r
			var env := exp(-t * 16.0)
			var sq := 1.0 if fmod(t * fr, 1.0) < 0.5 else -1.0
			out[idx] += sq * env * 0.07
	# Drums
	for b in range(beats):
		var start := int(b * beat * r)
		# kick
		for i in range(int(0.16 * r)):
			var idx := start + i
			if idx >= n:
				break
			var t := float(i) / r
			out[idx] += sin(TAU * (45.0 * t + 12.0 * (1.0 - exp(-t * 30.0)) / 30.0 * 3.0 + 55.0 * t)) * exp(-t * 20.0) * 0.8
		# snare on 2 and 4
		if b % 2 == 1:
			for i in range(int(0.12 * r)):
				var idx := start + i
				if idx >= n:
					break
				var t := float(i) / r
				out[idx] += rng.randf_range(-1.0, 1.0) * exp(-t * 30.0) * 0.28
		# hats on the off-beat
		var hs := start + int(beat * 0.5 * r)
		for i in range(int(0.03 * r)):
			var idx := hs + i
			if idx >= n:
				break
			var t := float(i) / r
			out[idx] += rng.randf_range(-1.0, 1.0) * exp(-t * 120.0) * 0.16
	# Normalise
	var peak := 0.001
	for i in range(n):
		peak = maxf(peak, absf(out[i]))
	var g := 0.8 / peak
	for i in range(n):
		out[i] *= g
	return _to_wav(out, MUSIC_RATE, true)
