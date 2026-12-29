class_name EveningDispatch
extends PaperSheet
## The evening dispatch: at seven each evening, once the line is quiet, a
## short field report of the day (Command.evening_dispatch): ground gained
## or lost, casualties, what scouting has seen, the men and the stores. The
## battle holds while it is open.

signal read


func _init() -> void:
	super(620.0, 32.0)


func open() -> void:
	clear()
	var G := Game.G
	kicker("COMPANY HEADQUARTERS · EVENING DISPATCH")
	title("Day %d at dusk" % G.dayCount, 30)
	var turn: String = Game.billets.day_text()
	heading(long_date(G.dayCount) + (" · " + turn if turn != "" else ""))
	for line in Game.command.evening_dispatch():
		var entry := VBoxContainer.new()
		entry.add_theme_constant_override("separation", 3)
		body.add_child(entry)
		kicker(str(line[0]).to_upper(), entry).add_theme_color_override("font_color", UiTheme.PAPER_RULE)
		para(line[1], entry)
	paper_button("CARRY ON", _close)
	visible = true
	UiTheme.settle(self)
	G.running = false


func _close() -> void:
	visible = false
	Game.G.running = true
	read.emit()
