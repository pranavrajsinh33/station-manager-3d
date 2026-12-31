extends ColorRect

# Keep dependent script classes on the main thread while loading the scene.
const GAME_SCRIPT := preload("res://Scripts/Core/GameManager.gd")
const HUD_SCRIPT := preload("res://Scripts/UI/SafeArea.gd")
const STATION_SCRIPT := preload("res://Scripts/Station/Station.gd")
const CAMERA_SCRIPT := preload("res://Scripts/Camera/TouchCamera.gd")
const GRAPHICS_SCRIPT := preload("res://Scripts/Core/Graphics.gd")
const SCENE := "res://Scenes/Station.tscn"
var progress := []

func _ready() -> void:
	TSWTheme.apply_font($Center/Stack/Tag, TSWTheme.mono_bold(), 12)
	TSWTheme.apply_font($Center/Stack/Title, TSWTheme.ui_bold(), 34)
	TSWTheme.apply_font($Center/Stack/Status, TSWTheme.mono_regular(), 13)
	var bar: ProgressBar = $Center/Stack/Bar
	bar.add_theme_stylebox_override("background", TSWTheme.bar_bg())
	bar.add_theme_stylebox_override("fill", TSWTheme.bar_fill(TSWTheme.CYAN))
	ResourceLoader.load_threaded_request(SCENE)

func _process(_delta: float) -> void:
	var status := ResourceLoader.load_threaded_get_status(SCENE,progress)
	if not progress.is_empty():
		var pct := float(progress[0]) * 100.0
		$Center/Stack/Bar.value = pct
		$Center/Stack/Status.text = "LOADING STATION ASSETS…  %03d%%" % roundi(pct)
	if status==ResourceLoader.THREAD_LOAD_LOADED:
		set_process(false)
		get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(SCENE))
	elif status in [ResourceLoader.THREAD_LOAD_FAILED,ResourceLoader.THREAD_LOAD_INVALID_RESOURCE]:
		set_process(false)
		$Center/Stack/Status.add_theme_color_override("font_color", TSWTheme.RED)
		$Center/Stack/Status.text = "ERROR: Station scene could not load. See the Godot error log."
