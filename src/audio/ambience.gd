class_name Ambience
extends Node

## The sound the valley makes when nothing is happening.
##
## Everything that made a noise before was an event: a kick, a coin, a piece
## going down. Between those the game was perfectly silent, and silence is what
## a picture of a place sounds like rather than the place itself. A child could
## stand in a meadow beside a river and hear nothing at all.
##
## Three continuous voices, mixed by where the player is standing:
##
## **Wind**, always there, rising as the ground does — loud on an open hillside,
## hushed down among the trees by the river. It breathes rather than drones,
## because a steady hiss is the fastest way to make somebody turn the sound off.
##
## **Water**, from the river and the lakes, loud enough at the bank to have to
## walk away from.
##
## **Birds**, in daylight only, and only where there are trees to hold them.
##
## All synthesised at load, like every other sound here: no files, and the whole
## valley's audio is a few kilobytes of generated waveform.

const RATE := 22050

## Long enough that the loop is not heard as a loop. Noise has no pitch to give
## the repeat away, so a few seconds is plenty.
const LOOP_SECONDS := 4.0

## How quickly a voice follows the world. Slow: sound that snaps when a child
## turns round is worse than sound that is slightly late.
const FOLLOW := 0.6

## Where wind starts to be heard, and where it is at full strength.
const WIND_QUIET_HEIGHT := 4.0
const WIND_LOUD_HEIGHT := 90.0

## How far from water it can still be heard.
const WATER_REACH := 34.0

## How loud each voice is at its loudest, in decibels.
##
## The river was the loudest thing in the valley: standing on the bank it
## drowned the wind, the birds and the game itself. A river heard from a few
## paces away is a presence, not a noise — these were all mixed by ear on a
## laptop and every one of them came out too loud on a phone held at arm's
## length, the water most of all.
const WIND_DB := -36.0
const LEAVES_DB := -34.0
const WATER_DB := -35.0
const BIRDS_DB := -40.0
const SWIMMING_DB := -28.0
## Crickets are the night's voice: very quiet, a presence rather than a sound,
## and gentle enough for a child going to sleep. Lowered from -44 with the
## sound itself: on a phone even that was the loudest thing at night.
const CRICKETS_DB := -52.0

var _crickets: AudioStreamPlayer
var _cricket_level := 0.0

var _wind: AudioStreamPlayer
var _leaves: AudioStreamPlayer
var _water: AudioStreamPlayer
var _birds: AudioStreamPlayer
## The sound of being in the water rather than beside it.
var _swimming: AudioStreamPlayer

var _wind_level := 0.0
var _leaf_level := 0.0

## Slow weather. Wind is not a constant with gusts on it — it gets up for a
## while and then drops away for a while, and a valley where it never does
## sounds like a machine left running. This drifts over minutes, so a child
## hears calm spells and blustery ones without either being an event.
var _weather := 0.5
var _water_level := 0.0
var _bird_level := 0.0
var _swim_level := 0.0

## How much the rest of the valley is hushed while a child is in the water.
## Standing in the river the wind and the leaves were exactly as loud as they
## are in a meadow, so being in the water sounded like being beside it.
const HUSHED_IN_WATER := 0.7

## `on_a_worker` is for the game: every loop below is synthesised in script,
## sample by sample, which was the largest single piece of the start-up (over a
## second on a laptop, a good deal more on a phone) and was done before the
## first frame. On a worker the players stand ready, silent, and take their
## streams as soon as the bake reports done, a few frames in; until then
## `_apply` and `bell` have nothing to play and say nothing. The checks, which
## want the streams in their hands at once, make it the plain way.
func _init(on_a_worker := false) -> void:
	name = "Ambience"
	# The players are made here, on the main thread, before anything can ask
	# for a sound. Built here rather than in _ready, because the game sets
	# these going on the frame it creates them. See LESSONS.md.
	_wind = _voice(null)
	_water = _voice(null)
	_leaves = _voice(null)
	_birds = _voice(null)
	_swimming = _voice(null)
	_crickets = _voice(null)
	_engine = _voice(null)
	_exhaust = _voice(null)
	_tyres = _voice(null)
	_ticks = _voice(null)
	_bell = _voice(null)
	if on_a_worker:
		_bake_task = WorkerThreadPool.add_task(_bake_all, false, "ambience")
	else:
		_install(_make_all())
		set_process(false)

## Every loop, made. Touches no node, so it can run on a worker.
func _make_all() -> Dictionary:
	return {
		&"wind": _make_wind(),
		&"water": _make_water(),
		&"leaves": _make_leaves(),
		&"birds": _make_birds(),
		&"swimming": _make_swimming(),
		&"crickets": _make_crickets(),
		&"engine": _make_engine(),
		&"exhaust": _make_exhaust(),
		&"tyres": _make_tyres(),
		&"ticks": _make_freewheel(),
		&"bell": _make_bell(),
	}

## Hand each player its loop. On the main thread.
func _install(made: Dictionary) -> void:
	_wind.stream = made[&"wind"]
	_water.stream = made[&"water"]
	_leaves.stream = made[&"leaves"]
	_birds.stream = made[&"birds"]
	_swimming.stream = made[&"swimming"]
	_crickets.stream = made[&"crickets"]
	_engine.stream = made[&"engine"]
	_exhaust.stream = made[&"exhaust"]
	_tyres.stream = made[&"tyres"]
	_ticks.stream = made[&"ticks"]
	_bell.stream = made[&"bell"]
	# A bell is struck, not looped.
	_bell.stream.loop_mode = AudioStreamWAV.LOOP_DISABLED

var _bake_task := -1
var _bake_mutex := Mutex.new()
var _baked: Dictionary = {}

func _bake_all() -> void:
	var made := _make_all()
	_bake_mutex.lock()
	_baked = made
	_bake_mutex.unlock()

func _process(_delta: float) -> void:
	if _bake_task < 0 or not WorkerThreadPool.is_task_completed(_bake_task):
		return
	_finish_bake()

func _finish_bake() -> void:
	WorkerThreadPool.wait_for_task_completion(_bake_task)
	_bake_task = -1
	_bake_mutex.lock()
	var made := _baked
	_baked = {}
	_bake_mutex.unlock()
	_install(made)
	set_process(false)

## Wait for the loops, for a check that wants them now.
func bake_now() -> void:
	if _bake_task >= 0:
		_finish_bake()

