# Herramientas del modo construcción con el ratón: vista previa y, al soltar, Builder lo aplica.
# Pared: arrastrar una fila · Puerta/Computadora/Girar: clic · Piso: arrastrar un rectángulo ·
# Mueble: clic (clic derecho o R gira; sale del inventario, o se compra si no hay) · Vender: pieza interior
# o mueble (antes la computadora) · Guardar: como Vender, pero el mueble vuelve al inventario ·
# Habitación: clic en un espacio cerrado · Terreno: clic en un lote marcado (los que tocan el local).
# Los pisos no se venden, se cambian. Sobre cada habitación se escribe su nombre y si funciona.
class_name BuildController
extends Node2D

## Cambió el texto de estado (costo, resultado o error).
signal status_changed(text: String)
## Cambió el terreno elegido con el ratón (o se compró).
signal land_changed
## Se tomó o se soltó un mueble con Mover (las paredes suben para lo colgado).
signal move_changed
## Hay algo que confirmar (mudar la Oficina Ejecutiva, vender terreno): text es la pregunta; vacío = nada pendiente.
signal confirm_changed(text: String)

const TOOL_WALL: String = "wall"
const TOOL_DOOR: String = "door"
const TOOL_WINDOW: String = "window"
## Puerta de vidrio de una hoja, en cualquier borde como una puerta.
const TOOL_GLASS_DOOR: String = "glass_door"
const TOOL_ROTATE: String = "rotate"
## Mover un mueble ya puesto: un clic lo toma, otro lo suelta donde se elija.
const TOOL_MOVE: String = "move"
const TOOL_SELL: String = "sell"
## Guardar en el inventario un mueble puesto (como Vender, pero sin dinero: se vuelve a colocar gratis).
const TOOL_STORE: String = "store"
const TOOL_UNMARK_ROOM: String = "unmark_room"
## Elige otra silla para el CEO (Habitaciones).
const TOOL_CEO_SEAT: String = "ceo_seat"
const TOOL_LAND: String = "land"
## Sin herramienta: el clic no hace nada (al abrir Inventario o cuando se acaba lo elegido).
const TOOL_NONE: String = "none"
const NONE_HINT: String = "Elige algo de tu inventario o una herramienta."
const LAND_HINT: String = "Clic en un lote marcado para comprarlo, o en uno tuyo para venderlo."
const LABEL_SELL_COLOR := Color(1.0, 0.82, 0.4)
## Mejorar computadora o silla a su calidad siguiente.
const TOOL_UPGRADE: String = "upgrade"

## Distancia máxima (casillas) a un borde para que Vender lo elija en vez de la casilla.
const SELL_EDGE_DISTANCE: float = 0.2
## Píxeles de movimiento con clic derecho que aún cuentan como clic (girar), no arrastre.
const RIGHT_CLICK_SLOP_PX: float = 6.0

const PREVIEW_OK := Color(0.4, 1.0, 0.5, 0.9)
const PREVIEW_BAD := Color(1.0, 0.35, 0.3, 0.9)
const PREVIEW_LINE_WIDTH: float = 3.0
## Contorno punteado del mueble que se elige (vender, girar, mejorar, ponerle computadora): grosor en px del
## mundo, y largo de cada tramo y separación de la silueta en px de sprite (2 por px del mundo).
const SELECTION_LINE_WIDTH: float = 1.5
const SELECTION_DASH: int = 6
const SELECTION_GAP: float = 1.0

const LABEL_FONT_SIZE: int = 20
const LABEL_WIDTH: float = 240.0
const LABEL_OUTLINE: int = 5
const LABEL_COLOR := Color(1.0, 1.0, 1.0)
const LABEL_OK_COLOR := Color(0.55, 1.0, 0.6)
const LABEL_BAD_COLOR := Color(1.0, 0.6, 0.5)
const LABEL_OUTLINE_COLOR := Color(0.0, 0.0, 0.0, 0.8)

## Herramienta: una constante TOOL_, un tipo de piso, un id de mueble o un tipo de habitación.
var tool: String = TOOL_WALL
var builder := Builder.new()

var _grid: OfficeGrid
var _active: bool = false
## Cuarto que marca la vista previa (mueble chico), o -1.
var _preview_quarter: int = -1
var _pointer := Vector2.ZERO  # posición del ratón en la cuadrícula, con decimales
var _dragging: bool = false
var _drag_start := Vector2.ZERO
var _placement_rotation: int = 0
var _right_press_position := Vector2.ZERO

