# Habitaciones: espacios cerrados con puerta, tipo de habitación y requisitos; la Recepción
# exige pared exterior y contener la entrada.
# Parte de test_all; sola: Godot --headless --path . res://tests/test_all.tscn -- --only=rooms
extends Node

## Lo escucha test_all: fallos y comprobaciones.
signal finished(failures: int, checks: int)

const GAME_SCENE: PackedScene = preload("res://scenes/main.tscn")
const MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"

var _failures: int = 0
var _checks: int = 0


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		print("Esta escena es una prueba automática sin ventana; se abre el juego normal.")
		get_tree().change_scene_to_file.call_deferred(MENU_SCENE_PATH)
		return
	# Carpeta aparte para no tocar las partidas del jugador.
	SaveManager.save_dir = "user://test_saves"
	_check_catalog()
	_check_starting_spaces()
	_check_mark_and_rules()
	_check_requirements()
	_check_walls_change_rooms()
	await _check_move_ceo_office()
	await _check_in_game_with_mouse()

	finished.emit(_failures, _checks)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALLO: " + message)


func _wall(x: int, y: int, axis: int, kind: String = ConstructionCatalog.WALL) -> Dictionary:
	return {"edge": Vector3i(x, y, axis), "kind": kind}


func _room_type_at(cell: Vector2i) -> String:
	var index: int = RoomRules.room_index_at(OfficeState.rooms, cell)
	return "" if index < 0 else String(OfficeState.rooms[index]["type"])


func _room_at(cell: Vector2i) -> Dictionary:
	return OfficeState.rooms[RoomRules.room_index_at(OfficeState.rooms, cell)]


# Habitación cerrada de 2×2 en (3..4, 3..4), en medio del local, con puerta al sur.
func _interior_room_changes() -> Array[Dictionary]:
	var x: int = GridEdge.AXIS_X
	var y: int = GridEdge.AXIS_Y
	return [_wall(2, 3, x), _wall(2, 4, x), _wall(4, 3, x), _wall(4, 4, x),
		_wall(3, 2, y), _wall(4, 2, y), _wall(3, 4, y, ConstructionCatalog.DOOR), _wall(4, 4, y)]


func _check_catalog() -> void:
	var ids: Array[String] = RoomCatalog.get_type_ids()
	_expect(ids.size() == 9, "debería haber 9 tipos de habitación: %s" % [ids])
	_expect(RoomCatalog.needs_exterior_wall("reception") and RoomCatalog.needs_entrance("reception"),
		"la Recepción exige pared exterior y entrada")
	_expect(RoomCatalog.is_locked("executive_office") and RoomCatalog.is_unique("executive_office"),
		"la Oficina Ejecutiva es única y obligatoria")
	_expect(RoomCatalog.get_min_area("meeting_room") == 9 and RoomCatalog.get_min_area("bathroom") == 2,
		"tamaños mínimos")


func _check_starting_spaces() -> void:
	SaveManager.new_game()
	Company.stage = 2  # Pequeña empresa: oficinas únicas y sala de servidores.
	var spaces: Array[Dictionary] = RoomRules.find_spaces(OfficeState.lot, OfficeState.edges)
	_expect(spaces.size() == 2, "la oficina inicial tiene 2 espacios: %d" % spaces.size())
	var office: Dictionary = spaces[RoomRules.space_index_at(spaces, Vector2i(0, 0))]
	var main_area: Dictionary = spaces[RoomRules.space_index_at(spaces, Vector2i(5, 7))]
	_expect(office["cells"].size() == 9 and office["closed"] and office["doors"] == 1 and office["exterior"],
		"espacio de la Oficina Ejecutiva: %s" % [office])
	_expect(main_area["cells"].size() == 39 and main_area["closed"] and main_area["doors"] == 2,
		"espacio principal: %d casillas, %d puertas" % [main_area["cells"].size(), main_area["doors"]])
	_expect(OfficeState.rooms.size() == 1 and _room_at(Vector2i(1, 1))["cells"] == office["cells"],
		"la Oficina Ejecutiva inicial ocupa su espacio")
	var builder := Builder.new()
	_expect(builder.room_status(_room_at(Vector2i(0, 0)))["ok"], "la Oficina Ejecutiva inicial debería funcionar")
	_expect(RoomRules.missing_mandatory(OfficeState.rooms) == ["Baño (0 de 2)", "Recepción"],
		"obligatorias que faltan: %s" % [RoomRules.missing_mandatory(OfficeState.rooms)])


