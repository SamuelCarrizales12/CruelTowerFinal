class_name PantallaMuerte
extends CanvasLayer
## Pantalla de Game Over al morir el jugador (compatible con teclado, mouse, gamepad y táctil).

const ESCENA_MENU: String = "res://Menu Inicio.tscn"
const FUENTE_PATH: String = "res://Recursos/Cinzel.ttf"

var causa_muerte: String = ""
var _panel_root: Control = null
var _btn_reintentar: Button = null


func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_construir_ui()

	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true

	if _panel_root != null:
		_panel_root.modulate.a = 0.0
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(_panel_root, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if _btn_reintentar != null:
		_btn_reintentar.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			get_viewport().set_input_as_handled()
			_on_reintentar()


func _construir_ui() -> void:
	var fuente: Font = null
	if ResourceLoader.exists(FUENTE_PATH):
		fuente = load(FUENTE_PATH)

	_panel_root = Control.new()
	_panel_root.name = "RaizMuerte"
	_panel_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_panel_root)

	var fondo := ColorRect.new()
	fondo.color = Color(0.14, 0.015, 0.02, 0.84)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_root.add_child(fondo)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_root.add_child(centro)

	var caja := PanelContainer.new()
	caja.custom_minimum_size = Vector2(520, 320)
	var estilo_caja := StyleBoxFlat.new()
	estilo_caja.bg_color = Color(0.08, 0.03, 0.035, 0.94)
	estilo_caja.border_color = Color(0.62, 0.14, 0.14, 0.95)
	estilo_caja.set_border_width_all(3)
	estilo_caja.set_corner_radius_all(10)
	estilo_caja.set_content_margin_all(32)
	caja.add_theme_stylebox_override("panel", estilo_caja)
	centro.add_child(caja)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	caja.add_child(vbox)

	var titulo := Label.new()
	titulo.text = "HAS MUERTO"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_size_override("font_size", 46)
	titulo.add_theme_color_override("font_color", Color(0.92, 0.18, 0.18, 1.0))
	titulo.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.95))
	titulo.add_theme_constant_override("outline_size", 6)
	if fuente:
		titulo.add_theme_font_override("font", fuente)
	vbox.add_child(titulo)

	var subtitulo := Label.new()
	subtitulo.text = _texto_causa(causa_muerte)
	subtitulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitulo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitulo.add_theme_font_size_override("font_size", 18)
	subtitulo.add_theme_color_override("font_color", Color(0.92, 0.84, 0.76, 1.0))
	if fuente:
		subtitulo.add_theme_font_override("font", fuente)
	vbox.add_child(subtitulo)

	if has_node("/root/EstadoNivel"):
		var est = get_node("/root/EstadoNivel")
		var resumen := Label.new()
		resumen.text = "Coleccionables: %d / %d   |   Progreso: %d%%" % [
			est.coleccionables_recogidos.size(),
			est.total_coleccionables,
			int(roundf(est.obtener_porcentaje_progreso()))
		]
		resumen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		resumen.add_theme_font_size_override("font_size", 15)
		resumen.add_theme_color_override("font_color", Color(0.76, 0.72, 0.66, 0.95))
		vbox.add_child(resumen)

	var sep := Control.new()
	sep.custom_minimum_size = Vector2(0, 8)
	vbox.add_child(sep)

	var fila := HBoxContainer.new()
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_theme_constant_override("separation", 20)
	vbox.add_child(fila)

	_btn_reintentar = _crear_boton("REINTENTAR", Color(0.45, 0.16, 0.14), fuente)
	_btn_reintentar.pressed.connect(_on_reintentar)
	fila.add_child(_btn_reintentar)

	var btn_menu := _crear_boton("MENÚ PRINCIPAL", Color(0.24, 0.2, 0.16), fuente)
	btn_menu.pressed.connect(_on_menu_principal)
	fila.add_child(btn_menu)


func _texto_causa(causa: String) -> String:
	var c := causa.to_lower()
	if "pasillero" in c:
		return "Te alcanzó un Pasillero en el corredor."
	if "manada" in c or "spider" in c:
		return "Fuiste acorralado por la manada de arañas."
	if "bloqueador" in c:
		return "Te derribó un Bloqueador."
	if "jefe" in c:
		return "Caíste ante un Jefe de la torre."
	return "La torre ha reclamado tu vida."


func _crear_boton(texto: String, color: Color, fuente: Font) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(210, 50)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", Color(0.96, 0.9, 0.78))
	if fuente:
		b.add_theme_font_override("font", fuente)
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.border_color = Color(0.65, 0.45, 0.28, 0.85)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(6)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = color.lightened(0.18)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	return b


func _on_reintentar() -> void:
	get_tree().paused = false
	if has_node("/root/Controles"):
		get_node("/root/Controles").aplicar_modo_mouse()
	get_tree().reload_current_scene()


func _on_menu_principal() -> void:
	get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file(ESCENA_MENU)
