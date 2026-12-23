# Sprites conectados: suelo, paredes con postes, árboles, muebles de piso y personajes se dibujan
# con las imágenes de data/sprites.json (SpriteLibrary).
extends Node

signal finished(failures: int, checks: int)

const GAME_SCENE: PackedScene = preload("res://scenes/main.tscn")
## Un cuadro de puerta y un poco más.
const DOOR_STEP: float = EdgePieceView.DOOR_FRAME_SECONDS * 1.01

var _failures: int = 0
var _checks: int = 0


func _ready() -> void:
	SaveManager.save_dir = "user://test_saves"
	_check_library()
	_check_furniture()
	_check_characters()
	_check_overlays()
	await _check_palette_drawing()
	await _check_game()
	finished.emit(_failures, _checks)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FALLO: " + message)


func _check_library() -> void:
	_expect(is_equal_approx(SpriteLibrary.get_scale(), 2.0), "2 px de sprite por px del mundo")
	var sprites: Dictionary = SpriteLibrary.get_data().get("sprites", {})
	_expect(sprites.size() >= 40, "hay sprites: %d" % sprites.size())
	for sprite: String in sprites:
		_expect(SpriteLibrary.get_texture(sprite) != null, "%s tiene su imagen importada" % sprite)
	_expect(not SpriteLibrary.has_sprite("no_existe") and SpriteLibrary.get_texture("no_existe") == null, "un nombre desconocido no da imagen")
	# Tramo alto de 72×160 con apoyo en (36, 142): en el mundo, la mitad.
	var rect: Rect2 = SpriteLibrary.get_rect("wall_tall_x")
	_expect(rect.is_equal_approx(Rect2(-18.0, -71.0, 36.0, 80.0)), "rectángulo de la pared alta en el mundo: %s" % rect)
	for kind: String in [ConstructionCatalog.WALL, ConstructionCatalog.DOOR, ConstructionCatalog.WINDOW, ConstructionCatalog.GLASS_DOOR]:
		for tall: bool in [true, false]:
			for axis: int in [GridEdge.AXIS_X, GridEdge.AXIS_Y]:
				var sprite: String = EdgePieceView.get_sprite_name(kind, tall, axis)
				_expect(SpriteLibrary.has_sprite(sprite), "hay sprite %s" % sprite)
	_expect(EdgePieceView.get_sprite_name("wall", true, GridEdge.AXIS_X) == "wall_tall_x", "nombre del tramo")
	# Postes: solo en las L.
	var plus_x: int = EdgePieceView.ARM_PLUS_X
	var plus_y: int = EdgePieceView.ARM_PLUS_Y
	var minus_x: int = EdgePieceView.ARM_MINUS_X
	var minus_y: int = EdgePieceView.ARM_MINUS_Y
	# Poste: wall_post_<−x><−y><+x><+y> con n (nada), l (bajo) o t (alto).
	_expect(EdgePieceView.get_corner_sprite({plus_x: true, plus_y: true}) == "wall_post_nntt", "esquina del fondo")
	_expect(EdgePieceView.get_corner_sprite({minus_y: true, plus_x: false}) == "wall_post_ntln", "esquina izquierda: alta que termina sobre baja")
	_expect(EdgePieceView.get_corner_sprite({minus_x: true, plus_y: false}) == "wall_post_tnnl", "esquina derecha")
	_expect(EdgePieceView.get_corner_sprite({minus_x: false, minus_y: false}) == "wall_post_llnn", "esquina del frente")
	_expect(EdgePieceView.get_corner_sprite({minus_y: true, plus_x: true}) == "wall_post_nttn", "con paredes arriba, la izquierda con las dos altas")
	_expect(EdgePieceView.get_corner_sprite({plus_x: true, minus_x: true}) == "" and EdgePieceView.get_corner_sprite({plus_y: false, minus_y: false}) == "",
		"dos tramos del mismo alto en línea no llevan poste")
	_expect(EdgePieceView.get_corner_sprite({plus_x: true, minus_x: false}) == "wall_post_lntn", "en línea con otro alto sí")
	_expect(EdgePieceView.get_corner_sprite({plus_x: true, plus_y: true, minus_x: true}) == "wall_post_tntt", "una T lleva su poste")
	_expect(EdgePieceView.get_corner_sprite({plus_x: false, plus_y: false, minus_x: false, minus_y: false}) == "wall_post_llll", "un cruce también")
	_expect(EdgePieceView.get_corner_sprite({plus_x: true}) == "", "la punta de una pared suelta no lleva poste")
	_expect(EdgePieceView.get_arm_code(ConstructionCatalog.DOOR, false) == "d" and EdgePieceView.get_arm_code(ConstructionCatalog.DOOR, true) == "h"
		and EdgePieceView.get_arm_code(ConstructionCatalog.WALL, true) == "t" and EdgePieceView.get_arm_code(ConstructionCatalog.GLASS_DOOR, false) == "l",
		"códigos de brazo: puertas d/h, lo demás como pared")
	_expect(EdgePieceView.get_corner_sprite({minus_x: "d", plus_x: "d"}) == "wall_post_dndn", "dos puertas bajas en línea: jamba compartida")
	_expect(EdgePieceView.get_corner_sprite({minus_y: "h", plus_y: "h"}) == "wall_post_nhnh", "dos puertas altas en línea: jamba compartida")
	_expect(EdgePieceView.get_corner_sprite({minus_x: "l", plus_x: "d"}) == "" and EdgePieceView.get_corner_sprite({minus_x: "d", plus_x: "l"}) == "",
		"pared y puerta del mismo alto en línea: sin poste")
	_expect(EdgePieceView.get_corner_sprite({minus_x: "t", plus_x: "t", plus_y: "d"}) == "wall_post_tntd", "puerta baja contra una pared alta: el poste la dibuja como puerta")
	_expect(EdgePieceView.get_corner_sprite({minus_y: "d", plus_x: "l"}) == "wall_post_nlln", "una puerta atrás del poste cuenta como pared")
	# Familias de pasto: fijas por casilla y salen las cuatro.
	var seen: Dictionary[String, int] = {}
	for x: int in range(60):
		for y: int in range(60):
			var family: String = MapDecor.get_grass_family(Vector2i(x, y))
			seen[family] = int(seen.get(family, 0)) + 1
	_expect(seen.size() == MapDecor.GRASS_FAMILIES.size(), "salen las cuatro familias de pasto: %s" % seen)
	_expect(MapDecor.get_grass_family(Vector2i(7, 9)) == MapDecor.get_grass_family(Vector2i(7, 9)), "la familia de una casilla no cambia")


