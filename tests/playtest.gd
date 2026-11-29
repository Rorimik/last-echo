## Headless bot that plays each level with a scripted plan, using the real
## game loop and physics. Proves every level is solvable and at par.
##   godot --headless --path . -s res://tests/playtest.gd
## Plan events per attempt:
##   ["jump", x, hold_ticks]  jump when player centre x >= x
##   ["jump_on_echo", n, hold] jump when centre x >= right edge of echo n (n-th oldest)
##   ["jump_blocked", hold]   jump once the player is stuck against something
##   ["echo_blocked"]         press ECHO once the player is stuck against something
##   ["echo_x", x]            press ECHO when centre x >= x and standing on something
##   ["echo_air_x", x]        press ECHO when centre x >= x while in the air
##   ["jump_above", y, hold]  jump once standing with centre y <= y (riding a living echo up)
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
	# 6 Bridge and Wall
	[
		[],
		[["jump", 220, 4], ["jump_on_echo", 0, 30], ["echo_blocked"]],
		[["jump", 220, 4], ["jump_on_echo", 0, 30], ["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 7 Plate Beyond
	[
		[],
		[["jump", 140, 4], ["jump_on_echo", 0, 30], ["echo_x", 540]],
		[["jump", 140, 4], ["jump_on_echo", 0, 30], ["jump_blocked", 30]],
	],
	# 8 Two Plates
	[
		[["echo_x", 340]],
		[["jump_blocked", 30], ["echo_x", 580]],
		[["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 9 Stairway
	[
		[["echo_blocked"]],
		[["jump_blocked", 30], ["jump_blocked", 30], ["echo_blocked"]],
		[["jump_blocked", 30], ["jump_blocked", 30], ["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump_blocked", 30], ["jump_blocked", 30], ["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 10 Everything at Once
	[
		[],
		[["jump", 100, 4], ["jump_on_echo", 0, 30], ["echo_x", 460]],
		[["jump", 100, 4], ["jump_on_echo", 0, 30], ["jump_blocked", 30], ["echo_blocked"]],
		[["jump", 100, 4], ["jump_on_echo", 0, 30], ["jump_blocked", 30], ["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 11 Ledge
	[
		[["jump", 420, 30], ["echo_blocked"]],
		[["jump", 420, 30], ["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 12 High Switch
	[
		[["echo_blocked"]],
		[["jump_blocked", 30], ["jump_blocked", 30], ["echo_x", 455]],
		[["jump_blocked", 30], ["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 13 Two Jobs: jump early so you die against the wall, not at the edge
	[
		[["jump", 460, 30]],
		[["jump", 460, 30], ["jump_blocked", 30]],
	],
	# 14 Up and Over
	[
		[["jump", 220, 30], ["echo_x", 380]],
		[["echo_blocked"]],
		[["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 15 The Last Echo
	[
		[["jump", 175, 30]],
		[["jump", 175, 30], ["jump_blocked", 30], ["echo_x", 500]],
		[["jump", 175, 30], ["jump_blocked", 30], ["jump_blocked", 30], ["echo_x", 620]],
		[["jump", 175, 30], ["jump_blocked", 30], ["jump_blocked", 30], ["jump_blocked", 30], ["echo_blocked"]],
		[["jump", 175, 30], ["jump_blocked", 30], ["jump_blocked", 30], ["jump_blocked", 30], ["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# ---- World 2 ----
	# 2-1 Drop It
	[
		[["jump", 336, 30], ["echo_air_x", 420]],
		[["jump", 310, 8], ["jump_on_echo", 0, 30]],
	],
	# 2-2 Two at a Time
	[
		[],
		[["jump", 300, 4], ["jump_on_echo", 0, 30]],
		[["jump", 300, 4], ["jump_on_echo", 0, 30], ["jump_on_echo", 1, 30]],
	],
	# 2-3 Double Duty
	[
		[["echo_blocked"]],
		[["jump_blocked", 4], ["jump_blocked", 30]],
	],
	# 2-4 Recycle: echo A blocks the tunnel until echo B makes it fade
	[
		[["echo_x", 340]],
		[["jump_blocked", 4], ["jump_blocked", 30], ["echo_x", 500]],
		[],
	],
	# 2-5 Juggle: jump early so the first echo lands mid-field
	[
		[["jump", 364, 30]],
		[["jump", 364, 30], ["jump_on_echo", 0, 30]],
		[["jump", 364, 30], ["jump_on_echo", 0, 30], ["jump_blocked", 30]],
	],
	# 2-6 Tight Budget
	[
		[],
		[["jump", 179, 4], ["jump_on_echo", 0, 30], ["echo_x", 578]],
		[["jump", 179, 4], ["jump_on_echo", 0, 30], ["jump_blocked", 30]],
	],
	# 2-7 Double Stack
	[
		[["echo_blocked"]],
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 2-8 Drop and Climb
	[
		[["jump", 296, 30], ["echo_air_x", 380]],
		[["jump", 278, 4], ["jump_on_echo", 0, 30], ["echo_blocked"]],
		[["jump", 278, 4], ["jump_on_echo", 0, 30], ["jump_blocked", 4], ["jump_blocked", 30]],
	],
	# 2-9 Spike Stack
	[
		[["jump", 490, 30]],
		[["jump", 490, 30], ["echo_blocked"]],
		[["jump", 490, 30], ["jump_blocked", 30]],
	],
	# 2-10 Recycle Bin
	[
		[["jump", 176, 30], ["echo_air_x", 300]],
		[["jump", 176, 30], ["jump_blocked", 30], ["echo_x", 578]],
		[["jump", 176, 30]],
	],
	# 2-11 Skyscraper
	[
		[["echo_blocked"]],
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 2-12 Long Way Up
	[
		[["jump", 292, 30]],
		[["jump", 292, 30], ["jump_blocked", 30], ["echo_x", 660]],
		[["jump", 292, 30], ["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 2-13 Order Matters: step first, plate second, bridge last (the step fades)
	[
		[["echo_x", 182]],
		[["jump_blocked", 4], ["jump_blocked", 30], ["echo_x", 300]],
		[["jump_blocked", 4], ["jump_blocked", 30], ["jump_blocked", 30]],
		[["jump", 379, 4], ["jump_on_echo", 1, 30]],
	],
	# 2-14 Plates Apart
	[
		[["echo_x", 260]],
		[["jump_blocked", 30], ["echo_blocked"]],
		[["jump_blocked", 30], ["jump_blocked", 4], ["jump_blocked", 30]],
	],
	# 2-15 Fade Out
	[
		[["echo_x", 182]],
		[["jump_blocked", 4], ["jump_blocked", 30], ["echo_x", 300]],
		[["jump_blocked", 4], ["jump_blocked", 30], ["jump_blocked", 30], ["jump", 490, 30]],
		[["jump", 490, 30], ["jump_blocked", 30]],
	],
	# ---- World 3 ----
	# 3-1 Boing: the spring does the work
	[[]],
	# 3-2 Low Ceiling: die in the ceiling spikes, the echo falls onto the springs;
	# then land on it from a long jump (you can't stop on a free-standing echo)
	[
		[],
		[["jump", 275, 30], ["jump_on_echo", 0, 30]],
	],
	# 3-3 Springboard
	[
		[],
		[["jump_on_echo", 0, 30]],
	],
	# 3-4 Cover Up
	[
		[],
		[["jump", 195, 30], ["jump_on_echo", 0, 30]],
	],
	# 3-5 High Plate
	[
		[["echo_x", 460]],
		[["jump_blocked", 30]],
	],
	# 3-6 Spring Step
	[
		[["echo_blocked"]],
		[["jump_blocked", 4], ["jump_blocked", 30]],
	],
	# 3-7 Long Jump
	[
		[],
		[["jump_on_echo", 0, 30]],
		[["jump_on_echo", 0, 30], ["jump_on_echo", 1, 30]],
	],
	# 3-8 Second Wall
	[
		[["echo_blocked"]],
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 3-9 One Landing
	[
		[],
		[["jump_on_echo", 0, 30]],
	],
	# 3-10 Pave the Way: a short hop off the first echo drops the second at the far end;
	# then jump from the very end of the first echo to land on the second
	[
		[],
		[["jump", 235, 30], ["jump_on_echo", 0, 4]],
		[["jump", 235, 30], ["jump", 401, 30]],
	],
	# 3-11 Tower
	[
		[["echo_blocked"]],
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 3-12 Bounce Plate
	[
		[["echo_x", 460]],
		[["jump_blocked", 30], ["echo_blocked"]],
		[["jump_blocked", 30], ["jump_blocked", 4], ["jump_blocked", 30]],
	],
	# 3-13 Double Cover: land on each covering echo from a long jump, leave from its far end
	[
		[],
		[["jump", 236, 30], ["jump", 401, 30]],
		[["jump", 236, 30], ["jump", 401, 30], ["jump", 596, 30], ["jump", 761, 30]],
	],
	# 3-14 Stacked Switch
	[
		[["echo_blocked"]],
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump_blocked", 30], ["jump_blocked", 30]],
	],
	# 3-15 Rebound
	[
		[],
		[["jump", 155, 30], ["jump", 321, 30], ["echo_x", 660]],
		[["jump", 155, 30], ["jump", 321, 30], ["jump_blocked", 30]],
	],
	# ---- World 4 ----
	# 4-1 Piggyback: jump at the wall and fail; next time ride that jump
	[
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump", 101, 30], ["jump_above", 500, 30]],
	],
	# 4-2 Sky High: jump off near the top of the echo's jump
	[
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump", 101, 30], ["jump_above", 480, 30]],
	],
	# 4-3 Spring Ride
	[
		[["echo_blocked"]],
		[["jump", 101, 30], ["jump_above", 400, 30]],
	],
	# 4-4 Elevator Plate
	[
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump", 101, 30], ["jump_above", 480, 30], ["echo_x", 540]],
		[["jump", 101, 30], ["jump_above", 480, 30]],
	],
	# 4-5 Relay
	[
		[["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump", 101, 30], ["jump_above", 500, 30], ["jump_blocked", 30], ["echo_blocked_after_jump"]],
		[["jump", 101, 30], ["jump_above", 500, 30], ["jump", 700, 30], ["jump_above", 500, 30]],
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
	SaveData.enabled = false
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	game.ready.connect(func() -> void: game.load_level(0))
	physics_frame.connect(_tick)


func _tick() -> void:
	ticks += 1
	if ticks > 60 * 60:  # one simulated minute per level
		print("TIMEOUT at level %d, player %s, door_open=%s" % [level_i + 1, game.player.position, game.level.door_open]); quit(1); return
	if game.player == null:
		return
	if game.state == game.State.WON:
		var par: int = LevelData.LEVELS[level_i]["par"]
		var ok: bool = game.echoes_used <= par
		print("Level %d %-20s WON  echoes=%d par=%d %s" % [level_i + 1, LevelData.LEVELS[level_i]["name"], game.echoes_used, par, "OK" if ok else "OVER PAR"])
		if not ok: failures += 1
		level_i += 1
		ticks = 0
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
	if hold > 0:
		game._on_jump_input(false)  # release a jump still held when the attempt ended
	attempt = a; ev = 0; hold = 0; stuck = 0
	last_echoes = 0 if a == 0 else last_echoes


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
			fire = p.position.x >= e[1] and p.is_on_floor()
		"jump_above":
			fire = p.position.y <= e[1] and p.is_on_floor()
		"echo_air_x":
			fire = p.position.x >= e[1] and not p.is_on_floor()
	if not fire:
		return
	ev += 1
	if e[0].begins_with("jump"):
		game._on_jump_input(true)
		hold = e[-1]
		stuck = 0
	else:
		game._on_echo_button()
