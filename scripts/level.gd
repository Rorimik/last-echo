## Builds one level from an ASCII map: solid geometry plus trigger rects.
## Triggers (spikes, plates, goal) are plain Rect2 checks, not Area2D, so that
## the game loop controls exactly when they are evaluated.
extends Node2D
class_name Level

const TILE := 40

var spawn := Vector2.ZERO
var goal_rect := Rect2()
var spike_rects: Array[Rect2] = []
var plate_rects: Array[Rect2] = []
var door_rects: Array[Rect2] = []
var wall_rects: Array[Rect2] = []

var door_open := false:
	set(value):
		if value == door_open:
			return
		door_open = value
		for shape in _door_shapes:
			shape.set_deferred("disabled", value)
		queue_redraw()

var _door_shapes: Array[CollisionShape2D] = []
var _time := 0.0


func build(map: Array) -> void:
	var solid := StaticBody2D.new()
	solid.name = "Solid"
	add_child(solid)
	var doors := StaticBody2D.new()
	doors.name = "Doors"
	add_child(doors)

	for r in map.size():
		var row: String = map[r]
		var c := 0
		while c < row.length():
			var ch := row[c]
			var cell := Rect2(c * TILE, r * TILE, TILE, TILE)
			match ch:
				"#":
					# Merge horizontal runs of wall into one collider to avoid seams.
					var start := c
					while c + 1 < row.length() and row[c + 1] == "#":
						c += 1
					var run := Rect2(start * TILE, r * TILE, (c - start + 1) * TILE, TILE)
					wall_rects.append(run)
					_add_rect(solid, run)
				"D":
					door_rects.append(cell)
					_door_shapes.append(_add_rect(doors, cell))
				"^":
					spike_rects.append(Rect2(cell.position.x + 4, cell.position.y + 24, TILE - 8, TILE - 24))
				"_":
					plate_rects.append(Rect2(cell.position.x + 2, cell.position.y + TILE - 8, TILE - 4, 8))
				"S":
					spawn = Vector2(cell.position.x + TILE * 0.5, cell.end.y - Player.SIZE * 0.5)
				"G":
					goal_rect = cell
			c += 1
	queue_redraw()


func _add_rect(body: StaticBody2D, rect: Rect2) -> CollisionShape2D:
	var shape := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = rect.size
	shape.shape = rs
	shape.position = rect.get_center()
	body.add_child(shape)
	return shape


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	for rect in wall_rects:
		draw_rect(rect, Palette.WALL)
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3)), Palette.WALL_EDGE)

	for rect in spike_rects:
		var n := 3
		var w := rect.size.x / n
		for i in n:
			var x := rect.position.x + i * w
			draw_colored_polygon(PackedVector2Array([
				Vector2(x, rect.end.y),
				Vector2(x + w * 0.5, rect.position.y),
				Vector2(x + w, rect.end.y),
			]), Palette.SPIKE)

	for rect in plate_rects:
		draw_rect(rect, Palette.PLATE)

	for rect in door_rects:
		if door_open:
			draw_rect(rect, Color(Palette.DOOR, 0.25), false, 2.0)
		else:
			draw_rect(rect.grow(-2), Palette.DOOR)

	if goal_rect.has_area():
		var pulse := 0.75 + 0.25 * sin(_time * 4.0)
		draw_rect(goal_rect.grow(-6), Color(Palette.GOAL, pulse))
		draw_rect(goal_rect.grow(-2), Color(Palette.GOAL, 0.4), false, 2.0)