# Cada mueble de piso con sprite en las 4 rotaciones; las sillas en asiento y respaldo.
func _check_furniture() -> void:
	for id: String in FurnitureCatalog.get_ids():
		for rotation: int in range(4):
			var sprite: String = SpriteLibrary.get_furniture_sprite(id, rotation)
			if FurnitureCatalog.is_monitor(id):
				# La pantalla extra va dibujada en el escritorio largo.
				_expect(sprite.is_empty(), "%s no tiene sprite propio" % id)
				continue
			if FurnitureCatalog.is_wall_mounted(id):
				_expect(sprite.is_empty(), "%s (de pared) no está entre los muebles de piso" % id)
				for axis: int in [GridEdge.AXIS_X, GridEdge.AXIS_Y]:
					var hung: String = SpriteLibrary.get_wall_item_sprite(id, axis, rotation)
					_expect(SpriteLibrary.get_texture(hung) != null and hung.ends_with("_x" if axis == GridEdge.AXIS_X else "_y"),
						"%s tiene sprite para el eje %d: «%s»" % [id, axis, hung])
					var back: String = SpriteLibrary.get_wall_item_sprite(id, axis, rotation, true)
					_expect(SpriteLibrary.get_texture(back) != null and back.contains("_back_"),
						"%s tiene vista de espaldas para el eje %d: «%s»" % [id, axis, back])
				_expect(SpriteLibrary.get_wall_item_base(id) > 0.0, "%s empieza sobre el piso" % id)
				continue
			_expect(SpriteLibrary.get_texture(sprite) != null, "%s r%d tiene sprite: «%s»" % [id, rotation, sprite])
			if FurnitureView.has_backrest(id):
				_expect(sprite.contains("_seat") and SpriteLibrary.get_furniture_sprite(id, rotation, "back").contains("_back"),
					"%s r%d va en asiento y respaldo" % [id, rotation])
			if id != "rug":
				_expect(not SpriteLibrary.get_furniture_sprite(id, rotation, "shadow").is_empty(), "%s r%d tiene sombra" % [id, rotation])
	_expect(SpriteLibrary.get_furniture_sprite("basic_chair", 5) == SpriteLibrary.get_furniture_sprite("basic_chair", 1),
		"la rotación da la vuelta")
	_expect(SpriteLibrary.get_furniture_sprite("small_plant", 0).ends_with("_q"), "el mueble chico usa su versión de cuarto de casilla")
	_expect(SpriteLibrary.get_furniture_sprite("no_existe", 0).is_empty(), "un mueble desconocido no da sprite")
	# El escritorio largo se dibuja entero: un sprite por computadora y pantallas extra.
	for rotation: int in range(4):
		for entry: Array in [["basic_computer", 0, "desk_long_basic"], ["pro_computer", 0, "desk_long_pro1"],
				["pro_computer", 1, "desk_long_pro2"], ["pro_computer", 2, "desk_long_pro3"]]:
			var whole: String = SpriteLibrary.get_desk_set_sprite("long_desk", entry[0], entry[1], rotation)
			_expect(whole == "%s_r%d" % [entry[2], rotation] and SpriteLibrary.get_texture(whole) != null
				and SpriteLibrary.get_texture(whole + "_shadow") != null, "largo con %s y %d pantallas extra: «%s»" % [entry[0], entry[1], whole])
	_expect(SpriteLibrary.get_desk_set_sprite("simple_desk", "pro_computer", 0, 0).is_empty()
		and SpriteLibrary.get_desk_set_sprite("long_desk", "", 0, 0).is_empty(), "el sencillo y el largo vacío van con su sprite de siempre")
	_expect(SpriteLibrary.get_seat_x("desk_long_pro1") > 0.5 and is_equal_approx(SpriteLibrary.get_seat_x("computer_basic"), 0.5)
		and SpriteLibrary.get_seat_x("no_existe") < 0.0, "dónde queda el teclado de cada sprite")


