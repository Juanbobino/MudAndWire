class_name FieldTips
extends PanelContainer
## Short notes in a real game: each comes once, the first time the thing it
## speaks of happens (UserSettings.tips_seen). One at a time, top right under
## the clock; it waits for the fighting to end unless it is about the fighting.
## They can be turned off, or read all over again, from Settings.

const WIDTH := 330.0
## Seconds between two notes, how long one stays unread, and how often to look.
const GAP := 12.0
const STAY := 40.0
const LOOK := 0.5

## In order of urgency. `fight`: may be shown while men are fighting.
const TIPS := [
	{"id": "gas", "fight": true, "title": "Gas", "text": "It drifts with the wind. Masks protect the men while they are sound; have them serviced at the hospital, and move men out of the trench if the cloud stays."},
	{"id": "prisoners", "fight": true, "title": "Hands up", "text": "Send prisoners back and Battalion questions them. Shoot them and the men take it badly, and the enemy gives no quarter for a week."},
	{"id": "expected", "title": "They are preparing an attack", "text": "The top of the screen says when it should come. Bring men to the front, crew the gun, and shell the place where they gather: it can put them off."},
	{"id": "captured", "title": "A trench taken", "text": "It is not safe yet. Bring men and rounds forward, crew the gun and let them dig in, for they will try to take it back. You can attack again once it is dug in."},
	{"id": "gun", "title": "A machine gun lost", "text": "Click the wreck and have it rebuilt in Trench works. Until then keep more riflemen in that trench."},
	{"id": "wounded", "title": "Wounded", "text": "Badly hurt men are carried to the hospital in the camp; click it to see who is waiting. A man lying out in front needs a stretcher party: select men in the front line, then More."},
	{"id": "cut", "title": "A connection is broken", "text": "Men, food and wounded can hardly pass. Select men beside it, choose More, then Repair connection."},
	{"id": "works", "title": "A battered trench", "text": "A broken parapet hides nobody. Select men there and choose More, then Trench works, to repair it."},
	{"id": "rounds", "title": "Out of rounds", "text": "This man has nothing left to fire. Send him back to a trench with a rifle stock, and he fills his pouches there."},
	{"id": "order", "title": "An order from Battalion", "text": "Click the officers’ tent, then Reports, to acknowledge or protest it. Meet it and your standing rises. Fail too often and you lose the company."},
	{"id": "morale", "title": "Low spirits", "text": "Rest, hot food, letters and rum bring morale up; losses and hunger bring it down. If it gives out, men refuse orders, and in the end the company is lost."},
	{"id": "tired", "title": "Tired men", "text": "The front line is worn out. Click its flag and choose Rotate to swap them with rested men."},
	{"id": "food", "title": "Food is running low", "text": "Click the officers’ tent, then Support, to ask for rations; a wagon takes about two days. Under Reports you can put the men on smaller rations meanwhile."},
	{"id": "rats", "title": "Rats in the stores", "text": "They eat a little every day. Click the officers’ tent, then Reports, to order a rat hunt."},
	{"id": "night", "title": "Night", "text": "Two to four men from the front line can go out now. Select them, choose More, then Night raid or Night work. When a flare goes up, hold {raidGround}."},
	{"id": "water", "title": "Water in the trench", "text": "Men move slowly in it and the walls slump. Drainage, under Trench works, carries it off."},
	{"id": "marksman", "title": "An enemy marksman", "text": "He fires from a ruined house by day. Shell it until it falls, or click it after dark and send two men to clear it. You can put a man of your own in one too."},
	{"id": "rain", "title": "Heavy rain", "text": "Men walk and recover more slowly, and shells fall wider of the mark."},
	{"id": "fog", "title": "Fog", "text": "Nobody sees far, and the enemy likes to attack in it. Keep the front line manned."},
	{"id": "surplus", "title": "More men than places", "text": "Every trench is full. Click the officers’ tent, then More and Troop deployment, to decide what the new men do."},
	{"id": "journal", "title": "The Company Journal", "text": "{journal} opens it: what needs seeing to, who is worn out, what is known of the enemy, and guides to everything else."},
]

## The note on the screen now, or "".
var shown := ""
var _title: Label
var _text: Label
var _wait := GAP
var _left := 0.0
var _look := 0.0