## Whether every loop has been handed to its player.
func is_baked() -> bool:
	return _bake_task < 0

## A node that is freed while a worker is running a method of it is refused
## ("Object is locked and can't be freed"), and the PREDELETE wait below comes
## too late to help, because the engine asks before it notifies. Leaving the tree
## (a parent going, a queue_free) is the last moment this can still wait.
func _exit_tree() -> void:
	bake_now()

## Never go away while the bake is still running: the worker reads this
## object, and freeing it first leaves the pool running a task against memory
## that is no longer there (see AnimalVoices, which learned it the hard way).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _bake_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_bake_task)
		_bake_task = -1

## How loud the engine is under the rider, and how far its pitch rises between
## idling and full pelt. Loud: the whole point of the machine is that it is
## heard before it is seen, and every animal within thirty metres leaves.
const ENGINE_DB := -13.0
const ENGINE_PITCH := 0.62
const ENGINE_PITCH_RANGE := 1.5

## And the exhaust under it: louder at rest than the wail is, and swept over a
## third of the range, so the low beat stays a low beat all the way up.
const EXHAUST_DB := -11.0
const EXHAUST_PITCH := 0.86
const EXHAUST_PITCH_RANGE := 0.5

## How much lower a quad sounds than the motorcycle: a bigger, softer engine in
## a machine that weighs half as much again.
const QUAD_PITCH := 0.82

var _engine: AudioStreamPlayer
var _exhaust: AudioStreamPlayer

## Called every frame with how hard the engine is working, from 0 for a
## machine standing still to 1 for one at full pelt, and -1 for no engine at
## all. It rises in pitch as well as in volume, because an engine that only
## gets louder reads as a volume knob rather than as an engine.
func engine(effort: float, delta := 0.0, heavy := false) -> void:
	if effort < 0.0:
		# Let go of gently. Stopping a player outright at the revs the rider
		# got off at is a click, in the one sound that is at its loudest at
		# that moment; the note is held where it was and dies away over a
		# third of a second. With no frame time given (a rider waiting for the
		# ground) there is no frame to spread it over, and it stops at once.
		_engine_gain = 0.0 if delta <= 0.0 else maxf(_engine_gain - delta / ENGINE_FADE, 0.0)
		if _engine_gain <= 0.0:
			_apply(_engine, 0.0, ENGINE_DB)
			_apply(_exhaust, 0.0, EXHAUST_DB)
			_revs = 0.0
			return
		_sound_engine(_revs, _engine_heavy)
		return
	# Faded in over a moment for the same reason: a loop that starts at full
	# strength on the first sample is a knock.
	_engine_gain = 1.0 if delta <= 0.0 else minf(_engine_gain + delta / ENGINE_FADE_IN, 1.0)
	_engine_heavy = heavy
	# Smoothed, because the number handed in is worked out from the machine's
	# speed and that jitters from frame to frame — an engine note wobbling at
	# the frame rate sounds broken rather than fast.
	var weight := 1.0 if delta <= 0.0 else clampf(delta * 6.0, 0.0, 1.0)
	_revs = lerpf(_revs, clampf(effort, 0.0, 1.0), weight)

	_sound_engine(_revs, heavy)

## The engine's voices at the revs given: their pitch and their loudness,
## scaled by how far the engine has faded in or out.
func _sound_engine(revs: float, heavy: bool) -> void:
	# Gears. The note climbs, drops as it changes up, and climbs again: three
	# of them across the machine's range. A single ramp from idle to flat out
	# is a siren, and a child knows what a gearbox sounds like long before
	# they know what one is.
	var gear := mini(int(revs * float(GEARS)), GEARS - 1)
	var through := revs * float(GEARS) - float(gear)
	var note := 0.30 + 0.70 * through
	# A quad is the same engine in a heavier machine: lower, slower to rise,
	# and more of it coming out of the pipe than out of the top end. One set
	# of waveforms and two characters, rather than a second pair of samples
	# for a machine a child rides half as often.
	var bigger := QUAD_PITCH if heavy else 1.0
	_engine.pitch_scale = (ENGINE_PITCH + ENGINE_PITCH_RANGE * note) * bigger
	# Loudness follows the pace rather than the note, so changing up does not
	# make the machine quieter.
	#
	# The wail is what a machine at speed sounds like and the exhaust is what
	# it sounds like standing still, so the two trade places as the revs come
	# up: at rest you hear the thump and almost no top end, and at full pelt
	# the top end is most of it. That trade is the difference between an engine
	# and a pitch-shifted buzz.
	_apply(_engine, (0.14 + 0.86 * revs) * _engine_gain, ENGINE_DB)
	# The exhaust climbs far less: a thump pitched up an octave is not a
	# thump, and the low beat has to stay low or the machine loses its weight.
	_exhaust.pitch_scale = (EXHAUST_PITCH + EXHAUST_PITCH_RANGE * note) * bigger
	_apply(_exhaust, ((1.1 if heavy else 0.95) - 0.45 * revs) * _engine_gain, EXHAUST_DB)

## How many gears the note climbs through between a standstill and full pelt.
const GEARS := 3
var _revs := 0.0

## How long the engine takes to die away when the rider gets off, and to come
## up when they get on. Short: a machine that lingers after it is left reads as
## a fault, but one that is cut off at speed clicks.
const ENGINE_FADE := 0.35
const ENGINE_FADE_IN := 0.15
var _engine_gain := 0.0
var _engine_heavy := false

## A bicycle has no engine, and is heard as what it is: tyres on grass, and the
## soft tick of the freewheel when nobody is pedalling. Both come up and die away
## over a quarter of a second, like the engine does, so that getting on or off
## is not a click.
const TYRE_DB := -22.0
const TICK_DB := -19.0
const CYCLE_FADE := 0.25
var _tyres: AudioStreamPlayer
var _ticks: AudioStreamPlayer
var _bell: AudioStreamPlayer
var _cycle_gain := 0.0
var _cycle_speed := 0.0
var _cycle_coasting := false