# Vista previa: lo marcado, si se puede y cómo aplicarlo.
var _preview_cells: Array[Vector2i] = []
var _preview_edges: Array[Vector3i] = []
var _preview_front := Vector2i.ZERO
## Mueble ya puesto que se elige (índice en OfficeState.furniture), o -1: se marca con el contorno punteado.
var _preview_item: int = -1
## Mueble que se va a poner ({id, cell, rotation, quarter}), o vacío: también lleva el contorno.
var _preview_new: Dictionary = {}
## Mueble tomado con Mover (índice en OfficeState.furniture), o -1.
var _move_index: int = -1
var _preview_ok: bool = false
var _apply_preview := Callable()
# Terreno elegido en BuildPanel: esquinas (vacío si no hay), si se arrastra y la casilla del
# clic (compra si se suelta en el mismo lote).
var _land_press := Vector2i.ZERO
var _land_pressed: bool = false
# Lo que se hace si el jugador confirma.
var _pending_confirm := Callable()
var _pending_question: String = ""
# Lotes comprables con un clic (Builder.get_land_plots) y el que está bajo el ratón.
var _plots: Array[Dictionary] = []
var _hover_plot: int = -1
# Zoom con el que se dibujaron los nombres.
var _label_zoom: float = 0.0


func setup(grid: OfficeGrid) -> void:
	_grid = grid


## Activa o desactiva el modo construcción.
func set_active(active: bool) -> void:
	if is_confirming():
		answer_confirm(false)
	_active = active
	_dragging = false
	cancel_move()
	_clear_preview()
	refresh_land_plots()
	queue_redraw()


## Lotes marcados de la herramienta Terreno.
func get_land_plots() -> Array[Dictionary]:
	return _plots


## Recalcula los lotes marcados (al elegir la herramienta y tras comprar).
func refresh_land_plots() -> void:
	_plots = builder.get_land_plots() if _active and tool == TOOL_LAND else ([] as Array[Dictionary])
	_hover_plot = -1
	if _grid != null:
		_grid.get_land_overlay().set_plots(_plots, _hover_plot)
	queue_redraw()


## Compra unidades de un mueble para el inventario (desde la Tienda).
func buy(id: String, count: int) -> Dictionary:
	var result: Dictionary = builder.buy(id, count)
	EventBus.sound_requested.emit("build" if result["ok"] else "error")
	status_changed.emit(result["message"])
	if result["ok"] and _active:
		_update_preview(false)
	return result


## Compra el lote marcado que contiene esa casilla; si es un lote propio, pregunta si se vende.
func buy_land_plot_at(cell: Vector2i) -> Dictionary:
	var index: int = _plot_at(cell)
	if index < 0:
		var none: Dictionary = {"ok": false, "message": LAND_HINT}
		status_changed.emit(none["message"])
		return none
	var plot: Dictionary = _plots[index]
	if plot["action"] == "sell":
		if not plot["ok"]:
			_play_result(plot)
			status_changed.emit(plot["message"])
			return plot
		var rect: Rect2i = plot["rect"]
		var question: String = "¿Vender este terreno de %d m² por %s?" % [rect.get_area(), MoneyFormat.format(-int(plot["cost"]))]
		return ask_confirm(question, func() -> Dictionary: return sell_land_plot(rect))
	var result: Dictionary = builder.buy_land_cells(plot["cells"])
	_play_result(result)
	if not result["ok"]:
		# Lo que impide comprar (dinero, una habitación que se perdería).
		result = builder.quote_land_cells(plot["cells"])
	status_changed.emit(result["message"])
	refresh_land_plots()
	_update_preview(false)
	land_changed.emit()
	return result


## Vende un lote propio (sin preguntar).
func sell_land_plot(rect: Rect2i) -> Dictionary:
	var result: Dictionary = builder.sell_land_plot(rect)
	if result["ok"]:
		EventBus.sound_requested.emit("sell")
	refresh_land_plots()
	land_changed.emit()
	return result


# Índice del lote marcado (para comprar o vender) que contiene esa casilla, o -1.
func _plot_at(cell: Vector2i) -> int:
	for index: int in range(_plots.size()):
		if (_plots[index]["marked"] as Array).has(cell):
			return index
	return -1


func is_active() -> bool:
	return _active


## Deja una pregunta pendiente; action se hace si se acepta (answer_confirm).
func ask_confirm(question: String, action: Callable) -> Dictionary:
	_pending_confirm = action
	_pending_question = question
	confirm_changed.emit(question)
	return {"ok": false, "message": question}


## Indica si hay una pregunta esperando respuesta.
func is_confirming() -> bool:
	return _pending_confirm.is_valid()


