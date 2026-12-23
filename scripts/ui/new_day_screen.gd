# Transición de un día al otro: tapa la oficina con el cielo de la ciudad (atardece, noche, amanece) mientras
# el reloj avanza hasta la llegada del CEO. Solo dibuja y mide el tiempo; las horas las pasa main.gd.
class_name NewDayScreen
extends CanvasLayer

## Se pulsó «Saltar».
signal skip_requested

enum Phase { HIDDEN, FADE_IN, RUN, FADE_OUT }

## Sobre la interfaz y bajo las ventanas que piden respuesta (ayuda 12, pausa y préstamo 15).
const LAYER: int = 10
const TITLE_SIZE: int = 44
const CLOCK_SIZE: int = 30
const MARGIN: float = 24.0
const MAX_NEWS: int = 4
const NEWS_WIDTH: float = 620.0
const DAY_NAMES: Array[String] = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]
## Cielo por hora: [hora, color de arriba, color del horizonte].
const SKY: Array[Array] = [
	[0.0, Color("0d1024"), Color("1d2244")], [5.0, Color("141938"), Color("3a2f5c")],
	[6.5, Color("3b4a86"), Color("f0956a")], [8.0, Color("5b9bd8"), Color("cfe6f2")],
	[16.5, Color("5b9bd8"), Color("cfe6f2")], [18.5, Color("4a3f7c"), Color("ee8052")],
	[20.0, Color("1a1d40"), Color("4a3566")], [24.0, Color("0d1024"), Color("1d2244")],
]
const PIXEL: float = 4.0
const STARS: int = 90
const SKYLINE_SEED: int = 7

## Solo para pruebas: en false el día salta de golpe, como antes. No se guarda.
static var enabled: bool = true

var phase: Phase = Phase.HIDDEN
# Segundos en la fase actual.
var _elapsed: float = 0.0
var _run_seconds: float = 0.0
var _cover: Control
var _sky: Control
var _caption: Label
var _title: Label
var _clock: Label
var _money: Label
var _news: Label
var _skip: Button
var _news_lines: Array[String] = []
# Minuto absoluto que se muestra (hora absoluta × 60 + minuto).
var _shown_minute: int = 0


func _ready() -> void:
	layer = LAYER
	_cover = Control.new()
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Atrapa los clics para que no se toque la oficina de atrás.
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	_cover.visible = false
	add_child(_cover)
	_sky = Control.new()
	_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky.draw.connect(_draw_sky)
	_cover.add_child(_sky)
	var rows := VBoxContainer.new()
	rows.set_anchors_preset(Control.PRESET_FULL_RECT)
	rows.anchor_top = 0.08
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", 6)
	_cover.add_child(rows)
	_caption = _add_label(rows, UiTheme.SECTION_FONT_SIZE, UiTheme.ACCENT)
	_title = _add_label(rows, TITLE_SIZE, UiTheme.TEXT)
	_title.theme_type_variation = &"HeaderLabel"
	_clock = _add_label(rows, CLOCK_SIZE, UiTheme.TEXT)
	_money = _add_label(rows, UiTheme.SECTION_FONT_SIZE, UiTheme.TEXT)
	_news = _add_label(rows, UiTheme.FONT_SIZE, UiTheme.TEXT)
	_news.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_news.custom_minimum_size = Vector2(NEWS_WIDTH, 0)
	_news.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_skip = Button.new()
	_skip.text = "Saltar"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.custom_minimum_size = Vector2(120, 44)
	_skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_skip.offset_left = -MARGIN
	_skip.offset_right = -MARGIN
	_skip.offset_top = -MARGIN
	_skip.offset_bottom = -MARGIN
	_skip.pressed.connect(func() -> void: skip_requested.emit())
	_cover.add_child(_skip)
	EventBus.notice.connect(_on_notice)