## Called every frame with how fast the bicycle is going, from 0 for one standing
## still to 1 for one at its top speed, and -1 for no bicycle at all; and
## whether the child is pedalling (the freewheel only ticks when they are not).
## The tick's rate rises with the speed because the loop is played faster, as
## the wheel is.
func cycling(speed: float, pedalling: bool, delta := 0.0) -> void:
	if speed < 0.0:
		_cycle_gain = 0.0 if delta <= 0.0 else maxf(_cycle_gain - delta / CYCLE_FADE, 0.0)
	else:
		_cycle_gain = 1.0 if delta <= 0.0 else minf(_cycle_gain + delta / CYCLE_FADE, 1.0)
		var weight := 1.0 if delta <= 0.0 else clampf(delta * 6.0, 0.0, 1.0)
		_cycle_speed = lerpf(_cycle_speed, clampf(speed, 0.0, 1.0), weight)
		_cycle_coasting = not pedalling
	if _cycle_gain <= 0.0:
		_apply(_tyres, 0.0, TYRE_DB)
		_apply(_ticks, 0.0, TICK_DB)
		_cycle_speed = 0.0
		return
	# Nothing at a standstill: a bicycle at rest is silent, and the hiss rises
	# with the pace rather than switching on with the first inch.
	var rolling := smoothstep(0.02, 0.25, _cycle_speed)
	_tyres.pitch_scale = 0.8 + 0.5 * _cycle_speed
	_apply(_tyres, (0.25 + 0.75 * _cycle_speed) * rolling * _cycle_gain, TYRE_DB)
	# Ticking while coasting; a faint chain tick while pedalling.
	_ticks.pitch_scale = 0.35 + 2.2 * _cycle_speed
	_apply(_ticks, (1.0 if _cycle_coasting else 0.22) * rolling * _cycle_gain, TICK_DB)

## Is the bicycle heard? For the checks.
func cycling_is_heard() -> bool:
	return _tyres.playing or _ticks.playing

## Ring the bell: two quick strikes of a small bell.
func bell() -> void:
	if _bell.stream == null:
		return
	_bell.volume_db = -11.0
	_bell.play()

## Tyres on grass: soft, low-passed noise, made to loop seamlessly by blending
## the end of a longer run of noise back into the start.
func _make_tyres() -> AudioStreamWAV:
	var samples := RATE
	var blend := 1500
	var noise := RandomNumberGenerator.new()
	noise.seed = 707070
	var raw := PackedFloat32Array()
	raw.resize(samples + blend)
	var low := 0.0
	for i in raw.size():
		low = lerpf(low, noise.randf_range(-1.0, 1.0), 0.22)
		raw[i] = low
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var v := raw[i]
		if i < blend:
			var w := float(i) / float(blend)
			v = raw[i] * w + raw[samples + i] * (1.0 - w)
		data.encode_s16(i * 2, int(clampf(v * 1.8, -1.0, 1.0) * 20000.0))
	return _wrap(data)

## The freewheel: a dozen small clicks a second, each a short ring of the pawl
## with a little noise at its head, soft enough to sit under the tyres.
func _make_freewheel() -> AudioStreamWAV:
	var samples := RATE
	var values := PackedFloat32Array()
	values.resize(samples)
	var noise := RandomNumberGenerator.new()
	noise.seed = 808080
	var ticks := 12
	var length := int(RATE * 0.012)
	for tick in ticks:
		var start := int(float(tick) / float(ticks) * float(samples))
		var loudness := 1.0 if tick % 3 != 0 else 0.7
		for i in length:
			var t := float(i) / float(RATE)
			var ring := sin(TAU * 2400.0 * t) * exp(-t * 700.0)
			var tap := noise.randf_range(-1.0, 1.0) * exp(-t * 1400.0) * 0.4
			values[start + i] += (ring + tap) * loudness * 0.5
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		data.encode_s16(i * 2, int(clampf(values[i], -1.0, 1.0) * 30000.0))
	return _wrap(data)

## A bicycle bell: two strikes a seventh of a second apart, each a bright tone
## with an inharmonic partial that dies faster, which is what makes it a bell
## and not a beep.
func _make_bell() -> AudioStreamWAV:
	var samples := int(RATE * 0.9)
	var values := PackedFloat32Array()
	values.resize(samples)
	for strike in 2:
		var start := int(float(strike) * 0.14 * float(RATE))
		var loudness := 1.0 if strike == 0 else 0.8
		for i in samples - start:
			var t := float(i) / float(RATE)
			var swell := 1.0 - exp(-t * 1200.0)
			var tone := (
				sin(TAU * 2700.0 * t) * exp(-t * 6.0)
				+ 0.5 * sin(TAU * 2700.0 * 2.76 * t) * exp(-t * 16.0)
				+ 0.25 * sin(TAU * 2700.0 * 5.4 * t) * exp(-t * 30.0)
			)
			values[start + i] += tone * swell * loudness * 0.4
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		data.encode_s16(i * 2, int(clampf(values[i], -1.0, 1.0) * 30000.0))
	return _wrap(data)

## Is the engine running? For the checks.
func engine_is_running() -> bool:
	return _engine.playing

## How much of the engine's sound sits at one frequency, against how much sits
## at its firing rate.
##
## A Goertzel filter, which is one bin of a Fourier transform and about ten
## lines. It exists so a check can ask the question a rider asked first: is
## there a bare tone up there? A whistle is a single narrow band standing well
## above its neighbours, and nothing here should be able to put one back.
func engine_tone_at(hz: float) -> float:
	return _tone(hz) / maxf(_tone(FIRINGS), 0.0001)

## The firing rate the engine waveform is built on, at rest.
const FIRINGS := 54.0

func _tone(hz: float) -> float:
	var stream := _engine.stream as AudioStreamWAV
	var samples := stream.data.size() / 2
	var turn := TAU * hz / float(RATE)
	var factor := 2.0 * cos(turn)
	var back := 0.0
	var further_back := 0.0
	for i in samples:
		var value := float(stream.data.decode_s16(i * 2)) / 32768.0
		var now := value + factor * back - further_back
		further_back = back
		back = now
	return sqrt(
		back * back + further_back * further_back - factor * back * further_back
	) / float(samples)

## The loudest sample in the engine's waveform, as a fraction of full scale.
## Two voices set to the same volume are only as loud as their samples are, and
## the engine's first version peaked at a fifth — quieter than a wood.
func engine_peak() -> float:
	var stream := _engine.stream as AudioStreamWAV
	var loudest := 0
	var data := stream.data
	var i := 0
	while i < data.size():
		var sample := data[i] | (data[i + 1] << 8)
		if sample >= 32768:
			sample -= 65536
		loudest = maxi(loudest, absi(sample))
		i += 2
	return float(loudest) / 32768.0

