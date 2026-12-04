extends CanvasLayer
# Controles táctiles: joystick, botones de acción y zona de cámara.
# Solo emite acciones del Input Map; el personaje no sabe que existe.

signal mirar(relativo: Vector2)

const RADIO_JOYSTICK: float = 100.0      # px de canvas (80-120)
const DIAMETRO_MIN_BOTON: float = 96.0   # mínimo táctil
const MARGEN_BORDE: float = 40.0
const ZONA_MIRAR_X_MIN: float = 0.35     # a la izquierda de esto solo vive el joystick
const UMBRAL_CORRER_ON: float = 0.92     # joystick casi al máximo = correr
const UMBRAL_CORRER_OFF: float = 0.85

# off = distancia desde la esquina (derecha, abajo; o derecha, arriba si ancla "tr")
var _botones: Array[Dictionary] = [
	{"texto": "FUEGO", "accion": "disparar", "radio": 72.0, "off": Vector2(150, 150), "ancla": "br", "dedo": -1},
	{"texto": "MIRA", "accion": "apuntar", "radio": 54.0, "off": Vector2(320, 110), "ancla": "br", "dedo": -1},
	{"texto": "SALTO", "accion": "saltar", "radio": 54.0, "off": Vector2(120, 310), "ancla": "br", "dedo": -1},
	{"texto": "E", "accion": "interactuar", "radio": 50.0, "off": Vector2(300, 260), "ancla": "br", "dedo": -1},
	{"texto": "R", "accion": "recargar", "radio": 48.0, "off": Vector2(450, 200), "ancla": "br", "dedo": -1},
	{"texto": "ARMA", "accion": "cambiar_arma", "radio": 48.0, "off": Vector2(450, 320), "ancla": "br", "dedo": -1},
	{"texto": "II", "accion": "", "radio": 44.0, "off": Vector2(80, 80), "ancla": "tr", "dedo": -1},
]

var _lienzo: Control
var _activas: Dictionary = {}   # acciones que este nodo mantiene presionadas
var _joy_centro := Vector2.ZERO
var _joy_radio: float = RADIO_JOYSTICK
var _joy_valor := Vector2.ZERO
var _joy_dedo: int = -1
var _mirar_dedo: int = -1
var _corriendo: bool = false

func _ready() -> void:
	layer = 20
	_lienzo = Control.new()
	_lienzo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lienzo)
	_lienzo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lienzo.draw.connect(_dibujar)
	Controles.ajustes_cambiados.connect(_actualizar)
	get_viewport().size_changed.connect(_actualizar)
	_actualizar()

func _notification(what: int) -> void:
	# Al pausar o salir no se deben quedar acciones presionadas
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_EXIT_TREE:
		_soltar_todo()

func _actualizar() -> void:
	var activo: bool = Controles.es_tactil()
	if visible and not activo:
		_soltar_todo()
	visible = activo
	_recalcular()
	_lienzo.modulate.a = Controles.opacidad
	_lienzo.queue_redraw()

# --- Posiciones y zona segura ---

func _recalcular() -> void:
	var vp := get_viewport().get_visible_rect().size
	var m: Vector4 = Controles.margenes_seguros(vp)  # izquierda, arriba, derecha, abajo
	var t: float = Controles.tamano
	_joy_radio = RADIO_JOYSTICK * t
	_joy_centro = Vector2(
		m.x + MARGEN_BORDE + _joy_radio + 30.0,
		vp.y - m.w - MARGEN_BORDE - _joy_radio - 30.0)
	for b in _botones:
		var r: float = maxf(float(b["radio"]) * t, DIAMETRO_MIN_BOTON * 0.5)
		var off: Vector2 = b["off"] * t
		b["radio_px"] = r
		if b["ancla"] == "tr":
			b["centro"] = Vector2(vp.x - m.z - off.x, m.y + off.y)
		else:
			b["centro"] = Vector2(vp.x - m.z - off.x, vp.y - m.w - off.y)

# --- Entrada multitouch ---

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_tocar(event.index, event.position)
		else:
			_soltar(event.index)
	elif event is InputEventScreenDrag:
		_arrastrar(event.index, event.position, event.relative)

func _tocar(idx: int, pos: Vector2) -> void:
	# 1. Botones (tienen prioridad)
	for b in _botones:
		if b["dedo"] == -1 and pos.distance_to(b["centro"]) <= float(b["radio_px"]) * 1.2:
			b["dedo"] = idx
			if String(b["accion"]) == "":
				_enviar_pausa()
			else:
				_set_accion(String(b["accion"]), 1.0)
			_lienzo.queue_redraw()
			get_viewport().set_input_as_handled()
			return
	# 2. Joystick (zona de activación más generosa que el dibujo)
	if _joy_dedo == -1 and pos.distance_to(_joy_centro) <= _joy_radio * 1.5:
		_joy_dedo = idx
		_mover_joystick(pos)
		get_viewport().set_input_as_handled()
		return
	# 3. Cámara: cualquier otro toque en la parte derecha
	if _mirar_dedo == -1 and pos.x > get_viewport().get_visible_rect().size.x * ZONA_MIRAR_X_MIN:
		_mirar_dedo = idx
		get_viewport().set_input_as_handled()

