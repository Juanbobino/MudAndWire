class_name Standing
extends RefCounted
## The captain's standing with Battalion, and the binding orders it sends.
##
## Standing runs 0–100 and starts at 50. Orders met, attacks thrown back and
## ground taken raise it; orders missed, trenches lost and weekly orders
## failed lower it. At 0 the captain is relieved of command: the game is lost,
## whatever the state of the line.
##
## A Battalion dispatch carries one order with a hard deadline. It must be
## acknowledged at the officers' tent; left unanswered it binds anyway, and
## the silence is noted. An order can be protested once: Battalion may
## withdraw it, at a smaller cost than failing it, or refuse and hold you to it.
## A failed attack order comes back harsher: attack again, sooner.

const START := 50.0
const MAX := 100.0
## Below this, a warning that questions are being asked.
const WARN := 25.0
## Changes for results that are not orders.
const REPULSE := 3.0
const CAPTURE := 5.0
const TRENCH_LOST := -8.0
const WEEKLY_MET := 4.0
const WEEKLY_MISSED := -5.0
const UNANSWERED := -5.0
## A protest: what it costs, and the chance Battalion withdraws the order.
const PROTEST_ACCEPTED := -6.0
const PROTEST_REFUSED := -3.0
const PROTEST_CHANCE := {"capture": 0.55, "raid": 0.5}
const PROTEST_DEFAULT := 0.35

## The orders. days: deadline at 06:00 that many days on (0 = same time tomorrow).
const ORDERS := {
	"capture": {"days": 2, "gain": 12.0, "loss": -15.0, "reward": {"ammo": 8}, "rewardText": "+8 munitions"},
	"raid": {"days": 2, "gain": 8.0, "loss": -10.0, "reward": {"ammo": 3}, "rewardText": "+3 munitions"},
	"recon": {"days": 2, "gain": 8.0, "loss": -10.0, "reward": {"rations": 3}, "rewardText": "+3 rations"},
	"hold": {"days": 2, "gain": 6.0, "loss": -15.0, "reward": {"rations": 5}, "rewardText": "+5 rations"},
	"wire": {"days": 0, "gain": 6.0, "loss": -8.0, "reward": {"ammo": 2}, "rewardText": "+2 munitions"},
	"op": {"days": 0, "gain": 6.0, "loss": -8.0, "reward": {"ammo": 2}, "rewardText": "+2 munitions"},
}
const WIRE_TARGET := 90.0

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.standing = START
	G.battalionOrder = null
	G.ordersHistory = []


func value() -> float:
	return float(G.get("standing", START))


## Raises or lowers standing; at 0 the captain is relieved.
func change(amount: float, reason: String) -> void:
	if G.result != "" or amount == 0.0:
		return
	var before := value()
	G.standing = clampf(before + amount, 0.0, MAX)
	if G.standing <= 0.0:
		G.endTitle = "RELIEVED OF COMMAND"
		Game.finish("Relieved of command. %sBattalion has lost all confidence in you. A staff car takes you back to the base depot that night; another captain has the company by morning, and the men you leave behind will not be told why." % (reason + " " if reason != "" else ""), false)
		return
	if before > WARN and G.standing <= WARN:
		Game.msg("A staff officer has been asking questions about you at Battalion. One more failure may cost you the company.")
		Game.toast("Battalion standing is low")


## Absolute game minute now.
func now() -> float:
	return G.dayCount * 1440.0 + G.dayMinute


func order() -> Variant:
	return G.get("battalionOrder")


# ---------- choosing and issuing ----------

## The order Battalion sends next, from what the sector allows.
func pick_type() -> String:
	var choices: Array = ["raid", "recon", "hold"]
	if G.F >= 0 and G.F < 5:
		choices.append("capture")
		choices.append("capture")
	if G.F >= 0:
		var front: Dictionary = G.trenches[G.F]
		if front.wire < WIRE_TARGET - 10.0:
			choices.append("wire")
		if not front.op:
			choices.append("op")
	return Game.pick(choices)