## The exhaust: the low thump under the wail.
##
## An engine is two sounds, and the first version was only the top one — a
## bright wail that, pitched down to idle, became a mosquito and, pitched up,
## became a hairdryer. What a child hears when a motorcycle goes past the
## window is the exhaust: a low beat you feel, one thump per firing, each
## thump the pipe ringing after the bang rather than the bang itself.
##
## So each firing here excites two damped tones — the pipe at about a hundred
## hertz and an octave under it — and the ring is wrapped round the end of the
## loop rather than cut off there, which is what keeps a one-second loop of
## fifty-four thumps seamless.
##
## The firings are not identical. A twin does not fire evenly, and the
## alternation is most of what stops an engine sounding like a test tone: every
## other beat is a little weaker and a little darker. Fifty-four is an even
## number, so the pattern still closes at the loop.
func _make_exhaust() -> AudioStreamWAV:
	var samples := int(RATE * 1.0)
	var values := PackedFloat32Array()
	values.resize(samples)
	var firings := 54.0
	var noise := RandomNumberGenerator.new()
	noise.seed = 606060

	# Long, soft rings rather than short hard ones. The first version cracked:
	# a burst of noise at the head of every thump, fifty-four times a second,
	# which is not an engine but a rattle — the sound of a stick held against
	# bicycle spokes. What an exhaust actually does is *ring*, so each firing
	# here swells over a few milliseconds and dies over forty, and there is no
	# noise in it at all.
	var ring := int(RATE * 0.085)
	for firing in int(firings):
		var start := int(float(firing) / firings * float(samples))
		var weak := firing % 2 == 1
		var loudness := 0.68 if weak else 1.0
		var pipe := 96.0 if weak else 104.0
		for i in ring:
			var t := float(i) / float(RATE)
			# Swelling in over four milliseconds and dying over forty: an
			# envelope with no edge on it anywhere.
			var fade := (1.0 - exp(-t * 260.0)) * exp(-t * 26.0)
			var body := (
				sin(TAU * pipe * t)
				+ 0.34 * sin(TAU * pipe * 2.0 * t)
				+ 0.16 * sin(TAU * pipe * 0.5 * t)
			)
			values[(start + i) % samples] += body * fade * loudness * 0.42

	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		data.encode_s16(i * 2, int(clampf(values[i], -1.0, 1.0) * 32000.0))
	return _wrap(data)

