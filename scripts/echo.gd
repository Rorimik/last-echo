## An echo of a failed attempt. It rests, solid, where that attempt ended,
## after falling onto whatever is below it, and a faint trail replays the
## recorded path each new attempt.
##
## The trail is pure playback of recorded positions (not re-simulation), so it
## is exactly reproducible on every device. The fall is resolved instantly for
## physics (see Game._settle_echoes); only the drawing animates it.
extends Node2D
class_name Echo

const FALL_GRAVITY := 2000.0

var final_pos := Vector2.ZERO
var path := PackedVector2Array()
var solid := false
## True when the level's echo limit is reached: this echo fades next.
var doomed := false:
	set(value):
		doomed = value
		queue_redraw()

var _tick := 0
var _body: StaticBody2D
var _shape: CollisionShape2D
var _draw_pos := Vector2.ZERO
var _fall_speed := 0.0
var _time := 0.0


func setup(at: Vector2, recorded: PackedVector2Array) -> void:
	final_pos = at
	_draw_pos = at
	path = recorded
	_body = StaticBody2D.new()
	_body.position = at
	_shape = CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(Player.SIZE, Player.SIZE)
	_shape.shape = rs
	_shape.disabled = true
	_body.add_child(_shape)
	add_child(_body)


static func rect_at(pos: Vector2) -> Rect2:
	return Rect2(pos - Vector2(Player.SIZE, Player.SIZE) * 0.5, Vector2(Player.SIZE, Player.SIZE))


func rect() -> Rect2:
	return rect_at(final_pos)


## Moves the resting position (after a fall). The drawing catches up.
func move_to(pos: Vector2) -> void:
	final_pos = pos
	_body.position = pos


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


func _process(delta: float) -> void:
	_time += delta
	if _draw_pos.y < final_pos.y:
		_fall_speed += FALL_GRAVITY * delta
		_draw_pos.y = minf(_draw_pos.y + _fall_speed * delta, final_pos.y)
	else:
		_draw_pos = final_pos
		_fall_speed = 0.0
	if doomed or _draw_pos != final_pos:
		queue_redraw()


func _draw() -> void:
	var r := rect_at(_draw_pos)
	if _tick < path.size():
		var p := path[_tick]
		var s := Player.SIZE * 0.7
		draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), Palette.ECHO_TRAIL)
	var alpha := 1.0
	if doomed:
		alpha = 0.45 + 0.3 * sin(_time * 6.0)  # flickers: fades on the next echo
	if solid:
		draw_rect(r, Color(Palette.ECHO, Palette.ECHO.a * alpha))
		draw_rect(r, Color(Palette.PLAYER, alpha), false, 2.0)
	else:
		draw_rect(r, Color(Palette.ECHO, 0.15 * alpha))
		draw_rect(r, Color(Palette.PLAYER, 0.4 * alpha), false, 1.0)
