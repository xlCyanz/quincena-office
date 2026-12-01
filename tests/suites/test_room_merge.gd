# Juntar habitaciones: un cambio de paredes que deja dos o más habitaciones en un mismo espacio las deshace a
# todas (no se fusionan); la Oficina Ejecutiva también se puede deshacer o quitar, pero no se sale de Construir
# hasta que esté marcada y funcionando (la Tienda se abre desde la bandeja); la herramienta Silla del CEO lo pasa
# a otra silla libre frente a un escritorio de su oficina; se marca de nuevo (donde está la silla del CEO, o en otro espacio con una silla libre frente a un escritorio).
# Parte de test_all; sola: Godot --headless --path . res://tests/test_all.tscn -- --only=room_merge
extends Node

## Terminó: cuántas comprobaciones fallaron y cuántas se hicieron (lo escucha test_all).
signal finished(failures: int, checks: int)

const GAME_SCENE: PackedScene = preload("res://scenes/main.tscn")
const BATHROOM: String = "bathroom"

var _failures: int = 0
var _checks: int = 0
var _builder := Builder.new()


func _ready() -> void:
	SaveManager.save_dir = "user://test_saves"
	GameClock.stop()
	SaveManager.start_with_demo = false
	SaveManager.new_game()
	Company.stage = 2
	Economy.earn(100000, "Prueba")
	_build_side_room()
	_check_two_rooms()
	await _check_executive_office()
	_check_ceo_seat()
	finished.emit(_failures, _checks)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALLO: " + message)


func _changes(edge: Vector3i, kind: String) -> Array[Dictionary]:
	var changes: Array[Dictionary] = [{"edge": edge, "kind": kind}]
	return changes


func _type_at(cell: Vector2i) -> String:
	var index: int = RoomRules.room_index_at(OfficeState.rooms, cell)
	return "" if index < 0 else String(OfficeState.rooms[index]["type"])


# Pared entre la Oficina Ejecutiva (x 0..3, y 0..3) y el cuarto de al lado (x 4..5, y 0..3).
func _shared_wall() -> Vector3i:
	return GridEdge.between(Vector2i(3, 1), Vector2i(4, 1))


# Cuarto de 2×4 junto a la Oficina Ejecutiva, con puerta al sur, marcado como Baño.
func _build_side_room() -> void:
	var changes: Array[Dictionary] = [
		{"edge": GridEdge.between(Vector2i(4, 3), Vector2i(4, 4)), "kind": ConstructionCatalog.DOOR},
		{"edge": GridEdge.between(Vector2i(5, 3), Vector2i(5, 4)), "kind": ConstructionCatalog.WALL}]
	var built: Dictionary = _builder.apply(changes)
	_expect(built["ok"], "se cierra un cuarto junto a la Oficina Ejecutiva: %s" % built["message"])
	_expect(_builder.mark_room(BATHROOM, Vector2i(4, 0))["ok"] and _type_at(Vector2i(5, 3)) == BATHROOM, "y se marca como Baño")


func _check_two_rooms() -> void:
	# Un Baño y una Recepción juntos se deshacen los dos.
	_expect(_builder.mark_room("reception", OfficeState.entrance)["ok"], "se marca la Recepción")
	var door: Vector3i = GridEdge.between(Vector2i(4, 3), Vector2i(4, 4))
	var quote: Dictionary = _builder.quote(_changes(door, ""))
	_expect(quote["ok"] and String(quote["message"]).contains("Se deshace: Baño, Recepción")
		and not String(quote["message"]).contains("antes de salir"), "avisa que se deshacen las dos: %s" % quote["message"])
	_builder.apply(_changes(door, ""))
	_expect(_type_at(Vector2i(4, 0)) == "" and _type_at(OfficeState.entrance) == "", "no se fusionan: %s" % [OfficeState.rooms])
	_expect(_type_at(Vector2i(0, 0)) == OfficeState.EXECUTIVE_OFFICE, "la Oficina Ejecutiva no se toca")
	_builder.apply(_changes(door, ConstructionCatalog.DOOR))
	_expect(_builder.mark_room(BATHROOM, Vector2i(4, 0))["ok"], "el Baño se marca de nuevo")
	_expect(_builder.mark_room("reception", OfficeState.entrance)["ok"], "y la Recepción")


