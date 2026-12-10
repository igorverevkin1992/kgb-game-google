class_name SoundBank
extends Node
## Звук стола: диегетические шумы (роторы «Фиалки», телетайп, бумага, штамп, катушка) и фон
## комнаты. Шины Master / SFX / Ambient, громкость из настроек.
##
## Пока своих записей нет, звуки синтезируются процедурно — тихие и короткие; фона комнаты без
## записи нет вовсе.
## Чтобы заменить звук, положите файл assets/sfx/<имя>.ogg или .wav — он возьмётся вместо
## заглушки. Имена и что где звучит — в docs/assets.md.

const RATE := 22050
const NAMES := ["click", "paper", "stamp", "rotor", "teletype", "reel", "pencil", "tunnel"]
const BUSES := ["SFX", "Ambient"]

var _cache := {}
var _players: Array[AudioStreamPlayer] = []
var _ambient: AudioStreamPlayer
var _tunnel: AudioStreamPlayer


func _ready() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_ambient = AudioStreamPlayer.new()
	_ambient.bus = "Ambient"
	add_child(_ambient)
	_tunnel = AudioStreamPlayer.new()
	_tunnel.bus = "Ambient"
	_tunnel.volume_db = -14.0
	add_child(_tunnel)


var _focus_muted := false
var _user_master := 80


## Громкость шины 0–100 (0 — без звука).
func set_volume(bus: String, percent: int) -> void:
	if bus == "Master":
		_user_master = percent
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	var muted := percent <= 0 or (bus == "Master" and _focus_muted)
	AudioServer.set_bus_mute(i, muted)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(percent, 1) / 100.0))


## Глушить звук при сворачивании окна (не меняя настройку громкости игрока).
func set_focus_muted(muted: bool) -> void:
	_focus_muted = muted
	set_volume("Master", _user_master)


func play(name: String, pitch := 1.0) -> void:
	var s := stream(name)
	if s == null:
		return
	var p_scale := pitch
	if is_equal_approx(pitch, 1.0) and name in ["click", "pencil", "paper"]:
		p_scale = randf_range(0.96, 1.04)
	for p in _players:
		if not p.playing:
			p.stream = s
			p.pitch_scale = p_scale
			p.play()
			return
	_players[0].stream = s
	_players[0].pitch_scale = p_scale
	_players[0].play()


## Фон комнаты — только записанный (assets/sfx/room.ogg|wav): синтезированный «коричневый шум»
## звучал как постоянное шипение, поэтому без файла фона нет.
func start_ambient() -> void:
	if _ambient.playing:
		return
	var s: AudioStream = _cache.get("room", null)
	if s == null:
		s = _file("room")
		if s == null:
			return
		_enable_loop(s)
		_cache["room"] = s
	_ambient.stream = s
	_ambient.play()


## Низкий гул «работ под зданием» (до раскрытия «Монополии»).
func set_tunnel(on: bool) -> void:
	if on and not _tunnel.playing:
		_tunnel.stream = stream("tunnel")
		_tunnel.play()
	elif not on and _tunnel.playing:
		_tunnel.stop()


static func _enable_loop(s: AudioStream) -> void:
	if s is AudioStreamOggVorbis:
		s.loop = true
	elif s is AudioStreamWAV:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD


## Записанный звук из assets/sfx или null.
static func _file(name: String) -> AudioStream:
	for ext in ["ogg", "wav"]:
		var path := "res://assets/sfx/%s.%s" % [name, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return null


## Поток по имени: свой файл из assets/sfx или процедурная заглушка (кэшируется).
func stream(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var s: AudioStream = _file(name)
	# Фон и гул — петли, даже если в настройках импорта петля не отмечена.
	if s != null and name in ["room", "tunnel"]:
		_enable_loop(s)
	if s == null:
		s = synth(name)
	_cache[name] = s
	return s


# ——— Процедурные заглушки ———

static func synth(name: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var out := PackedFloat32Array()
	match name:
		"click":
			out = _clicks(rng, [0.0], 0.06, 1600.0, 0.22, 0.1)
		"pencil":
			out = _noise(rng, 0.2, 0.1, 0.85, 8.0)
		"paper":
			out = _noise(rng, 0.3, 0.16, 0.8, 5.0)
		"stamp":
			out = _thump(rng, 0.3)
		"rotor":
			var t := []
			for i in 10:
				t.append(i * 0.07 + rng.randf() * 0.01)
			out = _clicks(rng, t, 0.9, 1100.0, 0.4, 0.25)
		"teletype":
			var t := []
			var x := 0.0
			while x < 1.5:
				t.append(x)
				x += 0.045 + rng.randf() * 0.03
			out = _clicks(rng, t, 1.6, 1800.0, 0.22, 0.25)
		"reel":
			out = _hum(rng, 1.0, 50.0, 0.1)
		"room":
			out = _room(rng, 6.0)
		"tunnel":
			out = _hum(rng, 4.0, 31.0, 0.18, true)
		_:
			out = _clicks(rng, [0.0], 0.05, 2000.0, 0.3)
	return _wav(out, name == "room" or name == "tunnel")


## Сухие механические щелчки в моменты t (секунды).
static func _clicks(rng: RandomNumberGenerator, times: Array, length: float, tone: float, amp: float, noise := 0.6) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for t0 in times:
		var start := int(float(t0) * RATE)
		var dur := int(0.018 * RATE)
		var a := amp * (0.7 + rng.randf() * 0.3)
		for i in dur:
			var k := start + i
			if k >= n:
				break
			var env := exp(-float(i) / (dur * 0.25))
			out[k] += a * env * (rng.randf_range(-1, 1) * noise + sin(TAU * tone * i / RATE) * (1.0 - noise))
	return out


## Шорох бумаги или карандаша: шум с огибающей и грубым фильтром.
static func _noise(rng: RandomNumberGenerator, length: float, amp: float, smooth: float, shape: float) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var x := float(i) / n
		var env := sin(PI * x) * (1.0 - exp(-x * shape))
		y = lerpf(y, rng.randf_range(-1, 1), 1.0 - smooth)
		out[i] = y * env * amp
	return out


## Удар штампа: низкий тон с быстрым затуханием плюс щелчок.
static func _thump(rng: RandomNumberGenerator, length: float) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		out[i] = 0.8 * exp(-t * 18.0) * sin(TAU * (90.0 - 40.0 * t) * t) + 0.25 * exp(-t * 120.0) * rng.randf_range(-1, 1)
	return out


## Гул мотора магнитофона (или бесшовная петля гула под зданием).
static func _hum(_rng: RandomNumberGenerator, length: float, freq: float, amp: float, seamless := false) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := 1.0 if seamless else minf(1.0, t * 8.0) * minf(1.0, (length - t) * 8.0)
		out[i] = amp * env * (sin(TAU * freq * t) * 0.65 + sin(TAU * freq * 2.0 * t) * 0.3)
	return out


## Тон комнаты: тихий «коричневый» шум и далёкий гул улицы; бесшовная петля.
static func _room(rng: RandomNumberGenerator, length: float) -> PackedFloat32Array:
	var n := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		y = clampf(y + rng.randf_range(-1, 1) * 0.02, -1.0, 1.0) * 0.998
		var t := float(i) / RATE
		out[i] = y * 0.5 + 0.05 * sin(TAU * 60.0 * t) + 0.03 * sin(TAU * 0.25 * t) * rng.randf_range(-1, 1)
	# Сшиваем концы петли.
	var fade := int(0.5 * RATE)
	for i in fade:
		var k := float(i) / fade
		out[i] = out[i] * k + out[n - fade + i] * (1.0 - k)
	return out


static func _wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w