func _check_mark_and_rules() -> void:
	SaveManager.new_game()
	Company.stage = 2  # Pequeña empresa: oficinas únicas y sala de servidores.
	var builder := Builder.new()
	var money: int = Economy.balance

	var result: Dictionary = builder.mark_room("reception", Vector2i(4, 6))
	_expect(result["ok"] and _room_type_at(OfficeState.entrance) == "reception" and Economy.balance == money,
		"marcar la Recepción: %s" % [result])
	_expect(String(result["message"]).contains("falta mostrador de recepción"),
		"el aviso debería decir que falta el mostrador: %s" % result["message"])
	_expect(_room_at(Vector2i(4, 6))["cells"].size() == 39, "la Recepción ocupa todo el espacio")
	result = builder.mark_room("reception", Vector2i(0, 7))
	_expect(not result["ok"], "volver a marcar lo mismo no hace nada: %s" % [result])

	# Un espacio abierto (sin pared en el borde del local) no es habitación.
	var open_space: Dictionary = {"cells": [Vector2i(0, 0)] as Array[Vector2i], "doors": 1, "closed": false, "exterior": false}
	_expect(RoomRules.mark_problem("bathroom", open_space, [], Vector2i.ZERO).contains("no está cerrado"),
		"un espacio sin cerrar no se puede marcar")

	# Esquina cerrada sin puerta: no se marca; con puerta, sí.
	var x: int = GridEdge.AXIS_X
	var y: int = GridEdge.AXIS_Y
	result = builder.apply([_wall(1, 6, x), _wall(1, 7, x), _wall(0, 5, y), _wall(1, 5, y)])
	_expect(result["ok"], "cerrar la esquina: %s" % [result])
	_expect(_room_at(OfficeState.entrance)["cells"].size() == 35, "la Recepción pierde las 4 casillas de la esquina")
	result = builder.mark_room("bathroom", Vector2i(0, 7))
	_expect(not result["ok"] and String(result["message"]).contains("puerta"), "sin puerta no hay habitación: %s" % [result])
	_expect(builder.apply([_wall(1, 7, x, ConstructionCatalog.DOOR)])["ok"], "poner la puerta del baño")
	result = builder.mark_room("bathroom", Vector2i(0, 7))
	_expect(result["ok"] and _room_type_at(Vector2i(1, 6)) == "bathroom", "marcar el baño: %s" % [result])
	_expect(RoomRules.missing_mandatory(OfficeState.rooms) == ["Baño (1 de 2)"],
		"obligatorias que faltan: %s" % [RoomRules.missing_mandatory(OfficeState.rooms)])

	_expect(builder.apply(_interior_room_changes())["ok"], "construir la habitación interior")
	builder.unmark_room(OfficeState.entrance)
	result = builder.quote_mark_room("reception", Vector2i(3, 3))
	_expect(not result["ok"] and String(result["message"]).contains("pared exterior"),
		"Recepción sin pared exterior: %s" % [result])
	result = builder.quote_mark_room("reception", Vector2i(0, 7))
	_expect(not result["ok"] and String(result["message"]).contains("entrada"), "Recepción sin la entrada: %s" % [result])
	_expect(builder.quote_mark_room("bathroom", Vector2i(3, 3))["ok"], "un baño sí puede ir en medio")

	# Únicas: solo una Sala de descanso.
	_expect(builder.mark_room("break_room", Vector2i(3, 3))["ok"], "marcar la sala de descanso")
	result = builder.mark_room("break_room", Vector2i(5, 7))
	_expect(not result["ok"] and String(result["message"]).contains("Solo puede haber una"), "dos salas de descanso: %s" % [result])
	# Cambiar el tipo (la Sala de reuniones se habilita con la primera oferta grande).
	Projects.meeting_room_unlocked = true
	result = builder.mark_room("meeting_room", Vector2i(3, 3))
	_expect(result["ok"] and _room_type_at(Vector2i(4, 4)) == "meeting_room"
		and RoomRules.room_index_at(OfficeState.rooms, Vector2i(3, 3)) == OfficeState.rooms.size() - 1
		and OfficeState.rooms.size() == 3, "cambiar de tipo: %s" % [OfficeState.rooms])

	# La Oficina Ejecutiva se quita o cambia de tipo (con aviso) y se vuelve a marcar.
	result = builder.unmark_room(Vector2i(0, 0))
	_expect(result["ok"] and _room_type_at(Vector2i(0, 0)) == "" and String(result["message"]).contains("antes de salir"),
		"quitar la Oficina Ejecutiva: %s" % [result])
	_expect(builder.mark_room("executive_office", Vector2i(0, 0))["ok"], "y marcarla de nuevo")
	result = builder.mark_room("single_office", Vector2i(0, 0))
	_expect(result["ok"] and _room_type_at(Vector2i(0, 0)) == "single_office" and String(result["message"]).contains("antes de salir"),
		"cambiar el tipo de la Oficina Ejecutiva: %s" % [result])
	_expect(builder.mark_room("executive_office", Vector2i(0, 0))["ok"], "y volver a la Oficina Ejecutiva")
	result = builder.unmark_room(Vector2i(3, 3))
	_expect(result["ok"] and _room_type_at(Vector2i(3, 3)) == "", "quitar la sala de reuniones: %s" % [result])
	_expect(not builder.unmark_room(Vector2i(5, 0))["ok"], "quitar donde no hay habitación")
	_expect(Economy.balance == money - 50 * 4 - 200 + 25 - 50 * 7 - 200, "las habitaciones no cuestan dinero")