## Responde la pregunta: con accept se hace; si no, se olvida.
func answer_confirm(accept: bool) -> Dictionary:
	var action: Callable = _pending_confirm
	_pending_confirm = Callable()
	_pending_question = ""
	confirm_changed.emit("")
	if not action.is_valid():
		return {"ok": false, "message": ""}
	var result: Dictionary = action.call() if accept else {"ok": false, "message": "No se hizo nada."}
	if accept:
		_play_result(result)
	status_changed.emit(result["message"])
	_update_preview(false)
	return result


func set_tool(new_tool: String) -> void:
	if is_confirming():
		answer_confirm(false)
	tool = new_tool
	_dragging = false
	cancel_move()
	_land_pressed = false
	refresh_land_plots()
	_update_preview()
	if tool == TOOL_LAND:
		status_changed.emit(LAND_HINT)
	elif tool == TOOL_NONE:
		status_changed.emit(NONE_HINT)
	if _is_room_tool():
		var missing: Array[String] = RoomRules.missing_mandatory(OfficeState.rooms)
		var hint: String = "Clic en un espacio cerrado con puerta."
		if not missing.is_empty():
			hint += " Faltan: %s." % ", ".join(missing)
		status_changed.emit(hint)


# Sonido de lo que hizo un clic: vender, construir o no se pudo. Una pregunta pendiente no suena.
func _play_result(result: Dictionary) -> void:
	if is_confirming() or tool == TOOL_NONE:
		return
	if not bool(result.get("ok", false)):
		EventBus.sound_requested.emit("error")
	else:
		EventBus.sound_requested.emit("sell" if tool == TOOL_SELL else "build")


## Indica si hay un mueble tomado con Mover.
func is_moving() -> bool:
	return _move_index >= 0


## Índice en OfficeState.furniture del mueble tomado con Mover, o -1.
func get_move_index() -> int:
	return _move_index


## Indica si lo tomado con Mover va colgado en una pared.
func is_moving_wall_item() -> bool:
	return is_moving() and FurnitureCatalog.is_wall_mounted(String(OfficeState.furniture[_move_index]["id"]))


## Toma con Mover el mueble index (si se puede); después un clic lo suelta.
func pick_up(index: int) -> Dictionary:
	var quote: Dictionary = builder.quote_pick_up(index)
	if not quote["ok"]:
		return quote
	_move_index = index
	_placement_rotation = int(OfficeState.furniture[index]["rotation"])
	move_changed.emit()
	_update_preview(false)
	return quote


## Suelta lo tomado con Mover sin moverlo (Esc, otra herramienta o salir de Construir).
func cancel_move() -> void:
	if _move_index < 0:
		return
	_move_index = -1
	move_changed.emit()
	_update_preview(false)


## Gira un cuarto de vuelta el mueble que se va a colocar.
func rotate_placement() -> void:
	_placement_rotation = (_placement_rotation + 1) % 4
	_update_preview()


# Los nombres van a tamaño fijo en pantalla: se redibujan al cambiar el zoom.
func _process(_delta: float) -> void:
	if _active and get_canvas_transform().get_scale().x != _label_zoom:
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not _active or _grid == null:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_R:
		rotate_placement()
		get_viewport().set_input_as_handled()
		return
	var mouse := event as InputEventMouse
	if mouse == null:
		return
	_pointer = _grid.world_to_grid(_grid.screen_to_world(mouse.position))
	if tool == TOOL_LAND:
		_land_input(event)
		return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_dragging = true
			_drag_start = _pointer
			_update_preview()
		elif _dragging:
			_update_preview(false)
			_dragging = false
			var result: Dictionary = _apply_preview.call() if _apply_preview.is_valid() else {
				"message": NONE_HINT if tool == TOOL_NONE else "No hay nada que hacer ahí."}
			_play_result(result)
			status_changed.emit(result["message"])
			_update_preview(false)
		get_viewport().set_input_as_handled()
	elif button != null and button.button_index == MOUSE_BUTTON_RIGHT:
		# El clic derecho arrastrado mueve la cámara; aquí solo cuenta el clic.
		if button.pressed:
			_right_press_position = button.position
		elif button.position.distance_to(_right_press_position) <= RIGHT_CLICK_SLOP_PX \
				and (_is_furniture_tool() or is_moving()):
			rotate_placement()
	elif event is InputEventMouseMotion:
		_update_preview()
		if _dragging:
			get_viewport().set_input_as_handled()


