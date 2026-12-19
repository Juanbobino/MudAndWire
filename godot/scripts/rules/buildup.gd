class_name Buildup
extends RefCounted
## The enemy's build-up before an assault. The rate of attacks is unchanged
## (Combat.ai still keeps the clock); what this adds is the last hours before
## one: men gathering in their support trench, ladders going up against the
## parapet, gaps cut in their own wire, and on a day with the wind behind
## them, gas cylinders carried forward.
##
## None of it is seen unless someone goes and looks. A night patrol, a scout
## raid, a friendly aerial observer or an observation post in the front line
## can learn of it, each with its own precision. Once it is known:
## - the signs are pencilled on the map (BuildupMarks);
## - the expected hour stands in the status line;
## - the company stands to before they come, and holds stand-to through it;
## - the ranging-shell warning lasts longer;
## - masks are ready if gas was reported;
## - our shells that land in their assembly can break it up and put the attack back.
## Unscouted, the attack lands as it always did: one ranging shell, then them.

## Real seconds before the assault that the preparations begin (15 game hours).
const LEAD := 600.0
## Ladders go up against their parapet over the last part of the build-up.
const LADDERS_AT := 0.5
## A known attack: stand-to this many real seconds before it is due.
const STAND_TO_LEAD := 120.0
## A known attack: the ranging-shell warning lasts this much longer.
const WARNED_BONUS := 30.0
## Shells in their assembly that break it up, and how far it is put back.
const DISRUPT_HITS := 2
const DISRUPT_REACH := 42.0
const POSTPONE := 300.0
const MAX_POSTPONE := 2
## How wide each source's estimate is (game minutes either side of the truth).
const ERROR := {"prisoner": 30.0, "patrol": 45.0, "raid": 90.0, "aerial": 90.0, "listening": 120.0, "post": 150.0}
const SOURCE := {"patrol": "Night reconnaissance patrol", "raid": "Night-raid scout", "listening": "Listening post",
	"aerial": "Friendly aerial observer", "post": "Observation post", "prisoner": "Prisoner interrogation"}
## The observation post looks every POST_LOOK seconds once ladders are up.
const POST_LOOK := 60.0
const POST_CHANCE := 0.5
## The chance the assault opens with gas when the wind is behind them.
const GAS_CHANCE := 0.45
## Readied masks protect this much better (capped).
const MASKS_READY := 1.25
## Game minutes per real second on a quiet day (Game.tick).
const MINUTES := 1.5

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.buildup = null


func active() -> bool:
	return G.get("buildup") != null


func known() -> bool:
	return active() and G.buildup.known


## Real seconds until the enemy goes over, as the AI's clock stands now.
func time_left() -> float:
	var A: Dictionary = G.ai
	if G.F < 0 or G.F >= G.trenches.size():
		return INF
	var warn: float = (55.0 if G.trenches[G.F].op else 35.0) + (WARNED_BONUS if known() else 0.0)
	if A.phase == "warned":
		return maxf(0.0, A.timer)
	var level: Dictionary = Config.DIFFICULTY_LEVELS[G.difficulty]
	return maxf(0.0, A.timer - 6.0) / maxf(0.01, float(level.enemyRate)) + warn


func _ready_men() -> Array:
	return Game.in_t(G.F + 1, 1).filter(func(s): return s.role == "line" and not s.wounded)


## Every frame.
func step(dt: float) -> void:
	if G.result != "" or G.F < 0 or G.F + 1 > 5:
		G.buildup = null
		return
	var b = G.get("buildup")
	if b == null:
		if G.assault[1] == null and (G.ai.phase == "warned" or time_left() <= LEAD):
			begin()
		return
	if b.front != G.F:
		G.buildup = null
		return
	if b.launched:
		return
	# The clock was put right back (a long hold-over): the preparations lapse.
	if G.ai.phase == "wait" and time_left() > LEAD + POSTPONE * MAX_POSTPONE + 200.0:
		G.buildup = null
		return
	if not b.ladders and time_left() <= LEAD * LADDERS_AT:
		b.ladders = true
	# A look that is still fresh sees what is going on over there.
	if not b.known and Game.raids.rear_revealed():
		learn("aerial" if float(G.get("rearSeenUntil", -1.0)) > G.seconds else "raid")
	b.nextLook -= dt
	if b.nextLook <= 0.0:
		b.nextLook = POST_LOOK
		var front: Dictionary = G.trenches[G.F]
		var watch: bool = Game.in_t(G.F, 0).any(func(s): return not s.wounded and s.role in ["line", "mg"])
		if b.ladders and front.op and watch and not Game.is_night() and Game.rng.randf() < POST_CHANCE:
			learn("post")