func _check_requirements() -> void:
	SaveManager.new_game()
	Company.stage = 2  # Pequeña empresa: oficinas únicas y sala de servidores.
	var builder := Builder.new()
	builder.apply(_interior_room_changes())
	builder.mark_room("work_area", Vector2i(3, 3))
	var status: String = builder.room_status(_room_at(Vector2i(3, 3)))["message"]
	_expect(status.contains("muy pequeña (4 de 6 m²)") and status.contains("falta escritorio")
		and status.contains("falta silla"), "estado del área de trabajo vacía: %s" % status)
	builder.mark_room("single_office", Vector2i(3, 3))
	_expect(not builder.room_status(_room_at(Vector2i(3, 3)))["ok"], "oficina única sin muebles")
	_expect(builder.place("simple_desk", Vector2i(4, 3), 2)["ok"], "poner el escritorio")
	status = builder.room_status(_room_at(Vector2i(3, 3)))["message"]
	_expect(not status.contains("escritorio") and status.contains("falta silla"), "solo falta la silla: %s" % status)
	_expect(builder.place("basic_chair", Vector2i(4, 4), 0)["ok"], "poner la silla")
	_expect(builder.room_status(_room_at(Vector2i(3, 3)))["ok"], "la oficina única amueblada debería funcionar")
	var chair: int = OfficeState.find_furniture_at(Vector2i(1, 1))
	var desk: int = OfficeState.find_furniture_at(Vector2i(1, 0))
	OfficeState.furniture.remove_at(desk)
	status = builder.room_status(_room_at(Vector2i(0, 0)))["message"]
	_expect(chair >= 0 and status.contains("falta escritorio ejecutivo"), "Oficina Ejecutiva sin escritorio: %s" % status)