# Las hojas traen índices de color; cada aspecto pone los suyos con un shader.
func _check_palettes() -> void:
	var characters: Dictionary = SpriteLibrary.get_data()["characters"]
	_expect(characters["looks"]["office_f1_v2"] == characters["looks"]["office_f1"]
		and characters["tool_looks"]["cleaning_v1"] == characters["tool_looks"]["cleaning"], "las paletas usan la misma hoja")
	_expect(SpriteLibrary.get_character_material("no_existe") == null, "un aspecto desconocido no tiene paleta")
	var material: ShaderMaterial = SpriteLibrary.get_character_material("woman_executive_f2_v2")
	var colors: Array = characters["palettes"]["woman_executive_f2_v2"]
	var shared: Array = characters["shared_colors"]
	_expect(material != null and material == SpriteLibrary.get_character_material("woman_executive_f2_v2"), "cada aspecto tiene un solo material")
	var table: Image = (material.get_shader_parameter("palette") as Texture2D).get_image()
	_expect(table.get_width() == colors.size() + shared.size() and table.get_width() <= 256, "la tabla trae los colores del aspecto y los de las sillas")
	_expect(table.get_pixel(3, 0).is_equal_approx(Color(String(colors[3]))) and table.get_pixel(colors.size(), 0).is_equal_approx(Color(String(shared[0]))),
		"los colores llegan en su lugar")
	_expect(characters["palettes"]["office"] != characters["palettes"]["office_v1"], "cada paleta tiene sus colores")
	# Hojas de un canal, dentro del límite de textura, con sitio para todos los cuadros y sin índices fuera de la tabla.
	var cell := Vector2i(int(characters["cell"][0]), int(characters["cell"][1]))
	var frames: int = 0
	for pose: String in characters["poses"]:
		frames = maxi(frames, int(characters["poses"][pose]["column"]) + int(characters["poses"][pose]["frames"]))
	var rows: int = 4 * ceili(float(frames) / float(characters["wrap"]))
	for look: String in ["office", "woman_f2", "cleaning_f1"]:
		var image: Image = SpriteLibrary.get_portrait(look)["texture"].get_image()
		_expect(image.get_format() == Image.FORMAT_L8 and image.get_size() == Vector2i(int(characters["wrap"]), rows) * cell
			and maxi(image.get_width(), image.get_height()) <= 8192, "hoja de %s: %s" % [look, image.get_size()])
		var top: int = 0
		for value: int in image.get_data():
			top = maxi(top, value)
		_expect(top > colors.size() and top < table.get_width(), "índices de %s dentro de la tabla: %d" % [look, top])


