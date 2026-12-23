# Transición de un día al otro: al irse el último la pantalla tapa la oficina 10 s o más, las horas pasan
# detrás y al terminar entra el CEO; los eventos la cortan y después sigue.
# Parte de test_all; sola: Godot --headless --path . res://tests/test_all.tscn -- --only=new_day
extends Node

## Terminó: cuántas comprobaciones fallaron y cuántas se hicieron (lo escucha test_all).
signal finished(failures: int, checks: int)

const GAME_SCENE: PackedScene = preload("res://scenes/main.tscn")
const STEP: float = 0.1
const MAX_STEPS: int = 400
const NEVER_DAYS: float = 1000000000.0
const ALWAYS_DAYS: float = 0.001

var _failures: int = 0
var _checks: int = 0
var _game: Node
var _screen: NewDayScreen


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		print("Esta escena es una prueba automática sin ventana; se abre el juego normal.")
		get_tree().change_scene_to_packed.call_deferred(GAME_SCENE)
		return
	SaveManager.save_dir = "user://test_saves"
	var demo_before: bool = SaveManager.start_with_demo
	_check_sky()
	# Sin eventos al azar; _check_event los provoca.
	var mean_before: Array = Events._events_data()["mean_days"]
	_set_mean_days(NEVER_DAYS)
	SaveManager.start_with_demo = false
	await _check_night()
	await _check_skip_and_weekend()
	await _check_event()
	SaveManager.start_with_demo = true
	await _check_with_staff()
	Events._events_data()["mean_days"] = mean_before
	SaveManager.start_with_demo = demo_before
	SaveManager.new_game()
	finished.emit(_failures, _checks)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALLO: " + message)


func _set_mean_days(days: float) -> void:
	Events._events_data()["mean_days"] = [days]


# Partida nueva con la escena abierta; la prueba lleva los cuadros a mano.
func _open_game() -> void:
	SaveManager.new_game()
	_game = GAME_SCENE.instantiate()
	add_child(_game)
	await get_tree().process_frame
	_game.set_process(false)
	_screen = _game.get_node("NewDayScreen")


func _close_game() -> void:
	GameClock.stop()
	_game.queue_free()
	await get_tree().process_frame


# Manda al CEO a casa y lo da por salido.
func _send_ceo_home() -> void:
	Staff.set_ceo_at_work(false)
	(_game.ceo as OfficeCharacter).update_routine(false)
	(_game.ceo as OfficeCharacter).settle()


# Avanza la transición hasta que termine o se cumpla until; devuelve los segundos.
func _play(until: Callable = Callable()) -> float:
	var seconds: float = 0.0
	for step: int in range(MAX_STEPS):
		_game._update_new_day(STEP)
		seconds += STEP
		if not _screen.is_running() or (until.is_valid() and until.call()):
			break
	return seconds


func _check_sky() -> void:
	var midnight: Array[Color] = NewDayScreen.sky_colors(0.0)
	var noon: Array[Color] = NewDayScreen.sky_colors(12.0)
	_expect(midnight[0].get_luminance() < 0.1 and noon[0].get_luminance() > 0.2, "de noche el cielo es oscuro y de día claro")
	_expect(NewDayScreen.sky_colors(24.0)[0].is_equal_approx(midnight[0]), "a las 24 el cielo es el de las 0")


func _check_night() -> void:
	await _open_game()
	GameClock.fast_forward_hours(9)
	_game._update_new_day(STEP)
	_expect(not _screen.is_running(), "con el CEO en la oficina no hay transición")
	Staff.set_ceo_at_work(false)
	(_game.ceo as OfficeCharacter).update_routine(false)
	_game._update_new_day(STEP)
	_expect(not _screen.is_running(), "mientras el CEO camina a la salida tampoco")
	_send_ceo_home()
	GameClock.set_paused(true)
	_game._update_new_day(STEP)
	_expect(not _screen.is_running(), "en pausa no empieza")
	GameClock.set_paused(false)
	GameClock.set_speed_index(2)
	_game._update_new_day(STEP)
	_expect(_screen.is_running() and not GameClock.is_processing(), "al salir el CEO empieza y el reloj se para")
	_expect(_game._is_menu_open() and _game._is_camera_locked(), "tapa el juego: ni clics, ni atajos, ni cámara")
	_expect(_screen.get_text().contains("Lunes 1 · Mes 1") and _screen.get_text().contains("Fin del día"), "empieza en el día que termina")
	var seconds: float = _play(func() -> bool: return _screen.phase == NewDayScreen.Phase.FADE_OUT)
	_expect(GameClock.get_day_count() == 1 and GameClock.get_hour() == 7 and GameClock.get_minute() == 29,
		"termina un minuto antes de que entre el CEO (%d, %d:%02d)" % [GameClock.get_day_count(), GameClock.get_hour(), GameClock.get_minute()])
	_expect(_screen.get_text().contains("Martes 2 · Mes 1") and _screen.get_text().contains("Nuevo día"), "acaba en el día nuevo")
	_expect(_game.ceo.activity == OfficeCharacter.Activity.AWAY, "el CEO no entra hasta que se destapa")
	seconds += _play()
	_expect(seconds >= 10.0 and seconds < 16.0, "dura 10 s o más (%.1f)" % seconds)
	_expect(not _screen.is_running() and GameClock.is_processing(), "al destapar, el reloj corre")
	_expect(GameClock.speed_index == 2 and not GameClock.is_paused, "sigue la velocidad del jugador")
	GameClock.skip_to_minute(30)
	_game._process(0.0)
	_expect(_game.ceo.activity == OfficeCharacter.Activity.WALKING_TO_DESK and _game.ceo.visible, "entonces entra el CEO")
	await _close_game()