# Mudar la Oficina Ejecutiva: marcarla en otro espacio pregunta antes y, con escritorio y silla libre
# delante, pasa al CEO ahí y deja la de antes sin marcar.
func _check_move_ceo_office() -> void:
	SaveManager.new_game()
	Economy.earn(20000, "Prueba")
	var builder := Builder.new()
	var x: int = GridEdge.AXIS_X
	var y: int = GridEdge.AXIS_Y
	# Otro espacio cerrado con puerta: (3..5, 0..2).
	_expect(builder.apply([_wall(3, 2, y), _wall(4, 2, y, ConstructionCatalog.DOOR), _wall(5, 2, y)])["ok"], "cerrar otra oficina")
	var target := Vector2i(4, 1)
	var old_seat: Vector2i = OfficeState.find_furniture_assigned_to("ceo")["cell"]
	var result: Dictionary = builder.quote_mark_room("executive_office", target)
	_expect(not result["ok"] and String(result["message"]).contains("silla libre"), "sin escritorio ni silla no se muda: %s" % result["message"])
	builder.place("executive_desk", Vector2i(3, 0), 2)
	result = builder.quote_mark_room("executive_office", target)
	_expect(not result["ok"], "con escritorio pero sin silla tampoco")
	builder.place("basic_chair", Vector2i(3, 1), 0)
	result = builder.quote_mark_room("executive_office", target)
	_expect(result["ok"] and bool(result.get("confirm", false)) and String(result["message"]).begins_with("¿Mudar")
		and result["seat"] == Vector2i(3, 1), "con escritorio y silla pide confirmar: %s" % result["message"])
	result = builder.mark_room("executive_office", target)
	_expect(not result["ok"] and _room_type_at(target) != "executive_office"
		and OfficeState.find_furniture_assigned_to("ceo")["cell"] == old_seat, "sin confirmar no se muda")
	# Con el ratón: el clic pregunta, No lo deja igual y Sí lo muda.
	var game: Node = GAME_SCENE.instantiate()
	add_child(game)
	await get_tree().process_frame
	GameClock.stop()
	var panel: BuildPanel = game.get_node("BuildPanel")
	var controller: BuildController = game.get_node("BuildController")
	panel.set_build_mode(true)
	panel.select_tool("executive_office")
	controller.set("_pointer", Vector2(target))
	controller.call("_update_preview", false)
	_expect(not panel.is_confirm_visible(), "antes del clic no hay pregunta")
	(controller.get("_apply_preview") as Callable).call()
	_expect(controller.is_confirming() and panel.is_confirm_visible(), "el clic muestra la pregunta con Sí y No")
	panel.get_confirm_button("no").pressed.emit()
	_expect(not controller.is_confirming() and not panel.is_confirm_visible()
		and OfficeState.find_furniture_assigned_to("ceo")["cell"] == old_seat, "No: todo queda como estaba")
	controller.call("_update_preview", false)
	(controller.get("_apply_preview") as Callable).call()
	panel.get_confirm_button("yes").pressed.emit()
	await get_tree().process_frame
	_expect(_room_type_at(target) == "executive_office" and _room_type_at(Vector2i(1, 1)) != "executive_office",
		"Sí: la Oficina Ejecutiva pasa al espacio nuevo y la de antes queda sin marcar")
	_expect(OfficeState.find_furniture_assigned_to("ceo")["cell"] == Vector2i(3, 1), "el CEO tiene la silla nueva")
	_expect(String(OfficeState.furniture[OfficeState.find_furniture_at(old_seat)]["assigned_to"]).is_empty(), "la silla de antes queda libre")
	_expect((game.get("ceo") as Ceo).get_seat_cell() == Vector2i(3, 1), "y el personaje del CEO va a su silla nueva")
	var count: int = 0
	for room: Dictionary in OfficeState.rooms:
		if room["type"] == "executive_office":
			count += 1
	_expect(count == 1, "sigue habiendo una sola Oficina Ejecutiva")
	_expect(builder.quote_sell_furniture_at(old_seat)["ok"], "la silla vieja ya se puede vender")
	panel.set_build_mode(false)
	game.queue_free()
	await get_tree().process_frame


func _check_walls_change_rooms() -> void:
	SaveManager.new_game()
	Company.stage = 2  # Pequeña empresa: oficinas únicas y sala de servidores.
	var builder := Builder.new()
	var x: int = GridEdge.AXIS_X
	var y: int = GridEdge.AXIS_Y
	builder.mark_room("reception", OfficeState.entrance)
	builder.apply([_wall(1, 6, x), _wall(1, 7, x, ConstructionCatalog.DOOR), _wall(0, 5, y), _wall(1, 5, y)])
	builder.mark_room("bathroom", Vector2i(0, 7))
	_expect(OfficeState.rooms.size() == 3, "tres habitaciones antes de tumbar paredes")

	# Quitar una pared del baño lo junta con la Recepción: no se fusionan, se deshacen las dos con aviso.
	var result: Dictionary = builder.quote([_wall(1, 6, x, "")])
	_expect(result["ok"] and String(result["message"]).contains("Se deshace: Recepción, Baño"), "aviso al deshacer: %s" % [result])
	builder.apply([_wall(1, 6, x, "")])
	_expect(_room_type_at(Vector2i(0, 7)) == "" and _room_type_at(OfficeState.entrance) == "" and OfficeState.rooms.size() == 1,
		"el baño y la Recepción se deshicieron: %s" % [OfficeState.rooms])
	builder.mark_room("reception", OfficeState.entrance)
	_expect(_room_at(OfficeState.entrance)["cells"].size() == 39, "y la Recepción se marca de nuevo en el espacio junto")

	# Las paredes exteriores no se venden: la Recepción no se abre a la calle.
	var money: int = Economy.balance
	for edge: Vector3i in [Vector3i(5, 0, x), Vector3i(-1, 0, x)]:
		result = builder.apply([{"edge": edge, "kind": ""}])
		_expect(not result["ok"] and String(result["message"]).contains("exteriores") and Economy.balance == money
			and OfficeState.get_edge(edge) == ConstructionCatalog.WALL, "vender la pared exterior %s: %s" % [edge, result])
	_expect(_room_type_at(OfficeState.entrance) == "reception" and _room_type_at(Vector2i(0, 0)) == "executive_office",
		"las habitaciones siguen igual")
	# Abierto a la calle la habitación se desharía.
	var open_edges: Dictionary[Vector3i, String] = OfficeState.edges.duplicate()
	open_edges.erase(Vector3i(-1, 0, x))
	var reconciled: Array[Dictionary] = RoomRules.reconcile(OfficeState.rooms,
		RoomRules.find_spaces(OfficeState.lot, open_edges), OfficeState.entrance, OfficeState.furniture)
	_expect(RoomRules.room_index_at(reconciled, Vector2i(0, 0)) < 0, "una Oficina Ejecutiva abierta debería deshacerse")
	# Juntarla con la Recepción las deshace a las dos (también la Oficina Ejecutiva, que hay que volver a marcar).
	result = builder.apply([_wall(2, 0, x, "")])
	_expect(result["ok"] and OfficeState.rooms.is_empty()
		and String(result["message"]).contains("Se deshace: Oficina Ejecutiva, Recepción")
		and String(result["message"]).contains("antes de salir de Construir"), "juntar la Oficina Ejecutiva: %s" % [result])
	builder.apply([_wall(2, 0, x)])
	_expect(builder.mark_room("executive_office", Vector2i(0, 0))["ok"] and _room_at(Vector2i(0, 0))["cells"].size() == 9,
		"al volver a poner la pared, la Oficina Ejecutiva se marca de nuevo en su espacio")


