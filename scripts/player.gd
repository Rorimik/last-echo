## The runner. It does not read input itself and has no _physics_process:
## the Game calls step() once per physics tick, so the player, the echoes and
## the triggers always advance in a known order.
extends CharacterBody2D
class_name Player

const SIZE := 36.0
const RUN_SPEED := 210.0
const GRAVITY := 2000.0
const MAX_FALL := 1200.0
const JUMP_VELOCITY := 660.0   # full jump ~109 px (2.7 tiles)
const JUMP_CUT := 420.0        # releasing early caps upward speed
const COYOTE_TIME := 0.08
const JUMP_BUFFER := 0.12

var _coyote := 0.0
var _buffer := 0.0


func _ready() -> void:
	var shape := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = Vector2(SIZE, SIZE)
	shape.shape = rs
	add_child(shape)
	floor_snap_length = 4.0


func reset(at: Vector2) -> void:
	position = at
	velocity = Vector2.ZERO
	_coyote = 0.0
	_buffer = 0.0


func rect() -> Rect2:
	return Rect2(position - Vector2(SIZE, SIZE) * 0.5, Vector2(SIZE, SIZE))


func step(delta: float, jump_pressed: bool, jump_held: bool) -> void:
	velocity.x = RUN_SPEED
	velocity.y = minf(velocity.y + GRAVITY * delta, MAX_FALL)

	_coyote = COYOTE_TIME if is_on_floor() else _coyote - delta
	_buffer = JUMP_BUFFER if jump_pressed else _buffer - delta

	if _buffer > 0.0 and _coyote > 0.0:
		velocity.y = -JUMP_VELOCITY
		_buffer = 0.0
		_coyote = 0.0

	if not jump_held and velocity.y < -JUMP_CUT:
		velocity.y = -JUMP_CUT

	move_and_slide()


func _draw() -> void:
	var half := SIZE * 0.5
	draw_rect(Rect2(-half, -half, SIZE, SIZE), Palette.PLAYER)
	# Eye, so the run direction reads at a glance.
	draw_rect(Rect2(half - 12, -half + 8, 6, 8), Palette.BG)