# Manchas de suciedad y globos de estado con sprites.
func _check_overlays() -> void:
	# Iconos de la barra: 24×24 en blanco (Godot los tiñe con el color del texto).
	for icon: String in ["build", "frame", "walls", "staff", "projects", "teams", "bank", "company", "ceo", "settings"]:
		var texture: Texture2D = SpriteLibrary.get_ui_icon(icon)
		_expect(texture != null and texture.get_size() == Vector2(24, 24), "icono de la barra %s" % icon)
	var dirt: Array[String] = SpriteLibrary.get_dirt_sprites()
	_expect(dirt.size() == 3 and dirt[0] == "dirt_0", "tres manchas: %s" % [dirt])
	var cells: Array[Vector2i] = []
	for x: int in range(4):
		for y: int in range(3):
			cells.append(Vector2i(x, y))
	var max_dirt: float = float(StaffCatalog.get_cleaning("max_dirt"))
	var overlay := DirtOverlay.new()
	var half: Array[Array] = overlay.get_stains({"type": "work_area", "cells": cells, "dirt": max_dirt / 2.0})
	var full: Array[Array] = overlay.get_stains({"type": "work_area", "cells": cells, "dirt": max_dirt})
	var spots: Dictionary[Vector2i, bool] = {}
	for stain: Array in full:
		spots[stain[0]] = true
	_expect(half.size() == 6 and full.size() == cells.size() and spots.size() == cells.size(),
		"media suciedad, media habitación manchada; al máximo, todas las casillas: %d, %d" % [half.size(), full.size()])
	_expect(full.slice(0, half.size()) == half and dirt.has(String(full[0][1])), "al ensuciarse se suman manchas sin mover las que había")
	_expect(overlay.get_stains({"type": "work_area", "cells": cells, "dirt": 0.0}).is_empty(), "limpia, sin manchas")
	overlay.free()
	for icon: String in OfficeCharacter.STATUS_ICONS:
		var sprite: String = SpriteLibrary.get_status_icon_sprite(icon)
		_expect(sprite == "status_" + icon and SpriteLibrary.get_texture(sprite) != null, "globo de %s: «%s»" % [icon, sprite])
	_expect(SpriteLibrary.get_status_icon_sprite("no_existe").is_empty(), "un icono desconocido no tiene globo")


# Al dibujar, el lienzo toma la paleta del aspecto y la cambia con él.
func _check_palette_drawing() -> void:
	var canvas := Node2D.new()
	var drawn: Array[String] = ["office_v1"]
	canvas.draw.connect(func() -> void: SpriteLibrary.draw_character(canvas, drawn[0], "stand", 0, 0))
	add_child(canvas)
	await get_tree().process_frame
	var first_material: Material = canvas.material
	drawn[0] = "office"
	canvas.queue_redraw()
	await get_tree().process_frame
	_expect(first_material != null and first_material == SpriteLibrary.get_character_material("office_v1")
		and canvas.material == SpriteLibrary.get_character_material("office"), "al dibujar, el lienzo toma la paleta del aspecto")
	canvas.queue_free()