## The enemy begins to prepare: where the signs stand is fixed now.
func begin() -> void:
	var gas: bool = G.dayCount >= 3 and G.wind == -1 and not Game.is_rain() and Game.rng.randf() < GAS_CHANCE
	var y := Game.rnd(150, 370)
	var t1: int = G.F + 1
	var signs: Array = [
		{"kind": "ladders", "x": Game.trench_x_at(t1, y - 30.0) + 6.0, "y": y - 30.0},
		{"kind": "wire", "x": Game.trench_x_at(t1, y + 20.0) - 34.0, "y": y + 20.0},
	]
	if gas:
		signs.append({"kind": "gas", "x": Game.trench_x_at(t1, y + 55.0) + 4.0, "y": y + 55.0})
	if t1 + 1 <= 5:
		var ay := y + Game.rnd(-40, 40)
		signs.append({"kind": "assembly", "x": Game.trench_x_at(t1 + 1, ay), "y": ay})
	G.buildup = {
		"front": G.F, "startedAt": G.seconds, "gas": gas, "ladders": false, "launched": false,
		"known": false, "source": "", "error": 0.0, "from": 0.0, "to": 0.0, "men": 0,
		"hits": 0, "postponed": 0, "signs": signs, "nextLook": POST_LOOK, "masks": false,
	}


## Someone has seen the preparations. A better source narrows the window.
func learn(source: String) -> bool:
	var b = G.get("buildup")
	if b == null or b.launched:
		return false
	var err: float = ERROR.get(source, 150.0)
	if b.known and err >= b.error:
		return false
	b.known = true
	b.source = source
	b.error = err
	_set_window()
	# The wave they can send (Combat.ai), as an estimate.
	var level: Dictionary = Config.DIFFICULTY_LEVELS[G.difficulty]
	var n: int = maxi(int(level.enemyMin), ceili(_ready_men().size() * float(level.enemyShare)))
	b.men = maxi(1, roundi(n * Game.rnd(0.8, 1.25)))
	var what: Array = ["men gathering in their support trench" if b.signs.any(func(s): return s.kind == "assembly") else "men gathering in their front line"]
	if b.ladders:
		what.append("ladders up against the parapet")
	what.append("gaps cut in their own wire")
	if b.gas:
		what.append("gas cylinders carried forward")
	Game.raids.intelligence({
		"source": SOURCE.get(source, "Observers"), "reliability": "Probable" if source != "post" else "Confirmed",
		"text": "The enemy is preparing an assault on your %s: %s. About %d men." % [Game.tn(G.F), ", ".join(what), b.men],
		"timing": "between %s and %s" % [clock(b.from), clock(b.to)],
		"minDays": 0, "maxDays": 1, "key": "buildup:%d:%s" % [int(b.startedAt), source],
	})
	Game.toast("Attack expected %s–%s" % [clock(b.from), clock(b.to)])
	return true


## The window the last report gave, around the real hour of the assault.
func _set_window() -> void:
	var b: Dictionary = G.buildup
	var due: float = G.dayCount * 1440.0 + G.dayMinute + time_left() * MINUTES
	# Not centred exactly on the truth: a report is an estimate.
	var lean: float = Game.rnd(-0.5, 0.5) * b.error
	b.from = snappedf(due + lean - b.error, 10.0)
	b.to = snappedf(due + lean + b.error, 10.0)


