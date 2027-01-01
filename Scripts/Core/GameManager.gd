extends Node

signal simulation_step(seconds: float)
signal speed_changed(value: int)
signal selected(target: Object)

const STEP := 0.1
var cycle := DayCycleManager.new()
var rail := TimetableManager.new()
var economy: EconomyManager
var rating := RatingManager.new()
var contracts := ContractManager.new()
var upgrades: Array = []
var upgrade_catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://Data/upgrades.json"))
var speed := 0
var audio := StationAudio.new()
var career := CareerSave.new()
var progression := preload("res://Scripts/GameplayLoops/DispatchCareer.gd").new()
var weather := preload("res://Scripts/Station/SeasonalWeather.gd").new()
var settings := {"weather":"Automatic","lightning":false,"exposure":0.58,"Master":0.85,"Music":0.5,"SFX":0.85,"Ambience":0.55,"quality":1,"shadows":true,"battery":false,"haptics":true,"dispatch_guide":true,"train_labels":true}
var started := false
var training := false
var lesson_until := 0.0
var lesson_rate := 1.0
var checkpoint_time := 0.0
var accumulator := 0.0
var crowd_time := 0.0
const station_key := "ahmedabad"
var definitions: Dictionary
var station: Dictionary
var suspended := false
var closing := false

func _ready() -> void:
	get_tree().auto_accept_quit = false
	training = get_tree().has_meta("adi_tutorial")
	if training:
		get_tree().remove_meta("adi_tutorial")
	definitions = JSON.parse_string(FileAccess.get_file_as_string("res://Data/stations.json"))
	settings.merge(career.data.settings,true)
	if settings.get("rain",false) and not career.data.settings.has("weather"):
		settings.weather = "Monsoon rain"
	settings.erase("rain")
	station = definitions[station_key]
	station.key = station_key
	economy = EconomyManager.new(int(station.get("starting_cash", 12500)))
	contracts.begin(cycle.day)
	update_comfort_rating()
	$World/Station.construct(station)
	cycle.minute_changed.connect(_on_minute_changed)
	$World/Station.illuminate(cycle.minute)
	$CameraControl.configure($World/Station/View, station.camera_bounds)
	$CameraControl.tapped.connect(_select)
	$Graphics.configure($World, $World/Station/Sun)
	apply_graphics()
	add_child(audio)
	audio.setup($World/Station,settings)
	rail.configure(self,$World/Station)
	apply_weather()
	if not training and career.data.stations.has(station_key):
		career.restore(self)
	$World/Station.illuminate(cycle.minute)
	audio.mix(cycle)
	cycle.period_changed.connect(func(_period): audio.mix(cycle))
	rail.changed.connect($World/Station.update_boards.bind(rail))
	$World/Station.update_boards(rail)
	_update_crowd()
	$SafeArea.bind(self)
	if training:
		started = true
		$CameraControl.set_input_enabled(false)
		$CameraControl.reset(true)
		var lesson := preload("res://Scripts/UI/Tutorial.gd").new()
		add_child(lesson)
		lesson.begin.call_deferred(self, $SafeArea)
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
	apply_weather()
	apply_train_labels()
	_update_crowd()

func apply_weather() -> void:
	var mode := "Clear" if training else String(settings.weather)
	weather.sample(cycle,mode,rail.incidents.kind == "rain")
	audio.rain_level = weather.rain
	var quality := int(settings.quality)
	$World/Station.set_weather(weather,quality)
	for lane in rail.signals:
		for head in rail.signals[lane]:
			head.set_wetness(weather.wet)
	$World/Station.illuminate(cycle.minute)
	$Graphics.film.set_shader_parameter("heat",weather.heat if quality > 0 else 0.0)
	_update_lightning()

func _update_lightning() -> void:
	var before := weather.flash
	var flash := weather.update_flash(cycle.elapsed+accumulator,bool(settings.lightning))
	if before != flash:
		$World/Station.set_lightning(flash)

func apply_train_labels() -> void:
	var show_labels := bool(settings.get("train_labels", true))
	for train in rail.active:
		if is_instance_valid(train.model):
			train.model.set_name_label_visible(show_labels)

func toggle_train_labels() -> void:
	settings["train_labels"] = not bool(settings.get("train_labels", true))
	apply_train_labels()
	save()

func _update_crowd() -> void:
	$World/Station.crowd.update_people(rail,maxf(0.0,accumulator),int(settings.quality))
	audio.platform_load = $World/Station.crowd.visible_load

func tutorial_complete() -> bool:
	# Existing careers predate training. Settings-only saves are still new.
	return bool(career.data.get("tutorial_complete", career.data.stations.has(station_key)))

func launch_tutorial() -> void:
	if started or closing:
		return
	save()
	get_tree().set_meta("adi_tutorial", true)
	_reload_station()

func finish_tutorial() -> void:
	if not training or closing:
		return
	career.data.tutorial_complete = true
	career._write()
	_reload_station()

