class_name StationOperations
extends RefCounted

signal changed
const WAGES := {"Cleaner":80,"Technician":120,"Security":100,"Dispatcher":180}
var game
var events := EventDirector.new()
var crowd := PassengerAI.new()
var staff: Array[StaffAI] = []
var floor_view := preload("res://Scripts/Station/Floor.gd").new()
var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://Data/upgrades.json"))
var upgrades := []
var history := []
var cleanliness := 100.0
var health := 100.0
var overflow := 0.0
var xp := 0
var debt := 0
var tutorial := 0
var pulse := 0.0
var preferred_line := 1
var difficulty := 1.0
var weekly := {"decision":0,"entries":0,"seconds":0.0,"result":""}
var level: int:
	get: return 1+floori(xp/100.0)

func setup(manager, world: Node3D) -> void:
	game = manager
	world.add_child(floor_view)
	floor_view.setup(catalog)
	events.ops = self
	crowd.setup(self,world)
	game.rail.notice.connect(log_line)
	game.simulation_step.connect(step)
	_update_difficulty()
	for role in ["Cleaner","Technician","Security"]:
		hire(role,true)
	markers()

func _update_difficulty() -> void:
	difficulty = 1.0 + (game.cycle.day - 1) * 0.15 + (level - 1) * 0.15

func wave_intensity() -> String:
	var count: int = game.rail.active.size()
	if game.rail.outer_backlog >= TimetableManager.OUTER_HARD_LIMIT or game.rail.conflict_count >= 2:
		return "Congested"
	if count >= 4 or peak():
		return "Peak Wave"
	if count >= 2:
		return "Busy"
	return "Calm"

func platform_waiting(lane: int) -> int:
	return crowd.waiting_on(lane)

func log_line(message: String) -> void:
	history.push_front(game.cycle.clock_text()+"   "+message)
	if history.size()>60:
		history.pop_back()

func alert(message: String) -> void:
	game.rail.notice.emit(message)
	changed.emit()

func peak() -> bool:
	return game.cycle.period in ["Morning rush","Evening peak"]

func has_upgrade(key: String) -> bool:
	return upgrades.has(key)

func benefit(key: String, value: float) -> float:
	return value if has_upgrade(key) else 0.0

func retail_chance() -> float:
	return minf(0.95,(benefit("coffee",0.35)+benefit("shop",0.26)+benefit("vending",0.21))*(1.4 if peak() else 1.0))

func hire(role: String, initial := false) -> void:
	if not initial:
		if staff.size()>=10 or (role=="Dispatcher" and (level<2 or count_staff(role)>0)):
			return
		if not game.economy.post(&"construction",int(WAGES[role])*3):
			alert("Insufficient funds")
			return
	var i := staff.size()
	var person := StaffAI.new(role,floor_view.worker(role,i),Vector3(RailLayout.x(1+(i*3)%RailLayout.COUNT,8),1.4,4+floori(i/2.0)*2))
	staff.append(person)
	if not initial:
		alert(role+" hired")

func count_staff(role: String) -> int:
	var total := 0
	for person in staff:
		if person.role==role:
			total+=1
	return total

func buy(key: String, restoring := false) -> void:
	if has_upgrade(key):
		return
	if not restoring and not game.economy.post(&"construction",int(catalog[key][1])):
		alert("Insufficient funds")
		return
	upgrades.append(key)
	if key=="extension":
		var p: Dictionary = game.rail.tracks[1]
		floor_view.extend_deck(int(p.length_m))
		p.length_m = 160
		p.accepts = ["local","goods","express","vande"]
	else:
		floor_view.install(key)
	if not restoring:
		xp += 10
		alert(catalog[key][0]+" opened")
		game.audio.cue("purchase")

func maintain() -> void:
	if game.economy.post(&"construction",125):
		health = 100
		cleanliness = 100
		alert("Maintenance complete")

func markers() -> void:
	floor_view.display_events(events)
	changed.emit()

func send(id: int) -> void:
	var issue := events.find_issue(id)
	if issue.is_empty() or issue.assigned:
		return
	for person in staff:
		if person.role==issue.role and not person.job:
			person.assign(issue)
			alert(person.role+" sent to P%d" % issue.lane)
			game.audio.cue("sweep" if person.role=="Cleaner" else "repair",events.spot(issue))
			markers()
			return
	alert("All %s staff busy" % issue.role)

