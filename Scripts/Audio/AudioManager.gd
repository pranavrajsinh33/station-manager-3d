class_name StationAudio
extends Node

const UI_POOL_SIZE := 4
const SFX_POOL_SIZE := 20
const KEY_COOLDOWNS := {
	"scan": 0.20,
	"purchase": 0.25,
	"alert": 0.90,
	"delay": 1.40,
	"express": 1.60,
	"change": 2.0,
}

var clips := {}
var loops := {}
var pool: Array[AudioStreamPlayer3D] = []
var ui := AudioStreamPlayer.new()
# Tutorial speech runs independently of the station clock and SFX pool.
var narrator := AudioStreamPlayer.new()
# Station PA announcements play sequentially on the SFX bus.
var pa_player := AudioStreamPlayer.new()
var pa_clips := {}
var pa_trilingual := {}
var pa_queue: Array[AudioStream] = []
var pa_batches: Array[Dictionary] = []
var _active_pa_train := ""
var _active_pa_event := ""
var _pa_cooldowns := {}
var ui_pool: Array[AudioStreamPlayer] = []
var ui_next := 0
var next := 0
var duck := 0.0
var rain_level := 0.0
var platform_load := 0.0
var settings: Dictionary
var targets := {}
var rolling := {}
var moving_trains := {}
var last_axle_distance := {}
const JOINT_SPACING := 13.0
const AXLE_SPACING := 2.5
var scene: Node3D
var _cooldowns := {}
var _paused := false

func setup(world: Node3D, values: Dictionary) -> void:
	settings = values
	scene = world
	if world.get_viewport() is SubViewport:
		(world.get_viewport() as SubViewport).audio_listener_enable_3d = true
	for title in ["Music", "SFX", "Ambience"]:
		if AudioServer.get_bus_index(title) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, title)
			AudioServer.set_bus_send(index, "Master")
			if title == "Ambience":
				var hall := AudioEffectReverb.new()
				hall.wet = 0.09
				AudioServer.add_bus_effect(index, hall)
	apply()
	narrator.bus = "Master"
	add_child(narrator)
	pa_player.bus = "SFX"
	pa_player.finished.connect(_play_next_pa)
	add_child(pa_player)
	ui.bus = "SFX"
	add_child(ui)
	ui_pool.append(ui)
	if DisplayServer.get_name() == "headless" and AudioServer.get_driver_name() == "Dummy":
		return
	for _i in UI_POOL_SIZE - 1:
		var player2d := AudioStreamPlayer.new()
		player2d.bus = "SFX"
		add_child(player2d)
		ui_pool.append(player2d)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://Audio/manifest.json"))
	if parsed is Dictionary:
		var manifest: Dictionary = parsed
		for group in manifest:
			for key in manifest[group].clips:
				var path := "res://Audio/SFX/%s.wav" % key
				if group in ["BGM", "Ambience", "Spatial"]:
					path = "res://Audio/%s/%s.ogg" % ["BGM" if group == "BGM" else "Ambience", key]
				var stream: AudioStream = null
				if ResourceLoader.exists(path):
					stream = load(path)
				elif group == "SFX" and FileAccess.file_exists(path):
					stream = AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(path))
				if stream == null:
					continue
				clips[key] = stream
				if stream is AudioStreamOggVorbis:
					stream.loop = true
				if group in ["BGM", "Ambience"]:
					var player := AudioStreamPlayer.new()
					add_child(player)
					player.bus = "Music" if group == "BGM" else "Ambience"
					player.volume_db = -60
					player.stream = stream
					loops[key] = player
					targets[key] = 0.0
					player.play()
	_load_pa_clips()
	for _i in SFX_POOL_SIZE:
		var player := AudioStreamPlayer3D.new()
		world.add_child(player)
		player.bus = "SFX"
		player.unit_size = 18
		player.max_distance = 150
		pool.append(player)

func apply() -> void:
	for title in ["Master", "Music", "SFX", "Ambience"]:
		var index := AudioServer.get_bus_index(title)
		if index != -1:
			AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, float(settings.get(title, 0.8)))))

