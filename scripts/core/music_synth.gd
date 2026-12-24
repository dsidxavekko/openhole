class_name MusicSynth
extends RefCounted
## Synthesises one background music loop (no audio files, no licences).
##
## The job is incremental: call step(budget) once a frame until it returns true,
## or step() once on a worker thread. Every note starts and ends at zero and a
## tail that runs past the end wraps to the start, so the loop point is silent
## to the ear.

const RATE := 22050
## Loudest sample of a loop; the rest is headroom for the effects.
const PEAK := 0.5
## Samples after the loop end, copied from the loop start. The engine reads the
## one at `loop_end` before it jumps back; without them that read is out of
## bounds, and Android kills the game there.
const GUARD := 16
## Seconds before the end of a match over which the music speeds up.
const TEMPO_WINDOW := 20.0
const TEMPO_MAX := 1.12
const TRACKS: Array[String] = ["menu", "match"]

enum Voice { PAD, BASS, PLUCK, BELL, KICK, HAT }

## Attack, release (seconds) and decay (per second) of each voice.
const SHAPES := [
	[0.45, 0.7, 0.15],
	[0.012, 0.08, 2.5],
	[0.004, 0.05, 9.0],
	[0.012, 0.2, 3.0],
	[0.003, 0.03, 16.0],
	[0.003, 0.012, 70.0],
]
## Samples rendered between two looks at the clock.
const CHUNK := 512

var track := ""
## Mono samples of the finished loop.
var samples := PackedFloat32Array()
var stream: AudioStreamWAV
## Set from the main thread to make a worker give up.
var cancelled := false

var _events: Array = []
var _rng := RandomNumberGenerator.new()
var _data := PackedByteArray()
var _stage := 0
var _event := 0
var _pos := 0
var _phase := 0.0
var _env := 1.0
var _noise := 0.0
var _peak := 0.0


## Playback rate of the match loop with `time_left` seconds on the clock.
static func tempo_for(time_left: float) -> float:
	return lerpf(1.0, TEMPO_MAX, clampf(1.0 - time_left / TEMPO_WINDOW, 0.0, 1.0))


static func render(p_track: String) -> MusicSynth:
	var job := MusicSynth.new(p_track)
	job.step()
	return job


func _init(p_track: String) -> void:
	track = p_track
	_rng.seed = hash(p_track)
	if track == "menu":
		_compose_menu()
	else:
		_compose_match()


## Works for about `budget_usec` (negative: until done). True when `stream` is ready.
func step(budget_usec := -1) -> bool:
	var until := Time.get_ticks_usec() + budget_usec
	while stream == null and not cancelled:
		match _stage:
			0:
				_render_chunk()
			1:
				_measure_chunk()
			2:
				_encode_chunk()
		if budget_usec >= 0 and Time.get_ticks_usec() >= until:
			break
	return stream != null


## C4 is MIDI note 60.
func _freq(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)


func _set_length(beats: int, bpm: float) -> float:
	var beat := 60.0 / bpm
	samples.resize(int(round(beats * beat * RATE)))
	return beat


func _add(voice: Voice, at: float, dur: float, note: int, gain: float) -> void:
	_events.append([voice, int(round(at * RATE)), int(dur * RATE), _freq(note), gain])


## Calm: slow pads, a bass note per half bar and a few bell notes. 20 s.
func _compose_menu() -> void:
	var beat := _set_length(32, 96.0)
	# Cmaj7 Am7 Fmaj7 G6 | Em7 Am7 Dm7 G7sus4
	var chords := [[60, 64, 67, 71], [57, 60, 64, 67], [57, 60, 65, 64], [55, 59, 62, 64],
		[55, 59, 62, 64], [57, 60, 64, 67], [57, 60, 62, 65], [55, 60, 62, 65]]
	var roots := [36, 45, 41, 43, 40, 45, 38, 43]
	# Beat, note, length in beats.
	var melody := [[1.0, 76, 2.0], [3.0, 79, 1.0], [6.0, 72, 2.0], [9.0, 81, 1.5],
		[10.5, 76, 1.5], [14.0, 74, 2.0], [17.0, 79, 2.0], [19.0, 83, 1.0], [22.0, 76, 2.0],
		[25.0, 77, 1.5], [26.5, 74, 1.5], [29.0, 72, 1.0], [30.0, 74, 2.0]]
	for bar in chords.size():
		var t := bar * 4 * beat
		for note in chords[bar]:
			_add(Voice.PAD, t, 4 * beat + 0.6, note, 0.11)
		_add(Voice.BASS, t, 2 * beat, roots[bar], 0.3)
		_add(Voice.BASS, t + 2 * beat, 2 * beat, roots[bar] + 7, 0.18)
		for b in 4:
			_add(Voice.HAT, t + (b + 0.5) * beat, 0.05, 60, 0.025)
	for m in melody:
		_add(Voice.BELL, m[0] * beat, m[2] * beat + 0.4, m[1], 0.14)
		# A quiet echo three quarters of a beat later.
		_add(Voice.BELL, (m[0] + 0.75) * beat, m[2] * beat, m[1], 0.045)