# Los 8 conjuntos de personajes en sus 3 formas y 3 paletas, con todas las poses.
func _check_characters() -> void:
	for woman: bool in [false, true]:
		for outfit: String in ["casual", "office", "executive", "cleaning"]:
			for number: int in range(9):
				var look: String = OfficeCharacter.make_look(woman, outfit, number)
				_expect(SpriteLibrary.has_character_look(look), "hay hoja para %s" % look)
	_expect(OfficeCharacter.make_look(true, "casual", 0) == "woman" and OfficeCharacter.make_look(false, "office", 1) == "office_v1"
		and OfficeCharacter.make_look(false, "office", 4) == "office_f1_v1"
		and OfficeCharacter.make_look(true, "executive", 8) == "woman_executive_f2_v2", "nombres de los aspectos")
	_expect(not SpriteLibrary.has_character_look("no_existe"), "un aspecto desconocido no tiene hoja")
	_check_palettes()
	_expect(SpriteLibrary.get_character_frames("walk") == 8 and SpriteLibrary.get_character_frames("idle") == 4
		and SpriteLibrary.get_character_frames("type") == 4 and SpriteLibrary.get_character_frames("sit") == 1
		and SpriteLibrary.get_character_frames("no_existe") == 0, "cuadros de cada pose")
	for chair: String in ["basic_chair", "ergonomic_chair", "mesh_chair", "manager_chair", "executive_chair",
			"visitor_chair", "stool"]:
		_expect(not SpriteLibrary.get_furniture_sprite(chair, 0).is_empty(), "%s tiene dibujo" % chair)
		_expect(SpriteLibrary.has_character_pose("sit_" + chair) and SpriteLibrary.get_character_frames("type_" + chair) == 4,
			"hay cuadros de sentado y tecleando en %s" % chair)
	_expect(not SpriteLibrary.has_character_pose("sit_waiting_sofa"), "en un asiento que no es silla, la pose suelta")
	_check_sofa()
	_expect(OfficeCharacter.is_woman_name("Ana García") and not OfficeCharacter.is_woman_name("Carlos García"), "el nombre dice si es mujer")


# En el sofá de espera visto de frente la persona se adelanta (las piernas pasan el canto); de espaldas, no.
func _check_sofa() -> void:
	var before: Array[Dictionary] = OfficeState.furniture
	for rotation: int in range(4):
		OfficeState.furniture = [{"id": "waiting_sofa", "cell": Vector2i(2, 2), "rotation": rotation, "assigned_to": ""}]
		var person := OfficeCharacter.new()
		person.set_seat(Vector2i(2, 2))
		person._refresh_seat()
		var forward := Vector2.ZERO
		if rotation == 1 or rotation == 2:
			forward = Vector2(FurnitureCatalog.get_front(rotation)) * OfficeCharacter.SOFA_FORWARD
		_expect(person._tuck.is_equal_approx(forward), "sofá r%d: adelantado %s (debe %s)" % [rotation, person._tuck, forward])
		person.free()
	OfficeState.furniture = before