func _check_skip_and_weekend() -> void:
	await _open_game()
	GameClock.fast_forward_hours(24 * 4 + 9)
	_send_ceo_home()
	_game._update_new_day(STEP)
	_expect(_game.handle_escape() == "new_day", "Esc salta la transición")
	var seconds: float = _play()
	_expect(seconds < 2.0, "saltada, solo queda el fundido (%.1f s)" % seconds)
	_expect(GameClock.get_weekday() == 0 and GameClock.get_day_count() == 7 and GameClock.get_hour() == 7,
		"el viernes pasa hasta el lunes")
	await _close_game()


func _check_event() -> void:
	await _open_game()
	GameClock.fast_forward_hours(9)
	_send_ceo_home()
	_game._update_new_day(STEP)
	_play(func() -> bool: return _screen.get_progress() > 0.3)
	_set_mean_days(ALWAYS_DAYS)
	_play(func() -> bool: return _screen.phase == NewDayScreen.Phase.FADE_OUT)
	_set_mean_days(NEVER_DAYS)
	_expect(not Events.card.is_empty(), "de noche también se sortean eventos")
	_expect(GameClock.get_day_count() == 0 and GameClock.get_hour() < 23, "un evento corta la transición a esa hora")
	_play()
	_game._update_new_day(STEP)
	_expect(not _screen.is_running() and GameClock.is_processing(), "espera la respuesta con el reloj andando")
	while not Events.card.is_empty():
		Events.choose(0)
	_game._update_new_day(STEP)
	_expect(_screen.is_running(), "respondido, sigue")
	_play()
	_expect(GameClock.get_day_count() == 1 and GameClock.get_hour() == 7, "y llega a la mañana")
	await _close_game()


# Todos los que ya no deben estar salen del local.
func _send_all_home() -> void:
	for character: OfficeCharacter in _game.get_characters():
		character.update_routine(false)
		character.settle()


# Con empleados: espera al último, no salta el almuerzo ni un turno del mismo día, y nadie queda a medio camino.
func _check_with_staff() -> void:
	await _open_game()
	GameClock.fast_forward_hours(4)
	while not Events.card.is_empty():
		Events.choose(0)
	_send_ceo_home()
	_game._update_new_day(STEP)
	_expect(not _game.is_office_empty() and not _screen.is_running(), "con empleados trabajando no empieza")
	_send_all_home()
	_expect(_game.is_office_empty() and _game._hours_to_new_day() == 0, "vacía al almuerzo tampoco: vuelven el mismo día")
	# El turno de la tarde sale a las 23.
	GameClock.fast_forward_hours(11)
	_send_all_home()
	_game._update_new_day(STEP)
	_expect(_screen.is_running(), "al irse el último, empieza")
	_play()
	_expect(GameClock.get_day_count() == 1 and GameClock.get_hour() == 7, "con empleados también llega a la mañana")
	var walking: int = 0
	for character: OfficeCharacter in _game.get_characters():
		if not character.get_path_cells().is_empty():
			walking += 1
	_expect(walking == 0, "nadie queda a medio camino (%d)" % walking)
	# Viernes de noche con un empleado que trabaja el sábado a las 10.
	Staff.set_ceo_at_work(false)
	GameClock.fast_forward_hours(24 * 3 + 16)
	Staff.set_ceo_at_work(false)
	var worker: int = -1
	for employee: Dictionary in Staff.employees:
		if worker < 0 and bool(Staff.set_own_schedule(int(employee["id"]), 10, [5] as Array[int])["ok"]):
			worker = int(employee["id"])
	_send_all_home()
	_game._update_new_day(STEP)
	_expect(worker >= 0 and _screen.is_running(), "el viernes también empieza")
	_play()
	_expect(GameClock.get_weekday() == 5 and GameClock.get_hour() in [9, 10],
		"el sábado llega hasta quien trabaja (día %d, %d h)" % [GameClock.get_weekday(), GameClock.get_hour()])
	await _close_game()
