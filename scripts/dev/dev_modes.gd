class_name DevModes
extends RefCounted
## Trial and screenshot modes launched from the command line (godot -- --x): screenshots
## (--shot, --shot-sizes, --shot-panels, --shot-catalog), computer-only games
## (--autotest), tutorial (--tutotest), update (--updatetest), headless network
## (--nettest-*). Nothing here serves the player: these modes drive the main screen
## (`main`) from outside, as a player would, and print what they see.
## This script dispatches (helpers frames, wait_s: main.dev.frames); the modes live in dev_shots.gd, dev_ui_tests.gd,
## dev_game_tests.gd and dev_net_tests.gd.

## Command-line flag -> "module.function" that runs it, in launch order (run). Each of these,
## like --autotest, --nettest-* and --trailer, keeps away from the player's files (is_dev_run).
const MODES := {
	"--shot": "shots.shot", "--shot-mine": "shots.shot_mine", "--shot-sizes": "shots.shot_sizes", "--shot-panels": "shots.shot_panels",
	"--shot-catalog": "shots.shot_catalog", "--shot-rules": "shots.shot_rules", "--shot-look": "shots.shot_look",
	"--shot-march": "shots.shot_march", "--shot-tuto": "shots.shot_tuto", "--tutotest": "game_tests.tutotest", "--lifetest": "game_tests.lifetest",
	"--routetest": "ui_tests.routetest", "--followtest": "ui_tests.followtest", "--edgetest": "ui_tests.edgetest", "--toasttest": "ui_tests.toasttest",
	"--clicktest": "ui_tests.clicktest", "--updatetest": "game_tests.updatetest",
}

## The main screen being driven.
var main: Main

var shots: DevShots
var ui_tests: DevUiTests
var game_tests: DevGameTests
var net_tests: DevNetTests


func _init(m: Main) -> void:
	main = m
	shots = DevShots.new(m)
	ui_tests = DevUiTests.new(m)
	game_tests = DevGameTests.new(m)
	net_tests = DevNetTests.new(m)


## A test, capture or video run: settings, layout and saves of the player are left alone.
static func is_dev_run(args: PackedStringArray) -> bool:
	if "--autotest" in args:
		return true
	return Array(args).any(func(a: String): return MODES.has(a) or a.begins_with("--nettest") or a.begins_with("--trailer"))


## A run that drives the interface (test or capture, not online): no caringie:// link
## registered, no automatic return to an online game.
static func is_ui_run(args: PackedStringArray) -> bool:
	return Array(args).any(func(a: String): return (MODES.has(a) and a != "--updatetest") or a.begins_with("--shot"))


## Starts every mode named in args (MODES), in table order.
func run(args: PackedStringArray) -> void:
	for flag in MODES:
		if flag in args:
			var target: Array = MODES[flag].split(".")
			get(target[0]).call(target[1])


## Waits n frames.
func frames(n: int) -> void:
	for i in n:
		await main.get_tree().process_frame


## Waits s seconds (scene-tree timer).
func wait_s(s: float) -> void:
	await main.get_tree().create_timer(s).timeout