func _check_game() -> void:
	SaveManager.new_game()
	var game: Node = GAME_SCENE.instantiate()
	add_child(game)
	await get_tree().process_frame
	GameClock.stop()
	var grid: OfficeGrid = game.get_node("OfficeGrid")
	var floor_layer: TileMapLayer = grid.get_node("Floor")
	var source: TileSetAtlasSource = floor_layer.tile_set.get_source(floor_layer.tile_set.get_source_id(0))
	_expect(source.texture.resource_path == String(SpriteLibrary.get_ground()["file"]), "el suelo usa el atlas de sprites")
	var rows: Dictionary = grid.get("_atlas_rows")
	for style: String in ["bare", "carpet", "wood", "ceramic", MapDecor.GRASS, MapDecor.OUTSIDE, MapDecor.PATH,
			MapDecor.SIDEWALK, MapDecor.ROAD, ConstructionCatalog.TERRAIN]:
		_expect(rows.has(style), "el atlas tiene %s" % style)
	# Dentro del local, una variante de su piso por casilla; afuera, pasto o camino.
	var variants: Dictionary[int, bool] = {}
	for cell: Vector2i in floor_layer.get_used_cells():
		var coords: Vector2i = floor_layer.get_cell_atlas_coords(cell)
		_expect(source.has_tile(coords), "casilla %s con una losa que existe" % cell)
		if grid.is_in_lot(cell):
			variants[coords.x] = true
	_expect(variants.size() > 2, "el piso usa más de dos variantes: %d" % variants.size())
	# Cada tramo con su sprite; las cuatro esquinas del local llevan poste.
	var with_post: int = 0
	var pieces: int = 0
	for child: Node in grid.get_node("Objects").get_children():
		if child is EdgePieceView and not child.is_queued_for_deletion():
			var view: EdgePieceView = child
			pieces += 1
			_expect(view.get_sprite() == EdgePieceView.get_sprite_name(view.kind, view.tall, view.edge.z),
				"el tramo %s usa %s" % [view.name, view.get_sprite()])
			if view.get_post_count() > 0:
				with_post += 1
	_expect(pieces > 0 and with_post >= 8, "tramos con poste de esquina: %d de %d" % [with_post, pieces])
	var trees: Array[TreeView] = grid.get_trees()
	var kinds: Dictionary[String, bool] = {}
	for tree: TreeView in trees:
		_expect(SpriteLibrary.has_sprite(tree.get_sprite()) and SpriteLibrary.has_sprite(tree.get_sprite() + "_shadow"),
			"árbol con sprite y sombra: %s" % tree.get_sprite())
		kinds[tree.get_sprite()] = true
	_expect(trees.size() > 0 and kinds.size() > 3, "árboles de varias clases: %d" % kinds.size())
	var furniture_views: int = 0
	for child: Node in grid.get_node("Objects").get_children():
		if child is FurnitureView and not child.is_queued_for_deletion():
			var piece: FurnitureView = child
			if FurnitureCatalog.is_wall_mounted(piece.item_id):
				continue
			furniture_views += 1
			_expect(SpriteLibrary.has_sprite(piece.get_sprite()), "%s usa un sprite: «%s»" % [piece.name, piece.get_sprite()])
	_expect(furniture_views >= 2, "hay muebles dibujados: %d" % furniture_views)
	# Objetos de pared: sprite en las caras que se ven de frente (+x o +y); de espaldas, el dibujo provisional.
	OfficeState.furniture.append({"id": "painting", "cell": Vector2i(0, 4), "rotation": 1})
	OfficeState.furniture.append({"id": "wall_clock", "cell": Vector2i(4, 0), "rotation": 2})
	OfficeState.furniture.append({"id": "painting", "cell": Vector2i(2, 1), "rotation": 3})
	OfficeState.furniture.append({"id": "presentation_screen", "cell": Vector2i(0, 6), "rotation": 1})
	EventBus.office_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_check_screen(grid)
	_check_wall_shadows(grid)
	_check_door(grid)
	var hung_sprites: Dictionary[String, String] = {}
	for child: Node in grid.get_node("Objects").get_children():
		if child is FurnitureView and not child.is_queued_for_deletion() and FurnitureCatalog.is_wall_mounted((child as FurnitureView).item_id):
			hung_sprites["%s_%d" % [(child as FurnitureView).item_id, (child as FurnitureView).rotation_index]] = (child as FurnitureView).get_sprite()
	_expect(String(hung_sprites.get("painting_1", "")).begins_with("painting") and String(hung_sprites.get("painting_1", "")).ends_with("_x"),
		"cuadro en pared del eje x: %s" % hung_sprites.get("painting_1", ""))
	_expect(hung_sprites.get("wall_clock_2", "") == "wall_clock_y", "reloj en pared del eje y: %s" % hung_sprites.get("wall_clock_2", ""))
	_expect(String(hung_sprites.get("painting_3", "")).begins_with("painting") and String(hung_sprites.get("painting_3", "")).contains("_back_"),
		"de espaldas, su vista de espaldas: %s" % hung_sprites.get("painting_3", ""))
	# Con ↕ todas las paredes van altas y lo colgado en una pared baja se ve a su tamaño.
	var front_edge: Vector3i = OfficeState.get_entrance_edge()
	_expect(not grid.is_tall_edge(front_edge) and not game.are_walls_up(), "al empezar las paredes de adelante van bajas")
	game.set_walls_up(true)
	await get_tree().process_frame
	var all_tall: bool = true
	for child: Node in grid.get_node("Objects").get_children():
		if child is EdgePieceView and not child.is_queued_for_deletion():
			all_tall = all_tall and (child as EdgePieceView).tall
	_expect(game.are_walls_up() and grid.is_tall_edge(front_edge) and all_tall, "paredes arriba: todas a su alto")
	_expect((game.get_node("BuildPanel") as BuildPanel).get_walls_button() != null and (game.get_node("BuildPanel") as BuildPanel).get_walls_button().button_pressed
		and not (game.get_node("BuildPanel") as BuildPanel).get_walls_button().tooltip_text.is_empty(), "el botón Paredes de Construir queda marcado y tiene descripción")
	game.set_walls_up(false)
	await get_tree().process_frame
	_expect(not game.are_walls_up() and not grid.is_tall_edge(front_edge), "paredes abajo otra vez")
	# Al elegir un objeto de pared en Construir suben solas y al salir vuelven.
	var build_panel: BuildPanel = game.get_node("BuildPanel")
	build_panel.set_build_mode(true)
	build_panel.select_tool("painting")
	await get_tree().process_frame
	_expect(game.are_walls_up() and not (game.get_node("BuildPanel") as BuildPanel).get_walls_button().button_pressed, "colgando algo las paredes suben solas")
	build_panel.select_tool(BuildController.TOOL_WALL)
	await get_tree().process_frame
	_expect(not game.are_walls_up(), "con otra herramienta bajan")
	build_panel.set_build_mode(false)
	await get_tree().process_frame
	# El CEO camina mirando hacia donde va y, sentado frente a su computadora, teclea mirándola.
	var ceo: Ceo = game.get("ceo")
	_expect(SpriteLibrary.has_character_look(ceo.look), "el CEO tiene aspecto: %s" % ceo.look)
	ceo.update_routine(true)
	GameClock.start()
	var walked: Dictionary[String, bool] = {}
	var guard: int = 0
	var facing_ok: bool = true
	while ceo.activity != OfficeCharacter.Activity.SEATED and guard < 4000:
		var before: Vector2 = ceo.grid_position
		await get_tree().process_frame
		guard += 1
		var walking: Dictionary = ceo.get_sprite_state()
		walked[String(walking["pose"])] = true
		# En un tramo recto (no en el cuadro en que dobla) mira hacia donde avanzó.
		var moved: Vector2 = ceo.grid_position - before
		if String(walking["pose"]) == "walk" and (moved.x == 0.0) != (moved.y == 0.0):
			facing_ok = facing_ok and FurnitureCatalog.get_front(int(walking["facing"])) == Vector2i(moved.sign())
	_expect(facing_ok, "camina mirando hacia donde va")
	GameClock.stop()
	_expect(walked.has("walk"), "caminando usa la animación de caminar")
	var seated: Dictionary = ceo.get_sprite_state()
	_expect(String(seated["pose"]) == "type", "sentado frente a su computadora teclea: %s" % seated["pose"])
	var desk_cell: Vector2i = ceo.get_seat_cell() + FurnitureCatalog.get_front(int(seated["facing"]))
	var desk: int = OfficeState.find_furniture_at(desk_cell)
	_expect(desk >= 0 and not String(OfficeState.furniture[desk].get("computer", "")).is_empty(), "mira hacia su computadora")
	# Sentado se dibuja con su silla en un solo cuadro: la silla no se dibuja aparte.
	_expect(OfficeCharacter.draws_chair_at(ceo.get_seat_cell()), "la silla del CEO se dibuja con él")
	ceo.standing = true
	_expect(String(ceo.get_sprite_state()["pose"]) == "idle", "de pie en su lugar no teclea")
	_expect(not OfficeCharacter.draws_chair_at(ceo.get_seat_cell()), "de pie, la silla vuelve a dibujarse sola")
	ceo.standing = false
	_expect(OfficeCharacter.draws_chair_at(ceo.get_seat_cell()), "y al sentarse otra vez, con él")
	game.queue_free()
	await get_tree().process_frame