# Terreno: un clic compra un lote marcado (solo los que tocan el local).
func _land_input(event: InputEvent) -> void:
	var cell: Vector2i = Vector2i(_pointer.round())
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_land_pressed = true
			_land_press = cell
		elif _land_pressed:
			_land_pressed = false
			var index: int = _plot_at(cell)
			if index >= 0 and index == _plot_at(_land_press):
				buy_land_plot_at(cell)
			else:
				status_changed.emit(LAND_HINT)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var hover: int = _plot_at(cell)
		if hover != _hover_plot:
			_hover_plot = hover
			_grid.get_land_overlay().set_plots(_plots, _hover_plot)
			if hover >= 0:
				var plot: Dictionary = _plots[hover]
				var verb: String = "Clic para comprar: " if plot["action"] == "buy" else "Clic para vender. "
				status_changed.emit((verb + String(plot["message"])) if plot["ok"] else String(plot["message"]))
			queue_redraw()


func _is_room_tool() -> bool:
	return not RoomCatalog.get_type(tool).is_empty()


func _is_furniture_tool() -> bool:
	var info: Dictionary = FurnitureCatalog.get_item(tool)
	return not info.is_empty() and not bool(info["on_desk"])


func _clear_preview() -> void:
	_preview_quarter = -1
	_preview_cells.clear()
	_preview_edges.clear()
	_preview_front = Vector2i.ZERO
	_preview_item = -1
	_preview_new = {}
	_preview_ok = false
	_apply_preview = Callable()


