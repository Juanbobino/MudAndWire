class_name RestPaper
extends PaperSheet
## The days out of the line on one sheet (Billets): how the turn went, three
## spells of two days to spend, and then the sector as the company finds it.

var _message: Label


func _init() -> void:
	super(900.0, 26.0)


func open() -> void:
	_build()
	visible = true


func _build() -> void:
	clear(false)
	body.add_theme_constant_override("separation", 8)
	if Game.postings.on():
		PostingPages.new(self).build()
	elif Game.G.billets.has("found"):
		_found()
	else:
		_rest()
	UiTheme.settle(self)


func _rest() -> void:
	var G := Game.G
	var B := Game.billets
	kicker("OUT OF THE LINE · %s TO %s" % [long_date(G.billets.from).to_upper(), long_date(int(G.billets.back) - 1).to_upper()])
	title("Six days in billets", 28)
	_lines(G.billets.report)
	if not G.billets.news.is_empty():
		_lines([["News", " ".join(G.billets.news)]], 12)
	body.add_child(rule())
	var left := B.spells_left()
	heading("How the company spends its days")
	para("The men rest and the wounded mend whatever you choose. Beyond that there is time for three things, two days each; the same thing can be done again." if left == Billets.SPELLS \
		else ("Four days left: choose two more." if left == 2 else ("Two days left: choose one more." if left == 1 else "The six days are spoken for.")), null, 13)
	for id: String in Billets.ORDER:
		_choice(id, G.billets.spent.count(id), left)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var again := UiTheme.make_button("Choose again", "paper_line", func():
		B.start_over()
		_build())
	again.disabled = left == Billets.SPELLS
	row.add_child(again)
	row.add_child(UiTheme.make_button("Save game", "paper_line", func():
		_message.text = Game.campaign.save_game()))
	var go := paper_button("MARCH BACK UP", func():
		if B.march_back():
			_build(), row)
	go.disabled = left > 0
	_message = para("", null, 12, UiTheme.PAPER_MUTED)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## One thing to spend two days on, with the days already given to it.
func _choice(id: String, times: int, left: int) -> void:
	var about: Array = Billets.CHOICES[id]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	body.add_child(row)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 1)
	row.add_child(words)
	heading(about[0], words, 15)
	para(about[1], words, 12, UiTheme.PAPER_MUTED)
	var days := ink("" if times == 0 else "%d days" % (times * 2), 13)
	days.custom_minimum_size = Vector2(52, 0)
	days.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	days.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(days)
	var b := UiTheme.make_button("Two days", "paper_line", func():
		Game.billets.spend(id)
		_build())
	b.disabled = left == 0
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)


func _found() -> void:
	var G := Game.G
	kicker("BACK IN THE LINE · %s" % long_date(G.dayCount).to_upper())
	title("Taking over the trenches", 28)
	_lines(G.billets.found)
	paper_button("TAKE OVER THE LINE", func():
		visible = false
		Game.billets.take_over())


func _lines(lines: Array, size := 14) -> void:
	for line in lines:
		var entry := VBoxContainer.new()
		entry.add_theme_constant_override("separation", 2)
		body.add_child(entry)
		kicker(str(line[0]).to_upper(), entry).add_theme_color_override("font_color", UiTheme.PAPER_RULE)
		para(line[1], entry, size)