func narrate(clip: AudioStreamOggVorbis) -> void:
	narrator.stop()
	narrator.stream = clip
	if clip != null:
		clip.loop = false
		narrator.play()

func _load_pa_clips() -> void:
	pa_clips.clear()
	pa_trilingual.clear()
	var names: Array[String] = []
	for k in ["local", "express", "rajdhani", "vande", "goods", "sleeper", "shatabdi", "charter", "gatimaan", "superfast", "duronto", "intercity", "memu_annd", "memu_vg", "memu_gnc", "memu_cross"]:
		names.append("train_" + k)
	for p in range(1, 9):
		names.append("stop_p%d" % p)
		names.append("nonstop_p%d" % p)
	for clip_name in names:
		var path := "res://Audio/PA/%s.ogg" % clip_name
		var stream := _load_ogg_clip(path)
		if stream != null:
			pa_clips[clip_name] = stream
	var tri_keys: Array[String] = ["delay", "safety"]
	for k in ["local", "express", "rajdhani", "vande", "goods", "sleeper", "shatabdi", "charter", "gatimaan", "superfast", "duronto", "intercity", "memu_annd", "memu_vg", "memu_gnc", "memu_cross"]:
		tri_keys.append("train_" + k)
	for p in range(1, 9):
		tri_keys.append("arr_p%d" % p)
		tri_keys.append("chg_p%d" % p)
		tri_keys.append("ns_p%d" % p)
		tri_keys.append("dep_p%d" % p)
	for lang in ["gu", "hi", "en"]:
		for key in tri_keys:
			var stream := _load_ogg_clip("res://Audio/PA/%s/%s.ogg" % [lang, key])
			if stream != null:
				pa_trilingual["%s_%s" % [lang, key]] = stream

func _load_ogg_clip(path: String) -> AudioStreamOggVorbis:
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path)
	elif FileAccess.file_exists(path):
		stream = AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(path))
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = false
		return stream as AudioStreamOggVorbis
	return null

func cancel_train_pa(train_id: String, events: Array = []) -> void:
	if train_id.is_empty():
		return
	for i in range(pa_batches.size() - 1, -1, -1):
		var b: Dictionary = pa_batches[i]
		if String(b.get("train_id", "")) == train_id and (events.is_empty() or String(b.get("event", "")) in events):
			pa_batches.remove_at(i)

