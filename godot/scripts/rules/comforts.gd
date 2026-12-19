class_name Comforts
extends RefCounted
## What keeps a man going between attacks: his food and his post.
##
## Rations: the captain sets the scale. Half rations stretch the stores but
## leave every man hungrier each morning; full rations are the usual issue;
## full rations with a tot of rum at dawn stand-to cost two more rations a
## day and lift every man. The hot meal that comes up at dusk cheers the men
## it reaches; a trench cut off from the rear eats cold bully beef instead.
##
## Letters: the post comes up every third day. Each man may get a letter or
## a parcel, which lifts him; now and then it brings bad news, which hits
## him hard. A man who has had no word from home for many days grows low.

const SCALES := {
	"half": {"label": "Half rations", "use": 0.55, "note": "Stores last almost twice as long; every man loses 4 morale each morning."},
	"full": {"label": "Full rations", "use": 1.0, "note": "The normal issue."},
	"rum": {"label": "Full rations and rum", "use": 1.0, "note": "A tot of rum at dawn stand-to: every man +3 morale, 2 rations a day."},
}
const SCALE_ORDER: Array[String] = ["half", "full", "rum"]
const HALF_MORALE := -4.0
const RUM_MORALE := 3.0
const RUM_COST := 2.0
## The hot meal at dusk (18:00), and the cold one in a cut-off trench.
const MEAL_MINUTE := 1080.0
const MEAL_MORALE := 2.0
const COLD_MORALE := -2.0
## The post: chance each man has mail, and that it is bad news.
const MAIL_CHANCE := 0.4
const BAD_NEWS := 0.15
const LETTER_MORALE := 6.0
const BAD_MORALE := -10.0
## Days without word from home before a man grows low, and what it costs a day.
const NO_WORD_DAYS := 9
const NO_WORD_MORALE := -2.0

const BAD_LETTERS: Array[String] = [
	"a letter telling him his brother has been killed at Ypres",
	"word that his mother is gravely ill and asking for him",
	"a short letter from his wife, who has not written in weeks and does not say why",
	"news that the family has been turned out of their rooms for the rent",
	"a letter from his sweetheart breaking it off",
	"word that his best pal from the mill went down with his ship at Jutland",
]

var G: Dictionary:
	get:
		return Game.G


func init_state() -> void:
	G.rationScale = "full"
	G.lastMealDay = 0


func scale() -> String:
	return String(G.get("rationScale", "full"))


## Consumption multiplier for Command.ration_rate().
func use_factor() -> float:
	return float(SCALES.get(scale(), SCALES.full).use)


func set_scale(key: String) -> void:
	if not SCALES.has(key) or key == scale():
		return
	G.rationScale = key
	Game.msg("Rations: %s from now on. %s" % [SCALES[key].label.to_lower(), SCALES[key].note])


func _men() -> Array:
	return G.men.filter(func(s): return s.alive and s.side == 0 and s.role != "recon")


static func _lift(s: Dictionary, amount: float) -> void:
	s.morale = clampf(float(s.morale) + amount, 0.0, 100.0)


# ---------- rations ----------

## Every morning (Command.campaign_morning): half rations bite, rum warms.
func dawn() -> void:
	var men := _men()
	match scale():
		"half":
			for s in men:
				_lift(s, HALF_MORALE)
			Game.msg("Another morning on half rations. The men are hungry, and short-tempered with it.")
		"rum":
			if G.sides[0].rations >= RUM_COST:
				Game.command.ration_change(-RUM_COST, "Rum issue")
				for s in men:
					_lift(s, RUM_MORALE)
				Game.msg("The rum jar comes round at stand-to. A tot each, and the cold goes out of the men a little.")
			else:
				Game.msg("No rum this morning: the stores are too low to spare it.")
	no_word_dawn()


## Every frame (Command.step): the hot meal goes up at dusk.
func step() -> void:
	if G.result != "" or G.F < 0:
		return
	if G.dayMinute < MEAL_MINUTE or int(G.get("lastMealDay", 0)) == G.dayCount:
		return
	G.lastMealDay = G.dayCount
	if G.sides[0].rations <= 0.0 or G.hunger > 0.0:
		return
	var cold := 0
	var hot := 0
	for s in _men():
		if s.t >= 0 and s.t <= G.F and Game.combat.isolated(s.t):
			_lift(s, COLD_MORALE)
			cold += 1
		elif scale() != "half":
			_lift(s, MEAL_MORALE)
			hot += 1
	if hot > 0:
		Game.msg("The ration party brings the hot meal up in dixies. Stew and tea, still warm.")
	if cold > 0:
		Game.msg("The route forward is cut: %d men in the line eat cold bully beef and biscuit again." % cold)


# ---------- letters ----------

## The post comes up (Campaign.dawn_post, every third day).
func post() -> void:
	var good: Array = []
	var bad: Array = []
	for s in _men():
		if Game.rng.randf() >= MAIL_CHANCE:
			continue
		s.lastLetter = G.dayCount
		if Game.rng.randf() < BAD_NEWS:
			s.letter = Game.pick(BAD_LETTERS)
			_lift(s, BAD_MORALE)
			bad.append(s)
		else:
			s.letter = Game.pick(Campaign.LETTERS)
			_lift(s, LETTER_MORALE)
			good.append(s)
		G.mail.push_front({"day": G.dayCount, "text": "%s has %s." % [Game.combat.label(s), s.letter], "bad": bad.has(s)})
	if not good.is_empty():
		G.sides[0].morale = clampf(G.sides[0].morale + 1, 0, 100)
	if good.is_empty() and bad.is_empty():
		Game.msg("The post comes up with the rations, but there is nothing for anyone this time.")
		return
	var text := "The post comes up with the rations: %d %s word from home." % [good.size() + bad.size(), "man has" if good.size() + bad.size() == 1 else "men have"]
	for s in bad:
		text += " %s has %s." % [Game.combat.label(s), s.letter]
	Game.msg(text)


## Every morning: a man with no word from home for many days grows low.
func no_word_dawn() -> void:
	var low := 0
	for s in _men():
		if G.dayCount - int(s.get("lastLetter", s.get("joinedDay", 1))) >= NO_WORD_DAYS:
			_lift(s, NO_WORD_MORALE)
			low += 1
	if low >= 3 and G.dayCount % 3 == 1:
		Game.msg("%d men have had no word from home in over a week. They have stopped asking when the post is due." % low)