## A racing engine: a hard, bright wail rather than a thump.
##
## The first version was a single cylinder — two dozen separate bangs a second
## with a rasp on top — which is a tractor. A racing machine fires several
## times as often and the ear stops hearing separate bangs at all: what is left
## is a tone with a great deal of edge on it, and the edge is the sound.
##
## So: a high firing rate, a very short pulse (a sharp edge is harmonics, and
## harmonics are what carries across a valley), the odd harmonics leaned on the
## way a four-stroke leans on them, and air being drawn in above it all. The
## pitch is swept by the game as the machine pulls away, over a range wide
## enough that idling and full pelt are plainly different engines.
##
## Nothing in here is a bare tone above the firing harmonics. One was, and it
## whistled — see the note beside the induction noise below.
func _make_engine() -> AudioStreamWAV:
	var seconds := 1.0
	var samples := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(samples * 2)
	# Fifty-four firings a second at rest. Above about thirty the ear hears a
	# pitch rather than a beat, which is exactly the line between a tractor
	# and a racing engine.
	var firings := 54.0
	# Seeded, like every other loop here: this runs on the bake worker, where
	# the global generator is shared with the main thread, and a loop that came
	# out differently on every launch could not be measured by a check.
	var roar_noise := RandomNumberGenerator.new()
	roar_noise.seed = 707070
	for i in samples:
		var t := float(i) / float(RATE)
		var phase := fmod(t * firings, 1.0)
		# A rounded pulse rather than a hard one.
		#
		# It was a fast attack and a fast decay, which carries an enormous
		# number of high harmonics — that is the whole reason it sounded like
		# a two-stroke strimmer. A raised sine to a power is smooth everywhere,
		# has no edge to alias, and still leans on the firing rate: what comes
		# out is a motor rather than a buzzer.
		var pulse := pow(sin(PI * phase), 6.0)
		# The wail: the first few harmonics of the firing rate only, the odd
		# ones louder, which is the character a four-stroke has. The eighth and
		# twelfth were what turned this into a hairdryer.
		var wail := 0.0
		for harmonic: int in [1, 2, 3, 4]:
			var weight := 1.0 / float(harmonic)
			if harmonic % 2 == 1:
				weight *= 1.4
			wail += sin(TAU * firings * float(harmonic) * t) * weight
		wail /= 3.0
		# There is no gear whine any more.
		#
		# It was one steady tone nine times the firing rate, kept very quiet on
		# the theory that a trace of gear and cam is what makes an engine sound
		# expensive. What a quiet pure tone actually does is separate itself
		# from everything around it: the ear has no trouble at all picking a
		# sine out of a rumble, so instead of colouring the engine it sat on
		# top of it as a whistle, and swept up and down with the throttle like
		# a kettle. Noise can be quiet and blend; a tone cannot.
		#
		# What replaces it is more air. Induction noise breathes with the
		# firing pulse — it is the engine drawing breath — and it carries the
		# same brightness without anywhere for the ear to catch hold.
		#
		# Every remaining part of this waveform completes a whole number of
		# cycles in the loop, or the end would not meet the beginning and the
		# join would be a click, once a second, for ever.
		var roar := (roar_noise.randf() * 2.0 - 1.0) * 0.16 * (0.25 + 0.75 * pulse)
		var value := pulse * 0.54 + wail * 0.42 + roar
		var sample := int(clampf(value * 1.25, -1.0, 1.0) * 32000.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	return _wrap(data)

func _voice(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	# The valley's own sound, so it goes dull under water — see Mix.
	player.bus = Mix.WORLD
	player.stream = stream
	# Silent until the world says otherwise, so nothing blares on the first
	# frame before anyone has said where the player is standing.
	player.volume_db = -80.0
	add_child(player)
	return player

## Called every frame with where the player is and what is around them.
func follow(
	at: Vector3, field: HeightField, places: Places, darkness: float, delta: float,
	in_water := 0.0
) -> void:
	# Clamped, because `delta / FOLLOW` passes 1.0 on any frame longer than six
	# tenths of a second — a chunk loading, a dam finishing — and an unclamped
	# lerp weight above 1 overshoots the target instead of approaching it. The
	# audible result is the wind lurching the wrong way on exactly the frames
	# where the game is already struggling.
	var weight := clampf(delta / FOLLOW, 0.0, 1.0)
	# Weather first: not dice of our own but the valley's one wind, the same
	# that is bending the trees, so what is heard is what is seen. It drifts
	# over minutes by itself, so nothing here needs to ease it.
	_weather = Wind.strength(Wind.clock())

	# Wind: the higher and barer the ground, the more of it. Sheltered down by
	# the river, wild up on a hillside.
	var exposure := smoothstep(WIND_QUIET_HEIGHT, WIND_LOUD_HEIGHT, at.y)
	# Asked of the river once for the frame: the wind and the water below both
	# want the same distance from the same spot.
	var to_river := field.distance_to_river(at.x, at.z)
	var sheltered := 1.0 - smoothstep(0.0, 60.0, to_river) * 0.35
	# Barely there down in the valley and only really heard on an open hillside.
	# The floor was 0.25, which meant a quarter of full wind everywhere a child
	# ever stood, including in the shelter of the trees — a constant hiss that
	# is exactly what makes somebody turn the sound off.
	_wind_level = lerpf(
		_wind_level, clampf(0.05 + exposure * 0.95, 0.0, 1.0) * sheltered * _weather, weight
	)

	# Water: from whichever is nearer, the river or a lake.
	var to_water := to_river
	if places != null:
		to_water = minf(to_water, Lakes.distance_to_water(at.x, at.z))
	# Full only well inside the water; from the bank it is already easing off,
	# so walking up to a river is a sound growing rather than a wall arriving.
	_water_level = lerpf(
		_water_level, 0.9 * (1.0 - smoothstep(1.0, WATER_REACH, to_water)), weight
	)

	# In the water: the water itself, close and moving, and everything else
	# hushed behind it. `in_water` is how deep the child is, from nothing on
	# the bank to one when swimming.
	var swimming := clampf(in_water, 0.0, 1.0)
	_swim_level = lerpf(_swim_level, swimming, weight)
	var hushed := 1.0 - _swim_level * HUSHED_IN_WATER

	# Leaves: only where there are leaves. Rustling was mixed into the wind
	# itself, so it followed a child out into an empty meadow and rustled there.
	# It is its own voice now, and it falls away sharply with the trees.
	var wooded := field.forest_density_at(at.x, at.z)
	_leaf_level = lerpf(_leaf_level, clampf(wooded * 1.3, 0.0, 1.0) * _weather, weight)

	# Birds: daylight, and where there is something for them to sit in.
	_bird_level = lerpf(_bird_level, (1.0 - darkness) * clampf(wooded * 1.6, 0.0, 1.0), weight)

	# Crickets: after dark, and only where one lives. They were everywhere,
	# the same piping wherever a child stood all night; now each cricket has its
	# own spot in the grass and is heard only on coming near it, full within ten
	# metres and gone by twenty. Not at all while swimming.
	#
	# By day the target is nothing whatever the crickets are doing, so they are
	# not looked for: nine squares of height field a frame, in broad daylight,
	# were the largest single cost in this function.
	var cricket_target := 0.0
	if darkness > 0.0:
		cricket_target = darkness * _cricket_near_cached(at, field) * (1.0 - _swim_level)
	_cricket_level = lerpf(_cricket_level, cricket_target, weight)

	# Quiet. All of these were mixed by ear on a laptop and were far too loud
	# on a tablet held at arm's length — the wind in particular drowned the
	# game.
	_apply(_wind, _wind_level * hushed, WIND_DB)
	_apply(_leaves, _leaf_level * hushed, LEAVES_DB)
	# The water heard from the bank gives way to the water you are in.
	_apply(_water, _water_level * (1.0 - _swim_level * 0.5), WATER_DB)
	_apply(_birds, _bird_level * hushed, BIRDS_DB)
	_apply(_swimming, _swim_level, SWIMMING_DB)
	_apply(_crickets, _cricket_level * hushed, CRICKETS_DB)

## Where crickets live: one in every square of this size, at a spot drawn from
## the square itself, so they stay put and both children's phones agree.
const CRICKET_CELL := 70.0
## Heard fully within the first distance, fading to nothing at the second.
const CRICKET_NEAR := 10.0
const CRICKET_FAR := 20.0

## How near the closest cricket is, as a loudness from 0 (none within earshot)
## to 1 (one at the child's feet). Crickets keep to dry ground: a spot in water
## has none.
## Where the cricket of one square lives, always inside that square.
##
## `hash` is negative for about half of all squares, and `%` keeps the sign of
## what it divides: those crickets were drawn up to a whole square outside their
## own, where the three-by-three squares searched around a child could not
## always see them. A cricket two steps away was silent, and sang the moment a
## child crossed a line on the grass that nothing marked.
static func cricket_spot(key: Vector2i) -> Vector2:
	var seed_at := hash(key)
	return Vector2(
		(float(key.x) + float(posmod(seed_at, 1000)) / 1000.0) * CRICKET_CELL,
		(float(key.y) + float(posmod(seed_at / 1000, 1000)) / 1000.0) * CRICKET_CELL
	)

static func cricket_near(at: Vector3, field: HeightField) -> float:
	var cell := Vector2i(floori(at.x / CRICKET_CELL), floori(at.z / CRICKET_CELL))
	return _loudness_of(at, _dry_crickets_around(cell, field))

## The crickets of the nine squares round `cell` that live on dry ground.
static func _dry_crickets_around(cell: Vector2i, field: HeightField) -> Array[Vector2]:
	var dry: Array[Vector2] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var spot := cricket_spot(Vector2i(cell.x + dx, cell.y + dz))
			if field != null and field.height_at(spot.x, spot.y) < field.water_level_at(spot.x, spot.y) + 0.2:
				continue
			dry.append(spot)
	return dry

static func _loudness_of(at: Vector3, spots: Array[Vector2]) -> float:
	var best := INF
	for spot in spots:
		best = minf(best, spot.distance_to(Vector2(at.x, at.z)))
	return 1.0 - smoothstep(CRICKET_NEAR, CRICKET_FAR, best)

## The square the child was last in, and the dry crickets round it. Where a
## cricket lives and whether the ground there is dry do not change, so they
## are worked out when the child crosses into another square rather than for
## every frame of the night: eighteen height-field samples, about a hundred
## microseconds on a laptop.
var _cricket_cell := Vector2i(1 << 30, 1 << 30)
var _cricket_field: HeightField
var _cricket_dry: Array[Vector2] = []
var _cricket_refreshes := 0

func _cricket_near_cached(at: Vector3, field: HeightField) -> float:
	var cell := Vector2i(floori(at.x / CRICKET_CELL), floori(at.z / CRICKET_CELL))
	if cell != _cricket_cell or field != _cricket_field:
		_cricket_cell = cell
		_cricket_field = field
		_cricket_dry = _dry_crickets_around(cell, field)
		_cricket_refreshes += 1
	return _loudness_of(at, _cricket_dry)

## How many times the cricket squares have been looked up. For the checks.
func cricket_refreshes() -> int:
	return _cricket_refreshes

## How loud each voice is right now, for the checks: nothing else can hear
## the mix.
func levels() -> Dictionary:
	return {
		"wind": _wind_level, "leaves": _leaf_level, "water": _water_level,
		"birds": _bird_level, "swimming": _swim_level, "crickets": _cricket_level,
		# How much of the meadow's own voices is let through while the child
		# is in the water: one on the bank, less than half of it swimming.
		"hush": 1.0 - _swim_level * HUSHED_IN_WATER,
	}

## The waveform behind a voice, for the checks: they measure the loop's seam
## and its length, and neither is visible from outside otherwise.
func _stream_of(voice: String) -> AudioStreamWAV:
	match voice:
		"wind":
			return _wind.stream as AudioStreamWAV
		"leaves":
			return _leaves.stream as AudioStreamWAV
		"water":
			return _water.stream as AudioStreamWAV
		"birds":
			return _birds.stream as AudioStreamWAV
		"crickets":
			return _crickets.stream as AudioStreamWAV
		_:
			return _swimming.stream as AudioStreamWAV

## Whether a voice is actually sounding. Also for the checks.
func is_sounding(voice: String) -> bool:
	match voice:
		"wind":
			return _wind.playing
		"leaves":
			return _leaves.playing
		"water":
			return _water.playing
		"birds":
			return _birds.playing
		"crickets":
			return _crickets.playing
		_:
			return _swimming.playing

## The sound of being in the water: a low, close wash with slow slaps in it,
## the way water sounds around your ears rather than across a meadow. Darker
## than the river's voice, which is bright because it is heard at a distance
## and over stones.
func _make_swimming() -> AudioStreamWAV:
	var samples := int(RATE * LOOP_SECONDS)
	var values := PackedFloat32Array()
	values.resize(samples)
	var noise := RandomNumberGenerator.new()
	noise.seed = 313131

	# The wash: noise run through two passes of smoothing, which takes the
	# hiss off it and leaves the low rolling part.
	var slow := 0.0
	var slower := 0.0
	for i in samples:
		slow = lerpf(slow, noise.randf_range(-1.0, 1.0), 0.06)
		slower = lerpf(slower, slow, 0.08)
		# Breathing in and out over a few seconds, as water does around you.
		var swell := 0.65 + 0.35 * sin(TAU * float(i) / float(samples) * 2.0)
		values[i] = slower * 2.4 * swell

	# Slaps: short soft knocks of water, a handful of times through the loop,
	# each a burst of low noise that dies away.
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var at := int(RATE * 0.3)
	while at < samples - int(RATE * 0.4):
		var length := int(RATE * rng.randf_range(0.10, 0.22))
		var pitch := rng.randf_range(110.0, 230.0)
		var carried := 0.0
		for i in length:
			var index := at + i
			if index >= samples:
				break
			var fade := 1.0 - float(i) / float(length)
			carried = lerpf(carried, rng.randf_range(-1.0, 1.0), 0.25)
			var body := sin(TAU * pitch * float(i) / float(RATE)) * 0.6 + carried * 0.4
			values[index] += body * fade * fade * 0.5
		at += length + int(RATE * rng.randf_range(0.25, 0.8))

	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		data.encode_s16(i * 2, int(clampf(values[i], -1.0, 1.0) * 32767.0))
	return _wrap(data)

## Below a whisper, a voice is stopped outright rather than left playing at a
## volume nobody can hear but the mixer still has to work on.
func _apply(player: AudioStreamPlayer, level: float, loudest_db: float) -> void:
	# Nothing to play until the worker has handed the loop over.
	if player.stream == null:
		return
	if level < 0.02:
		if player.playing:
			player.stop()
		return
	if not player.playing:
		player.play()
	player.volume_db = loudest_db + linear_to_db(clampf(level, 0.001, 1.0))

## Wind: two bands of noise, gusting.
##
## One band of filtered noise is a hiss, however quiet it is made — the ear
## hears a single unchanging colour and reads it as static. Air has a deep part
## you feel and a light part that moves in the leaves, and the two do not gust
## together. Layering them at different cutoffs, with gusts that swell one more
## than the other, is what turns noise into weather.
func _make_wind() -> AudioStreamWAV:
	var samples := int(RATE * LOOP_SECONDS)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var noise := RandomNumberGenerator.new()
	noise.seed = 424242

	var deep := 0.0
	var light := 0.0
	for i in samples:
		var t := float(i) / float(RATE)
		var source := noise.randf_range(-1.0, 1.0)
		# Very heavily damped: the body of the wind, more felt than heard.
		deep = lerpf(deep, source, 0.020)
		# Barely damped: the rustle, which is what carries the movement.
		light = lerpf(light, source, 0.180)

		# Gusts on one, three and seven whole cycles per loop, so the loop joins
		# without a step in loudness (the old rates fell part-way through a
		# cycle at the seam, and the wind jumped every four seconds), and the
		# numbers share no factor, so it never settles into a countable rhythm.
		var gust := 0.45 + 0.32 * sin(TAU * t / LOOP_SECONDS) + 0.14 * sin(TAU * t * 3.0 / LOOP_SECONDS + 2.2)
		gust += 0.09 * sin(TAU * t * 7.0 / LOOP_SECONDS + 0.6)
		# The rustle rises with the gust much more than the body does, the way
		# leaves answer a breeze the ground does not notice.
		# Mostly the body of the air. The rustle used to be carried here too,
		# which is why it followed a child into an empty meadow; it is its own
		# voice now and this keeps only enough of it to give the gusts an edge.
		var value := deep * 1.6 * (0.6 + gust * 0.4) + light * 0.18 * gust
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767.0))
	return _wrap(data)