# Recalcula la vista previa; si announce, avisa su costo.
func _update_preview(announce: bool = true) -> void:
	_clear_preview()
	var start: Vector2 = _drag_start if _dragging else _pointer
	var cell: Vector2i = Vector2i(_pointer.round())
	var quarter: int = FurnitureCatalog.quarter_at(_pointer)
	var quote: Dictionary = {}
	var info: Dictionary = FurnitureCatalog.get_item(tool)
	if tool == TOOL_LAND:
		# Los lotes marcados se dibujan aparte (_draw_land_plots).
		queue_redraw()
		return
	elif tool == TOOL_MOVE and (_move_index < 0 or _move_index >= OfficeState.furniture.size()):
		# Mover, paso 1: lo de bajo el ratón (lo colgado en la pared junto al ratón gana, como al vender).
		_move_index = -1
		var index: int = _wall_item_under_pointer()
		if index < 0:
			index = OfficeState.find_furniture_at(cell, quarter)
		if index >= 0:
			_preview_item = index
			quote = builder.quote_pick_up(index)
			_apply_preview = func() -> Dictionary: return pick_up(index)
	elif tool == TOOL_MOVE:
		# Mover, paso 2: el mueble tomado donde se soltaría, con su contorno.
		var moving: Dictionary = OfficeState.furniture[_move_index]
		var target: Dictionary = moving.duplicate()
		if FurnitureCatalog.is_wall_mounted(moving["id"]):
			var slot: Array = _wall_slot()
			target["cell"] = slot[0]
			target["rotation"] = slot[1]
		else:
			target["cell"] = cell
			target["rotation"] = _placement_rotation
			if FurnitureCatalog.is_small(moving["id"]):
				target["quarter"] = quarter
			_preview_front = FurnitureCatalog.get_front(_placement_rotation)
			_preview_cells = FurnitureCatalog.get_footprint(moving["id"], cell, _placement_rotation)
		_preview_new = target
		var index: int = _move_index
		quote = builder.quote_move(index, target["cell"], target["rotation"], int(target.get("quarter", -1)))
		var same: bool = target["cell"] == moving["cell"] and target["rotation"] == moving["rotation"] \
			and FurnitureCatalog.get_quarter(target) == FurnitureCatalog.get_quarter(moving)
		if same:
			quote = {"ok": true, "cost": 0, "message": "Clic para dejarlo donde estaba."}
		_apply_preview = func() -> Dictionary: return _drop(index, target, same)
	elif _is_furniture_tool() and bool(info["wall_mounted"]):
		# Objeto de pared: en la pared más cercana, del lado del ratón.
		var slot: Array = _wall_slot()
		var wall_cell: Vector2i = slot[0]
		var wall_rotation: int = slot[1]
		_preview_cells = [wall_cell]
		_preview_edges = [FurnitureCatalog.get_wall_edge(wall_cell, wall_rotation)]
		_preview_new = {"id": tool, "cell": wall_cell, "rotation": wall_rotation}
		quote = builder.quote_place(tool, wall_cell, wall_rotation)
		_apply_preview = func() -> Dictionary: return builder.place(tool, wall_cell, wall_rotation)
	elif (tool == TOOL_SELL or tool == TOOL_STORE) and _wall_item_under_pointer() >= 0:
		var hung: Dictionary = OfficeState.furniture[_wall_item_under_pointer()]
		var hung_cell: Vector2i = hung["cell"]
		var hung_rotation: int = hung["rotation"]
		_preview_item = _wall_item_under_pointer()
		_preview_cells = [hung_cell]
		if tool == TOOL_STORE:
			quote = builder.quote_store_wall_item(hung_cell, hung_rotation)
			_apply_preview = func() -> Dictionary: return builder.store_wall_item(hung_cell, hung_rotation)
		else:
			quote = builder.quote_sell_wall_item(hung_cell, hung_rotation)
			_apply_preview = func() -> Dictionary: return builder.sell_wall_item(hung_cell, hung_rotation)
	elif _is_furniture_tool():
		var placement_rotation: int = _placement_rotation
		var placement_quarter: int = quarter if FurnitureCatalog.is_small(tool) else -1
		_preview_cells = FurnitureCatalog.get_footprint(tool, cell, placement_rotation)
		_preview_quarter = placement_quarter
		_preview_front = FurnitureCatalog.get_front(placement_rotation)
		_preview_new = {"id": tool, "cell": cell, "rotation": placement_rotation, "quarter": placement_quarter}
		quote = builder.quote_place(tool, cell, placement_rotation, placement_quarter)
		_apply_preview = func() -> Dictionary: return builder.place(tool, cell, placement_rotation, placement_quarter)
	elif not info.is_empty() and FurnitureCatalog.is_monitor(tool):  # segundo monitor
		_preview_cells = _footprint_at(cell)
		quote = builder.quote_install_monitor(tool, cell)
		_apply_preview = func() -> Dictionary: return builder.install_monitor(tool, cell)
	elif not info.is_empty():  # computadora
		_preview_cells = _footprint_at(cell)
		quote = builder.quote_install_computer(tool, cell)
		_apply_preview = func() -> Dictionary: return builder.install_computer(tool, cell)
	elif tool == TOOL_UPGRADE:
		_preview_cells = _footprint_at(cell)
		quote = builder.quote_upgrade(cell)
		_apply_preview = func() -> Dictionary: return builder.upgrade(cell)
	elif tool == TOOL_ROTATE:
		quote = builder.quote_rotate(cell, quarter)
		var index: int = OfficeState.find_furniture_at(cell, quarter)
		if index >= 0:
			var item: Dictionary = OfficeState.furniture[index]
			_preview_item = index
			_preview_cells = FurnitureCatalog.get_footprint(item["id"], item["cell"], int(item["rotation"]) + 1)
			_preview_quarter = FurnitureCatalog.get_quarter(item)
			_preview_front = FurnitureCatalog.get_front(int(item["rotation"]) + 1)
		_apply_preview = func() -> Dictionary: return builder.rotate(cell, quarter)
	elif tool == TOOL_CEO_SEAT:
		_preview_cells = _footprint_at(cell)
		quote = builder.quote_set_ceo_seat(cell)
		_apply_preview = func() -> Dictionary: return builder.set_ceo_seat(cell)
	elif _is_room_tool() or tool == TOOL_UNMARK_ROOM:
		if OfficeState.lot.has_point(cell):
			_preview_cells = _space_at(cell)
			if tool == TOOL_UNMARK_ROOM:
				quote = builder.quote_unmark_room(cell)
				_apply_preview = func() -> Dictionary: return builder.unmark_room(cell)
			else:
				var room_type: String = tool
				quote = builder.quote_mark_room(room_type, cell)
				if bool(quote.get("confirm", false)):
					# Mudar la Oficina Ejecutiva: el clic pregunta y la respuesta lo hace.
					var question: String = String(quote["message"])
					_apply_preview = func() -> Dictionary: return ask_confirm(question,
						func() -> Dictionary: return builder.move_ceo_office(cell))
				else:
					_apply_preview = func() -> Dictionary: return builder.mark_room(room_type, cell)
	elif tool == TOOL_SELL and _sell_targets_furniture(cell):
		_preview_cells = _footprint_at(cell, quarter)
		quote = builder.quote_sell_furniture_at(cell, quarter)
		_apply_preview = func() -> Dictionary: return builder.sell_furniture_at(cell, quarter)
	elif tool == TOOL_STORE:
		var stored: int = OfficeState.find_furniture_at(cell, quarter)
		if stored >= 0:
			_preview_item = stored
			_preview_cells = _footprint_at(cell, quarter)
			quote = builder.quote_store_furniture_at(cell, quarter)
			_apply_preview = func() -> Dictionary: return builder.store_furniture_at(cell, quarter)
	else:
		var changes: Array[Dictionary] = _structure_changes(start, _pointer)
		for change: Dictionary in changes:
			if change.has("edge"):
				_preview_edges.append(change["edge"])
			else:
				_preview_cells.append(change["cell"])
		if not changes.is_empty():
			quote = builder.quote(changes)
			_apply_preview = func() -> Dictionary: return builder.apply(changes)
	if not quote.is_empty():
		_preview_ok = quote["ok"]
		if announce:
			status_changed.emit(quote["message"])
	queue_redraw()


