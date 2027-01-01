extends RefCounted

const MODES := ["Automatic","Clear","Summer heat","Monsoon rain","Thunderstorm","Winter fog"]
const SEASONS := ["Summer","Monsoon","Winter"]
var season := ""
var condition := ""
var rain := 0.0
var mist := 0.0
var heat := 0.0
var cloud := 0.0
var wet := 0.0
var thunder := false
var previous_time := -1.0
var previous_mode := ""
var flash := 0.0
var strike_time := -1.0

func _window(minute: float, start: float, end: float, fade: float) -> float:
	return smoothstep(start,start+fade,minute)*(1.0-smoothstep(end-fade,end,minute))

func sample(cycle: DayCycleManager, mode: String, incident: bool) -> void:
	var minute := float(cycle.minute)
	var season_index := posmod(cycle.day-1,3)
	season = SEASONS[season_index] if mode == "Automatic" else mode
	heat = 0.0
	mist = 0.0
	rain = 0.0
	cloud = 0.0
	thunder = false
	match season:
		"Summer":
			heat = _window(minute,545,1090,145)
		"Monsoon":
			var drift := float(posmod(cycle.day*17,51))
			var morning := _window(minute,280+drift,509+drift,45)
			var afternoon := _window(minute,795-drift,1000-drift,35)
			var evening := _window(minute,1110+drift,1320+drift,54)
			rain = maxf(morning*0.64,maxf(afternoon,evening*0.78))
			cloud = 0.28+0.72*rain
			thunder = afternoon > 0.82
		"Winter":
			mist = _window(minute,200,600,112)*0.85
		"Summer heat":
			heat = 1.0
		"Monsoon rain":
			rain = 0.74
			cloud = 0.78
		"Thunderstorm":
			thunder = true
		"Winter fog":
			mist = 1.0
	if incident or thunder:
		thunder = true
		cloud = 1.0
		rain = 1.0
		mist = 0.0
		heat = 0.0
	var delta := cycle.elapsed-previous_time
	if previous_time < 0.0 or previous_mode != mode or delta < 0.0 or delta > 10.0:
		wet = rain
	else:
		wet = move_toward(wet,rain,delta*(0.12 if rain > wet else 0.009))
	previous_time = cycle.elapsed
	previous_mode = mode
	condition = "Clear"
	if thunder:
		condition = "Thunderstorm"
	elif rain > 0.04:
		condition = "Rain"
	elif mist > 0.04:
		condition = "Morning mist" if mode == "Automatic" else "Fog"
	elif heat > 0.04:
		condition = "Heat haze"
	elif cloud > 0.2:
		condition = "Overcast"

func update_flash(seconds: float, enabled: bool) -> float:
	if not enabled or not thunder:
		strike_time = -1.0
		flash = 0.0
	elif strike_time < 0.0:
		strike_time = seconds+5.0
	elif seconds >= strike_time:
		flash = 1.0-smoothstep(0.0,0.48,seconds-strike_time)
		if flash == 0.0:
			strike_time = seconds+19.0+9.0*(1.0+sin(seconds*0.417))
	return flash