## Bouncy: octave bass, off-beat chord plucks, a light tune and soft drums. 17 s.
func _compose_match() -> void:
	var beat := _set_length(32, 112.0)
	# C G Am F | C Em F G
	var chords := [[60, 64, 67], [59, 62, 67], [60, 64, 69], [60, 65, 69],
		[60, 64, 67], [59, 64, 67], [60, 65, 69], [59, 62, 67]]
	var roots := [36, 43, 45, 41, 36, 40, 41, 43]
	var melody := [[0.0, 76], [0.5, 79], [1.5, 81], [2.5, 79], [4.0, 74], [5.5, 79],
		[8.0, 76], [8.5, 81], [9.5, 84], [11.0, 81], [12.0, 77], [13.5, 81], [14.5, 79],
		[16.0, 76], [16.5, 79], [17.5, 81], [18.5, 84], [20.0, 83], [21.5, 79],
		[24.0, 81], [25.0, 77], [26.5, 81], [28.0, 79], [29.0, 74], [30.0, 71], [31.0, 74]]
	for bar in chords.size():
		var t := bar * 4 * beat
		for note in chords[bar]:
			_add(Voice.PAD, t, 4 * beat + 0.4, note, 0.035)
			for b in 4:
				_add(Voice.PLUCK, t + (b + 0.5) * beat, 0.3, note, 0.08)
		var root: int = roots[bar]
		for hit in [[0.0, 0], [1.0, 12], [2.0, 0], [2.5, 0], [3.0, 7]]:
			_add(Voice.BASS, t + hit[0] * beat, 0.45 * beat, root + hit[1], 0.26)
		_add(Voice.KICK, t, 0.18, 43, 0.3)
		_add(Voice.KICK, t + 2 * beat, 0.18, 43, 0.24)
		for b in 8:
			_add(Voice.HAT, t + b * 0.5 * beat, 0.05, 60, 0.05 if b % 2 == 1 else 0.022)
	for m in melody:
		_add(Voice.BELL, m[0] * beat, 0.9 * beat, m[1], 0.12)


func _render_chunk() -> void:
	var e: Array = _events[_event]
	var voice: int = e[0]
	var start: int = e[1]
	var length: int = e[2]
	var freq: float = e[3]
	var gain: float = e[4]
	var size := samples.size()
	var attack: float = SHAPES[voice][0] * RATE
	var release: float = SHAPES[voice][1] * RATE
	var decay := exp(-float(SHAPES[voice][2]) / RATE)
	var turn := TAU * freq / RATE
	for i in range(_pos, mini(_pos + CHUNK, length)):
		var s := 0.0
		match voice:
			Voice.PAD:
				s = sin(_phase) + 0.2 * sin(_phase * 2.0)
			Voice.BASS:
				s = sin(_phase) + 0.25 * sin(_phase * 2.0)
			Voice.PLUCK:
				s = sin(_phase) + 0.3 * _env * sin(_phase * 4.0)
			Voice.BELL:
				s = sin(_phase) + 0.3 * _env * sin(_phase * 3.0)
			Voice.KICK:
				# The pitch drops from two and a half times the note.
				s = sin(_phase)
				_phase += turn * 1.5 * _env
			Voice.HAT:
				# Differentiated noise: only the hiss is left.
				var n := _rng.randf_range(-0.5, 0.5)
				s = n - _noise
				_noise = n
		_phase += turn
		var env := _env * minf(1.0, i / attack) * minf(1.0, (length - 1 - i) / release)
		samples[(start + i) % size] += s * env * gain
		_env *= decay
	_pos += CHUNK
	if _pos >= length:
		_pos = 0
		_phase = 0.0
		_env = 1.0
		_noise = 0.0
		_event += 1
		if _event >= _events.size():
			_stage = 1


func _measure_chunk() -> void:
	for i in range(_pos, mini(_pos + CHUNK * 4, samples.size())):
		_peak = maxf(_peak, absf(samples[i]))
	_pos += CHUNK * 4
	if _pos >= samples.size():
		_pos = 0
		_data.resize((samples.size() + GUARD) * 2)
		_stage = 2


func _encode_chunk() -> void:
	var scale := PEAK / maxf(_peak, 0.001)
	for i in range(_pos, mini(_pos + CHUNK * 4, samples.size())):
		samples[i] *= scale
		_data.encode_s16(i * 2, int(samples[i] * 32767.0))
	_pos += CHUNK * 4
	if _pos < samples.size():
		return
	for i in GUARD:
		_data.encode_s16((samples.size() + i) * 2, _data.decode_s16(i * 2))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = _data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = samples.size()
	stream = w