func _reload_station() -> void:
	closing = true
	suspended = true
	audio.shutdown()
	await get_tree().create_timer(0.18, true, false, true).timeout
	get_tree().reload_current_scene()

func start() -> void:
	if training or not tutorial_complete():
		return
	started = true
	var slot: Dictionary = career.data.stations.get(station_key,{})
	$CameraControl.restore_view(slot.get("camera",{}))
	set_speed(1)
	save()

func _on_minute_changed(minute: int) -> void:
	apply_weather()
	if minute == 0 and started and not training:
		_settle_day()

func has_upgrade(key: String) -> bool:
	return upgrades.has(key)

func apply_upgrade_effect(key: String) -> void:
	if key == "extension" and rail.tracks.has(1):
		var p: Dictionary = rail.tracks[1]
		p.length_m = 160
		p.accepts = ["local", "goods", "express", "vande"]
	update_comfort_rating()

func buy_upgrade(key: String) -> bool:
	if not upgrade_catalog.has(key) or has_upgrade(key) or training:
		return false
	var cost := int(upgrade_catalog[key][1])
	if not economy.post(&"construction", cost):
		rail.notice.emit("Insufficient funds for %s (Rs %d)" % [String(upgrade_catalog[key][0]), cost])
		return false
	upgrades.append(key)
	apply_upgrade_effect(key)
	rail.notice.emit("%s opened (-Rs %d)" % [String(upgrade_catalog[key][0]), cost])
	audio.cue("purchase")
	rail.changed.emit()
	return true

func retail_bonus_for(t: TrainController) -> int:
	if training or t.kind == "goods" or t.required != 0:
		return 0
	var base := 0
	if has_upgrade("coffee"):
		base += 35
	if has_upgrade("shop"):
		base += 45
	if has_upgrade("vending"):
		base += 20
	if base <= 0:
		return 0
	var mult := 1.4 if cycle.period in ["Morning rush", "Evening peak"] else 1.0
	return roundi(base * mult * (0.8 + rating.stars * 0.1))

func update_comfort_rating() -> void:
	var comfort := 52.0
	if has_upgrade("bench"):
		comfort += 14.0
	if has_upgrade("lounge"):
		comfort += 18.0
	if has_upgrade("restroom"):
		comfort += 12.0
	if has_upgrade("boards"):
		comfort += 4.0
	rating.update_metric("comfort", comfort)

func accept_contract() -> bool:
	if contracts.decision != 0:
		return false
	contracts.decision = 1
	rail.notice.emit("Contract accepted: %s" % String(contracts.offer.get("title", "")))
	rail.changed.emit()
	return true

func decline_contract() -> bool:
	if contracts.decision != 0:
		return false
	contracts.decision = -1
	rail.notice.emit("Contract declined: %s" % String(contracts.offer.get("title", "")))
	rail.changed.emit()
	return true

func _settle_day() -> void:
	var contract_note := contracts.settle(economy, maxi(1, rail.total))
	var summary := economy.settle(station)
	var delta := rating.settle()
	var net := int(summary.get("net", 0))
	var sign_text := "+" if net >= 0 else ""
	rail.notice.emit("Day %d settled • %s • Net %sRs %d • ★ %+.2f" % [cycle.day - 1, contract_note, sign_text, net, delta])
	contracts.begin(cycle.day)
	economy.begin_shift()
	update_comfort_rating()
	rail.changed.emit()
	save()

func save() -> void:
	if training:
		return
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
	var seconds := delta * speed
	if training:
		seconds = minf(seconds * lesson_rate, maxf(0.0, lesson_until - rail.elapsed - accumulator))
	$World/Station.traffic.advance(seconds, int(settings.quality), cycle.period)
	accumulator += seconds
	while accumulator >= STEP - 0.0000001 and speed > 0:
		accumulator -= STEP
		simulation_step.emit(STEP)
		cycle.advance(STEP)
	if weather.thunder and settings.lightning:
		_update_lightning()
	if training and rail.elapsed >= lesson_until - 0.000001:
		set_speed(0)
	# Draw at the current frame time while dispatch stays on its fixed clock.
	for train in rail.active:
		train.present(maxf(0.0, accumulator))
	crowd_time += delta
	if crowd_time >= 1.0/30.0 or speed==0:
		crowd_time = 0.0
		_update_crowd()

func set_speed(value: int) -> void:
	if value in [0, 1, 2]:
		speed = value
		speed_changed.emit(speed)

func _select(point: Vector2) -> void:
	var view: Camera3D = $World/Station/View
	var pixel := point * Vector2($World.size) / get_viewport().get_visible_rect().size
	if $CameraControl.in_office():
		var action: String = $CameraControl.office.hit(view,pixel)
		if action != "":
			$SafeArea.office_action(action)
		return
	var start := view.project_ray_origin(pixel)
	var query := PhysicsRayQueryParameters3D.create(start, start + view.project_ray_normal(pixel) * 350)
	var result := view.get_world_3d().direct_space_state.intersect_ray(query)
	selected.emit(result.get("collider"))
