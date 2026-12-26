extends Node
## Sound effects synthesised in code at startup (no audio files, no licences).
## Sfx.play("gulp", pitch) from anywhere. Sfx.music("match") starts a loop.

const RATE := 22050
const VOICES := 8
const MUSIC_FADE := 0.8
## Music level while the match is paused.
const MUSIC_PAUSE_GAIN := 0.35
## Time per frame for synthesis where there are no threads.
const MUSIC_BUDGET_USEC := 3000

var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
## Loop name -> its own player and fade level (0..1).
var _music_players := {}
var _music_levels := {}
var _track := ""
var _rate := 1.0
var _duck := 1.0
var _job: MusicSynth
var _job_task := -1
var _clock := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for track in MusicSynth.TRACKS:
		var m := AudioStreamPlayer.new()
		add_child(m)
		_music_players[track] = m
		_music_levels[track] = 0.0
	# Nobody listens to a headless run.
	set_process(DisplayServer.get_name() != "headless")
	_streams["gulp"] = _sweep(0.14, 520.0, 160.0, 0.0, 0.55)
	_streams["gulp_big"] = _sweep(0.42, 230.0, 55.0, 0.35, 0.8)
	_streams["powerup"] = _sweep(0.3, 300.0, 1400.0, 0.0, 0.45, 18.0)
	_streams["eat_hole"] = _sweep(0.65, 420.0, 70.0, 0.5, 0.8)
	_streams["level"] = _notes([523.0, 659.0, 784.0, 1047.0], 0.075, 0.22, 0.4)
	_streams["eaten"] = _notes([392.0, 330.0, 262.0], 0.14, 0.3, 0.45)
	_streams["end"] = _notes([523.0, 659.0, 784.0, 1047.0], 0.11, 0.5, 0.45)
	_streams["tick"] = _sweep(0.035, 1500.0, 1400.0, 0.0, 0.3)
	_streams["ui"] = _sweep(0.06, 700.0, 1100.0, 0.0, 0.35)
	_streams["crumble"] = _crumble(1.0, 0.8)
	# Shift: a fast downward whoosh with a wobble, the hole shrinking.
	_streams["shift"] = _sweep(0.38, 1100.0, 160.0, 0.15, 0.55, 14.0)
	# Bounty: a bright coin-like run for eating the leader.
	_streams["bounty"] = _notes([784.0, 1175.0, 988.0, 1568.0], 0.07, 0.3, 0.4)
	# Combo: a short rising chirp, played faster-pitched as the streak grows.
	_streams["combo"] = _notes([740.0, 1108.0], 0.05, 0.1, 0.32)
	# Boom: the low thud under a whole building collapsing into the hole.
	_streams["boom"] = _sweep(0.55, 150.0, 36.0, 0.8, 0.8)
	# Pop: a small bubble surfacing, for respawning holes.
	_streams["pop"] = _sweep(0.16, 320.0, 950.0, 0.0, 0.4)
	# Train horn: a high blast, then a lower, longer one.
	_streams["horn"] = _horn([[370.0, 466.0, 0.35], [294.0, 370.0, 0.75]], 0.3)
	# Match event: two quick alarms, then a high note that rings.
	_streams["event"] = _notes([880.0, 659.0, 880.0, 659.0, 1319.0], 0.11, 0.45, 0.45)
	# Explosives: a hissing fuse, then a blast with a crackling tail.
	_streams["fuse"] = _hiss(0.8, 0.35)
	_streams["explosion"] = _explosion(1.1, 0.95)


func _exit_tree() -> void:
	if _job_task >= 0:
		_job.cancelled = true
		WorkerThreadPool.wait_for_task_completion(_job_task)
		_job_task = -1
	_job = null
	for p in _players + _music_players.values():
		p.stop()
		p.stream = null


## `min_gap_ms` drops the sound if the same one played less than that ago.
func play(sound: String, pitch := 1.0, volume_db := 0.0, min_gap_ms := 0) -> void:
	if not _streams.has(sound):
		return
	var now := Time.get_ticks_msec()
	if min_gap_ms > 0 and now - int(_last.get(sound, -100000)) < min_gap_ms:
		return
	_last[sound] = now
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[sound]
	p.pitch_scale = clampf(pitch, 0.25, 4.0)
	p.volume_db = volume_db
	p.play()


## "menu", "match" or "" (silence), with a short crossfade. A loop that is not
## synthesised yet fades in when it is ready.
func music(track: String) -> void:
	if track == _track:
		return
	_track = track
	_rate = 1.0


## Playback speed of the current loop.
func music_rate(rate: float) -> void:
	_rate = rate


func _process(_delta: float) -> void:
	# Real time, so fades ignore slow motion.
	var now := Time.get_ticks_usec()
	var dt := minf((now - _clock) / 1000000.0, 0.1)
	_clock = now
	_synthesise()
	_mix(dt)


## One loop at a time, the wanted one first. Waits while music is turned off.
func _synthesise() -> void:
	if _job == null:
		if GameState.music_volume <= 0.0:
			return
		for track in [_track] + MusicSynth.TRACKS:
			if _music_players.has(track) and _music_players[track].stream == null:
				_job = MusicSynth.new(track)
				break
		if _job == null:
			return
		if OS.has_feature("threads"):
			_job_task = WorkerThreadPool.add_task(_job.step, false, "music")
	if _job_task >= 0:
		if not WorkerThreadPool.is_task_completed(_job_task):
			return
		WorkerThreadPool.wait_for_task_completion(_job_task)
		_job_task = -1
	elif not _job.step(MUSIC_BUDGET_USEC):
		return
	_music_players[_job.track].stream = _job.stream
	_job = null


