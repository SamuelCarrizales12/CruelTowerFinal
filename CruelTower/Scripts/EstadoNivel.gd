extends Node
## Autoload "EstadoNivel": rastrea el progreso de la partida actual
## (coleccionables, enemigos, jefes, armas, condición "sin matar" y evaluación de finales).
## Diseñado como columna vertebral compartida para armas, coleccionables, enemigos, jefes, NPCs y meta.

signal progreso_actualizado(resumen: Dictionary)
signal coleccionable_registrado(id_coleccionable: String, nivel_altura: String, recogidos: int, total: int)
signal enemigo_eliminado(id_enemigo: String, es_jefe: bool, categoria: String)
signal arma_obtenida(tipo_arma: int)
signal jugador_murio(causa: String)
signal nivel_reiniciado(nombre_nivel: String)

enum TipoArma {
	NINGUNA = 0,
	ARMA_1 = 1,
	ARMA_2 = 2
}

enum TipoFinal {
	NINGUNO = 0,
	CIEN_POR_CIENTO = 1,
	COLECCIONABLES_SIN_MATAR = 2,
	TODOS_ENEMIGOS = 3,
	TODOS_JEFES = 4,
	TODOS_COLECCIONABLES = 5
}

const GRUPO_ENEMIGOS := "enemigos"
const GRUPO_JEFES := "jefes"
const GRUPO_PASILLEROS := "pasilleros"
const GRUPO_COLECCIONABLES := "coleccionables"
const GRUPO_JUGADOR := "jugador"

var nombre_nivel: String = "Nivel 1"

# Coleccionables
var total_coleccionables: int = 0
var coleccionables_recogidos: Array[String] = []
var coleccionables_por_nivel: Dictionary = {
	"N1": 0,
	"N2": 0,
	"N3": 0
}

# Enemigos (regulares + pasilleros) y Jefes
var total_enemigos: int = 0
var enemigos_eliminados: int = 0
var total_pasilleros: int = 0
var pasilleros_eliminados: int = 0
var total_jefes: int = 0
var jefes_eliminados: int = 0

var _ids_enemigos_muertos: Dictionary = {}
var _ids_jefes_muertos: Dictionary = {}
var _ids_coleccionables_recogidos: Dictionary = {}

# Condición pacifista y armas
var ha_matado: bool = false
var tiene_arma_1: bool = false
var tiene_arma_2: bool = false
var jugador_esta_muerto: bool = false


## Reinicia contadores y escanea los nodos activos dentro del árbol del nivel.
## Debe llamarse desde el _ready() de la raíz del nivel (cuando los hijos ya entraron a sus grupos).
func iniciar_nivel(raiz_nivel: Node, nombre: String = "") -> void:
	if nombre != "":
		nombre_nivel = nombre
	elif has_node("/root/SaveLoad"):
		var sl := get_node("/root/SaveLoad")
		nombre_nivel = str(sl.contents_to_save.get("level_name", "Nivel 1"))
	else:
		nombre_nivel = "Nivel 1"

	coleccionables_recogidos.clear()
	coleccionables_por_nivel = {"N1": 0, "N2": 0, "N3": 0}
	_ids_enemigos_muertos.clear()
	_ids_jefes_muertos.clear()
	_ids_coleccionables_recogidos.clear()

	enemigos_eliminados = 0
	pasilleros_eliminados = 0
	jefes_eliminados = 0
	ha_matado = false
	tiene_arma_1 = false
	tiene_arma_2 = false
	jugador_esta_muerto = false

	total_coleccionables = _contar_en_grupo_bajo_raiz(GRUPO_COLECCIONABLES, raiz_nivel)
	total_jefes = _contar_en_grupo_bajo_raiz(GRUPO_JEFES, raiz_nivel)
	total_pasilleros = _contar_en_grupo_bajo_raiz(GRUPO_PASILLEROS, raiz_nivel)
	total_enemigos = _contar_enemigos_no_jefe(raiz_nivel)

	nivel_reiniciado.emit(nombre_nivel)
	_emitir_progreso()


