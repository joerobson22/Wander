class_name Confetti
extends Control
## A burst of paper bits that fly up and flutter down, then it's gone:
## for completing a project, and for an activity on the timetable reaching
## its target. Nothing plays with Reduce motion on.

## Over before the row's gap has closed, so a list rebuilt then cuts
## none of it short.
const LIFE := 1.0
var _bits: Array = []
var _age := 0.0


func start(width: float, count: int = 44) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var colours: Array = UI.SERIES + Podium.MEDALS
	for i in count:
		var angle := randf_range(-PI * 0.9, -PI * 0.1)
		var speed := randf_range(260.0, 560.0)
		_bits.append({
			"at": Vector2(randf_range(-width * 0.3, width * 0.3), 0.0),
			"v": Vector2(cos(angle), sin(angle)) * speed,
			"spin": randf_range(-9.0, 9.0),
			"turn": randf() * TAU,
			"size": Vector2(randf_range(5.0, 9.0), randf_range(3.0, 5.0)),
			"colour": colours[i % colours.size()],
		})


func _process(dt: float) -> void:
	_age += dt
	if _age > LIFE:
		queue_free()
		return
	for b in _bits:
		b["v"] = b["v"] * (1.0 - 1.6 * dt) + Vector2(0, 900.0) * dt
		b["at"] += b["v"] * dt
		b["turn"] += b["spin"] * dt
	queue_redraw()


func _draw() -> void:
	var fade := clampf((LIFE - _age) / 0.35, 0.0, 1.0)
	for b in _bits:
		draw_set_transform(b["at"], b["turn"], Vector2(1.0, absf(cos(b["turn"] * 1.7)) + 0.2))
		var s: Vector2 = b["size"]
		draw_rect(Rect2(-s * 0.5, s), Color(b["colour"], fade))
	draw_set_transform(Vector2.ZERO)


## Throws a burst from `at` (global), `width` wide, over `host`'s
## drawing (it ignores `host`'s clipping), falling the way `host` faces.
## Does nothing with Reduce motion.
static func burst(host: CanvasItem, at: Vector2, width: float, count: int = 44) -> void:
	if Motion.reduced() or not is_instance_valid(host):
		return
	var c := Confetti.new()
	c.top_level = true
	c.z_index = 3
	host.add_child(c)
	c.global_position = at
	# Falls the way `host` faces (a timetable turned on its side too).
	c.rotation = host.get_global_transform().get_rotation()
	c.start(width, count)
