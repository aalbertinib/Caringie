class_name TitleBackdrop
extends Control
## Title screen background: the map with a slow looping drift and a mouse parallax, under
## two fog layers (assets/fx/brume.gdshader). Still when « Animations » is off. Display only.

# Lengths are fractions of the screen height, so the motion looks the same at any window size.
const LOOP := 30.0          # seconds of one drift loop (figure eight, ends where it starts)
const DRIFT := Vector2(0.06, 0.035)
const BREATHE := 0.04       # zoom swing over a loop
const PARALLAX := 0.025     # map shift at the screen edge; fog layers move more
const FOG_DEPTH := [1.8, 3.0]
const EASE := 1.5           # mouse follow, 1/s

var main: Main
var map: TextureRect
var fog: ColorRect
var t := 0.0
var look := Vector2.ZERO    # smoothed mouse, -1..1


func _init(m: Main) -> void:
	main = m
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	map = TextureRect.new()
	map.texture = load("res://assets/map/carte.png")
	map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map.stretch_mode = TextureRect.STRETCH_SCALE
	map.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(map)
	fog = ColorRect.new()
	fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	fog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/fx/brume.gdshader")
	fog.material = mat
	add_child(fog)


func _ready() -> void:
	_step(0.0)


func _process(dt: float) -> void:
	_step(dt)


func _step(dt: float) -> void:
	var anim: bool = main.fx == null or main.fx.anim
	var vs := size if size.x > 0 else get_viewport_rect().size
	if anim:
		t += dt
		var mp := get_local_mouse_position() / vs * 2.0 - Vector2.ONE
		var aim := mp.clamp(-Vector2.ONE, Vector2.ONE) if get_viewport_rect().has_point(get_global_mouse_position()) else Vector2.ZERO
		look = look.lerp(aim, 1.0 - exp(-dt * EASE))
	var a := TAU * fmod(t, LOOP) / LOOP
	var unit := vs.y   # shader uv: one screen height = 1
	var drift := Vector2(sin(a) * DRIFT.x, sin(2.0 * a) * DRIFT.y) * unit
	var par := PARALLAX * unit
	var zoom := 1.0 + BREATHE * (0.5 - 0.5 * cos(a))
	var ts := map.texture.get_size()
	var margin := (DRIFT * unit + Vector2.ONE * par) * 2.0
	var cover := maxf((vs.x + margin.x) / ts.x, (vs.y + margin.y) / ts.y) * zoom
	map.size = ts * cover
	map.position = (vs - map.size) * 0.5 + drift - look * par
	var mat := fog.material as ShaderMaterial
	mat.set_shader_parameter("t", t)
	mat.set_shader_parameter("aspect", Vector2(vs.x / unit, 1.0))
	mat.set_shader_parameter("far_ofs", -(drift - look * par * FOG_DEPTH[0]) / unit * 1.6)
	mat.set_shader_parameter("near_ofs", -(drift - look * par * FOG_DEPTH[1]) / unit * 2.6)
	mat.set_shader_parameter("veil_col", UITheme.BG)
	mat.set_shader_parameter("fog_col", UITheme.BG.lerp(Color.WHITE, 0.75))