## Leaves: a wood in a breeze, which is thousands of small dry collisions and
## not a band of noise.
##
## The old version was one differenced noise band with a gust on it. That is
## the *average* of a wood, and an average sounds like surf: there is no grain
## in it, nothing the ear can pick out as a single leaf. Two things fix that.
##
## **The band is shaped like a leaf, not like a hiss.** Damped once to take the
## top off, differenced to take the body out, then damped again — a band around
## the middle rather than everything above it. A leaf is a small dry object and
## small dry objects have no bottom end and no sizzle either.
##
## **The grain is put back by hand.** A few hundred individual ticks, each a
## handful of milliseconds long, scattered through the loop and louder while
## the gust is up. Those are single leaves, and they are what make a wood sound
## close rather than recorded from across a field.
##
## The gust never falls to nothing: a wood between gusts is quiet, not silent,
## and clamping it at zero left holes in the loop that a child hears as the
## sound cutting out.
func _make_leaves() -> AudioStreamWAV:
	var seconds := 6.0
	var samples := int(RATE * seconds)
	var fade := int(RATE * FADE_SECONDS)
	var noise := RandomNumberGenerator.new()
	noise.seed = 313131

	var values := PackedFloat32Array()
	values.resize(samples + fade)

	var carried := 0.0
	var previous := 0.0
	var softened := 0.0
	for i in values.size():
		var phase := float(i) / float(samples)
		carried = lerpf(carried, noise.randf_range(-1.0, 1.0), 0.30)
		# Differenced, to take the body out and leave the dry papery part.
		var dry := carried - previous
		previous = carried
		# Then damped again, which rolls the sizzle off the top. What is left
		# is a band, and a band is a leaf.
		softened = lerpf(softened, dry, 0.55)
		# Gusts on three whole numbers of cycles per loop, so the loop joins,
		# with a floor under them so the wood is never dead.
		var gust := 0.30 + 0.34 * sin(TAU * phase * 2.0 + 0.4)
		gust += 0.22 * sin(TAU * phase * 5.0) + 0.14 * sin(TAU * phase * 11.0 + 1.7)
		values[i] = softened * maxf(gust, 0.14) * 3.4

	# Single leaves. Short, dry, and more of them while the gust is up — which
	# is what a breeze coming through a crown actually sounds like.
	var ticks := RandomNumberGenerator.new()
	ticks.seed = 515151
	for _tick in 420:
		var start := ticks.randi_range(0, samples - 1)
		var phase := float(start) / float(samples)
		var gust := 0.30 + 0.34 * sin(TAU * phase * 2.0 + 0.4)
		gust += 0.22 * sin(TAU * phase * 5.0) + 0.14 * sin(TAU * phase * 11.0 + 1.7)
		if ticks.randf() > clampf(gust, 0.1, 1.0):
			continue
		var length := int(RATE * ticks.randf_range(0.002, 0.009))
		var loudness := ticks.randf_range(0.05, 0.20) * maxf(gust, 0.2)
		var voice := 0.0
		var last := 0.0
		for i in length:
			var fall := 1.0 - float(i) / float(length)
			voice = lerpf(voice, ticks.randf_range(-1.0, 1.0), 0.6)
			var edge := voice - last
			last = voice
			values[(start + i) % samples] += edge * fall * fall * loudness * 4.0

	return _wrap(_join_ends(values, samples, fade))