# Suelta lo tomado con Mover en target (o lo deja donde estaba).
func _drop(index: int, target: Dictionary, same: bool) -> Dictionary:
	if same:
		cancel_move()
		return {"ok": true, "message": "Se quedó donde estaba."}
	var result: Dictionary = builder.move(index, target["cell"], target["rotation"], int(target.get("quarter", -1)))
	if result["ok"]:
		_move_index = -1
		move_changed.emit()
	return result


# [casilla, rotación] de la cara de pared más cercana: el borde más cercano y la casilla del lado del ratón.
func _wall_slot() -> Array:
	var edge: Vector3i = GridEdge.nearest(_pointer)
	var cells: Array[Vector2i] = GridEdge.get_cells(edge)
	var cell: Vector2i = cells[0]
	if (Vector2(cells[1]) - _pointer).length_squared() < (Vector2(cells[0]) - _pointer).length_squared():
		cell = cells[1]
	var other: Vector2i = cells[1] if cell == cells[0] else cells[0]
	return [cell, FurnitureCatalog.FRONT_DIRECTIONS.find(cell - other)]


# Objeto colgado en la cara de pared junto al ratón (índice en furniture), o -1.
func _wall_item_under_pointer() -> int:
	var edge: Vector3i = GridEdge.nearest(_pointer)
	if GridEdge.distance_to(edge, _pointer) > SELL_EDGE_DISTANCE * 2.0:
		return -1
	var slot: Array = _wall_slot()
	return OfficeState.find_wall_item(slot[0], slot[1])


# Vender toma el mueble de la casilla salvo que el ratón esté junto a una pared o puerta.
func _sell_targets_furniture(cell: Vector2i) -> bool:
	if OfficeState.find_furniture_at(cell) < 0:
		return false
	var edge: Vector3i = GridEdge.nearest(_pointer)
	return OfficeState.get_edge(edge).is_empty() or GridEdge.distance_to(edge, _pointer) > SELL_EDGE_DISTANCE


# Casillas del espacio que contiene cell.
func _space_at(cell: Vector2i) -> Array[Vector2i]:
	var spaces: Array[Dictionary] = RoomRules.find_spaces(OfficeState.lot, OfficeState.edges)
	var index: int = RoomRules.space_index_at(spaces, cell)
	if index < 0:
		return [cell]
	return spaces[index]["cells"]


func _footprint_at(cell: Vector2i, quarter: int = -1) -> Array[Vector2i]:
	var index: int = OfficeState.find_furniture_at(cell, quarter)
	if index < 0:
		return [cell]
	var item: Dictionary = OfficeState.furniture[index]
	_preview_item = index
	_preview_quarter = FurnitureCatalog.get_quarter(item)
	return FurnitureCatalog.get_footprint(item["id"], item["cell"], item["rotation"])