# La pantalla de presentaciones se prende en horario con sus cuadros de frente y se apaga fuera.
func _check_screen(grid: OfficeGrid) -> void:
	var screen: FurnitureView = null
	var strips: int = 0
	for child: Node in grid.get_node("Objects").get_children():
		if child is FurnitureView and not child.is_queued_for_deletion() and (child as FurnitureView).item_id == "presentation_screen":
			screen = child
			strips += 1
	# Mide dos tramos: va en tres tiras (la suya y media de cada vecina) para que la pared de al lado no la tape.
	_expect(FurnitureView.get_wall_reach("presentation_screen") == 1 and strips == 3 and FurnitureView.get_wall_reach("painting") == 0,
		"la pantalla va en 3 tiras de pared: %d" % strips)
	_expect(screen != null and screen.can_play() and SpriteLibrary.get_wall_item_play_frames("presentation_screen") == 12,
		"la pantalla se prende y tiene 12 cuadros")
	if screen == null:
		return
	var hour: int = GameClock.get_hour()
	var on: bool = hour >= GameConstants.PRESENTATION_SCREEN_HOURS.x and hour < GameConstants.PRESENTATION_SCREEN_HOURS.y
	_expect(on == screen.get_sprite().contains("_play_"), "a las %d la pantalla %s: %s" % [hour, "prendida" if on else "apagada", screen.get_sprite()])
	screen.set_screen_frame(5)
	_expect(screen.get_sprite().ends_with("_x_play_5"), "cuadro 5: %s" % screen.get_sprite())
	screen.set_screen_frame(0)
	_expect(screen.get_sprite() == "presentation_screen_x", "apagada: %s" % screen.get_sprite())