## Water: a river, which is three sounds at once rather than one.
##
## The first version was a bright hiss with burbles on it, and it sounded like
## a tap left running — because a tap is exactly that, one narrow band of noise
## that never changes. A river heard from the bank has a body to it: a low
## rush you feel under the brightness, a middle where most of the water is, and
## the bright sheet only on top. Take the low end away and what is left is
## plumbing.
##
## Three things make it sound like water rather than like noise:
##
## * **Three bands, swelling separately.** The low rush and the bright top do
##   not rise and fall together in a river, so they are given slow swells on
##   different periods and the colour of the sound wanders.
## * **Gurgles with a pitch in them.** A burble is not a burst of noise, it is
##   a bubble, and a bubble has a note that rises as it collapses. That rising
##   note is the single most recognisable thing about running water.
## * **A longer loop, joined seamlessly.** Four seconds of water with two dozen
##   audible events in it is heard as a repeat within half a minute. Eight
##   seconds, crossfaded end to beginning, is not.
func _make_water() -> AudioStreamWAV:
	var seconds := 8.0
	var samples := int(RATE * seconds)
	var fade := int(RATE * FADE_SECONDS)
	var noise := RandomNumberGenerator.new()
	noise.seed = 909090

	var values := PackedFloat32Array()
	values.resize(samples + fade)

	var deep := 0.0
	var middle := 0.0
	var middle_last := 0.0
	var bright := 0.0
	var bright_last := 0.0
	for i in values.size():
		var source := noise.randf_range(-1.0, 1.0)
		# The rush: heavily damped noise, the weight of the water.
		deep = lerpf(deep, source, 0.045)
		# The middle: damped, then differenced, which leaves a band rather than
		# either a rumble or a hiss.
		middle = lerpf(middle, source, 0.17)
		var band := middle - middle_last
		middle_last = middle
		# The sheet on top: the part that carries over stones.
		bright = lerpf(bright, source, 0.36)
		var sheet := bright - bright_last
		bright_last = bright

		# Swells on whole numbers of cycles per loop, so the end still meets
		# the beginning, and on different numbers for each band, so the water
		# never settles into one colour.
		var phase := float(i) / float(samples)
		var low_swell := 0.80 + 0.20 * sin(TAU * phase * 2.0)
		var top_swell := 0.72 + 0.28 * sin(TAU * phase * 3.0 + 1.3)
		values[i] = deep * 1.15 * low_swell + band * 1.25 + sheet * 1.05 * top_swell

	# Gurgles: a bubble rising through the water and collapsing. The note
	# climbs as it goes — which is the physics of a shrinking bubble, and the
	# thing the ear recognises as water without being told.
	for _gurgle in 54:
		var start := noise.randi_range(0, samples - 1)
		var length := int(RATE * noise.randf_range(0.03, 0.13))
		var pitch := noise.randf_range(260.0, 1500.0)
		var climb := noise.randf_range(1.25, 2.6)
		var loudness := noise.randf_range(0.10, 0.34)
		var wander := 0.0
		var wander_last := 0.0
		var phase := 0.0
		for i in length:
			var progress := float(i) / float(length)
			# Quick to speak, slow to die: a bubble does not fade in.
			var envelope := minf(progress * 12.0, 1.0) * pow(1.0 - progress, 1.6)
			var note := pitch * (1.0 + (climb - 1.0) * progress)
			# Carried from sample to sample. Written as note times time, a note
			# that climbs is heard climbing twice as far as it was told to —
			# the pitch heard is how fast that product changes — and the
			# bubbles squealed up past six kilohertz.
			phase += TAU * note / float(RATE)
			wander = lerpf(wander, noise.randf_range(-1.0, 1.0), 0.40)
			var edge := wander - wander_last
			wander_last = wander
			# Wrapped round the end of the loop rather than cut off there, so
			# the last second of water is as busy as the first.
			values[(start + i) % samples] += (sin(phase) * 0.7 + edge * 0.5) * envelope * loudness

	# Glugs: the deeper, rarer knock of water folding over itself in a hollow.
	#
	# Deep for a phone rather than deep in fact. They sat at ninety to a
	# hundred and ninety cycles, which a phone's speaker does not play at all,
	# so they were nine silent sounds in every loop of the river.
	for _glug in 9:
		var start := noise.randi_range(0, samples - 1)
		var length := int(RATE * noise.randf_range(0.10, 0.20))
		var pitch := noise.randf_range(260.0, 420.0)
		var phase := 0.0
		for i in length:
			var progress := float(i) / float(length)
			var envelope := minf(progress * 8.0, 1.0) * pow(1.0 - progress, 2.2)
			phase += TAU * pitch * (1.0 + 0.5 * progress) / float(RATE)
			values[(start + i) % samples] += sin(phase) * envelope * 0.22

	return _wrap(_join_ends(values, samples, fade))

