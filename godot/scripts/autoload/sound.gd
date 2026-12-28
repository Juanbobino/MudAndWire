extends Node
## Battle sound (atmosphere-and-audio.js). The original plays five recordings
## and builds every other sound from filtered noise and swept tones in Web
## Audio; this ports both: recordings from assets/audio, and the synthesised
## sounds rendered once into AudioStreamWAV clips and cached.
##
## Three volume groups follow the original's buses: ambient, combat and
## interface. Stereo position uses five panned buses.
##
## The company wireless (remarks-and-radio.js) sits off to the left: Morse
## and receiver noise now and then, and rarely a quiet song on the set.

const RATE := 22050
const PANS := [-0.8, -0.4, 0.0, 0.4, 0.8]
const SAMPLES := {
	"distantExplosion": "res://assets/audio/distant-explosion.wav",
	"friendlyRifle": "res://assets/audio/friendly-rifle.wav",
	"enemyRifle": "res://assets/audio/enemy-rifle.wav",
	"attackWhistle": "res://assets/audio/attack-whistle.wav",
	"rain": "res://assets/audio/rain.wav",
	"plane": "res://assets/audio/plane.wav",
}
const VOICES := 40
const RADIO_SONG := "res://assets/audio/radio-song.wav"
## MW_COMPANY_AUDIO.
const WIRELESS_GAIN := 0.12
const SONG_GAIN := 0.022
const SONG_CHANCE := 0.22
const SONG_GAP := 420.0
const RADIO_PAN := -0.65
const MORSE := ["...- ...- ...-", ".-. . -.-. . .. ...- . -..", ".- -.-. -.-", "... - .- -. -.. / - ---"]

## MW_SETTINGS defaults for sound.
const DEFAULTS := {
	"ambientEnabled": true, "ambientVolume": 0.45, "combatVolume": 0.65,
	"interfaceVolume": 0.45, "backgroundEffects": true, "muted": false,
}
var settings := DEFAULTS.duplicate()

var _noise := PackedFloat32Array()
var _samples: Dictionary = {}
var _clips: Dictionary = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _queue: Array = []
var _beds: Dictionary = {}
var _bed_levels: Dictionary = {}
var _now := 0.0
var _last_combat := -100.0
var _last_interface := -100.0
var _random := RandomNumberGenerator.new()
# The wireless (mwRadioState): a clock that runs only while the battle is live.
var _radio_clock := 0.0
var _next_radio := -1.0
var _last_song := -INF
var _radio_game: Dictionary = {}
var _song: AudioStreamPlayer
var _song_fade := 1.0
var _song_stopping := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_random.seed = 0x19160701
	# The web player wires buses added at run time into a loop with Master,
	# and the browser mutes any such loop: no sound at all. It also ignores
	# the panner effect, so on the web every sound simply goes to Master.
	for i in (0 if OS.has_feature("web") else PANS.size()):
		var bus := AudioServer.bus_count
		AudioServer.add_bus(bus)
		AudioServer.set_bus_name(bus, "Pan%d" % i)
		AudioServer.set_bus_send(bus, "Master")
		var panner := AudioEffectPanner.new()
		panner.pan = PANS[i]
		AudioServer.add_bus_effect(bus, panner)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_voices.append(p)
	for key in SAMPLES:
		if ResourceLoader.exists(SAMPLES[key]):
			_samples[key] = load(SAMPLES[key])
	_noise = _noise_buffer()
	_make_bed("wind", _filtered_loop("lowpass", 430.0))
	_make_bed("hiss", _filtered_loop("highpass", 1350.0))
	_make_bed("rumble", _filtered_loop("lowpass", 82.0))
	_make_bed("aircraft", _filtered_loop("bandpass", 100.0))
	if _samples.has("rain"):
		var rain: AudioStream = _samples.rain.duplicate()
		if rain is AudioStreamWAV:
			rain.loop_mode = AudioStreamWAV.LOOP_FORWARD
			rain.loop_end = int(rain.get_length() * rain.mix_rate)
		_make_bed("rain", rain)
	if _samples.has("plane"):
		var plane: AudioStream = _samples.plane.duplicate()
		if plane is AudioStreamWAV:
			plane.loop_mode = AudioStreamWAV.LOOP_FORWARD
			plane.loop_end = int(plane.get_length() * plane.mix_rate)
		_make_bed("plane", plane)
	Game.sound_event.connect(_on_event)


