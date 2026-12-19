extends RefCounted
## Gameplay-only vitals. All rates are measured in simulation seconds/blocks.
const MAX_HEALTH := 20.0
const MAX_HUNGER := 20.0
const SPRINT_MIN := 4.0
const REGEN_MIN := 15.0
const EAT_SECONDS := 0.85
var health := MAX_HEALTH
var hunger := MAX_HUNGER
var dead := false
var regen_clock := 0.0
var starvation_clock := 0.0
var fall_peak := -INF

func reset() -> void:
	health = MAX_HEALTH
	hunger = MAX_HUNGER
	dead = false
	regen_clock = 0.0
	starvation_clock = 0.0
	fall_peak = -INF

func damage(amount: float) -> bool:
	if dead or amount <= 0.0:
		return false
	health = maxf(0.0, health - amount)
	dead = health <= 0.0
	return true

func eat(amount: float) -> bool:
	if dead or hunger >= MAX_HUNGER or amount <= 0.0:
		return false
	hunger = minf(MAX_HUNGER, hunger + amount)
	starvation_clock = 0.0
	return true

func tick(delta: float, moved: float, sprinting: bool, jumped: bool) -> void:
	if dead:
		return
	hunger = maxf(0.0, hunger - 0.022 * delta - moved * (0.07 if sprinting else 0.018) - (0.15 if jumped else 0.0))
	if hunger >= REGEN_MIN and health < MAX_HEALTH:
		regen_clock += delta
		while regen_clock >= 3.0 and hunger >= REGEN_MIN and health < MAX_HEALTH:
			regen_clock -= 3.0
			health = minf(MAX_HEALTH, health + 1.0)
			hunger = maxf(0.0, hunger - 0.6)
	else:
		regen_clock = 0.0
	if hunger <= 0.0:
		starvation_clock += delta
		while starvation_clock >= 4.0 and not dead:
			starvation_clock -= 4.0
			damage(1.0)
	else:
		starvation_clock = 0.0

func fall_step(start_y: float, end_y: float, was_grounded: bool, landed: bool, water: bool) -> float:
	if dead or water:
		fall_peak = -INF
		return 0.0
	if was_grounded or is_inf(fall_peak):
		fall_peak = start_y
	fall_peak = maxf(fall_peak, end_y)
	if not landed:
		return 0.0
	var distance := fall_peak - end_y
	fall_peak = -INF
	return float(maxi(0, ceili(distance - 3.0001))) * 2.0