## Crickets: one, far off, chirping now and then.
##
## It was two crickets on the four-second loop, one every half second and one
## every eight-tenths, at 3.3 and 3.7 kHz: about three bursts of piping a
## second without a gap, at the very pitch a phone's speaker is shrillest and
## an ear most sensitive. Through a whole night that was the one sound in the
## valley, and on the phone it was loud, relentless and maddening. Now a single
## cricket, lower and softer, chirps a short run at uneven moments a few
## seconds apart, on a loop of its own three times as long, so the ear hears a
## night with an insect in it rather than an alarm.
const CRICKET_LOOP := 12.0
const CRICKET_CHIRPS: Array[float] = [0.6, 4.1, 6.9, 10.2]

func _make_crickets() -> AudioStreamWAV:
	var samples := int(RATE * CRICKET_LOOP)
	var values := PackedFloat32Array()
	values.resize(samples)
	var pitch := 2500.0
	for chirp_at: float in CRICKET_CHIRPS:
		for pulse in 3:
			var start := int(RATE * (chirp_at + float(pulse) * 0.06))
			var length := int(RATE * 0.03)
			for i in length:
				var at := start + i
				if at >= samples:
					break
				var progress := float(i) / float(length)
				# Swelling in and out: no edge for the ear to catch on.
				var envelope := sin(PI * progress)
				values[at] += sin(TAU * pitch * float(i) / float(RATE)) * envelope * 0.35
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		data.encode_s16(i * 2, int(clampf(values[i], -1.0, 1.0) * 32767.0))
	return _wrap(data)

## Birds: a few short whistles scattered through the loop, on the same scale the
## rest of the game's sounds use so they belong to it.
func _make_birds() -> AudioStreamWAV:
	var samples := int(RATE * LOOP_SECONDS)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 171717

	var values := PackedFloat32Array()
	values.resize(samples)

	# Three calls in four seconds rather than eight. Birdsong is punctuation in
	# a quiet place, and at eight a second it was a dawn chorus that never let
	# up.
	for _call in 3:
		var start := rng.randi_range(0, samples - int(RATE * 0.5))
		var pitch := rng.randf_range(1700.0, 3000.0)
		var bend := rng.randf_range(-0.30, 0.42)
		var length := int(RATE * rng.randf_range(0.06, 0.13))
		var wobble := rng.randf_range(18.0, 34.0)
		var phase := 0.0
		for i in length:
			var progress := float(i) / float(length)
			var t := float(i) / float(RATE)
			# A chirp, not a note: quick to speak and slower to fall away. A
			# symmetrical envelope sounds like a synthesiser being played.
			var envelope := minf(progress * 9.0, 1.0) * pow(1.0 - progress, 1.4)
			# Vibrato, and a quiet second harmonic. A pure sine is the one sound
			# nothing in a wood makes.
			var frequency := pitch * (1.0 + bend * progress) * (1.0 + 0.02 * sin(TAU * wobble * t))
			# Carried phase. Frequency times time doubles the bend and lets
			# the vibrato grow with every sample, until a two-percent wobble
			# was a swing of more than half the note: the birds were sirens.
			phase += TAU * frequency / float(RATE)
			var tone := sin(phase) + 0.28 * sin(phase * 2.0)
			var at := start + i
			if at < samples:
				values[at] += tone * envelope * 0.34

	for i in samples:
		data.encode_s16(i * 2, int(clampf(values[i], -1.0, 1.0) * 32767.0))
	return _wrap(data)

## How much of the end of a loop is folded back over its beginning.
const FADE_SECONDS := 0.30

## Turn a run of samples into a loop with no seam in it.
##
## Every one of these voices is built by running a filter over noise, and a
## filter has a memory: the last sample of the loop knows nothing about the
## first, so the join is a step, and a step is a tick — once every few seconds,
## for ever. It is the one artificial thing in an otherwise natural sound, and
## once heard it cannot be unheard.
##
## So a little extra is generated past the end, and folded back over the start:
## the beginning of the loop is the beginning and the continuation mixed, which
## means the end now runs smoothly into it. `values` must hold `samples + fade`
## entries; the result holds `samples`.
func _join_ends(values: PackedFloat32Array, samples: int, fade: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var value := values[i]
		if i < fade:
			var weight := float(i) / float(fade)
			value = values[i] * weight + values[i + samples] * (1.0 - weight)
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32767.0))
	return data

## A looping stream. Without the loop points these play once and the valley goes
## quiet again four seconds later.
func _wrap(data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = data.size() / 2
	return stream