# Cambios de pisos y bordes (de Builder.quote) para la herramienta actual.
func _structure_changes(start: Vector2, end: Vector2) -> Array[Dictionary]:
	var changes: Array[Dictionary] = []
	match tool:
		TOOL_WALL:
			for edge: Vector3i in _edge_line(_build_edge(start), end):
				changes.append({"edge": edge, "kind": ConstructionCatalog.WALL})
		TOOL_DOOR:
			changes.append({"edge": _piece_edge(end, true), "kind": ConstructionCatalog.DOOR})
		TOOL_WINDOW:
			changes.append({"edge": _piece_edge(end), "kind": ConstructionCatalog.WINDOW})
		TOOL_GLASS_DOOR:
			changes.append({"edge": _piece_edge(end, true), "kind": ConstructionCatalog.GLASS_DOOR})
		TOOL_SELL:
			var edge: Vector3i = GridEdge.nearest(end)
			if not OfficeState.get_edge(edge).is_empty() and GridEdge.distance_to(edge, end) <= SELL_EDGE_DISTANCE:
				changes.append({"edge": edge, "kind": ""})
			else:
				changes.append({"cell": Vector2i(end.round()), "kind": ConstructionCatalog.BARE_FLOOR})
		TOOL_ROTATE, TOOL_UNMARK_ROOM, TOOL_CEO_SEAT, TOOL_MOVE, TOOL_NONE:
			pass
		_:
			var first: Vector2i = Vector2i(start.round())
			var last: Vector2i = Vector2i(end.round())
			var area := Rect2i(first.min(last), (first - last).abs() + Vector2i.ONE)
			if OfficeState.build_blocks_enabled:
				area = BuildGrid.snap_rect_to_blocks(area)
			for x: int in range(area.position.x, area.end.x):
				for y: int in range(area.position.y, area.end.y):
					if OfficeState.lot.has_point(Vector2i(x, y)):
						changes.append({"cell": Vector2i(x, y), "kind": tool})
	return changes


# Borde de construcción bajo un punto: con bloques, solo en las líneas de bloque.
func _build_edge(grid_position: Vector2) -> Vector3i:
	if OfficeState.build_blocks_enabled:
		return BuildGrid.nearest_block_edge(grid_position)
	return GridEdge.nearest(grid_position)


# Borde para una puerta o ventana: la pared que ya está bajo el ratón (también una vieja fuera de bloque); si no hay,
# el borde de 1 m más cercano para una puerta (free) o el de construcción para una ventana.
func _piece_edge(grid_position: Vector2, free: bool = false) -> Vector3i:
	var edge: Vector3i = GridEdge.nearest(grid_position)
	if not OfficeState.get_edge(edge).is_empty() and GridEdge.distance_to(edge, grid_position) <= SELL_EDGE_DISTANCE * 2.0:
		return edge
	return edge if free else _build_edge(grid_position)


# Bordes de 1 m de la línea de start, de start hasta la altura de end (con bloques, start ya está en una línea de bloque).
func _edge_line(start: Vector3i, end: Vector2) -> Array[Vector3i]:
	var edges: Array[Vector3i] = []
	if start.z == GridEdge.AXIS_X:
		var last: int = roundi(end.y)
		for y: int in range(mini(start.y, last), maxi(start.y, last) + 1):
			edges.append(Vector3i(start.x, y, GridEdge.AXIS_X))
	else:
		var last: int = roundi(end.x)
		for x: int in range(mini(start.x, last), maxi(start.x, last) + 1):
			edges.append(Vector3i(x, start.y, GridEdge.AXIS_Y))
	return edges


func _draw() -> void:
	if not _active:
		return
	_draw_room_labels()
	_draw_land_plots()
	var color: Color = PREVIEW_OK if _preview_ok else PREVIEW_BAD
	var outline: PackedVector2Array = get_selection_outline()
	if not outline.is_empty():
		draw_multiline(outline, color, SELECTION_LINE_WIDTH)
	else:
		_draw_preview_shapes(color)
	# Flecha hacia el frente del mueble.
	if _preview_front != Vector2i.ZERO and not _preview_cells.is_empty():
		var center := Vector2.ZERO
		for cell: Vector2i in _preview_cells:
			center += Vector2(cell)
		center /= _preview_cells.size()
		var tip: Vector2 = center + Vector2(_preview_front) * 0.45
		draw_line(_grid.grid_to_world(center), _grid.grid_to_world(tip), color, PREVIEW_LINE_WIDTH)
		draw_circle(_grid.grid_to_world(tip), PREVIEW_LINE_WIDTH * 1.5, color)


## Rectángulo (px) que ocupa el dibujo del mueble elegido; vacío si no hay.
func get_selection_bounds() -> Rect2:
	if not _active or _preview_item < 0 or _preview_item >= OfficeState.furniture.size():
		return Rect2()
	return _grid.get_furniture_bounds(OfficeState.furniture[_preview_item])


## Contorno punteado con la silueta del mueble elegido o del que se va a poner (pares de puntos, px);
## vacío si no hay.
func get_selection_outline() -> PackedVector2Array:
	if not _active:
		return PackedVector2Array()
	if _preview_item >= 0 and _preview_item < OfficeState.furniture.size():
		return _grid.get_furniture_outline(OfficeState.furniture[_preview_item], SELECTION_DASH, SELECTION_GAP)
	if not _preview_new.is_empty():
		return _grid.get_furniture_outline(_preview_new, SELECTION_DASH, SELECTION_GAP)
	return PackedVector2Array()


