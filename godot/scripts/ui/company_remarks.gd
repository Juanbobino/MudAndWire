class_name CompanyRemarks
extends RefCounted
## What the men say when the captain picks them out: a short line that follows
## the morale of the man, or the average of a trench, with cooldowns so clicks
## never become chatter. Ports the mood notes of remarks-and-radio.js
## (MW_MORALE_LINES, mwChooseMoodNote).

const LINES := {
	"low": ["I don't want to die, sir.", "I'm scared.", "How much longer can we hold?", "I'd give anything for a quiet night."],
	"steady": ["Still here, sir.", "We could use a spell off the line.", "We'll do what we can.", "Mind the men, sir."],
	"high": ["We'll hold this bit, sir.", "Keep us supplied. We'll manage.", "I mean to get home.", "We're ready when you need us."],
}
const MOODS := {"low": "Worried", "steady": "Holding on", "high": "Determined"}
## MW_MOOD_TEXT, in milliseconds of real time.
const RESPONSE_CHANCE := 0.55
const COOLDOWN := 5000
const SELECTION_GAP := 1200
const SAME_SELECTION_COOLDOWN := 12000

## The note being shown: {key, kind, id, speaker, mood, line}, or null.
var note = null
var _game: Dictionary = {}
var _last_at := -1
var _last_attempt := -1
var _last_by_key := {}
var _last_line := ""
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_random.randomize()


static func band(morale: float) -> String:
	return "low" if morale < 30 else ("steady" if morale < 65 else "high")


## A target for a click on one soldier or on a trench's flag, or {}.
static func target(kind: String, id: int) -> Dictionary:
	var G := Game.G
	if G.is_empty() or G.result != "":
		return {}
	if kind == "soldier":
		var s = Game.by_id(id)
		if s == null or not s.alive or s.side != 0:
			return {}
		return {"kind": kind, "id": id, "morale": Game.soldier_morale(s), "speaker": Game.combat.label(s)}
	if id < 0 or id > G.F:
		return {}
	var men: Array = Game.in_t(id, 0)
	if men.is_empty():
		return {}
	var sum := 0.0
	for s in men:
		sum += Game.soldier_morale(s)
	return {"kind": kind, "id": id, "morale": sum / men.size(), "speaker": "From the " + Game.tn(id)}


## Ports mwChooseMoodNote(): may pick a new line for this target.
func choose(t: Dictionary, now := -1) -> void:
	if now < 0:
		now = Time.get_ticks_msec()
	if not is_same(_game, Game.G):
		_game = Game.G
		_last_at = -1
		_last_attempt = -1
		_last_by_key.clear()
		_last_line = ""
		note = null
	if t.is_empty():
		note = null
		return
	var key := "%s:%d" % [t.kind, t.id]
	var same: bool = note != null and note.key == key
	if _last_attempt >= 0 and now - _last_attempt < SELECTION_GAP:
		return
	if (_last_at >= 0 and now - _last_at < COOLDOWN) or (_last_by_key.has(key) and now - _last_by_key[key] < SAME_SELECTION_COOLDOWN):
		return
	_last_attempt = now
	# The first selection always speaks; later ones only sometimes.
	if _last_at >= 0 and _random.randf() >= RESPONSE_CHANCE:
		if not same:
			note = null
		return
	var b := band(t.morale)
	var choices: Array = LINES[b].filter(func(l): return l != _last_line)
	var line: String = choices[_random.randi_range(0, choices.size() - 1)]
	_last_at = now
	_last_by_key[key] = now
	_last_line = line
	note = {"key": key, "kind": t.kind, "id": t.id, "speaker": t.speaker, "mood": MOODS[b], "line": line}


## Ports mwMoodTargetMatches(): the note stays only while its target is selected.
func matches_selection() -> bool:
	if note == null or Game.G.is_empty() or Game.G.result != "":
		return false
	var sel: Array = Game.G.selection
	if note.kind == "soldier":
		return sel.size() == 1 and sel[0] == note.id
	var men := Game.selected_men()
	return not men.is_empty() and men.all(func(s): return s.t == note.id)


func text() -> String:
	return "%s · %s\n“%s”" % [note.speaker, note.mood, note.line] if matches_selection() else ""
