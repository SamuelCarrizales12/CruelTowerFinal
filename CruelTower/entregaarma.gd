extends Area3D

@export var lineas_dialogo: PackedStringArray = [
	"¡Espera! Toma esta pistola antes de seguir.",
	"Úsala con cuidado, la munición es limitada.",
	"Haz clic o toca para continuar."
]
@export var balas_iniciales: int = 12
@export var municion_reserva_inicial: int = 36
@export var activar_una_vez: bool = true

@export var capa_dialogo: CanvasLayer
@export var etiqueta_texto: Label

var _ya_activado := false
var _en_dialogo := false
var _indice_linea := 0
var _jugador_actual: Node3D = null

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if capa_dialogo != null:
		capa_dialogo.visible = false

func _on_body_entered(body: Node3D) -> void:
	if _ya_activado and activar_una_vez:
		return
	if not (body.is_in_group("jugador") or body.has_method("curar")):
		return
	if lineas_dialogo.is_empty():
		_entregar_arma(body)
		return

	_ya_activado = true
	_en_dialogo = true
	_indice_linea = 0
	_jugador_actual = body

	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if capa_dialogo != null:
		capa_dialogo.visible = true
	_mostrar_linea_actual()

func _mostrar_linea_actual() -> void:
	if etiqueta_texto != null and _indice_linea < lineas_dialogo.size():
		etiqueta_texto.text = lineas_dialogo[_indice_linea]

# Conecta la señal pressed() del Button de tu interfaz a esta función desde el editor
func _on_boton_avanzar_pressed() -> void:
	if not _en_dialogo:
		return

	_indice_linea += 1
	if _indice_linea < lineas_dialogo.size():
		_mostrar_linea_actual()
	else:
		_cerrar_dialogo_y_entregar()

func _cerrar_dialogo_y_entregar() -> void:
	_en_dialogo = false
	if capa_dialogo != null:
		capa_dialogo.visible = false
	if is_instance_valid(_jugador_actual):
		_entregar_arma(_jugador_actual)
	if typeof(Controles) != TYPE_NIL and Controles.has_method("aplicar_modo_mouse"):
		Controles.aplicar_modo_mouse()
	if activar_una_vez:
		queue_free()

func _entregar_arma(jugador: Node3D) -> void:
	if "tiene_pistola" in jugador:
		jugador.tiene_pistola = true
	if "municion_actual" in jugador:
		jugador.municion_actual = balas_iniciales
	if "municion_reserva" in jugador:
		jugador.municion_reserva = municion_reserva_inicial