func _ready() -> void:
	add_theme_stylebox_override("panel", UiTheme.box(Color(0.13, 0.13, 0.1, 0.95), Color("#8e895f"), 4, 14.0, 10.0))
	custom_minimum_size = Vector2(WIDTH, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	_title = UiTheme.text_label("", 15, UiTheme.HEADING, UiTheme.heading_font(), false)
	column.add_child(_title)
	_text = UiTheme.text_label("", 14, UiTheme.TEXT)
	_text.custom_minimum_size = Vector2(WIDTH - 28.0, 0)
	column.add_child(_text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var off := Button.new()
	off.text = "No more tips"
	off.flat = true
	off.focus_mode = Control.FOCUS_NONE
	off.pressed.connect(func():
		UserSettings.tips = false
		UserSettings.save()
		put_away())
	row.add_child(off)
	var got := UiTheme.make_button("Got it", "order", put_away)
	got.focus_mode = Control.FOCUS_NONE
	row.add_child(got)
	visible = false


func put_away() -> void:
	shown = ""
	visible = false
	_wait = GAP


## Every frame. `clear`: nothing else is being read.
func refresh(delta: float, clear: bool) -> void:
	if not UserSettings.tips or Game.G.get("tutorial", false) or Game.G.result != "":
		if shown != "":
			put_away()
		return
	visible = shown != "" and clear
	if not clear or not Game.G.running:
		return
	if shown != "":
		_left -= delta
		if _left <= 0.0:
			put_away()
		else:
			position = Vector2(get_viewport_rect().size.x - size.x - 12.0, 56.0)
		return
	_wait -= delta
	_look -= delta
	if _wait > 0.0 or _look > 0.0:
		return
	_look = LOOK
	var id := due()
	if id != "":
		_open(id)


func _open(id: String) -> void:
	for tip in TIPS:
		if tip.id == id:
			_title.text = tip.title
			_text.text = TutorialGuide.copy(tip.text)
	shown = id
	_left = STAY
	visible = true
	UiTheme.settle(self)
	reset_size()
	position = Vector2(get_viewport_rect().size.x - size.x - 12.0, 56.0)
	UserSettings.tips_seen[id] = true
	UserSettings.save()


## The first note not yet read whose moment has come, or "".
static func due() -> String:
	var fighting: bool = not Game._calm()
	for tip in TIPS:
		if not UserSettings.tips_seen.has(tip.id) and (not fighting or tip.get("fight", false)) and happens(tip.id):
			return tip.id
	return ""


## Whether the thing a note speaks of is going on now.
static func happens(id: String) -> bool:
	var G := Game.G
	var side: Dictionary = G.sides[0]
	var lines := range(maxi(0, G.F + 1))
	var ours := func(test: Callable) -> bool:
		return G.men.any(func(s): return s.alive and s.side == 0 and test.call(s))
	match id:
		"gas":
			return not G.gas.is_empty() and G.gas.any(func(c): return c.x < Config.XS[clampi(G.F, 0, 5)] + 60.0)
		"prisoners":
			return G.prisonerChoice != null
		"expected":
			return Game.buildup.expected_text() != ""
		"captured":
			return G.F > 2 and G.trenches[G.F].consol < 100.0
		"gun":
			return lines.any(func(t): return Game.combat.guns(t).any(func(g): return g.mgDestroyed))
		"wounded":
			return ours.call(func(s): return s.wounded)
		"cut":
			# Sound at the start of a battle; the way to the enemy is not one of ours.
			return range(maxi(0, G.F)).any(func(i): return i != 2 and Game.link_state(i) != "ok")
		"works":
			return lines.any(func(t): return G.trenches[t].cond < 65.0)
		"rounds":
			return ours.call(func(s): return s.role == "line" and not s.wounded and s.rounds <= 0)
		"order":
			return G.hqOrder != null
		"morale":
			return side.morale < 45.0
		"tired":
			var men: Array = Game.in_t(G.F, 0).filter(func(s): return s.role == "line")
			return men.size() > 0 and men.filter(func(s): return s.fat > 65.0).size() * 2 >= men.size()
		"food":
			return Game.command.ration_days() < 2.0
		"rats":
			return Game.campaign.rats_active()
		"night":
			return Game.is_night() and G.dayMinute > 720.0
		"water":
			return lines.any(func(t): return int(G.trenches[t].get("waterNote", 0)) >= 1)
		"marksman":
			return G.get("posts", []).any(func(p): return p.side == 1 and p.known)
		"rain":
			return Game.is_rain()
		"fog":
			return G.fog > 0.5
		"surplus":
			return G.surplusOffer != null
		"journal":
			return G.seconds > 90.0
	return false
