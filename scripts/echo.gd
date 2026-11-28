## An echo of a failed attempt. It sits, solid, where that attempt ended, and
## a faint trail replays the recorded path each new attempt.
##
## The trail is pure playback of recorded positions (not re-simulation), so it
## is exactly reproducible on every device.
extends Node2D
class_name Echo

var final_pos := Vector2.ZERO
var path := PackedVector2Array()
var solid := false

var _tick := 0
var _shape: CollisionShape2D


func setup(at: Vector2, recorded: PackedVector2Array) -> void:
	final_pos = at
	path = recorded
	var body := StaticBody2D.new()
	body.position = at
	_shape = CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(Player.SIZE, Player.SIZE)
	_shape.shape = rs
	_shape.disabled = true
	body.add_child(_shape)
	add_child(body)


func rect() -> Rect2:
	return Rect2(final_pos - Vector2(Player.SIZE, Player.SIZE) * 0.5, Vector2(Player.SIZE, Player.SIZE))


## Called at the start of every attempt.
func restart() -> void:
	_tick = 0
	_set_solid(false)


## Called once per physics tick, after the player moved.
func step(player_rect: Rect2) -> void:
	_tick += 1
	# Become solid only once the player is not inside us, so an echo left at
	# the spawn point never traps or launches the player.
	if not solid and not rect().grow(-1).intersects(player_rect):
		_set_solid(true)
	queue_redraw()


func _set_solid(value: bool) -> void:
	solid = value
	_shape.set_deferred("disabled", not value)
	queue_redraw()


func _draw() -> void:
	var r := rect()
	if _tick < path.size():
		var p := path[_tick]
		var s := Player.SIZE * 0.7
		draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), Palette.ECHO_TRAIL)
	if solid:
		draw_rect(r, Palette.ECHO)
		draw_rect(r, Palette.PLAYER, false, 2.0)
	else:
		draw_rect(r, Color(Palette.ECHO, 0.15))
		draw_rect(r, Color(Palette.PLAYER, 0.4), false, 1.0)