func _push(event: InputEvent) -> void:
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _click(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	await _push(motion)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		await _push(event)


func _check_in_game_with_mouse() -> void:
	SaveManager.new_game()
	Company.stage = 2  # Pequeña empresa: oficinas únicas y sala de servidores.
	var game: Node = GAME_SCENE.instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	GameClock.stop()
	var grid: OfficeGrid = game.get_node("OfficeGrid")
	var panel: BuildPanel = game.get_node("BuildPanel")
	var overlay: RoomOverlay = grid.get_node("RoomOverlay")
	var at_cell: Callable = func(cell: Vector2i) -> Vector2:
		return grid.get_canvas_transform() * grid.cell_to_world(cell)
	# Abre con clics la sección (y la categoría) de la herramienta y la elige.
	var press: Callable = func(tool: String) -> void:
		for i: int in range(3):
			await _click(panel.get_button_toward(tool).get_global_rect().get_center())
			if panel.get_selected_tool() == tool:
				break

	_expect(not overlay.visible, "el tinte de habitaciones no debería verse fuera del modo construcción")
	await _click(panel.get_open_button().get_global_rect().get_center())
	_expect(overlay.visible, "el tinte de habitaciones debería verse en modo construcción")

	await press.call("reception")
	await _click(at_cell.call(Vector2i(4, 6)))
	_expect(_room_type_at(Vector2i(4, 6)) == "reception", "marcar la Recepción con el ratón")
	await press.call("bathroom")
	await _click(at_cell.call(Vector2i(4, 6)))
	_expect(_room_type_at(Vector2i(4, 6)) == "bathroom", "cambiar a baño con el ratón")
	await press.call(BuildController.TOOL_UNMARK_ROOM)
	await _click(at_cell.call(Vector2i(4, 6)))
	_expect(_room_type_at(Vector2i(4, 6)) == "", "quitar la habitación con el ratón")
	await _click(at_cell.call(Vector2i(1, 1)))
	_expect(_room_type_at(Vector2i(1, 1)) == "", "la Oficina Ejecutiva también se quita con el ratón")
	await press.call("executive_office")
	await _click(at_cell.call(Vector2i(1, 1)))
	_expect(_room_type_at(Vector2i(1, 1)) == "executive_office", "y se marca de nuevo con el ratón")
	await press.call("reception")
	await _click(at_cell.call(Vector2i(4, 6)))

	var before: String = JSON.stringify(OfficeState.export_state())
	OfficeState.import_state(JSON.parse_string(before))
	_expect(JSON.stringify(OfficeState.export_state()) == before, "las habitaciones no se restauraron igual")
	_expect(OfficeState.rooms.size() == 2, "deberían quedar 2 habitaciones guardadas")

	await _click(panel.get_exit_button().get_global_rect().get_center())
	_expect(not overlay.visible, "el tinte debería ocultarse al salir del modo construcción")
	game.queue_free()
	await get_tree().process_frame
