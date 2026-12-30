class_name PostingPages
extends RefCounted
## The sheets between two postings of a run (Postings), on the paper of
## RestPaper: where to go next, what to take along, and the sector as found.

const GOOD := Color("#3f5a2a")
const BAD := Color("#8a2d22")

var sheet: PaperSheet
var _message: Label


func _init(on: PaperSheet) -> void:
	sheet = on


func build() -> void:
	var G := Game.G
	if G.billets.has("found"):
		_found()
	elif G.run.choice == "":
		_sectors()
	else:
		_kit()


func _dates() -> String:
	var G := Game.G
	if G.run.log.is_empty():
		return "THREE POSTINGS · %s" % PaperSheet.long_date(G.dayCount).to_upper()
	return "OUT OF THE LINE · %s TO %s" % [PaperSheet.long_date(G.billets.from).to_upper(), PaperSheet.long_date(int(G.billets.back) - 1).to_upper()]


## Three sectors side by side.
func _sectors() -> void:
	var G := Game.G
	sheet.kicker(_dates())
	var first: bool = G.run.log.is_empty()
	sheet.title("Where does the company go?" if first else "Where to next?", 28)
	if first:
		sheet.para("One company, three postings of four days each, in three different sectors. The men who live through one go on to the next, with all they have learned. Lose a sector and it ends there.", null, 13)
	else:
		sheet._lines(G.billets.report, 13)
	sheet.body.add_child(sheet.rule())
	sheet.heading("Posting %d of %d: Battalion lets you choose" % [G.run.index + 1, Postings.COUNT])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	sheet.body.add_child(row)
	for id: String in G.run.offers:
		var S: Dictionary = Postings.SECTORS[id]
		var card := _card(row)
		sheet.heading(S.name, card, 17)
		card.add_child(SectorSketch.new(S))
		sheet.para("+ " + S.good, card, 12, GOOD)
		sheet.para("– " + S.bad, card, 12, BAD)
		var task: Array = Game.postings.task_words(id)
		var asked := sheet.para("Task: %s. %s" % [task[0], task[1]], card, 12)
		asked.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_small("Go here", card, func():
			Game.postings.choose(id)
			sheet._build())
	sheet.para("Do the task and you may take two things along to the next posting, not one." if G.run.index < Postings.COUNT - 1 \
		else "The last posting. The task counts in Battalion's grade.", null, 12, UiTheme.PAPER_MUTED)
	if not first:
		_foot(sheet.body)


## What to take along, a card each.
func _kit() -> void:
	var G := Game.G
	var S: Dictionary = Postings.SECTORS[G.run.choice]
	var left: int = G.run.picks - G.run.picked.size()
	sheet.kicker(_dates())
	sheet.title("What do you take along?", 28)
	sheet.para("To %s. %s But: %s" % [S.name, S.good, S.bad[0].to_lower() + S.bad.substr(1)], null, 13)
	if not G.run.kit.is_empty():
		sheet.para("With you already: %s." % ", ".join(G.run.kit.map(func(id): return Postings.KIT[id][0].to_lower())), null, 13, UiTheme.PAPER_MUTED)
	sheet.body.add_child(sheet.rule())
	sheet.heading("Choose %s" % ("one" if G.run.picks == 1 else "two: you did what was asked") if left == G.run.picks else ("Choose one more" if left > 0 else "Ready to go"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	sheet.body.add_child(row)
	for id: String in G.run.draw:
		var K: Array = Postings.KIT[id]
		var taken: bool = id in G.run.picked
		var card := _card(row, taken)
		sheet.heading(K[0], card, 16)
		var what := sheet.para(K[1], card, 13)
		what.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sheet.para("Stays with you to the end" if K[2] else "Once, now", card, 11, UiTheme.PAPER_MUTED)
		var b := _small("✓ Taken" if taken else "Take it", card, func():
			Game.postings.pick(id)
			sheet._build())
		b.disabled = left == 0 and not taken
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 10)
	sheet.body.add_child(foot)
	foot.add_child(UiTheme.make_button("Another sector", "paper_line", func():
		Game.postings.choose("")
		sheet._build()))
	var go := sheet.paper_button("MARCH UP", func():
		if Game.postings.march_up():
			# The new battlefield closed every sheet.
			sheet.visible = true
			sheet._build(), foot)
	go.disabled = not Game.postings.ready()


func _found() -> void:
	var G := Game.G
	sheet.kicker("POSTING %d OF %d · %s" % [G.run.index + 1, Postings.COUNT, PaperSheet.long_date(G.dayCount).to_upper()])
	sheet.title(Game.postings.sector().name, 28)
	sheet._lines(G.billets.found)
	sheet.paper_button("TAKE OVER THE LINE", func():
		sheet.visible = false
		Game.billets.take_over())


func _foot(parent: Control) -> void:
	_message = sheet.para("", null, 12, UiTheme.PAPER_MUTED)
	_message.visible = false
	var save := UiTheme.make_button("Save game", "paper_line", func():
		_message.text = Game.campaign.save_game()
		_message.visible = true)
	save.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(save)
	parent.move_child(_message, -1)


## A third (or a quarter) of the row.
func _card(row: Control, chosen := false) -> VBoxContainer:
	var box := sheet.inset(UiTheme.PAPER_CARD if not chosen else Color("#d9c88f"), UiTheme.PAPER_CARD_BORDER if not chosen else UiTheme.PAPER_BUTTON, 2, 12.0, row)
	var panel: Control = box.get_parent()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(100, 0)
	return box


func _small(text: String, parent: Control, action: Callable) -> Button:
	var b := UiTheme.make_button(text, "paper_line", action)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b