func _mix(dt: float) -> void:
	_duck = move_toward(_duck, MUSIC_PAUSE_GAIN if get_tree().paused else 1.0, dt * 3.0)
	for track: String in _music_players:
		var p: AudioStreamPlayer = _music_players[track]
		if p.stream == null:
			continue
		var on: bool = track == _track and GameState.music_volume > 0.0
		var level := move_toward(_music_levels[track], 1.0 if on else 0.0, dt / MUSIC_FADE)
		_music_levels[track] = level
		if level <= 0.0:
			p.stop()
			continue
		# A loop on its way out keeps the speed it had.
		if on:
			p.pitch_scale = _rate
		p.volume_db = linear_to_db(level * GameState.music_volume * _duck)
		if not p.playing:
			p.play()


func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## Exponential pitch sweep with a soft attack and an exponential decay.
## `noise` mixes in a low rumble, `vibrato` is in Hz.
func _sweep(dur: float, f0: float, f1: float, noise: float, gain: float, vibrato := 0.0) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		var f := f0 * pow(f1 / f0, t)
		if vibrato > 0.0:
			f *= 1.0 + 0.03 * sin(TAU * vibrato * i / RATE)
		phase += TAU * f / RATE
		var s := sin(phase) + 0.25 * sin(phase * 2.0)
		if noise > 0.0:
			lp = lerpf(lp, randf_range(-1.0, 1.0), 0.08)
			s = lerpf(s, lp * 3.0, noise)
		var env := minf(1.0, t * dur / 0.006) * pow(1.0 - t, 1.6)
		out[i] = s * env * gain
	return _to_wav(out)


## Fuse: thin crackling noise that swells.
func _hiss(dur: float, gain: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var last := 0.0
	for i in n:
		var t := float(i) / n
		var white := randf_range(-1.0, 1.0)
		var s := (white - last) * 0.5
		last = white
		if randf() < 0.004:
			s += randf_range(-1.0, 1.0)
		var env := minf(1.0, t * 20.0) * (0.45 + 0.55 * t) * minf(1.0, (1.0 - t) * 12.0)
		out[i] = clampf(s, -1.0, 1.0) * env * gain
	return _to_wav(out)


## Explosion: a sharp crack, a falling thump and rumbling noise.
func _explosion(dur: float, gain: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lp := 0.0
	var low := 0.0
	for i in n:
		var t := float(i) / n
		var white := randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.25 - 0.2 * t)
		low = lerpf(low, white, 0.03)
		phase += TAU * 110.0 * pow(0.28, t) / RATE
		var crack := white * maxf(0.0, 1.0 - t * dur / 0.05)
		var s := crack * 0.7 + lp * 1.3 + low * 2.0 + sin(phase) * 0.8
		var env := minf(1.0, t * dur / 0.003) * pow(1.0 - t, 2.2)
		out[i] = clampf(s * env, -1.0, 1.0) * gain
	return _to_wav(out)


## Collapse: low filtered rumble with random cracks of rubble on top.
func _crumble(dur: float, gain: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var crack := 0.0
	for i in n:
		var t := float(i) / n
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.04)
		lp2 = lerpf(lp2, lp, 0.2)
		if randf() < 0.0025 * (1.0 - t):
			crack = randf_range(0.4, 1.0)
		crack *= 0.993
		var s := lp2 * 5.0 + randf_range(-1.0, 1.0) * crack * 0.6
		var env := minf(1.0, t * dur / 0.02) * pow(1.0 - t, 1.4)
		out[i] = clampf(s, -1.0, 1.0) * env * gain
	return _to_wav(out)


## Short note sequence (triangle-ish), the last note rings for `tail` seconds.
func _notes(freqs: Array, step: float, tail: float, gain: float) -> AudioStreamWAV:
	var total := step * (freqs.size() - 1) + tail
	var n := int(total * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for k in freqs.size():
		var start := int(k * step * RATE)
		var length := int((tail if k == freqs.size() - 1 else step * 1.6) * RATE)
		var f: float = freqs[k]
		for i in length:
			if start + i >= n:
				break
			var t := float(i) / length
			var ph := TAU * f * i / RATE
			var s := sin(ph) + 0.3 * sin(ph * 3.0) / 3.0
			var env := minf(1.0, i / (0.004 * RATE)) * pow(1.0 - t, 1.3)
			out[start + i] += s * env * gain
	return _to_wav(out)


## Reedy two-note chords one after another: [low Hz, high Hz, seconds] each.
func _horn(blasts: Array, gain: float) -> AudioStreamWAV:
	var out := PackedFloat32Array()
	for b in blasts:
		var n := int(b[2] * RATE)
		for i in n:
			var s := 0.0
			for f: float in [b[0], b[1]]:
				var ph := TAU * f * i / RATE
				s += sin(ph) + 0.5 * sin(ph * 2.0) + 0.3 * sin(ph * 3.0)
			var env := minf(1.0, minf(i, n - i) / (0.04 * RATE))
			out.append(s * 0.4 * env * gain)
	return _to_wav(out)