func registrar_coleccionable(id_coleccionable: String, nivel_altura: String = "N1") -> void:
	var clave := id_coleccionable.strip_edges()
	if clave == "":
		clave = "coleccionable_%d" % (coleccionables_recogidos.size() + 1)
	if _ids_coleccionables_recogidos.has(clave):
		return

	_ids_coleccionables_recogidos[clave] = true
	coleccionables_recogidos.append(clave)
	if not coleccionables_por_nivel.has(nivel_altura):
		coleccionables_por_nivel[nivel_altura] = 0
	coleccionables_por_nivel[nivel_altura] += 1

	if coleccionables_recogidos.size() > total_coleccionables:
		total_coleccionables = coleccionables_recogidos.size()

	coleccionable_registrado.emit(clave, nivel_altura, coleccionables_recogidos.size(), total_coleccionables)
	_emitir_progreso()


func registrar_enemigo_muerto(id_enemigo: String, es_jefe: bool = false, categoria: String = "enemigo") -> void:
	var clave := id_enemigo.strip_edges()
	if clave == "":
		clave = "entidad_%d" % Time.get_ticks_usec()

	if es_jefe:
		if _ids_jefes_muertos.has(clave):
			return
		_ids_jefes_muertos[clave] = true
		jefes_eliminados += 1
		if jefes_eliminados > total_jefes:
			total_jefes = jefes_eliminados
	else:
		if _ids_enemigos_muertos.has(clave):
			return
		_ids_enemigos_muertos[clave] = true
		enemigos_eliminados += 1
		if enemigos_eliminados > total_enemigos:
			total_enemigos = enemigos_eliminados
		if categoria == "pasillero":
			pasilleros_eliminados += 1
			if pasilleros_eliminados > total_pasilleros:
				total_pasilleros = pasilleros_eliminados

	ha_matado = true
	enemigo_eliminado.emit(clave, es_jefe, categoria)
	_emitir_progreso()


func registrar_arma_obtenida(tipo_arma: int) -> void:
	match tipo_arma:
		TipoArma.ARMA_1:
			if tiene_arma_1:
				return
			tiene_arma_1 = true
		TipoArma.ARMA_2:
			if tiene_arma_2:
				return
			tiene_arma_2 = true
		_:
			return

	arma_obtenida.emit(tipo_arma)
	_emitir_progreso()


func registrar_muerte_jugador(causa: String = "desconocido") -> void:
	if jugador_esta_muerto:
		return
	jugador_esta_muerto = true
	jugador_murio.emit(causa)
	_emitir_progreso()


# ------------------------------------------------------------------ Consultas

func puede_obtener_arma_2() -> bool:
	return (not ha_matado) and (not tiene_arma_2)


func todos_coleccionables_recogidos() -> bool:
	return total_coleccionables > 0 and coleccionables_recogidos.size() >= total_coleccionables


func todos_enemigos_eliminados() -> bool:
	return total_enemigos > 0 and enemigos_eliminados >= total_enemigos


func todos_jefes_eliminados() -> bool:
	return total_jefes > 0 and jefes_eliminados >= total_jefes


func es_cien_por_ciento() -> bool:
	var cumple_col := todos_coleccionables_recogidos()
	var cumple_enem := todos_enemigos_eliminados()
	var cumple_jefes := (total_jefes == 0) or todos_jefes_eliminados()
	return cumple_col and cumple_enem and cumple_jefes


## Evalúa qué final corresponde al llegar a la Meta (orden de prioridad de mayor a menor logro).
## Devuelve TipoFinal.NINGUNO si todavía no cumple ninguna condición (Meta bloqueada).
func evaluar_final() -> int:
	if es_cien_por_ciento():
		return TipoFinal.CIEN_POR_CIENTO
	if todos_coleccionables_recogidos() and not ha_matado:
		return TipoFinal.COLECCIONABLES_SIN_MATAR
	if todos_enemigos_eliminados():
		return TipoFinal.TODOS_ENEMIGOS
	if todos_jefes_eliminados():
		return TipoFinal.TODOS_JEFES
	if todos_coleccionables_recogidos():
		return TipoFinal.TODOS_COLECCIONABLES
	return TipoFinal.NINGUNO


