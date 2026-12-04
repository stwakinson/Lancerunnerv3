extends RefCounted
## Analytical title-screen lane motion; no gameplay simulation or saved state.

const APPROACH_LENGTH := 76.0
const DEPARTURE_LENGTH := 90.0
const RAMP_SECONDS := 1.35

var entry: Vector3
var axis: Vector3
var length: float
var normal_speed: float
var highway_speed: float
var ramp_seconds: float
var ramp_distance: float
var approach_seconds: float
var cruise_seconds: float
var departure_seconds: float
var cycle_seconds: float


func configure(start: Vector3, finish: Vector3, speed: float) -> void:
	entry = start
	axis = start.direction_to(finish)
	length = start.distance_to(finish)
	normal_speed = speed
	highway_speed = speed * 10.0
	ramp_seconds = minf(RAMP_SECONDS, length / (normal_speed + highway_speed) * 0.8)
	ramp_distance = (normal_speed + highway_speed) * ramp_seconds * 0.5
	approach_seconds = APPROACH_LENGTH / normal_speed
	cruise_seconds = (length - ramp_distance * 2.0) / highway_speed
	departure_seconds = DEPARTURE_LENGTH / normal_speed
	cycle_seconds = approach_seconds + ramp_seconds * 2.0 + cruise_seconds + departure_seconds


func _ramp_integral(time: float) -> float:
	var u: float = clampf(time / ramp_seconds, 0.0, 1.0)
	return ramp_seconds * (u * u * u - 0.5 * u * u * u * u)


func sample(time: float) -> Dictionary:
	var clock: float = fposmod(time, cycle_seconds)
	var along: float
	var speed: float
	var phase: String
	var stage_time: float = clock
	if stage_time < approach_seconds:
		along = -APPROACH_LENGTH + normal_speed * stage_time
		speed = normal_speed
		phase = "approach"
	else:
		stage_time -= approach_seconds
		if stage_time < ramp_seconds:
			var u: float = stage_time / ramp_seconds
			along = normal_speed * stage_time + (highway_speed - normal_speed) * _ramp_integral(stage_time)
			speed = lerpf(normal_speed, highway_speed, u * u * (3.0 - 2.0 * u))
			phase = "capturing"
		else:
			stage_time -= ramp_seconds
			if stage_time < cruise_seconds:
				along = ramp_distance + highway_speed * stage_time
				speed = highway_speed
				phase = "cruising"
			else:
				stage_time -= cruise_seconds
				if stage_time < ramp_seconds:
					var u: float = stage_time / ramp_seconds
					along = length - ramp_distance + highway_speed * stage_time - (highway_speed - normal_speed) * _ramp_integral(stage_time)
					speed = lerpf(highway_speed, normal_speed, u * u * (3.0 - 2.0 * u))
					phase = "exiting"
				else:
					stage_time -= ramp_seconds
					along = length + normal_speed * stage_time
					speed = normal_speed
					phase = "departure"
	var opacity: float = smoothstep(0.0, 0.7, clock) * smoothstep(0.0, 0.7, cycle_seconds - clock)
	return {"position": entry + axis * along, "direction": axis, "along": along,
		"speed": speed, "normal_speed": normal_speed, "highway_speed": highway_speed,
		"phase": phase, "cruising": phase == "cruising", "captured": phase in ["capturing", "cruising", "exiting"], "opacity": opacity,
		"travel_phase": clock / cycle_seconds}