func _add_label(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", UiTheme.OUTLINE)
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	return label


## Empieza a tapar la oficina; run_seconds es lo que dura el paso de las horas, sin los fundidos.
func begin(run_seconds: float) -> void:
	_run_seconds = maxf(run_seconds, 0.01)
	_news_lines.clear()
	_news.text = ""
	_cover.modulate.a = 0.0
	_cover.visible = true
	_skip.visible = true
	_set_phase(Phase.FADE_IN)


## Avanza la animación; las fases pasan solas salvo el final de RUN, que cierra finish().
func advance(delta: float) -> void:
	if phase == Phase.HIDDEN:
		return
	_elapsed += delta
	match phase:
		Phase.FADE_IN:
			_cover.modulate.a = minf(_elapsed / GameConstants.NEW_DAY_FADE_SECONDS, 1.0)
			if _elapsed >= GameConstants.NEW_DAY_FADE_SECONDS:
				_set_phase(Phase.RUN)
		Phase.FADE_OUT:
			_cover.modulate.a = maxf(1.0 - _elapsed / GameConstants.NEW_DAY_FADE_SECONDS, 0.0)
			if _elapsed >= GameConstants.NEW_DAY_FADE_SECONDS:
				hide_now()


## Parte recorrida del paso de las horas, de 0 a 1.
func get_progress() -> float:
	return clampf(_elapsed / _run_seconds, 0.0, 1.0) if phase == Phase.RUN else float(phase == Phase.FADE_OUT)


## Lleva el paso de las horas al final.
func skip() -> void:
	if phase == Phase.FADE_IN:
		_cover.modulate.a = 1.0
		_set_phase(Phase.RUN)
	if phase == Phase.RUN:
		_elapsed = _run_seconds


## Destapa la oficina.
func finish() -> void:
	_skip.visible = false
	_set_phase(Phase.FADE_OUT)


func hide_now() -> void:
	_cover.visible = false
	_set_phase(Phase.HIDDEN)


## Indica si tapa el juego (con los fundidos).
func is_running() -> bool:
	return phase != Phase.HIDDEN


func get_skip_button() -> Button:
	return _skip


## Textos en pantalla (para las pruebas).
func get_text() -> String:
	return "\n".join([_caption.text, _title.text, _clock.text, _money.text, _news.text])


## Muestra ese minuto absoluto; arrival es el de la próxima llegada y totals,
## {income, expense} del día que termina, que cae en ended_weekday.
func show_minute(minute: int, arrival: int, totals: Dictionary, ended_weekday: int) -> void:
	_shown_minute = minute
	var day_minutes: int = GameConstants.HOURS_PER_DAY * 60
	@warning_ignore("integer_division")
	var day: int = minute / day_minutes
	@warning_ignore("integer_division")
	var arrival_day: int = arrival / day_minutes
	@warning_ignore("integer_division")
	var hour: int = (minute % day_minutes) / 60
	var weekday: int = day % GameConstants.DAYS_PER_WEEK
	if day == arrival_day:
		_caption.text = "Nuevo día"
	else:
		_caption.text = "Fin de semana" if weekday >= 5 else "Fin del día"
	@warning_ignore("integer_division")
	var month: int = day / GameConstants.DAYS_PER_MONTH + 1
	_title.text = "%s %d · Mes %d" % [DAY_NAMES[weekday], day % GameConstants.DAYS_PER_MONTH + 1, month]
	_clock.text = "%02d:%02d" % [hour, minute % 60]
	_money.text = "%s: entró %s · salió %s" % [DAY_NAMES[ended_weekday],
		MoneyFormat.format(int(totals.get("income", 0))), MoneyFormat.format(int(totals.get("expense", 0)))]
	_sky.queue_redraw()


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	_elapsed = 0.0


# Los avisos de la noche se leen aquí: detrás de esta pantalla se perderían.
func _on_notice(text: String) -> void:
	if not is_running():
		return
	_news_lines.append(text)
	if _news_lines.size() > MAX_NEWS:
		_news_lines.pop_front()
	_news.text = "\n".join(_news_lines)


# Color del cielo a esa hora: [arriba, horizonte].
static func sky_colors(hour: float) -> Array[Color]:
	for index: int in range(1, SKY.size()):
		var after: Array = SKY[index]
		if hour <= float(after[0]):
			var before: Array = SKY[index - 1]
			var t: float = inverse_lerp(float(before[0]), float(after[0]), hour)
			return [(before[1] as Color).lerp(after[1], t), (before[2] as Color).lerp(after[2], t)]
	return [SKY[0][1], SKY[0][2]]


func _draw_sky() -> void:
	var size: Vector2 = _sky.size
	var hour: float = float(_shown_minute % (GameConstants.HOURS_PER_DAY * 60)) / 60.0
	var colors: Array[Color] = sky_colors(hour)
	# Cielo en franjas, como el resto del pixel art.
	var bands: int = 18
	var band: float = ceilf(size.y / bands)
	for index: int in range(bands):
		_sky.draw_rect(Rect2(0.0, index * band, size.x, band), colors[0].lerp(colors[1], float(index) / (bands - 1)))
	var night: float = clampf(1.25 - colors[0].get_luminance() * 4.0, 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = SKYLINE_SEED
	for index: int in range(STARS):
		var at := Vector2(rng.randf() * size.x, rng.randf() * size.y * 0.6).snapped(Vector2.ONE * PIXEL)
		_sky.draw_rect(Rect2(at, Vector2.ONE * PIXEL * (0.5 if index % 3 else 1.0)), Color(1.0, 0.98, 0.88, night * rng.randf_range(0.4, 1.0)))
	# Sol de 6 a 18 y luna de 18 a 6, de izquierda a derecha.
	_draw_disc(size, inverse_lerp(5.5, 18.8, hour), 34.0, Color("ffd27a"))
	_draw_disc(size, inverse_lerp(18.8, 29.5, hour if hour > 12.0 else hour + 24.0), 26.0, Color("e9ecf5"))
	_draw_skyline(size, rng, night, colors)


# Astro en su arco, bajo los textos; t de 0 (sale) a 1 (se pone).
func _draw_disc(size: Vector2, t: float, radius: float, color: Color) -> void:
	if t < 0.0 or t > 1.0:
		return
	var center := Vector2(size.x * lerpf(0.08, 0.92, t), size.y * (0.80 - 0.32 * sin(t * PI))).snapped(Vector2.ONE * PIXEL)
	_sky.draw_circle(center, radius * 1.5, Color(color, 0.18))
	var y: float = -radius
	while y < radius:
		var half: float = snappedf(sqrt(maxf(radius * radius - (y + PIXEL / 2.0) ** 2, 0.0)), PIXEL)
		_sky.draw_rect(Rect2(center.x - half, center.y + y, half * 2.0, PIXEL), color)
		y += PIXEL


# Dos filas de edificios; de noche se prenden sus ventanas.
func _draw_skyline(size: Vector2, rng: RandomNumberGenerator, night: float, colors: Array[Color]) -> void:
	for row: int in range(2):
		var body: Color = Color("2a2f4a").lerp(colors[1], 0.35 - 0.25 * row).darkened(0.35 * night)
		var x: float = -20.0
		while x < size.x:
			var width: float = snappedf(rng.randf_range(70.0, 130.0), PIXEL)
			var height: float = snappedf(size.y * (rng.randf_range(0.20, 0.36) - 0.10 * row), PIXEL)
			var top: float = size.y - height
			_sky.draw_rect(Rect2(x, top, width, height), body)
			_sky.draw_rect(Rect2(x, top, width, PIXEL), body.lightened(0.15))
			var wx: float = x + 12.0
			while wx < x + width - 14.0:
				var wy: float = top + 16.0
				while wy < size.y - 8.0:
					# Cada ventana se prende y se apaga a su hora.
					var lit: bool = rng.randf() < 0.55 * night
					_sky.draw_rect(Rect2(wx, wy, 8.0, 12.0), Color("ffd98a") if lit else body.darkened(0.22))
					wy += 24.0
				wx += 20.0
			x += width