# Bordes y casillas de lo que se construye o se pone.
func _draw_preview_shapes(color: Color) -> void:
	for edge: Vector3i in _preview_edges:
		var ends: Array[Vector2] = GridEdge.get_endpoints(edge)
		draw_line(_grid.grid_to_world(ends[0]), _grid.grid_to_world(ends[1]), color, PREVIEW_LINE_WIDTH)
	for cell: Vector2i in _preview_cells:
		var center := Vector2(cell)
		var half := Vector2(0.5, 0.5)
		if _preview_quarter >= 0:  # mueble chico: solo su cuarto
			center += FurnitureCatalog.get_quarter_offset(_preview_quarter)
			half = Vector2(0.25, 0.25)
		var corners: PackedVector2Array = IsoBox.grid_rect_corners(_grid, center - half, center + half)
		corners.append(corners[0])
		draw_polyline(corners, color, PREVIEW_LINE_WIDTH / 2.0)


# Precio de los lotes marcados (los rellenos y bordes van en LandOverlay, bajo las paredes): el de cada
# lote que se compra y, bajo el ratón, lo que devuelve uno propio.
func _draw_land_plots() -> void:
	if tool != TOOL_LAND or _plots.is_empty():
		return
	var font: Font = ThemeDB.fallback_font
	var zoom: float = get_canvas_transform().get_scale().x
	for index: int in range(_plots.size()):
		var plot: Dictionary = _plots[index]
		var selling: bool = plot["action"] == "sell"
		if selling and index != _hover_plot:
			continue
		var center := Vector2.ZERO
		var cells: Array = plot["marked"]
		for cell: Vector2i in cells:
			center += Vector2(cell)
		draw_set_transform(_grid.grid_to_world(center / cells.size()), 0.0, Vector2.ONE / zoom)
		var amount: int = int(plot["cost"])
		var text: String = ("+" + MoneyFormat.format(-amount)) if selling else MoneyFormat.format(amount)
		var color: Color = (LABEL_SELL_COLOR if selling else LABEL_OK_COLOR) if plot["ok"] else LABEL_BAD_COLOR
		var at := Vector2(-LABEL_WIDTH / 2.0, LABEL_FONT_SIZE * 0.35)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, LABEL_WIDTH, LABEL_FONT_SIZE, LABEL_OUTLINE, LABEL_OUTLINE_COLOR)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, LABEL_WIDTH, LABEL_FONT_SIZE, color)
		draw_set_transform(Vector2.ZERO)


# Nombre de cada habitación y, debajo, si funciona.
func _draw_room_labels() -> void:
	var font: Font = ThemeDB.fallback_font
	_label_zoom = get_canvas_transform().get_scale().x
	for room: Dictionary in OfficeState.rooms:
		var cells: Array[Vector2i] = room["cells"]
		var center := Vector2.ZERO
		for cell: Vector2i in cells:
			center += Vector2(cell)
		center = _grid.grid_to_world(center / cells.size())
		var working: bool = builder.room_status(room)["ok"]
		var lines: Array[Array] = [
			[RoomCatalog.get_display_name(room["type"]), LABEL_COLOR],
			["Funciona" if working else "No funciona", LABEL_OK_COLOR if working else LABEL_BAD_COLOR],
		]
		var windows: int = OfficeState.count_room_windows(room)
		var door_points: int = OfficeState.get_room_door_ambiance(room)
		var ambiance: int = Ambiance.get_value(room, OfficeState.furniture, windows, door_points)
		if ambiance != 0:
			lines.append([Ambiance.describe(room, OfficeState.furniture, windows, door_points).split(" (")[0],
				LABEL_OK_COLOR if ambiance > 0 else LABEL_BAD_COLOR])
		# Escala inversa al zoom, para que el texto no crezca ni se pixele.
		draw_set_transform(center, 0.0, Vector2.ONE / _label_zoom)
		var text_position := Vector2(-LABEL_WIDTH / 2.0, 0.0)
		for line: Array in lines:
			draw_string_outline(font, text_position, line[0], HORIZONTAL_ALIGNMENT_CENTER, LABEL_WIDTH,
				LABEL_FONT_SIZE, LABEL_OUTLINE, LABEL_OUTLINE_COLOR)
			draw_string(font, text_position, line[0], HORIZONTAL_ALIGNMENT_CENTER, LABEL_WIDTH,
				LABEL_FONT_SIZE, line[1])
			text_position.y += LABEL_FONT_SIZE + 2
	draw_set_transform(Vector2.ZERO)
