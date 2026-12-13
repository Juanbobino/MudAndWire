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
	heading(long_date(G.dayCount))
	for line in Game.command.evening_dispatch():
		heading(line[0], null, 14)
		para(line[1])
	paper_button("CARRY ON", _close)
	visible = true
	G.running = false


func _close() -> void:
	visible = false
	Game.G.running = true
	read.emit()