# ---------- synthesis ----------

## Ports audioNoiseBuffer(): four seconds of white noise mixed with brown noise.
func _noise_buffer() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(RATE * 4)
	var brown := 0.0
	for i in out.size():
		var white := _random.randf() * 2.0 - 1.0
		brown = (brown + 0.023 * white) / 1.023
		out[i] = white * 0.65 + brown * 2.5
	return out


## A two-pole filter close to the Web Audio biquad (lowpass, highpass or bandpass).
static func _filter(data: PackedFloat32Array, kind: String, frequency: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * frequency / RATE)
	var out := PackedFloat32Array()
	out.resize(data.size())
	var l1 := 0.0
	var l2 := 0.0
	var h1 := 0.0
	var h2 := 0.0
	for i in data.size():
		var x := data[i]
		l1 += a * (x - l1)
		l2 += a * (l1 - l2)
		match kind:
			"lowpass":
				out[i] = l2
			"highpass":
				out[i] = x - l2
			_:
				# Band: the low-passed signal with its slow drift removed.
				h1 += a * 0.5 * (l2 - h1)
				h2 += a * 0.5 * (h1 - h2)
				out[i] = (l2 - h2) * 2.0
	return out


static func _to_wav(data: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = data.size()
	return w


## Filtered noise that loops without a click: the tail is faded into the head.
func _filtered_loop(kind: String, frequency: float) -> AudioStreamWAV:
	var f := _filter(_noise, kind, frequency)
	var fade := RATE / 2
	var n := f.size() - fade
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = f[i]
	for i in fade:
		var t := float(i) / fade
		out[i] = f[n + i] * (1.0 - t) + f[i] * t
	return _to_wav(out, true)


## Ports the envelope of audioNoiseEvent(): a fast exponential attack and decay.
static func _envelope(i: int, attack: float, duration: float) -> float:
	var t := float(i) / RATE
	if t < attack:
		return 0.0001 * pow(10000.0, t / attack)
	if t > duration:
		return 0.0
	return pow(0.0001, (t - attack) / maxf(0.001, duration - attack))


func _noise_clip(duration: float, frequency: float) -> AudioStreamWAV:
	var key := "n%d:%d" % [roundi(duration * 1000), roundi(frequency)]
	if _clips.has(key):
		return _clips[key]
	var frames := int((duration + 0.03) * RATE)
	var start := _random.randi_range(0, maxi(0, _noise.size() - frames - 1))
	var raw := _noise.slice(start, start + frames)
	# A sound longer than the noise itself (thunder close by) goes round again.
	while raw.size() < frames:
		raw.append_array(_noise.slice(0, frames - raw.size()))
	var f := _filter(raw, "lowpass", frequency)
	for i in frames:
		f[i] *= _envelope(i, 0.012, duration)
	_clips[key] = _to_wav(f)
	return _clips[key]


func _tone_clip(f0: float, f1: float, duration: float, wave: String) -> AudioStreamWAV:
	var key := "t%d:%d:%d:%s" % [roundi(f0), roundi(f1), roundi(duration * 1000), wave]
	if _clips.has(key):
		return _clips[key]
	var frames := int((duration + 0.02) * RATE)
	var out := PackedFloat32Array()
	out.resize(frames)
	var phase := 0.0
	var end := maxf(20.0, f1)
	for i in frames:
		var t := minf(1.0, float(i) / RATE / duration)
		var freq := f0 * pow(end / f0, t)
		phase = fmod(phase + freq / RATE, 1.0)
		var v := sin(phase * TAU) if wave == "sine" else (phase * 2.0 - 1.0 if wave == "sawtooth" else 1.0 - 4.0 * absf(phase - 0.5))
		out[i] = v * _envelope(i, 0.025, duration)
	_clips[key] = _to_wav(out)
	return _clips[key]


# ---------- playback ----------

func _group_volume(group: String) -> float:
	if settings.muted:
		return 0.0
	match group:
		"ambient":
			return settings.ambientVolume if settings.ambientEnabled and _live() else 0.0
		"combat":
			var busy: bool = not Game.G.is_empty() and (Game.G.assault.any(func(a): return a != null) or Game.G.attackPending)
			return settings.combatVolume * (1.08 if busy else 1.0) if _live() else 0.0
		_:
			return settings.interfaceVolume


func _live() -> bool:
	return not Game.G.is_empty() and Game.G.running and Game.G.result == ""


func _pan_bus(pan: float) -> String:
	if OS.has_feature("web"):
		return "Master"
	var best := 0
	for i in PANS.size():
		if absf(PANS[i] - pan) < absf(PANS[best] - pan):
			best = i
	return "Pan%d" % best


## Plays a clip now or after a delay (seconds of real time).
func _play(stream: AudioStream, group: String, volume: float, pan := 0.0, rate := 1.0, delay := 0.0) -> void:
	if stream == null:
		return
	if delay > 0.0:
		_queue.append({"at": _now + delay, "args": [stream, group, volume, pan, rate]})
		return
	var level := volume * _group_volume(group)
	if level <= 0.00001:
		return
	var p: AudioStreamPlayer = null
	for i in VOICES:
		var v := _voices[(_next_voice + i) % VOICES]
		if not v.playing:
			p = v
			break
	if p == null:
		p = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	p.stream = stream
	p.bus = _pan_bus(pan)
	p.volume_db = linear_to_db(level)
	p.pitch_scale = rate
	p.play()


func _noise_event(group: String, volume: float, duration: float, frequency: float, pan := 0.0, delay := 0.0) -> void:
	_play(_noise_clip(duration, frequency), group, volume, pan, 1.0, delay)


func _tone_event(group: String, f0: float, f1: float, volume: float, duration: float, wave := "sine", pan := 0.0, delay := 0.0) -> void:
	_play(_tone_clip(f0, f1, duration, wave), group, volume, pan, 1.0, delay)


func _sample(name: String, group: String, volume: float, pan := 0.0, rate := 1.0) -> bool:
	if not _samples.has(name):
		return false
	_play(_samples[name], group, volume, pan, rate)
	return true


func _on_event(kind: String, x: float, side: int) -> void:
	var pan := 0.0
	match kind:
		"rifle", "machinegun":
			pan = -0.25 if side == 0 else 0.25
		"impact":
			pan = 0.25 if side == 0 else -0.25
		"shell":
			pan = -0.5 if side == 0 else 0.5
		"grenade", "bayonet":
			pan = clampf((x - 500.0) / 500.0, -1.0, 1.0)
	play(kind, pan, side)


## Ports soundPlay().
func play(kind: String, pan := 0.0, side := 0) -> void:
	if kind == "interface" or kind == "order":
		if _now - _last_interface < 0.06:
			return
		_last_interface = _now
		_tone_event("interface", 220.0 if kind == "order" else 370.0, 160.0 if kind == "order" else 320.0, 0.024, 0.09, "triangle")
		return
	if not _live() or _now - _last_combat < 0.022:
		return
	_last_combat = _now
	match kind:
		"rifle":
			if not _sample("enemyRifle" if side == 1 else "friendlyRifle", "combat", 0.18, pan, 0.98 + _random.randf() * 0.04):
				_noise_event("combat", 0.12, 0.1, 2600.0, pan)
				_tone_event("combat", 110.0, 55.0, 0.03, 0.13, "triangle", pan)
		"machinegun":
			for i in 5:
				_noise_event("combat", 0.075, 0.06, 2100.0, pan, i * 0.065)
		"shell", "impact":
			var hit := kind == "impact"
			_noise_event("combat", 0.19 if hit else 0.105, 1.05 if hit else 0.42, 310.0 if hit else 650.0, pan)
			_tone_event("combat", 70.0, 30.0, 0.055 if hit else 0.025, 0.65, "sine", pan)
		"grenade":
			# grenades.js: a sharp crack over a short low burst.
			_noise_event("combat", 0.09, 0.08, 1700.0, pan)
			_noise_event("combat", 0.07, 0.29, 280.0, pan, 0.025)
			_tone_event("combat", 74.0, 38.0, 0.024, 0.32, "triangle", pan)
		"flare":
			_noise_event("combat", 0.07, 0.15, 1800.0, pan)
			_tone_event("combat", 760.0, 160.0, 0.012, 0.65, "sine", pan)
		"bayonet":
			# Steel on steel, or a butt on wood and webbing.
			if _random.randf() < 0.6:
				_ring(0.014, pan, 0.0, 1.5 + _random.randf() * 0.7)
				_noise_event("combat", 0.03, 0.05, 3000.0, pan)
			else:
				_noise_event("combat", 0.075, 0.12, 420.0, pan)
		"whistle":
			if not _sample("attackWhistle", "combat", 0.12, pan, 0.98 + _random.randf() * 0.04):
				_noise_event("combat", 0.035, 0.8, 2200.0, pan)
				_tone_event("combat", 930.0, 1390.0, 0.065, 0.24, "sine", pan)
				_tone_event("combat", 1390.0, 1060.0, 0.065, 0.64, "sine", pan, 0.2)


## A machine gun blown apart: a crack over a deep burst, steam out of its
## jacket and the metal ringing. Kept apart from play(), which drops a sound
## that comes with another: the shell that hits the gun is heard as well.
func gun_blast(pan := 0.0) -> void:
	_noise_event("combat", 0.2, 0.09, 2800.0, pan)
	_noise_event("combat", 0.24, 0.8, 340.0, pan, 0.02)
	_tone_event("combat", 82.0, 30.0, 0.09, 0.7, "sine", pan)
	_noise_event("combat", 0.05, 0.55, 4200.0, pan, 0.08)
	_ring(0.03, pan, 0.03, 1.0)


## A piece of it coming down: the heavier (0-1), the lower and louder.
func gun_piece(weight: float, pan := 0.0) -> void:
	_noise_event("combat", 0.05 + 0.08 * weight, 0.16, 260.0, pan)
	_ring(0.012 + 0.014 * weight, pan, 0.0, 1.35 - 0.6 * weight)


## Struck metal: a few high notes that do not agree, dying at their own pace.
func _ring(volume: float, pan: float, delay: float, pitch: float) -> void:
	for note in [[743.0, 0.5], [1187.0, 0.34], [1931.0, 0.2], [2857.0, 0.12]]:
		var f: float = note[0] * pitch
		_tone_event("combat", f, f * 0.985, volume, note[1], "triangle", pan, delay)
		volume *= 0.7


## Ports atmosphereAmbient(): background sounds that do no harm.
func ambient(kind: String, pan := 0.0) -> void:
	if not settings.ambientEnabled or settings.ambientVolume <= 0 or not _live():
		return
	match kind:
		"thud":
			var distance := _random.randf()
			var stereo := clampf(pan + (_random.randf() - 0.5) * 0.34, -1.0, 1.0)
			# The original also low-passes the recording; distance lowers its pitch a little.
			_sample("distantExplosion", "ambient", 0.075 + distance * 0.09, stereo, 0.94 + _random.randf() * 0.12)
			_noise_event("ambient", 0.08 + distance * 0.07, 1.5 + distance * 0.5, 100.0 + distance * 80.0, stereo)
			_tone_event("ambient", 48.0 + distance * 12.0, 24.0, 0.025 + distance * 0.018, 1.2, "sine", stereo)
			_tone_event("ambient", 40.0, 22.0, 0.01, 1.0, "sine", stereo, 0.28)
		"overhead":
			_tone_event("ambient", 460.0, 95.0, 0.017, 1.2, "sine", pan)
			_noise_event("ambient", 0.019, 0.9, 1100.0, pan)
		"boot":
			_noise_event("ambient", 0.018, 0.2, 220.0, pan)
			_noise_event("ambient", 0.008, 0.09, 1300.0, pan, 0.1)
		"drop":
			_noise_event("ambient", 0.012, 0.05, 5200.0, pan)
			_tone_event("ambient", 1900.0, 1350.0, 0.004, 0.055, "triangle", pan)
		"creak":
			_tone_event("ambient", 105.0, 67.0, 0.012, 0.9, "triangle", pan)
			_noise_event("ambient", 0.008, 0.55, 160.0, pan)
		"far_whistle":
			# Muffled by distance and the fog: a thin, short officer's whistle.
			_tone_event("ambient", 1180.0, 1240.0, 0.006, 0.32, "sine", pan)
			_tone_event("ambient", 1240.0, 1150.0, 0.005, 0.28, "sine", pan, 0.36)
		"far_digging":
			for i in 3:
				_noise_event("ambient", 0.014, 0.12, 380.0, pan, i * 0.62)
				_tone_event("ambient", 140.0, 90.0, 0.006, 0.12, "triangle", pan, i * 0.62 + 0.02)
		"far_engine":
			# A lorry or a limber on the road behind their lines.
			_tone_event("ambient", 52.0, 58.0, 0.012, 3.2, "triangle", pan)
			_noise_event("ambient", 0.01, 3.0, 140.0, pan)
		"thunder":
			# Near (pan in -1..1, `near` folded into how loud): a crack, then
			# the long roll; far off only the roll, low and soft.
			var near := _random.randf()
			if near > 0.55:
				_noise_event("ambient", 0.09 * near, 0.35, 1400.0, pan)
			_noise_event("ambient", 0.16 + near * 0.12, 3.2 + near, 95.0, pan, 0.05)
			_noise_event("ambient", 0.08, 2.4, 180.0, -pan * 0.5, 0.6)
			_tone_event("ambient", 46.0, 28.0, 0.03 + near * 0.02, 2.6, "sine", pan, 0.1)
		"far_guns":
			# Aircraft guns high and far off: a short faint rattle.
			for i in 5 + _random.randi() % 4:
				_noise_event("ambient", 0.012, 0.04, 1500.0, pan, i * 0.075)
		"caw":
			# A crow: two or three harsh calls.
			for i in 2 + _random.randi() % 2:
				# Pitches on a coarse grid, so few clips are rendered and cached.
				var f := 520.0 + _random.randi_range(0, 3) * 30.0
				_tone_event("ambient", f, f * 0.78, 0.012, 0.22, "sawtooth", pan, i * 0.32)
				_noise_event("ambient", 0.006, 0.2, 1200.0, pan, i * 0.32)
		"birdsong":
			# A lark going up at first light: quick high trills.
			for i in 6 + _random.randi() % 6:
				var f := 2600.0 + _random.randi_range(0, 5) * 300.0
				_tone_event("ambient", f, f * (1.1 if i % 2 == 0 else 0.86), 0.0035, 0.07, "sine", pan, i * 0.11)
		"flap":
			for i in 4:
				_noise_event("ambient", 0.01, 0.06, 700.0, pan, i * 0.09)
		"bugle":
			var notes := [261.63, 329.63, 392.0, 329.63, 392.0, 523.25]
			for i in notes.size():
				_tone_event("ambient", notes[i], notes[i] * 0.998, 0.012, 0.8 if i == notes.size() - 1 else 0.34, "triangle", -0.65, i * 0.39)


# ---------- beds (atmosphereMix) ----------

func _make_bed(name: String, stream: AudioStream) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -80.0
	add_child(p)
	_beds[name] = p
	_bed_levels[name] = 0.0


func _set_bed(name: String, level: float, delta: float, tau := 0.12) -> void:
	if not _beds.has(name):
		return
	var p: AudioStreamPlayer = _beds[name]
	var k := 1.0 - exp(-delta / tau)
	_bed_levels[name] += (level - _bed_levels[name]) * k
	var v: float = _bed_levels[name]
	if v < 0.0002:
		if p.playing:
			p.stop()
		return
	if not p.playing:
		p.play()
	p.volume_db = linear_to_db(v)


## The weather and battle beds; plane_progress is -1 with no plane overhead.
func mix(delta: float, plane_progress: float) -> void:
	if Game.G.is_empty():
		return
	var G := Game.G
	var night := Game.night_strength() / 0.68
	var rain: bool = G.weather == "Heavy rain"
	var busy: bool = G.assault.any(func(a): return a != null) or G.attackPending
	var amb := _group_volume("ambient")
	# Gusts swell the wind (AtmosphereOverlay.gust; about 0.16 in a light breeze).
	var blow := 0.6 + AtmosphereOverlay.gust * 2.6
	_set_bed("wind", 0.028 * (1.0 - night * 0.24) * (1.3 if rain else 1.0) * blow * amb, delta, 0.5)
	_set_bed("hiss", (0.006 if rain else 0.0) * amb, delta, 0.65)
	_set_bed("rain", (0.13 if rain else 0.0) * (1.35 if Game.is_storm() else 1.0) * amb, delta, 0.65)
	_set_bed("rumble", (0.025 if busy else 0.007) * (1.0 - night * 0.4) * amb, delta)
	var plane: bool = plane_progress >= 0.0 and settings.backgroundEffects
	_set_bed("plane", (0.11 if plane else 0.0) * amb, delta, 0.55 if plane else 0.65)
	_set_bed("aircraft", (0.005 * maxf(0.0, sin(plane_progress * PI)) if plane else 0.0) * amb, delta, 0.3)


func _process(delta: float) -> void:
	_now += delta
	_radio_step(delta)
	if _queue.is_empty():
		return
	var due := _queue.filter(func(q): return q.at <= _now)
	_queue = _queue.filter(func(q): return q.at > _now)
	for q in due:
		callv("_play", q.args)


# ---------- the company wireless (remarks-and-radio.js) ----------

## Ports mwRadioPriority(): the set stays quiet when anything needs attention.
func radio_priority() -> bool:
	var G := Game.G
	if G.is_empty():
		return true
	return G.attackPending or G.assault.any(func(a): return a != null) or G.raid != null \
		or (G.eraid != null and G.eraid.get("spotted", false)) or G.ui.get("briefing", false) or Game.held


func _radio_audible() -> bool:
	return settings.ambientEnabled and settings.ambientVolume > 0 and not settings.muted


## Ports the wireless part of atmosphereStep(): what the set does now, if
## anything ("song" or "wireless"), on the radio's own clock.
func radio_due(delta: float) -> String:
	var G := Game.G
	if not is_same(_radio_game, G):
		stop_song(true)
		_radio_game = G
		_last_song = -INF
		_next_radio = -1.0
	if G.is_empty() or not _live():
		return ""
	_radio_clock += delta
	if _next_radio < 0.0:
		_next_radio = _radio_clock + 24.0 + _random.randf() * 45.0
	if _radio_clock < _next_radio:
		return ""
	if radio_priority() or song_playing():
		_next_radio = _radio_clock + 12.0 + _random.randf() * 15.0
		return ""
	_next_radio = _radio_clock + 65.0 + _random.randf() * 100.0
	var song := _radio_audible() and _radio_clock - _last_song >= SONG_GAP and _random.randf() < SONG_CHANCE
	return "song" if song else "wireless"


func _radio_step(delta: float) -> void:
	if song_playing() and (not _live() or radio_priority() or not _radio_audible()):
		stop_song()
	_update_song(delta)
	match radio_due(delta):
		"song":
			if not play_song():
				wireless_burst()
		"wireless":
			wireless_burst()


## Ports mwWirelessBurst(): a Morse group over band-limited receiver noise.
func wireless_clip(message: String) -> AudioStreamWAV:
	var units: Array = []
	var cursor := 0.04
	for symbol in message:
		if symbol == " ":
			cursor += 0.19
			continue
		if symbol == "/":
			cursor += 0.3
			continue
		var duration := 0.065 if symbol == "." else 0.19
		units.append([cursor, duration, 650.0 + _random.randf() * 170.0])
		cursor += duration + 0.075
	var end := cursor + 0.5
	var frames := int(end * RATE)
	var start := _random.randi_range(0, maxi(0, _noise.size() - frames - 1))
	var noise := _filter(_noise.slice(start, start + frames), "bandpass", 1250.0)
	var out := PackedFloat32Array()
	out.resize(frames)
	for i in frames:
		var t := float(i) / RATE
		var level := 0.11
		if t < 0.24:
			level = 0.0001 + (0.11 - 0.0001) * clampf((t - 0.04) / 0.2, 0.0, 1.0)
		elif t > end - 0.25:
			level = 0.11 * clampf((end - t) / 0.25, 0.0, 1.0)
		out[i] = noise[i] * level if i < noise.size() else 0.0
	for u in units:
		var a := int(u[0] * RATE)
		var n := int(u[1] * RATE)
		for k in n:
			if a + k >= frames:
				break
			var t := float(k) / RATE
			var env := minf(1.0, t / 0.009) * minf(1.0, (u[1] - t) / 0.008)
			out[a + k] += sin(TAU * u[2] * t) * 0.1 * env
	return _to_wav(out)


func wireless_burst() -> bool:
	if not _live() or not _radio_audible():
		return false
	_play(wireless_clip(MORSE[_random.randi_range(0, MORSE.size() - 1)]), "ambient", WIRELESS_GAIN, RADIO_PAN)
	return true


func song_playing() -> bool:
	return _song != null and _song.playing


## Ports mwPlayRadioSong(): fades in over 3 s and out over the last few.
func play_song() -> bool:
	if not _live() or not _radio_audible() or radio_priority() or song_playing() or not ResourceLoader.exists(RADIO_SONG):
		return false
	if _song == null:
		_song = AudioStreamPlayer.new()
		_song.stream = load(RADIO_SONG)
		add_child(_song)
	_song.bus = _pan_bus(RADIO_PAN)
	_song_fade = 1.0
	_song_stopping = false
	_last_song = _radio_clock
	_song.volume_db = -80.0
	_song.play()
	return true


## Ports mwStopRadioSong(): a short fade, or at once.
func stop_song(now := false) -> void:
	if not song_playing():
		return
	if now:
		_song.stop()
	else:
		_song_stopping = true


func _update_song(delta: float) -> void:
	if not song_playing():
		return
	if _song_stopping:
		_song_fade -= delta / 0.75
		if _song_fade <= 0.0:
			_song.stop()
			_song_stopping = false
			return
	var t := _song.get_playback_position()
	var length := _song.stream.get_length()
	var fade := minf(4.0, length / 3.0)
	var shape := minf(1.0, t / 3.0) * clampf((length - t) / fade, 0.0, 1.0)
	_song.volume_db = linear_to_db(maxf(0.00001, SONG_GAIN * shape * _song_fade * _group_volume("ambient")))