func announce_trilingual(event_key: String, chime_key := "change", min_gap := 3.0, train_kind := "", front := false, train_id := "", event_tag := "", ttl := 22.0) -> void:
	var now := Time.get_ticks_msec() * 0.001
	# Drop expired batches before checking queue depth.
	for i in range(pa_batches.size() - 1, -1, -1):
		if now > float(pa_batches[i].get("expires", INF)):
			pa_batches.remove_at(i)
	# Never let background safety announcements block real train events.
	if event_tag != "safety":
		for i in range(pa_batches.size() - 1, -1, -1):
			if String(pa_batches[i].get("event", "")) == "safety":
				pa_batches.remove_at(i)
	if not front and pa_batches.size() >= 2:
		return
	var cooldown_key := event_key if train_kind.is_empty() else "%s_%s" % [train_kind, event_key]
	var last := float(_pa_cooldowns.get(cooldown_key, -999.0))
	if now - last < min_gap:
		return
	var sequence: Array[AudioStream] = []
	for lang in ["gu", "hi", "en"]:
		var train_key := "%s_train_%s" % [lang, train_kind]
		var full_key := "%s_%s" % [lang, event_key]
		if not pa_trilingual.has(full_key):
			continue
		if not train_kind.is_empty() and pa_trilingual.has(train_key):
			sequence.append(pa_trilingual[train_key])
		sequence.append(pa_trilingual[full_key])
	if sequence.is_empty():
		return
	_pa_cooldowns[cooldown_key] = now
	var streams: Array[AudioStream] = []
	if clips.has(chime_key):
		var chime: AudioStream = clips[chime_key]
		if chime is AudioStreamWAV:
			(chime as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
		streams.append(chime)
	streams.append_array(sequence)
	var batch := {
		"streams": streams,
		"train_id": train_id,
		"event": event_tag if not event_tag.is_empty() else event_key,
		"expires": now + ttl,
	}
	if front:
		# Keep at most one pending batch ahead so departure/non-stop plays right away.
		if pa_batches.size() >= 2:
			pa_batches.pop_back()
		pa_batches.push_front(batch)
	else:
		pa_batches.append(batch)
	duck = maxf(duck, 8.5)
	if not pa_player.playing and pa_queue.is_empty():
		_play_next_pa()

func announce_arrival(kind: String, platform: int, non_stop: bool, train_id := "") -> void:
	if platform < 1 or platform > 8:
		return
	if not train_id.is_empty():
		cancel_train_pa(train_id, ["arrival", "nonstop", "change"])
	var tri_key := ("ns_p%d" if non_stop else "arr_p%d") % platform
	if pa_trilingual.has("gu_" + tri_key) or pa_trilingual.has("en_" + tri_key):
		announce_trilingual(tri_key, "express" if non_stop else "change", 3.5, kind, non_stop, train_id, "nonstop" if non_stop else "arrival", 20.0 if non_stop else 24.0)
		return
	if pa_queue.size() > 6:
		return
	var train_key := "train_" + kind
	var end_key := ("nonstop_p%d" if non_stop else "stop_p%d") % platform
	if not pa_clips.has(train_key) or not pa_clips.has(end_key):
		return
	var chime_key := "express" if non_stop else "change"
	if clips.has(chime_key):
		var chime: AudioStream = clips[chime_key]
		if chime is AudioStreamWAV:
			(chime as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
		pa_queue.append(chime)
	pa_queue.append(pa_clips[train_key])
	pa_queue.append(pa_clips[end_key])
	duck = maxf(duck, 6.5)
	if not pa_player.playing:
		_play_next_pa()

func announce_platform_change(platform: int, kind := "", train_id := "") -> void:
	if platform < 1 or platform > 8:
		return
	if not train_id.is_empty():
		cancel_train_pa(train_id, ["arrival", "nonstop", "change"])
	announce_trilingual("chg_p%d" % platform, "change", 3.0, kind, true, train_id, "change", 20.0)

func announce_delay(kind := "", train_id := "") -> void:
	announce_trilingual("delay", "delay", 14.0, kind, false, train_id, "delay", 22.0)

func announce_departure(platform: int, kind := "", train_id := "") -> void:
	if platform < 1 or platform > 8:
		return
	if not train_id.is_empty():
		cancel_train_pa(train_id, ["arrival", "change", "delay"])
	announce_trilingual("dep_p%d" % platform, "change", 3.5, kind, true, train_id, "departure", 20.0)

func announce_safety() -> void:
	if pa_player.playing or not pa_queue.is_empty() or not pa_batches.is_empty():
		return
	announce_trilingual("safety", "change", 75.0, "", false, "", "safety", 15.0)

func _play_next_pa() -> void:
	if pa_queue.is_empty():
		var now := Time.get_ticks_msec() * 0.001
		while not pa_batches.is_empty():
			var next_batch: Dictionary = pa_batches.pop_front()
			if now > float(next_batch.get("expires", INF)):
				continue
			_active_pa_train = String(next_batch.get("train_id", ""))
			_active_pa_event = String(next_batch.get("event", ""))
			var batch_streams: Array = next_batch.get("streams", [])
			for s in batch_streams:
				if s is AudioStream:
					pa_queue.append(s)
			if not pa_queue.is_empty():
				break
		if pa_queue.is_empty():
			_active_pa_train = ""
			_active_pa_event = ""
			return
	var stream: AudioStream = pa_queue.pop_front()
	if stream == null:
		_play_next_pa()
		return
	pa_player.stream = stream
	pa_player.play()

func _can_play(key: String) -> bool:
	var min_gap := float(KEY_COOLDOWNS.get(key, 0.0))
	if min_gap <= 0.0:
		return true
	var now := Time.get_ticks_msec() * 0.001
	var last := float(_cooldowns.get(key, -99.0))
	if now - last < min_gap:
		return false
	_cooldowns[key] = now
	return true

func _next_ui_player() -> AudioStreamPlayer:
	if ui_pool.is_empty():
		return null
	for p in ui_pool:
		if is_instance_valid(p) and not p.playing:
			return p
	var p := ui_pool[ui_next]
	ui_next = (ui_next + 1) % ui_pool.size()
	return p if is_instance_valid(p) else null

func _next_spatial_player() -> AudioStreamPlayer3D:
	if pool.is_empty():
		return null
	for offset in pool.size():
		var idx := (next + offset) % pool.size()
		var candidate := pool[idx]
		if is_instance_valid(candidate) and not candidate.playing:
			next = (idx + 1) % pool.size()
			return candidate
	var fallback := pool[next]
	next = (next + 1) % pool.size()
	return fallback if is_instance_valid(fallback) else null

func cue(key: String, at := Vector3.ZERO) -> void:
	if not clips.has(key) or not _can_play(key):
		return
	var is_horn := key in ["horn", "horn_local", "horn_express", "horn_vande", "horn_goods"]
	var is_train_sfx := is_horn or key in ["brake", "whoosh", "door", "door_warning", "pa"]
	if is_horn or key in ["pa", "express", "change", "delay"]:
		duck = maxf(duck, maxf(2.0, clips[key].get_length() + 0.25))
	if at != Vector3.ZERO and not pool.is_empty():
		var player3d := _next_spatial_player()
		if not player3d:
			return
		player3d.position = at
		player3d.stream = clips[key]
		player3d.unit_size = 70.0 if is_train_sfx else 18.0
		player3d.max_distance = 320.0 if is_train_sfx else 150.0
		player3d.pitch_scale = randf_range(0.97, 1.03)
		if is_horn or key in ["brake", "whoosh"]:
			player3d.volume_db = randf_range(-1.5, 0.5)
		elif key in ["door", "pa"]:
			player3d.volume_db = randf_range(-4.0, -2.0)
		else:
			player3d.volume_db = randf_range(-8.0, -5.0)
		player3d.play()
		return
	var player2d := _next_ui_player()
	if not player2d:
		return
	player2d.stream = clips[key]
	player2d.pitch_scale = randf_range(0.97, 1.03)
	player2d.volume_db = -10.5 if key == "alert" else (randf_range(-2.0, 0.0) if is_horn else randf_range(-8.0, -5.0))
	player2d.play()

func cue_conflict() -> void:
	cue("alert")

func clear_train(id: String) -> void:
	var source = rolling.get(id)
	rolling.erase(id)
	moving_trains.erase(id)
	last_axle_distance.erase(id)
	if is_instance_valid(source):
		source.stop()

func train_sound(t: TrainController) -> void:
	if not t or not is_instance_valid(t.model) or not clips.has("rumble"):
		return
	moving_trains[t.id] = t
	last_axle_distance[t.id] = t.model.rail_distance
	var current_src = rolling.get(t.id)
	if not is_instance_valid(current_src):
		var source := AudioStreamPlayer3D.new()
		t.model.add_child(source)
		source.stream = clips.rumble
		source.bus = "SFX"
		source.unit_size = 65.0
		source.max_distance = 300.0
		source.volume_db = -8.0
		source.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
		source.stream_paused = _paused
		rolling[t.id] = source
		source.play()
	else:
		var existing: AudioStreamPlayer3D = current_src
		existing.stream_paused = _paused
		if not existing.playing:
			existing.play()

func _wheel_impacts(t: TrainController, amount: float) -> void:
	var at := t.model.position
	var travelled := t.model.rail_distance
	var previous := float(last_axle_distance.get(t.id, travelled))
	last_axle_distance[t.id] = travelled
	if travelled <= previous or travelled - previous > JOINT_SPACING or amount < 0.04 or not clips.has("rail_joint"):
		return
	# Two axles cross each joint. Sample rendered distance, including 2x play.
	var front := floori(travelled / JOINT_SPACING)
	var rear := floori((travelled - AXLE_SPACING) / JOINT_SPACING)
	if front == floori(previous / JOINT_SPACING) and rear == floori((previous - AXLE_SPACING) / JOINT_SPACING):
		return
	var camera := t.model.get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_squared_to(t.model.global_position) > 155.0 * 155.0:
		return
	# Skip a transient when busy rather than interrupt a horn or PA cue.
	for player in pool:
		if player.playing:
			continue
		player.position = at + Vector3.UP * 0.45
		player.stream = clips.rail_joint
		player.unit_size = 32.0
		player.max_distance = 155.0
		player.pitch_scale = randf_range(0.93, 1.06)
		player.volume_db = lerpf(-19.0, -7.0, amount) + randf_range(-1.0, 1.0)
		player.play()
		return

func _update_rolling(delta: float) -> void:
	for id in moving_trains:
		var t: TrainController = moving_trains[id]
		var player = rolling.get(id)
		if not is_instance_valid(player) or not is_instance_valid(t.model) or not player.playing:
			continue
		var amount := clampf(t.speed_mps(t.timer)/24.0,0,1)
		_wheel_impacts(t, amount)
		player.pitch_scale = lerpf(player.pitch_scale,0.74+amount*0.43,minf(1.0,delta*6))
		player.volume_db = lerpf(-20.0, -4.5, sqrt(amount))

func mix(cycle: DayCycleManager) -> void:
	var rush := cycle.period in ["Morning rush","Evening peak"]
	var theme := "night" if cycle.minute>=1230 or cycle.minute<300 else ("rush" if rush else "day")
	for key in ["day","rush","night"]:
		targets[key] = 0.09 if key==theme else 0.0
	targets.traffic = 0.15 if theme=="night" else (0.28 if rush else 0.22)
	targets.crowd = 0.32 if rush else 0.16

func _process(delta: float) -> void:
	duck = maxf(0.0, duck - delta)
	var parent := get_parent()
	var paused: bool = parent != null and (parent.get("suspended") == true or int(parent.get("speed")) == 0)
	# Pausing the simulation gives players time to listen. Only suspend the
	# voice when the application itself goes into the background.
	if parent != null and narrator.stream != null:
		narrator.stream_paused = bool(parent.get("suspended"))
	if paused != _paused:
		_paused = paused
		for key in rolling.keys():
			var src = rolling[key]
			if is_instance_valid(src):
				src.stream_paused = _paused
			else:
				rolling.erase(key)
	if not paused:
		_update_rolling(delta)
	for key in loops:
		var gain := float(targets.get(key, 0.0))
		if key == "rain":
			gain = 0.21 * rain_level
		if key == "crowd":
			gain = minf(0.42,gain*0.6+platform_load*0.008)
		if narrator.playing:
			gain *= 0.24 if loops[key].bus == "Music" else 0.42
		elif loops[key].bus == "Music":
			if duck > 0.0:
				gain *= 0.28
			elif _paused:
				gain *= 0.62
		var fade := 1.25 if narrator.playing or (duck>0 and loops[key].bus=="Music") else 0.14
		loops[key].volume_linear = move_toward(loops[key].volume_linear, gain, delta * fade)

func shutdown() -> void:
	set_process(false)
	var all_players := [narrator]
	all_players.append_array(loops.values())
	all_players.append_array(pool)
	all_players.append_array(rolling.values())
	all_players.append_array(ui_pool)
	for player in all_players:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	loops.clear()
	rolling.clear()
	moving_trains.clear()
	last_axle_distance.clear()
	clips.clear()
	ui_pool.clear()
	pool.clear()

func _exit_tree() -> void:
	shutdown()