## The wording of an order of a type, as it stands now.
func describe(type: String, target: int) -> Dictionary:
	var name: String = Config.TN[clampi(target, 0, 5)]
	match type:
		"capture":
			return {"title": "Take the %s" % name, "detail": "Assault from your front line and hold the %s. Battalion does not ask what it will cost." % name}
		"raid":
			return {"title": "Carry out a night raid", "detail": "Complete any raid task on the enemy line and bring the party back."}
		"recon":
			return {"title": "Report on the enemy's intentions", "detail": "Bring back observations of the enemy line: a night patrol's report or a scout raid's."}
		"hold":
			return {"title": "Hold the %s" % name, "detail": "Do not give up a yard. The %s must still be yours when the order runs out." % name}
		"wire":
			return {"title": "Wire the %s" % name, "detail": "Bring the entanglement in front of the %s up to %d%%." % [name, roundi(WIRE_TARGET)]}
		"op":
			return {"title": "Build an observation post in the %s" % name, "detail": "Battalion wants eyes on the enemy line from the %s." % name}
	return {"title": type.capitalize(), "detail": ""}


## The dispatch arrives: an order awaiting acknowledgement.
func dispatch(type: String, renewed := false) -> Dictionary:
	var target: int = G.F + 1 if type == "capture" else G.F
	var spec: Dictionary = ORDERS[type]
	var day: int = G.dayCount + int(spec.days)
	var due: float = day * 1440.0 + 360.0 if int(spec.days) > 0 else now() + 1440.0
	if renewed:
		# Harsher: again, and sooner.
		due = (G.dayCount + 1) * 1440.0 + 360.0
	var words := describe(type, target)
	var o := {
		"type": type, "target": target, "title": words.title, "detail": words.detail,
		"issued": now(), "due": due, "status": "dispatched", "protested": false, "renewed": renewed,
		"gain": spec.gain, "loss": spec.loss, "reward": spec.reward, "rewardText": spec.rewardText,
		"ackBy": G.seconds + 240.0,
	}
	G.battalionOrder = o
	G.calendarEvents.append({"day": int(floor(due / 1440.0)), "type": "orderDue", "status": "ordered", "title": o.title})
	return o


## The captain acknowledges the order: it binds.
func acknowledge() -> void:
	var o = order()
	if o == null or o.status != "dispatched":
		return
	o.status = "active"
	Game.msg("You acknowledge the order: %s, by %s." % [o.title, due_text(o)])


## The captain protests the order, once.
func protest() -> String:
	var o = order()
	if o == null or o.protested or not o.status in ["dispatched", "active"]:
		return ""
	o.protested = true
	if Game.rng.randf() < float(PROTEST_CHANCE.get(o.type, PROTEST_DEFAULT)):
		_close(o, "withdrawn")
		change(PROTEST_ACCEPTED, "")
		Game.msg("Battalion withdraws the order after your protest: %s. Your objection has been noted on your file." % o.title)
		return "withdrawn"
	o.status = "active"
	change(PROTEST_REFUSED, "")
	Game.msg("Battalion refuses your protest. The order stands: %s, by %s." % [o.title, due_text(o)])
	return "refused"


# ---------- keeping the order ----------

## Every frame.
func step(_dt: float) -> void:
	if G.result != "":
		return
	var o = order()
	if o == null:
		return
	if o.status == "dispatched" and G.seconds >= o.ackBy:
		o.status = "active"
		change(UNANSWERED, "")
		G.sides[0].morale = clampf(G.sides[0].morale - 4, 0, 100)
		Game.msg("The battalion order went unanswered. Battalion takes your silence as acceptance: %s, by %s." % [o.title, due_text(o)])
	if not o.status in ["dispatched", "active"]:
		return
	match o.type:
		"capture":
			if G.F >= o.target:
				succeed(o)
		"wire":
			if G.F >= 0 and G.trenches[mini(o.target, G.F)].wire >= WIRE_TARGET:
				succeed(o)
		"op":
			if G.F >= 0 and G.trenches[mini(o.target, G.F)].op:
				succeed(o)
	if order() == null or now() < o.due:
		return
	if o.type == "hold" and G.F >= o.target:
		succeed(o)
	else:
		fail(o)