func _check_executive_office() -> void:
	var game: Node = GAME_SCENE.instantiate()
	add_child(game)
	await get_tree().process_frame
	GameClock.stop()
	var panel: BuildPanel = game.get_node("BuildPanel")
	panel.set_build_mode(true)
	var seat: Dictionary = OfficeState.find_furniture_assigned_to("ceo")
	var quote: Dictionary = _builder.quote(_changes(_shared_wall(), ""))
	_expect(quote["ok"] and String(quote["message"]).contains("Se deshace: Oficina Ejecutiva, Baño")
		and String(quote["message"]).contains("antes de salir de Construir"), "la Oficina Ejecutiva se puede deshacer, con aviso: %s"
		% quote["message"])
	_builder.apply(_changes(_shared_wall(), ""))
	_expect(OfficeState.find_room(OfficeState.EXECUTIVE_OFFICE).is_empty() and _type_at(Vector2i(4, 0)) == "",
		"se deshacen la Oficina Ejecutiva y el Baño: %s" % [OfficeState.rooms])
	_expect(OfficeState.find_furniture_assigned_to("ceo") == seat, "el CEO conserva su silla")
	_expect(not panel.set_build_mode(false) and panel.is_build_mode(), "sin Oficina Ejecutiva no se sale de Construir")
	_expect(game.handle_escape() == "build" and panel.is_build_mode(), "ni con Escape")
	# Al volver a poner la pared, en el cuarto del Baño no está la silla del CEO: se muda y pide una silla libre.
	_builder.apply(_changes(_shared_wall(), ConstructionCatalog.WALL))
	var elsewhere: Dictionary = _builder.quote_mark_room(OfficeState.EXECUTIVE_OFFICE, Vector2i(4, 0))
	_expect(not elsewhere["ok"] and String(elsewhere["message"]).contains("silla libre"),
		"donde no está su silla hace falta una silla libre: %s" % elsewhere["message"])
	var marked: Dictionary = _builder.mark_room(OfficeState.EXECUTIVE_OFFICE, Vector2i(0, 0))
	_expect(marked["ok"] and (OfficeState.find_room(OfficeState.EXECUTIVE_OFFICE)["cells"] as Array).size() == 16,
		"se marca de nuevo donde está la silla del CEO: %s" % marked["message"])
	_expect(not OfficeState.get_working_room(OfficeState.EXECUTIVE_OFFICE).is_empty(), "y funciona")
	_expect(panel.set_build_mode(true) and panel.set_build_mode(false) and not panel.is_build_mode(), "ya se sale de Construir")
	# Quitarla a mano también se puede, con el mismo aviso; y no basta marcarla: tiene que funcionar.
	panel.set_build_mode(true)
	var unmarked: Dictionary = _builder.unmark_room(Vector2i(0, 0))
	_expect(unmarked["ok"] and String(unmarked["message"]).contains("antes de salir de Construir"),
		"se quita a mano: %s" % unmarked["message"])
	_expect(not panel.set_build_mode(false) and panel.get_exit_problem() == BuildPanel.NEED_EXECUTIVE_OFFICE_TEXT,
		"y no se sale sin marcarla")
	_builder.mark_room(OfficeState.EXECUTIVE_OFFICE, Vector2i(0, 0))
	var facing: Dictionary = OfficeState.get_desk_facing(OfficeState.find_furniture_assigned_to("ceo")["cell"])
	var desk: Dictionary = OfficeState.furniture[int(facing["index"])].duplicate()
	# Lo de encima (la computadora) se vende primero.
	for attempt: int in range(3):
		if not OfficeState.find_furniture_assigned_to("ceo").is_empty() \
				and OfficeState.get_desk_facing(OfficeState.find_furniture_assigned_to("ceo")["cell"]).is_empty():
			break
		_builder.sell_furniture_at(desk["cell"])
	_expect(OfficeState.get_desk_facing(OfficeState.find_furniture_assigned_to("ceo")["cell"]).is_empty(),
		"se vende el escritorio del CEO")
	_expect(not panel.set_build_mode(false) and panel.is_build_mode() and panel.get_exit_problem().contains("no funciona"),
		"marcada pero sin funcionar no se sale: %s" % panel.get_exit_problem())
	# La Tienda se abre desde la bandeja: sin ella no habría cómo comprar lo que le falta.
	var shop_button: Button = panel.get_tray_shop_button()
	_expect(shop_button != null and shop_button.is_visible_in_tree(), "botón Tienda en la bandeja de Construir")
	shop_button.pressed.emit()
	_expect(panel.is_shop_open() and panel.is_build_mode(), "abre la Tienda sin salir de Construir")
	var stock: int = OfficeState.get_stock(desk["id"])
	panel.get_shop().buy_requested.emit(desk["id"], 1)
	_expect(OfficeState.get_stock(desk["id"]) == stock + 1, "compra el escritorio y queda en el Inventario")
	_expect(game.handle_escape() == "shop" and not panel.is_shop_open() and panel.is_build_mode(),
		"Escape cierra la Tienda y vuelve a la bandeja")
	var back: Dictionary = _builder.place(desk["id"], desk["cell"], int(desk["rotation"]))
	_expect(back["ok"] and panel.set_build_mode(false) and not panel.is_build_mode(),
		"con el escritorio de vuelta se sale: %s" % back["message"])
	game.queue_free()
	await get_tree().process_frame


