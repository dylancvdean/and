extends Node

# Offline procedural dark-fantasy tabletop soundscape & tactile SFX.
# Uses Godot's AudioStreamWAV synthesis with zero external audio assets.
# Automatically silent when running headless.

const RATE := 22050
var enabled := true
var active := false
var ambient_player: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
var sfx_cursor := 0
var streams := {}

func _ready():
	if DisplayServer.get_name().to_lower().contains("headless"):
		return
	active = true
	ambient_player = AudioStreamPlayer.new()
	ambient_player.volume_db = -24.0
	add_child(ambient_player)
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.volume_db = -10.0
		add_child(p)
		sfx_players.append(p)
	streams.ambient = _make_ambient()
	streams.dice = _make_dice()
	streams.hit = _make_hit(false)
	streams.crit = _make_hit(true)
	streams.fumble = _make_fumble()
	streams.spell = _make_spell()
	streams.step = _make_step()
	streams.page = _make_page()
	ambient_player.stream = streams.ambient
	if enabled:
		ambient_player.play()

func toggle() -> bool:
	enabled = not enabled
	if not active:
		return enabled
	if enabled:
		if not ambient_player.playing:
			ambient_player.play()
	else:
		ambient_player.stop()
	return enabled

func _play(key: String, volume_db := -10.0, pitch := 1.0):
	if not active or not enabled or not streams.has(key):
		return
	var p := sfx_players[sfx_cursor]
	sfx_cursor = (sfx_cursor + 1) % sfx_players.size()
	p.stream = streams[key]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()

func play_dice():
	_play("dice", -11.0, randf_range(0.94, 1.08))

func play_hit(crit := false):
	_play("crit" if crit else "hit", -8.0 if crit else -10.0, randf_range(0.95, 1.05))

func play_fumble():
	_play("fumble", -10.0, randf_range(0.94, 1.02))

func play_spell():
	_play("spell", -11.0, randf_range(0.97, 1.04))

func play_step():
	_play("step", -17.0, randf_range(0.88, 1.12))

func play_page():
	_play("page", -15.0, randf_range(0.96, 1.05))

static func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav

static func _make_ambient() -> AudioStreamWAV:
	# 3-second seamless warm hearth/wind murmur with gentle crackle
	var n := RATE * 3
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 414
	var low := 0.0
	for i in n:
		var white := rng.randf_range(-1.0, 1.0)
		low = low * 0.965 + white * 0.035
		var swell := 0.72 + 0.28 * sin(TAU * float(i) / float(n))
		var crackle := 0.0
		if rng.randf() < 0.0005:
			crackle = rng.randf_range(-0.22, 0.22)
		buf[i] = low * 1.45 * swell + crackle
	# Crossfade loop seam
	for i in 1024:
		var t := float(i) / 1024.0
		buf[i] = lerpf(buf[n - 1024 + i], buf[i], t)
	return _wav(buf, true)

static func _make_dice() -> AudioStreamWAV:
	# 4 short wooden/bone clacks with natural bounce spacing
	var n := int(RATE * 0.36)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	var taps := [[0, 0.75, 1180.0], [int(RATE * 0.075), 0.55, 1420.0], [int(RATE * 0.145), 0.42, 1290.0], [int(RATE * 0.21), 0.28, 1510.0]]
	for tap in taps:
		var start: int = tap[0]
		var amp: float = tap[1]
		var freq: float = tap[2]
		var dur := int(RATE * 0.038)
		for j in dur:
			if start + j >= n:
				break
			var env := exp(-float(j) / (RATE * 0.008))
			var tone := sin(TAU * freq * float(j) / RATE) * 0.5 + rng.randf_range(-0.5, 0.5)
			buf[start + j] += tone * amp * env
	return _wav(buf)

static func _make_hit(crit: bool) -> AudioStreamWAV:
	var n := int(RATE * (0.48 if crit else 0.26))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99 if crit else 44
	for i in n:
		var t := float(i) / RATE
		var thud := sin(TAU * lerpf(150.0, 52.0, minf(1.0, t * 7.0)) * t) * exp(-t * 14.0) * 0.65
		var clang := (sin(TAU * 680.0 * t) + 0.5 * sin(TAU * 1040.0 * t)) * exp(-t * (6.0 if crit else 16.0)) * (0.38 if crit else 0.22)
		var grit := rng.randf_range(-0.25, 0.25) * exp(-t * 28.0)
		buf[i] = thud + clang + grit
	return _wav(buf)

static func _make_fumble() -> AudioStreamWAV:
	# Low dull descending clank for Natural 1 / Critical Failure
	var n := int(RATE * 0.34)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / RATE
		var freq := lerpf(165.0, 74.0, minf(1.0, t * 3.5))
		buf[i] = (sin(TAU * freq * t) * 0.6 + sin(TAU * freq * 1.41 * t) * 0.3) * exp(-t * 9.0) * 0.7
	return _wav(buf)

static func _make_spell() -> AudioStreamWAV:
	# Warm medieval fifth chord shimmer (D4, A4, F#5)
	var n := int(RATE * 0.62)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t * 28.0) * exp(-t * 4.5)
		var s := sin(TAU * 293.66 * t) * 0.35 + sin(TAU * 440.0 * t) * 0.3 + sin(TAU * 587.33 * t) * 0.22 + sin(TAU * 739.99 * t) * 0.14
		buf[i] = s * env * 0.75
	return _wav(buf)

static func _make_step() -> AudioStreamWAV:
	var n := int(RATE * 0.085)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp = lp * 0.8 + rng.randf_range(-1.0, 1.0) * 0.2
		buf[i] = lp * exp(-t * 45.0) * 0.85
	return _wav(buf)

static func _make_page() -> AudioStreamWAV:
	var n := int(RATE * 0.12)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 73
	var hp := 0.0
	var prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var w := rng.randf_range(-1.0, 1.0)
		hp = 0.7 * (hp + w - prev)
		prev = w
		var env := sin(PI * float(i) / float(n))
		buf[i] = hp * env * 0.32
	return _wav(buf)
