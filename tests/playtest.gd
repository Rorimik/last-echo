## Headless bot that plays each level with a scripted plan, using the real
## game loop and physics. Proves every level is solvable and at par.
##   godot --headless --path . -s res://tests/playtest.gd
## Plan events per attempt:
##   ["jump", x, hold_ticks]  jump when player centre x >= x
##   ["jump_on_echo", n, hold] jump when centre x >= right edge of echo n (n-th oldest)
##   ["echo_blocked"]         press ECHO once the player is stuck against something
##   ["echo_x", x]            press ECHO when centre x >= x
extends SceneTree

const PLANS := [
	[[["jump", 505, 30]]],
	[
		[],
		[["jump", 300, 4], ["jump_on_echo", 0, 30]],
		[["jump", 300, 4], ["jump_on_echo", 0, 30], ["jump_on_echo", 1, 30]],
	],
	[
		[["echo_blocked"]],
		[["jump", 500, 30], ["jump_blocked", 30]],
	],
	[
		[["echo_x", 420]],
		[["jump_blocked", 30]],
	],
	[
		[["echo_blocked"]],
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump", 480, 30], ["jump_blocked", 30]],
	],
]

var game
var level_i := 0
var attempt := 0
var ev := 0
var hold := 0
var stuck := 0
var ticks := 0
var failures := 0
var last_state := 0
var last_echoes := 0


func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	physics_frame.connect(_tick)


func _tick() -> void:
	ticks += 1
	if ticks > 60 * 60 * 3:
		print("TIMEOUT at level %d, player %s, door_open=%s" % [level_i + 1, game.player.position, game.level.door_open]); quit(1); return
	if game.player == null:
		return
	if game.state == game.State.WON:
		var par: int = LevelData.LEVELS[level_i]["par"]
		var ok: bool = game.echoes_used <= par
		print("Level %d %-18s WON  echoes=%d par=%d %s" % [level_i + 1, LevelData.LEVELS[level_i]["name"], game.echoes_used, par, "OK" if ok else "OVER PAR"])
		if not ok: failures += 1
		level_i += 1
		if level_i >= PLANS.size():
			print("FAILURES: %d" % failures)
			quit(failures)
			return
		game._on_jump_input(true); game._on_jump_input(false)
		_new_attempt(0)
		return
	if game.echoes_used != last_echoes:
		last_echoes = game.echoes_used
		print("  L%d attempt %d ended at %s" % [level_i + 1, attempt, game.echoes[-1].final_pos])
		_new_attempt(attempt + 1)
		if attempt >= PLANS[level_i].size():
			print("Level %d FAILED: ran out of plan" % [level_i + 1]); quit(1)
		return
	if game.state != game.State.PLAYING:
		return
	_drive()
	_maybe_screenshot()


## With SHOT=<path>, saves one frame mid-climb on the last level (needs a display).
func _maybe_screenshot() -> void:
	var path := OS.get_environment("SHOT")
	if path != "" and level_i == 4 and attempt == 2 and game.player.position.x >= 600:
		await process_frame
		await process_frame
		root.get_texture().get_image().save_png(path)
		print("Saved screenshot to ", path)
		quit(0)


func _new_attempt(a: int) -> void:
	attempt = a; ev = 0; hold = 0; stuck = 0
	last_echoes = 0 if a == 0 else last_echoes
	if hold > 0: game._on_jump_input(false)


func _drive() -> void:
	var p: Player = game.player
	if hold > 0:
		hold -= 1
		if hold == 0:
			game._on_jump_input(false)
	var moving: bool = p.get_real_velocity().x > 1.0
	stuck = 0 if moving else stuck + 1
	var plan: Array = PLANS[level_i][attempt]
	if ev >= plan.size():
		return
	var e: Array = plan[ev]
	var fire := false
	match e[0]:
		"jump":
			fire = p.position.x >= e[1]
		"jump_on_echo":
			var echo: Echo = game.echoes[e[1]]
			fire = p.position.x >= echo.final_pos.x + 14 and p.is_on_floor()
		"jump_blocked":
			fire = stuck > 3 and p.is_on_floor()
		"echo_blocked", "echo_blocked_after_jump":
			fire = stuck > 3 and p.is_on_floor()
		"echo_x":
			fire = p.position.x >= e[1]
	if not fire:
		return
	ev += 1
	if e[0].begins_with("jump"):
		game._on_jump_input(true)
		hold = e[-1]
		stuck = 0
	else:
		game._on_echo_button()