## Devuelve una lista legible de lo que falta para desbloquear al menos una condición de salida.
func obtener_requisitos_faltantes() -> Array[String]:
	var faltantes: Array[String] = []
	if total_coleccionables > 0 and coleccionables_recogidos.size() < total_coleccionables:
		faltantes.append("Coleccionables: %d / %d" % [coleccionables_recogidos.size(), total_coleccionables])
	if total_enemigos > 0 and enemigos_eliminados < total_enemigos:
		faltantes.append("Enemigos eliminados: %d / %d" % [enemigos_eliminados, total_enemigos])
	if total_jefes > 0 and jefes_eliminados < total_jefes:
		faltantes.append("Jefes derrotados: %d / %d" % [jefes_eliminados, total_jefes])
	if ha_matado:
		faltantes.append("Ruta sin matar: no disponible (ya eliminaste enemigos)")
	return faltantes


## Porcentaje de progreso general (0.0 a 100.0) útil para HUD y SaveLoad.
func obtener_porcentaje_progreso() -> float:
	var total_objetivos: int = total_coleccionables + total_enemigos + total_jefes
	if total_objetivos <= 0:
		return 0.0
	var completados: int = coleccionables_recogidos.size() + enemigos_eliminados + jefes_eliminados
	return clampf((float(completados) / float(total_objetivos)) * 100.0, 0.0, 100.0)


func obtener_resumen() -> Dictionary:
	return {
		"nombre_nivel": nombre_nivel,
		"coleccionables_recogidos": coleccionables_recogidos.size(),
		"total_coleccionables": total_coleccionables,
		"coleccionables_por_nivel": coleccionables_por_nivel.duplicate(),
		"enemigos_eliminados": enemigos_eliminados,
		"total_enemigos": total_enemigos,
		"pasilleros_eliminados": pasilleros_eliminados,
		"total_pasilleros": total_pasilleros,
		"jefes_eliminados": jefes_eliminados,
		"total_jefes": total_jefes,
		"ha_matado": ha_matado,
		"tiene_arma_1": tiene_arma_1,
		"tiene_arma_2": tiene_arma_2,
		"jugador_esta_muerto": jugador_esta_muerto,
		"final_disponible": evaluar_final(),
		"porcentaje": snappedf(obtener_porcentaje_progreso(), 0.1)
	}


func exportar_estado() -> Dictionary:
	return {
		"nombre_nivel": nombre_nivel,
		"coleccionables_recogidos": coleccionables_recogidos.duplicate(),
		"coleccionables_por_nivel": coleccionables_por_nivel.duplicate(),
		"enemigos_eliminados": enemigos_eliminados,
		"pasilleros_eliminados": pasilleros_eliminados,
		"jefes_eliminados": jefes_eliminados,
		"ha_matado": ha_matado,
		"tiene_arma_1": tiene_arma_1,
		"tiene_arma_2": tiene_arma_2
	}


# ------------------------------------------------------------------ Internos

func _emitir_progreso() -> void:
	progreso_actualizado.emit(obtener_resumen())


func _contar_en_grupo_bajo_raiz(grupo: String, raiz: Node) -> int:
	var cuenta := 0
	for nodo in get_tree().get_nodes_in_group(grupo):
		if is_instance_valid(nodo) and (raiz == null or nodo == raiz or raiz.is_ancestor_of(nodo)):
			cuenta += 1
	return cuenta


func _contar_enemigos_no_jefe(raiz: Node) -> int:
	var cuenta := 0
	for nodo in get_tree().get_nodes_in_group(GRUPO_ENEMIGOS):
		if not is_instance_valid(nodo):
			continue
		if nodo.is_in_group(GRUPO_JEFES):
			continue
		if raiz == null or nodo == raiz or raiz.is_ancestor_of(nodo):
			cuenta += 1
	return cuenta