func guide() -> String:
	match tutorial:
		0: return "1/4   Route L101 to PF 1. Dispatch when ready."
		1: return "2/4   Open Alerts and send a cleaner to the spill."
		2: return "3/4   Choose EX12 and route it to PF 2."
		3: return "4/4   Open Build and buy seating or coffee."
	return ""

func _guide_step() -> void:
	if tutorial==0 and game.rail.total>0:
		tutorial=1
		events.create("Coffee spill",1)
	elif tutorial==1 and not events.has("Coffee spill"):
		tutorial=2
	elif tutorial==2 and (game.rail.occupant(2)!=null or game.rail.total>=2):
		tutorial=3
	elif tutorial==3 and (has_upgrade("bench") or has_upgrade("coffee")):
		tutorial=4
		alert("Training complete")

func step(dt: float) -> void:
	overflow = maxf(0,overflow-dt)
	crowd.step(dt)
	events.step(dt)
	for person in staff:
		person.step(dt,events)
	if game.settings.auto_route and count_staff("Dispatcher")>0:
		var order: Array = [7, 8, 5, 6, 1, 2, 3, 4] if preferred_line % 2 == 1 else [8, 7, 6, 5, 4, 3, 2, 1]
		for t in game.rail.active:
			if t.kind=="local" and t.state==TrainController.State.OUTER:
				var chosen := 0
				for pass_idx in 2:
					for raw_id in order:
						var id := int(raw_id)
						if not game.rail.available(t, id):
							continue
						if pass_idx == 0 and not game.rail.reserved_for(id, 22.0).is_empty():
							continue
						chosen = id
						break
					if chosen != 0:
						break
				if chosen != 0:
					game.rail.assign(t, chosen)
					preferred_line = 1 + (preferred_line % RailLayout.COUNT)
	pulse += dt
	if pulse<0.99:
		return
	pulse = 0
	_update_difficulty()
	_guide_step()
	cleanliness = maxf(0,cleanliness-(0.18 if peak() else 0.085)-(0.15 if events.weather=="Rain" else 0.0)-0.3*events.issues.size())
	health = maxf(0,health-0.12)
	var congestion: int = game.rail.outer_backlog
	var delayed: int = game.rail.delayed_count
	game.rating.update_metric("queue",100.0-crowd.waiting*2.6-congestion*8.0-delayed*7.0-minf(28.0,crowd.lost*2.0))
	game.rating.update_metric("cleanliness",cleanliness)
	game.rating.update_metric("comfort",52+benefit("bench",14)+benefit("lounge",18)+benefit("restroom",12)+benefit("boards",4))
	game.rating.update_metric("safety",100-events.issues.size()*17)
	floor_view.rain.emitting = events.weather=="Rain"
	if events.power>0:
		floor_view.station.materials.lamp.emission_energy_multiplier = 0.03
	game.audio.mix(self)
	changed.emit()

func settle() -> void:
	if weekly.decision==1:
		weekly.entries += crowd.entries
		weekly.seconds += crowd.wait_total
		if game.cycle.day%7==0:
			if weekly.entries>=700 and weekly.seconds/weekly.entries<12:
				game.economy.post(&"contracts",4500)
				weekly.result = "Weekly queue goal met • Rs 4500"
			else:
				weekly.result = "Weekly queue goal missed"
	for person in staff:
		game.economy.post(&"wages",WAGES[person.role])
	if debt>0:
		game.economy.post(&"interest",ceili(debt*0.08))
	xp += game.rail.punctual*5

func new_day() -> void:
	if game.cycle.day%7==0:
		weekly = {"decision":0,"entries":0,"seconds":0.0,"result":""}
	crowd.reset()
	events.ops = null
	events = EventDirector.new()
	events.ops = self
	tutorial = 4
	overflow = 0
	_update_difficulty()
	cleanliness = minf(100,cleanliness+30)
	for person in staff:
		person.job = 0
		person.actor.position = person.home
	markers()