# Cada pared alta del local deja su sombra en la casilla de adentro.
func _check_wall_shadows(grid: OfficeGrid) -> void:
	var shadows: Array[Array] = grid.get_wall_shadows().get_shadows()
	var inside: bool = true
	for shadow: Array in shadows:
		inside = inside and grid.is_in_lot(shadow[0]) and String(shadow[1]).begins_with("wall_tall_")
	_expect(shadows.size() > 0 and inside, "sombras de las paredes altas dentro del local: %d" % shadows.size())
	_expect(SpriteLibrary.get_wall_shadow_sprite(GridEdge.AXIS_X) == "wall_tall_x_shadow"
		and SpriteLibrary.get_wall_shadow_sprite(GridEdge.AXIS_Y) == "wall_tall_y_shadow", "sprites de sombra por eje")


# Una puerta alta se abre de a un cuadro con alguien cerca y se cierra cuando se va; la baja no se abre.
func _check_door(grid: OfficeGrid) -> void:
	var edge := Vector3i(4, 2, GridEdge.AXIS_Y)
	var door := EdgePieceView.new()
	grid.get_node("Objects").add_child(door)
	door.setup(grid, edge, ConstructionCatalog.DOOR, true)
	var low := EdgePieceView.new()
	grid.get_node("Objects").add_child(low)
	low.setup(grid, edge, ConstructionCatalog.DOOR, false)
	_expect(door.can_open() and not low.can_open() and SpriteLibrary.get_door_frames(ConstructionCatalog.DOOR) == 6,
		"la puerta alta tiene 6 cuadros de abrir y la baja ninguno")
	var doors: Array[EdgePieceView] = grid.get_doors()
	doors.append(door)
	var visitor := Node2D.new()
	grid.get_node("Objects").add_child(visitor)
	var ends: Array[Vector2] = GridEdge.get_endpoints(edge)
	visitor.position = grid.grid_to_world((ends[0] + ends[1]) / 2.0 + Vector2(0.0, 0.5))
	var people: Array[Node2D] = [visitor]
	grid.set("_characters", people)
	grid.update_doors()
	door._process(DOOR_STEP)
	_expect(door.get_door_frame() == 1, "abre de a un cuadro: %d" % door.get_door_frame())
	door._process(1.0)
	_expect(door.get_door_frame() == 6 and SpriteLibrary.has_sprite(SpriteLibrary.get_door_frame_sprite(door.get_sprite(), 6)),
		"abierta del todo con su cuadro: %d" % door.get_door_frame())
	visitor.position = grid.grid_to_world(Vector2(ends[0]) + Vector2(3.0, 3.0))
	grid.update_doors()
	door._process(1.0)
	_expect(door.get_door_frame() == 0, "sin nadie cerca se cierra: %d" % door.get_door_frame())
	doors.erase(door)
	for node: Node in [door, low, visitor]:
		node.queue_free()
