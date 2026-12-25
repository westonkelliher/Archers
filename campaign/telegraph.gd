extends Node2D
# Ground markings that warn of (or show) an effect, then free themselves.
#   circle - danger zone filling up over `duration`; `on_done` fires at the end
#   line   - charge lane from the origin along +x (rotate the node)
#   blast  - explosion flash
#   spawn  - where an enemy is about to appear

var mode := "circle"
var radius := 90.0
var length := 800.0
var width := 70.0
var duration := 1.0
var color := Color(1.0, 0.16, 0.1)
var on_done := Callable()
var t := 0.0

func _ready():
	z_index = 3 if mode == "blast" else -2

func _process(delta):
	t += delta
	queue_redraw()
	if t >= duration:
		set_process(false)
		if on_done.is_valid():
			on_done.call()
		queue_free()

func _draw():
	var k := clampf(t / duration, 0.0, 1.0)
	match mode:
		"circle":
			draw_circle(Vector2.ZERO, radius, Color(color, 0.14))
			draw_circle(Vector2.ZERO, radius * k, Color(color, 0.26))
			draw_arc(Vector2.ZERO, radius, 0, TAU, 48, Color(color, 0.85), 3.0, true)
		"line":
			draw_rect(Rect2(0, -width / 2, length, width), Color(color, 0.13))
			draw_rect(Rect2(0, -width / 2, length * k, width), Color(color, 0.24))
			draw_rect(Rect2(0, -width / 2, length, width), Color(color, 0.8), false, 3.0)
		"blast":
			var r := radius * (0.35 + 0.65 * k)
			draw_circle(Vector2.ZERO, r, Color(1.0, 0.62, 0.15, 0.55 * (1.0 - k)))
			draw_circle(Vector2.ZERO, r * 0.6, Color(1.0, 0.92, 0.6, 0.6 * (1.0 - k)))
			draw_arc(Vector2.ZERO, r, 0, TAU, 48, Color(1, 1, 1, 0.8 * (1.0 - k)), 4.0, true)
		"spawn":
			var r2 := 14.0 + 26.0 * (1.0 - k)
			draw_circle(Vector2.ZERO, r2, Color(color, 0.25))
			draw_arc(Vector2.ZERO, r2, t * 9.0, t * 9.0 + 4.5, 24, Color(color, 0.9), 4.0, true)