# Pone una silla de id con un escritorio delante en alguna casilla libre de cells; devuelve su casilla o (-1, -1).
func _place_chair_at_desk(id: String, cells: Array[Vector2i]) -> Vector2i:
	for cell: Vector2i in cells:
		if OfficeState.find_furniture_at(cell) >= 0:
			continue
		for rotation: int in range(4):
			if _builder.place(id, cell, rotation)["ok"]:
				if not OfficeState.get_desk_facing(cell).is_empty():
					return cell
				_builder.sell_furniture_at(cell)
	return Vector2i(-1, -1)


func _check_ceo_seat() -> void:
	SaveManager.new_game()
	Economy.earn(100000, "Prueba")
	var old_seat: Vector2i = OfficeState.find_furniture_assigned_to("ceo")["cell"]
	_expect(_builder.quote_set_ceo_seat(old_seat)["message"] == "Esa ya es la silla del CEO.", "su silla ya es suya")
	var room_cells: Array[Vector2i] = OfficeState.find_room(OfficeState.EXECUTIVE_OFFICE)["cells"]
	var chair: Vector2i = _place_chair_at_desk("executive_chair", room_cells)
	_expect(chair != Vector2i(-1, -1), "se pone un sillón ejecutivo frente a un escritorio de su oficina")
	var result: Dictionary = _builder.set_ceo_seat(chair)
	_expect(result["ok"] and OfficeState.find_furniture_assigned_to("ceo")["cell"] == chair,
		"el CEO pasa al sillón: %s" % result["message"])
	var old_index: int = OfficeState.find_furniture_at(old_seat)
	_expect(old_index >= 0 and String(OfficeState.furniture[old_index]["assigned_to"]).is_empty()
		and _builder.quote_sell_furniture_at(old_seat)["ok"], "la silla de antes queda libre y se puede vender")
	_expect(not OfficeState.get_working_room(OfficeState.EXECUTIVE_OFFICE).is_empty(), "la oficina sigue funcionando")
	# Fuera de su oficina no: para eso se marca ahí la Oficina Ejecutiva.
	var outside: Array[Vector2i] = []
	for cell: Vector2i in OfficeState.lot.get_cells():
		if not room_cells.has(cell) and cell != OfficeState.entrance:
			outside.append(cell)
	var far: Vector2i = Vector2i(-1, -1)
	for cell: Vector2i in outside:
		for rotation: int in range(4):
			var front: Vector2i = cell + FurnitureCatalog.get_front(rotation)
			if not outside.has(front) or not _builder.place("simple_desk", cell, rotation)["ok"]:
				continue
			if _builder.place("basic_chair", front, 0)["ok"] and not OfficeState.get_desk_facing(front).is_empty():
				far = front
				break
			_builder.sell_furniture_at(front)
			_builder.sell_furniture_at(cell)
		if far != Vector2i(-1, -1):
			break
	var refused: Dictionary = _builder.quote_set_ceo_seat(far)
	_expect(far != Vector2i(-1, -1) and not refused["ok"]
		and String(refused["message"]).contains("marca ahí"), "fuera de su oficina no: %s" % refused["message"])
	_expect(not _builder.quote_set_ceo_seat(Vector2i(5, 7))["ok"], "donde no hay silla no")

