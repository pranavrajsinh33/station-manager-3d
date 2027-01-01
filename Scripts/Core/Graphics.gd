extends Node

const PRESETS := ["Low", "Medium", "High"]
const MIN_RES := [0.55, 0.60, 0.70]
const MAX_RES := [0.80, 0.90, 1.0]
const START_RES := [0.65, 0.75, 0.88]
const SHADOW_DIST := [0.0, 80.0, 140.0]

var quality := 1
var resolution := 0.9
var world: SubViewport
var sun: DirectionalLight3D
var pixels: Vector2i
var frames := 0
var elapsed := 0.0
var film := ShaderMaterial.new()
var battery := false
var shadows := true

func configure(target: SubViewport, light: DirectionalLight3D) -> void:
	world = target
	film.shader = preload("res://Shaders/Film.gdshader")
	get_parent().get_node("Image").material = film
	sun = light
	apply(quality)

func apply(index: int) -> void:
	quality = clampi(index, 0, 2)
	film.set_shader_parameter("bloom",0.0 if battery else [0.0,0.0,0.04][quality])
	var max_r := _max_resolution()
	resolution = clampf(float(START_RES[quality]), float(MIN_RES[quality]), max_r)
	Engine.max_fps = 30 if battery or quality == 0 else 60
	if is_instance_valid(sun):
		sun.shadow_enabled = shadows and quality != 0
		sun.directional_shadow_max_distance = float(SHADOW_DIST[quality])
		sun.directional_shadow_split_1 = 0.16
	if is_instance_valid(world):
		world.msaa_3d = Viewport.MSAA_2X if quality == 2 and not battery else Viewport.MSAA_DISABLED
	resize(DisplayServer.window_get_size())

func _max_resolution() -> float:
	var max_res := float(MAX_RES[quality])
	return minf(max_res, 0.85) if battery else max_res

func resize(size: Vector2i) -> void:
	pixels = size
	if is_instance_valid(world) and pixels.x > 0 and pixels.y > 0:
		world.size = Vector2i((Vector2(pixels) * resolution).round()).maxi(2)
	frames = 0
	elapsed = 0.0

func _process(delta: float) -> void:
	if not is_instance_valid(world) or pixels.x <= 2 or pixels.y <= 2:
		return
	var parent := get_parent()
	if parent and parent.get("suspended") is bool and bool(parent.get("suspended")):
		frames = 0
		elapsed = 0.0
		return
	# Avoid a synchronous window-property request every frame on X11.
	if DisplayServer.get_name() not in ["headless", "X11", "x11"] and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		frames = 0
		elapsed = 0.0
		return
	if delta > 0.5:
		return
	elapsed += delta
	frames += 1
	if elapsed < 2.0:
		return
	var target_fps := float(Engine.max_fps if Engine.max_fps > 0 else 60)
	var ratio := frames / elapsed / target_fps
	frames = 0
	elapsed = 0.0
	var change := -0.05 if ratio < 0.86 else (0.05 if ratio > 0.97 else 0.0)
	var next := clampf(resolution + change, float(MIN_RES[quality]), _max_resolution())
	if not is_equal_approx(next, resolution):
		resolution = next
		resize(pixels)
