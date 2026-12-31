extends Node

signal simulation_step(seconds: float)
signal speed_changed(value: int)
signal shift_finished(report: Dictionary)
signal selected(target: Object)

const STEP := 0.1
var cycle := DayCycleManager.new()
var rail := TimetableManager.new()
var speed := 0
var audio := StationAudio.new()
var career := CareerSave.new()
var settings := {"exposure":0.58,"Master":0.85,"Music":0.5,"SFX":0.85,"Ambience":0.55,"quality":1,"shadows":true,"battery":false,"rain":false,"haptics":true,"dispatch_guide":true}
var last_report := {}
var started := false
var checkpoint_time := 0.0
static var jump_in := false
var accumulator := 0.0
var crowd_time := 0.0
const station_key := "ahmedabad"
var definitions: Dictionary
var station: Dictionary
var suspended := false
var closing := false

func _ready() -> void:
	get_tree().auto_accept_quit = false
	definitions = JSON.parse_string(FileAccess.get_file_as_string("res://Data/stations.json"))
	settings.merge(career.data.settings,true)
	station = definitions[station_key]
	station.key = station_key
	cycle.closed.connect(_close)
	$World/Station.construct(station)
	cycle.minute_changed.connect($World/Station.illuminate)
	$World/Station.illuminate(cycle.minute)
	$CameraControl.configure($World/Station/View, station.camera_bounds)
	$CameraControl.tapped.connect(_select)
	$Graphics.configure($World, $World/Station/Sun)
	apply_graphics()
	add_child(audio)
	audio.setup($World/Station,settings)
	rail.configure(self,$World/Station)
	if career.data.stations.has(station_key):
		career.restore(self)
	$World/Station.illuminate(cycle.minute)
	audio.mix(cycle)
	cycle.period_changed.connect(func(_period): audio.mix(cycle))
	rail.changed.connect($World/Station.update_boards.bind(rail))
	$World/Station.update_boards(rail)
	_update_crowd()
	$SafeArea.bind(self)
	if jump_in:
		jump_in = false
		start()
	else:
		$SafeArea.console.open("Welcome")
	get_viewport().size_changed.connect(_resize)
	_resize()
	if OS.has_feature("android") and Engine.has_singleton("AndroidRuntime"):
		var runtime := Engine.get_singleton("AndroidRuntime")
		var bridge = JavaClassWrapper.wrap("com.godot.game.StationWindow")
		if bridge:
			bridge.install(runtime.getActivity())

func apply_graphics() -> void:
	$Graphics.film.set_shader_parameter("exposure",float(settings.exposure))
	$Graphics.shadows = settings.shadows
	$Graphics.battery = settings.battery
	$Graphics.apply(int(settings.quality))
	$World/Station.set_rain(settings.rain,int(settings.quality))
	_update_crowd()

func _update_crowd() -> void:
	$World/Station.crowd.update_people(rail,maxf(0.0,accumulator),int(settings.quality))
	audio.platform_load = $World/Station.crowd.visible_load

func start() -> void:
	started = true
	var slot: Dictionary = career.data.stations.get(station_key,{})
	$CameraControl.restore_view(slot.get("camera",{}))
	if cycle.minute == DayCycleManager.CLOSE:
		$SafeArea._finished(last_report)
	else:
		set_speed(1)
		if cycle.elapsed==0:
			save_opening()

func save_opening() -> void:
	if not career.data.has("opening"):
		career.data.opening = {}
	career.store_game(self)
	career.data.opening[station_key] = career.data.stations[station_key].duplicate(true)
	career._write()

func restart_shift() -> void:
	if career.data.get("opening",{}).has(station_key):
		career.data.stations[station_key] = career.data.opening[station_key]
	else:
		career.data.stations.erase(station_key)
	career._write()
	started = false
	jump_in = true
	get_tree().reload_current_scene()

func save() -> void:
	if started:
		career.store_game(self)
	else:
		career.data.settings = settings.duplicate()
		career._write()

func _resize() -> void:
	$Graphics.resize(DisplayServer.window_get_size())
	$SafeArea.apply_insets()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		suspended = true
		if is_node_ready():
			$CameraControl.cancel()
			save()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not closing:
		closing = true
		suspended = true
		save()
		audio.shutdown()
		# Give the audio server time to retire buffered Ogg playbacks before teardown.
		await get_tree().create_timer(0.18,true,false,true).timeout
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		suspended = false
		if is_node_ready():
			_resize.call_deferred()

func _process(delta: float) -> void:
	if not started and not suspended:
		$CameraControl.yaw += delta*0.055
		$CameraControl._pose()
	if suspended or speed == 0:
		return
	checkpoint_time += delta
	if checkpoint_time>=30:
		checkpoint_time = 0
		save()
	$World/Station.traffic.advance(delta*speed)
	accumulator += delta * speed
	while accumulator >= STEP - 0.0000001 and speed > 0:
		accumulator -= STEP
		simulation_step.emit(STEP)
		cycle.advance(STEP)
	# Draw at the current frame time while dispatch stays on its fixed clock.
	for train in rail.active:
		train.present(maxf(0.0, accumulator))
	crowd_time += delta
	if crowd_time >= 1.0/30.0 or speed==0:
		crowd_time = 0.0
		_update_crowd()

func set_speed(value: int) -> void:
	if value in [0, 1, 2] and cycle.minute < DayCycleManager.CLOSE:
		speed = value
		speed_changed.emit(speed)

func _close() -> void:
	speed = 0
	accumulator = 0.0
	rail.finish()
	var report := {"summary":rail.summary}
	speed_changed.emit(0)
	last_report = report
	audio.cue("complete")
	save()
	shift_finished.emit(report)

func next_shift() -> void:
	if cycle.minute == DayCycleManager.CLOSE:
		last_report = {}
		cycle.next_day()
		rail.begin()
		set_speed(1)
		save_opening()

func _select(point: Vector2) -> void:
	var view: Camera3D = $World/Station/View
	var pixel := point * Vector2($World.size) / get_viewport().get_visible_rect().size
	var start := view.project_ray_origin(pixel)
	var query := PhysicsRayQueryParameters3D.create(start, start + view.project_ray_normal(pixel) * 350)
	var result := view.get_world_3d().direct_space_state.intersect_ray(query)
	selected.emit(result.get("collider"))
