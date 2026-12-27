class_name RestSaver
extends Node

## Fewer frames while nobody is playing.
##
## A phone set down on the sofa with the valley open went on drawing it at the
## screen's full rate, a hundred and twenty times a second on some, until the
## battery or the screen's own timer ended it. After a minute without a touch the
## game is drawn thirty times a second instead, and the first touch gives the full
## rate back before that same touch is acted on.
##
## Only the drawing slows. The physics keeps its sixty steps a second, so a ball
## in flight, a ride and the other child's phone see no difference. And never
## while the child is being carried: a ride is watched, not played, and it is the
## one time that thirty frames would be noticed.

const AFTER := 60.0
const RESTING_FPS := 30

## Asked before resting: `func() -> bool`, true while the screen is being watched
## though not touched.
var watched := Callable()

var _untouched := 0.0
var _resting := false
var _full_rate := 0

func _init() -> void:
	name = "RestSaver"

func _input(event: InputEvent) -> void:
	# A mouse drifting on a desk is not somebody playing; a press or a drag is.
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask == 0:
		return
	wake()

func wake() -> void:
	_untouched = 0.0
	if _resting:
		_resting = false
		Engine.max_fps = _full_rate

func is_resting() -> bool:
	return _resting

func _process(delta: float) -> void:
	if watched.is_valid() and bool(watched.call()):
		wake()
		return
	if _resting:
		return
	_untouched += delta
	if _untouched >= AFTER:
		_resting = true
		_full_rate = Engine.max_fps
		Engine.max_fps = RESTING_FPS

## The rate belongs to the engine and outlives this scene.
func _exit_tree() -> void:
	wake()
