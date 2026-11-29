## An echo of a failed attempt.
##
## Still echo (Worlds 1-3): rests, solid, where its attempt ended, after
## falling onto whatever is below it. A faint trail replays the recorded path.
##
## Living echo (World 4): every attempt it replays its recorded path as a solid
## body you can stand on, then drops to the same resting place. It replays
## positions, not physics, so it moves exactly the same way on every device.
##
## Falls to the resting place are resolved instantly for physics (see
## Game._settle_echoes); only the drawing animates them.
extends Node2D
class_name Echo

const FALL_GRAVITY := 2000.0

## Resting position, after the fall.
var final_pos := Vector2.ZERO
## Where the echo is this tick (follows the path while a living echo replays).
var pos := Vector2.ZERO
var path := PackedVector2Array()
var living := false
var solid := false
## True when the level's echo limit is reached: this echo fades next.
var doomed := false:
	set(value):
		doomed = value
		queue_redraw()
var body: StaticBody2D

var _tick := 0
var _shape: CollisionShape2D
var _draw_pos := Vector2.ZERO
var _fall_speed := 0.0
var _time := 0.0


func setup(at: Vector2, recorded: PackedVector2Array, is_living: bool) -> void:
	final_pos = at
	pos = at
	_draw_pos = at
	path = recorded
	living = is_living
	body = StaticBody2D.new()
	body.position = at
	_shape = CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(Player.SIZE, Player.SIZE)
	_shape.shape = rs
	_shape.disabled = true
	body.add_child(_shape)
	add_child(body)


static func rect_at(p: Vector2) -> Rect2:
	return Rect2(p - Vector2(Player.SIZE, Player.SIZE) * 0.5, Vector2(Player.SIZE, Player.SIZE))


## The resting rect (used for settling and stacking).
func rect() -> Rect2:
	return rect_at(final_pos)


## Where the echo is right now: what plates, springs and the player feel.
func current_rect() -> Rect2:
	return rect_at(pos)


func replaying() -> bool:
	return living and _tick < path.size()


## Moves the resting position (after a fall). The drawing catches up.
func move_to(p: Vector2) -> void:
	final_pos = p
	if not replaying():
		_set_pos(p)


## Called at the start of every attempt.
func restart(spawn: Vector2) -> void:
	_tick = 0
	_set_solid(false)
	if living:
		_set_pos(spawn)
		_draw_pos = spawn


## Called once per physics tick, before the player moves. Returns how far the
## echo moved, so a player standing on it can be carried.
func advance() -> Vector2:
	_tick += 1
	if not living:
		return Vector2.ZERO
	var target := final_pos
	if _tick <= path.size():
		target = path[_tick - 1]  # where the player was after this tick back then
	var moved := target - pos
	_set_pos(target)
	if _tick <= path.size():
		_draw_pos = pos  # follow exactly while replaying; animate only the final drop
	return moved


## Called once per physics tick, after the player moved.
func update_solid(player_rect: Rect2) -> void:
	# Become solid only once the player is not inside us, so an echo that
	# starts at the spawn point never traps or launches the player.
	if not solid and not current_rect().grow(-1).intersects(player_rect):
		_set_solid(true)
	queue_redraw()


func _set_pos(p: Vector2) -> void:
	pos = p
	body.position = p


func _set_solid(value: bool) -> void:
	solid = value
	_shape.set_deferred("disabled", not value)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if _draw_pos.y < pos.y:
		_fall_speed += FALL_GRAVITY * delta
		_draw_pos.y = minf(_draw_pos.y + _fall_speed * delta, pos.y)
	else:
		_draw_pos = pos
		_fall_speed = 0.0
	if doomed or _draw_pos != pos:
		queue_redraw()


func _draw() -> void:
	var r := rect_at(_draw_pos)
	if not living and _tick < path.size():
		var p := path[_tick]
		var s := Player.SIZE * 0.7
		draw_rect(Rect2(p - Vector2(s, s) * 0.5, Vector2(s, s)), Palette.ECHO_TRAIL)
	if replaying():
		# Mark where this living echo will come to rest.
		draw_rect(rect(), Color(Palette.PLAYER, 0.25), false, 1.0)
	var alpha := 1.0
	if doomed:
		alpha = 0.45 + 0.3 * sin(_time * 6.0)  # flickers: fades on the next echo
	var fill := Palette.ECHO_LIVING if living else Palette.ECHO
	if solid:
		draw_rect(r, Color(fill, fill.a * alpha))
		draw_rect(r, Color(Palette.PLAYER, alpha), false, 2.0)
	else:
		draw_rect(r, Color(fill, 0.15 * alpha))
		draw_rect(r, Color(Palette.PLAYER, 0.4 * alpha), false, 1.0)
	if living:
		# An eye, like the player's: this one remembers how to move.
		draw_rect(Rect2(r.position + Vector2(Player.SIZE - 12, 8), Vector2(6, 8)), Color(Palette.BG, 0.8 * alpha))