func succeed(o: Dictionary) -> void:
	_close(o, "met")
	var r: Dictionary = o.reward
	if r.has("ammo"):
		G.sides[0].ammo += int(r.ammo)
	if r.has("rations"):
		Game.command.ration_change(float(r.rations), "Battalion order reward")
	change(o.gain, "")
	Game.msg("Battalion order met: %s. Battalion is satisfied. %s sent up." % [o.title, o.rewardText])
	Game.toast("Order met · standing +%d" % roundi(o.gain))


func fail(o: Dictionary) -> void:
	_close(o, "failed")
	Game.toast("Order failed · standing %d" % roundi(o.loss))
	var cut := "Rations for the company are cut by four as a mark of Battalion's displeasure."
	Game.command.ration_change(-4.0, "Battalion displeasure")
	if o.type == "capture" and not o.renewed and G.F >= 0 and G.F < 5:
		Game.msg("Battalion order failed: %s. %s The order is renewed: you will attack again before dawn tomorrow, with what you have." % [o.title, cut])
		change(o.loss, "The attack you were ordered to make was never pressed home.")
		if G.result == "":
			var renewed := dispatch("capture", true)
			renewed.status = "active"
		return
	Game.msg("Battalion order failed: %s. %s" % [o.title, cut])
	change(o.loss, "You failed to carry out Battalion's orders.")


func _close(o: Dictionary, status: String) -> void:
	o.status = status
	o.closedAt = now()
	if not G.has("ordersHistory"):
		G.ordersHistory = []
	G.ordersHistory.append(o)
	if G.ordersHistory.size() > 30:
		G.ordersHistory = G.ordersHistory.slice(G.ordersHistory.size() - 30)
	if order() == o:
		G.battalionOrder = null
	for e in G.calendarEvents:
		if e.type == "orderDue" and e.status == "ordered" and e.get("title", "") == o.title:
			e.status = {"met": "complete", "withdrawn": "cancelled"}.get(status, status)
			break


# ---------- results reported by the battle ----------

## A raid task done (Campaign.on_raid_task).
func on_raid() -> void:
	var o = order()
	if o != null and o.type == "raid" and o.status in ["dispatched", "active"]:
		succeed(o)


## Our men brought back observations (a patrol report or scout raid).
func on_observations() -> void:
	var o = order()
	if o != null and o.type == "recon" and o.status in ["dispatched", "active"]:
		succeed(o)


## Captures, losses and repulses (Campaign.on_result).
func on_result(kind: String) -> void:
	match kind:
		"repulse":
			change(REPULSE, "")
		"capture":
			change(CAPTURE, "")
		"lost":
			var o = order()
			if o != null and o.type == "hold" and o.status in ["dispatched", "active"] and G.F < o.target:
				fail(o)
			change(TRENCH_LOST, "Ground was given up to the enemy.")


# ---------- the words ----------

func due_text(o: Dictionary) -> String:
	var minute := int(o.due)
	return "%s %02d:%02d" % [Command.date_text(minute / 1440), (minute % 1440) / 60, minute % 60]


## Game time left on the order, as "1d 4h" or "3h 20m".
func left_text(o: Dictionary) -> String:
	var left := maxi(0, int(o.due - now()))
	if left >= 1440:
		return "%dd %dh" % [left / 1440, (left % 1440) / 60]
	return "%dh %02dm" % [left / 60, left % 60]


## The HUD line: standing and the order in hand.
func hud_text() -> String:
	var text := "STANDING %d" % roundi(value())
	var o = order()
	if o == null:
		return text
	if o.status == "dispatched":
		return text + " · NEW ORDER: %s · acknowledge at the officers' tent" % o.title
	return text + " · ORDER: %s · %s left" % [o.title, left_text(o)]
