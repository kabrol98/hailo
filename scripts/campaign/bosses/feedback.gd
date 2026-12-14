extends RefCounted
## Last short burst of confirmed damage, owned by the encounter. Holds no
## reference to a part that may be freed on the same physics tick.
var kind := ""
var amount := 0.0
var index := -1
var remaining := 0.0
var broken := false


func tick(delta: float) -> void:
	remaining = maxf(0, remaining - delta)


func record(target: String, damage: float, health := INF, part := -1) -> void:
	var actual := clampf(damage, 0, maxf(health, 0))
	if actual <= 0:
		# An explosion can hit an exposed part and its invulnerable parent.
		# Keep the positive result if the blocked contact arrived last.
		if remaining > 0.58 and amount > 0:
			return
		target = "blocked"
	if remaining > 0.47 and kind == target and index == part:
		amount += actual
	else:
		amount = actual
	kind = target
	index = part
	broken = part >= 0 and actual >= health
	remaining = 0.65


func label() -> String:
	if kind == "blocked":
		return "BLOCKED"
	var number := str(roundi(amount)) if is_equal_approx(amount, roundf(amount)) else "%.1f" % amount
	if kind == "regen":
		return "−" + number + "%   REGEN"
	var name := "REDUCED" if kind == "armour" else kind.to_upper()
	return "−" + number + " HP   " + name + (" BROKEN" if broken else "")
