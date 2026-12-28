class_name UiLook
extends RefCounted

## How every plain button looks: one slab, in three states.
##
## The panels, the purse, the bag and the map had each been given a rounded dark
## ground of their own, and the buttons between them were still the engine's: flat
## black squares with a three-pixel corner, on which a press showed as a slightly
## darker black. A child's thumb covers most of a button, so what is left round it
## has to answer: held, the slab lights up.
##
## Put into the default theme rather than onto each button, because the HUD is a
## CanvasLayer and a theme does not come down through one. A button with a look of
## its own (a face, a dish, a map tool) overrides it as before.

const FACE := Color(0.13, 0.16, 0.21, 0.72)
const HELD := Color(0.34, 0.42, 0.52, 0.92)
const OFF := Color(0.13, 0.16, 0.21, 0.42)
const EDGE := Color(1.0, 1.0, 1.0, 0.16)
const EDGE_HELD := Color(1.0, 1.0, 1.0, 0.55)
const CORNER := 18

## The two answers to a question, and the one button that spends: green goes on,
## red stops. Dark enough that white on them reads.
const YES := Color(0.20, 0.52, 0.28, 0.95)
const NO := Color(0.62, 0.22, 0.20, 0.95)

static var _dressed := false

## Dress the default theme. Safe to call for every HUD that is built; only the
## first does anything.
static func dress() -> void:
	if _dressed:
		return
	_dressed = true
	var theme := ThemeDB.get_default_theme()
	var face := slab(FACE, EDGE)
	var held := slab(HELD, EDGE_HELD)
	for state: String in ["normal", "hover"]:
		theme.set_stylebox(state, "Button", face)
	# Focus is drawn over the state's own slab, so a filled one doubled the
	# ground of a focused button. Nothing marks focus: a child taps, and the
	# HUD's own buttons never take it.
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for state: String in ["pressed", "hover_pressed"]:
		theme.set_stylebox(state, "Button", held)
	theme.set_stylebox("disabled", "Button", slab(OFF, Color(1.0, 1.0, 1.0, 0.07)))
	theme.set_stylebox("normal", "LineEdit", slab(Color(0.08, 0.10, 0.13, 0.85), EDGE))

static func slab(ground: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = ground
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(CORNER)
	# The engine's own margin up and down, so nothing measured against it moves,
	# and a little more at the sides: words ran into the end of the slab.
	box.set_content_margin_all(4.0)
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	return box

## Give one button a colour of its own that still answers a press.
static func colour(button: Button, ground: Color) -> void:
	var face := slab(ground, EDGE)
	button.add_theme_stylebox_override("normal", face)
	button.add_theme_stylebox_override("hover", face)
	var held := slab(ground.lightened(0.22), EDGE_HELD)
	button.add_theme_stylebox_override("pressed", held)
	# Or a press under a mouse showed the theme's grey slab, not this colour lit.
	button.add_theme_stylebox_override("hover_pressed", held)