## An absolute game minute as a clock time.
static func clock(minute: float) -> String:
	var m := int(fposmod(minute, 1440.0))
	return "%02d:%02d" % [m / 60, m % 60]


## What the status line says, or "" when nothing is known.
func expected_text() -> String:
	if not known() or G.buildup.launched:
		return ""
	return "ATTACK EXPECTED %s–%s%s" % [clock(G.buildup.from), clock(G.buildup.to), " · GAS" if G.buildup.gas else ""]


## The signs on the map, as they are known (BuildupMarks).
func marks() -> Array:
	if not known() or G.buildup.launched:
		return []
	var b: Dictionary = G.buildup
	var out: Array = []
	for s in b.signs:
		if s.kind == "ladders" and not b.ladders:
			continue
		var label: String = {"ladders": "LADDERS", "wire": "WIRE GAPS", "gas": "GAS CYLINDERS",
			"assembly": "ASSEMBLY ~%d" % b.men}.get(s.kind, "")
		out.append({"kind": s.kind, "label": label, "x": s.x, "y": s.y})
	return out


## A known attack: the company stands to before it, and through it.
func stand_to() -> bool:
	if not known() or G.F < 0:
		return false
	return G.buildup.launched or time_left() <= STAND_TO_LEAD


func warned_bonus() -> float:
	return WARNED_BONUS if known() else 0.0


## The ranging shell is going over (Combat.ai): gas, if they planned it and
## the wind still serves. Masks are on in time if the gas was reported.
func on_warned() -> void:
	var b = G.get("buildup")
	if b == null:
		return
	if b.known:
		Game.msg("The ranging shell lands as the scouts said it would. The company is on the fire-step, waiting for them.")
	if not b.gas or G.wind != -1 or Game.is_rain():
		return
	b.masks = b.known
	for i in 2:
		var y := Game.rnd(160, 360)
		Game.artillery.fire(Game.artillery._enemy_shell(Config.XS[G.F] + Game.rnd(15, 45), y, {"y": y, "kind": "ground", "idx": G.F, "gas": true}))
	Game.msg("Gas shells come over ahead of the assault. %s" % ("Masks were readied on the scouts' warning." if b.masks \
		else "Masks are %d%% serviceable." % roundi(G.sides[0].gasMasks)))
	Game.toast("GAS ALARM · masks on")


## The assault has gone in (Combat.ai).
func on_launch() -> void:
	if G.get("buildup") != null:
		G.buildup.launched = true


## The assault is over (Combat.end_assault).
func on_assault_end() -> void:
	G.buildup = null


## Gas protection for our side is better with masks already on.
func mask_factor(side: int) -> float:
	return MASKS_READY if side == 0 and active() and G.buildup.masks else 1.0


## One of our shells landed (Artillery.impact): among their assembly or the
## trench they will go from, enough of them break it up and put it back.
func shell_landed(x: float, y: float) -> void:
	var b = G.get("buildup")
	if b == null or b.launched or G.assault[1] != null:
		return
	var near := false
	for t in [G.F + 1, G.F + 2]:
		if t <= 5 and absf(x - Game.trench_x_at(t, y)) <= DISRUPT_REACH:
			near = true
	if not near:
		return
	b.hits += 1
	if b.hits < DISRUPT_HITS:
		return
	b.hits = 0
	if b.postponed >= MAX_POSTPONE:
		Game.msg("Shells burst among them again, but the enemy has dug in its assembly. They will come regardless.")
		return
	b.postponed += 1
	var level: Dictionary = Config.DIFFICULTY_LEVELS[G.difficulty]
	if G.ai.phase == "warned":
		G.ai.phase = "wait"
		G.ai.timer = 6.0 + POSTPONE * float(level.enemyRate)
	else:
		G.ai.timer += POSTPONE * float(level.enemyRate)
	b.ladders = false
	if b.known:
		_set_window()
	Game.msg("Our shells burst in the enemy's assembly. The attack is broken up; they must gather again.%s" % (
		" New estimate: between %s and %s." % [clock(b.from), clock(b.to)] if b.known else ""))
	Game.toast("Enemy assembly broken up")