func _arrastrar(idx: int, pos: Vector2, relativo: Vector2) -> void:
	if idx == _joy_dedo:
		_mover_joystick(pos)
	elif idx == _mirar_dedo:
		mirar.emit(relativo)

func _soltar(idx: int) -> void:
	if idx == _joy_dedo:
		_joy_dedo = -1
		_joy_valor = Vector2.ZERO
		_aplicar_joystick()
	elif idx == _mirar_dedo:
		_mirar_dedo = -1
	else:
		for b in _botones:
			if b["dedo"] == idx:
				b["dedo"] = -1
				if String(b["accion"]) != "":
					_set_accion(String(b["accion"]), 0.0)
	_lienzo.queue_redraw()

func _soltar_todo() -> void:
	_joy_dedo = -1
	_mirar_dedo = -1
	_joy_valor = Vector2.ZERO
	_corriendo = false
	for b in _botones:
		b["dedo"] = -1
	for accion in _activas.keys():
		Input.action_release(accion)
	_activas.clear()
	if is_instance_valid(_lienzo):
		_lienzo.queue_redraw()

# --- Joystick -> acciones del Input Map ---

func _mover_joystick(pos: Vector2) -> void:
	var v := (pos - _joy_centro) / _joy_radio
	if v.length() > 1.0:
		v = v.normalized()
	_joy_valor = v
	_aplicar_joystick()

func _aplicar_joystick() -> void:
	var mag := _joy_valor.length()
	var zm := Controles.zona_muerta
	var dir := Vector2.ZERO
	if mag > zm:
		# Reescala para que la fuerza arranque en 0 justo al salir de la zona muerta
		dir = _joy_valor.normalized() * ((mag - zm) / (1.0 - zm))
	_set_accion("mover_derecha", maxf(dir.x, 0.0))
	_set_accion("mover_izquierda", maxf(-dir.x, 0.0))
	_set_accion("mover_atras", maxf(dir.y, 0.0))
	_set_accion("mover_adelante", maxf(-dir.y, 0.0))
	# Empujar el joystick al máximo = correr (con histéresis para que no parpadee)
	if mag >= UMBRAL_CORRER_ON:
		_corriendo = true
	elif mag < UMBRAL_CORRER_OFF:
		_corriendo = false
	_set_accion("correr", 1.0 if _corriendo else 0.0)
	_lienzo.queue_redraw()

func _set_accion(nombre: String, fuerza: float) -> void:
	if fuerza > 0.0:
		Input.action_press(nombre, fuerza)
		_activas[nombre] = true
	elif _activas.has(nombre):
		Input.action_release(nombre)
		_activas.erase(nombre)

# El botón de pausa simula ESC: Pausa.gd ya sabe qué hacer con "ui_cancel"
func _enviar_pausa() -> void:
	var abajo := InputEventAction.new()
	abajo.action = "ui_cancel"
	abajo.pressed = true
	Input.parse_input_event(abajo)
	var arriba := InputEventAction.new()
	arriba.action = "ui_cancel"
	arriba.pressed = false
	Input.parse_input_event(arriba)

# --- Dibujo ---

func _dibujar() -> void:
	var fuente := ThemeDB.fallback_font
	# Joystick
	_lienzo.draw_circle(_joy_centro, _joy_radio, Color(0, 0, 0, 0.35))
	_lienzo.draw_arc(_joy_centro, _joy_radio, 0.0, TAU, 48, Color(1, 1, 1, 0.8), 3.0, true)
	_lienzo.draw_arc(_joy_centro, _joy_radio * Controles.zona_muerta, 0.0, TAU, 32, Color(1, 1, 1, 0.35), 2.0, true)
	_lienzo.draw_circle(_joy_centro + _joy_valor * _joy_radio, _joy_radio * 0.42, Color(1, 1, 1, 0.55))
	# Botones
	for b in _botones:
		var centro: Vector2 = b["centro"]
		var radio: float = b["radio_px"]
		var pulsado: bool = b["dedo"] != -1
		_lienzo.draw_circle(centro, radio, Color(0.71, 0.0, 0.16, 0.6 if pulsado else 0.3))
		_lienzo.draw_arc(centro, radio, 0.0, TAU, 48, Color(0.79, 0.64, 0.29, 0.95), 3.0, true)
		var texto: String = b["texto"]
		var tam: int = int(radio * 0.4)
		var medida := fuente.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam)
		_lienzo.draw_string(fuente, centro + Vector2(-medida.x * 0.5, medida.y * 0.3),
			texto, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, Color.WHITE)
