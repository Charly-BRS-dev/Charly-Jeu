class_name WaveManager
extends Node

## Gère le spawn des ennemis par vagues progressives.
## Chaque vague contient davantage d'ennemis et les spawne dans la limite simultanée configurée.

signal wave_started(wave: int)
signal wave_completed(wave: int)

@export_group("Scenes")
@export var enemy_scene: PackedScene
@export var spawn_root: NodePath
@export var game_manager_path: NodePath

@export_group("Wave Settings")
@export var time_between_waves: float = 3.0
@export var base_enemy_count: int = 3
@export var enemy_increase_per_wave: int = 2

@export_group("Spawn Settings")
@export var max_enemies_alive_at_once: int = 5
@export var spawn_delay: float = 0.4

@export_group("Debug")
@export var debug_enabled: bool = false

var current_wave: int = 0
var alive_enemies: int = 0
var is_spawning: bool = false
var enemies_to_spawn: int = 0

var game_manager: GameManager = null
var spawn_points: Array[Node2D] = []


# ---------------------------------------------------------------------------
# Lifecycle
# ---------------------------------------------------------------------------

## Initialise le gestionnaire : résout les références et démarre la première vague.
func _ready() -> void:
	randomize()
	game_manager = get_node_or_null(game_manager_path) as GameManager
	_cache_spawn_points()
	start_next_wave()


# ---------------------------------------------------------------------------
# Waves
# ---------------------------------------------------------------------------

## Incrémente le compteur de vague, calcule le nombre d'ennemis et lance le spawn.
func start_next_wave() -> void:
	current_wave += 1
	enemies_to_spawn = _compute_enemy_count(current_wave)
	wave_started.emit(current_wave)

	if debug_enabled:
		print("=== Vague ", current_wave, " ===")
		print("Enemies à spawn : ", enemies_to_spawn)

	_spawn_wave_async()


## Retourne le nombre d'ennemis à spawner pour la vague [param wave] donnée.
func _compute_enemy_count(wave: int) -> int:
	return base_enemy_count + (wave - 1) * enemy_increase_per_wave


# ---------------------------------------------------------------------------
# Spawn loop
# ---------------------------------------------------------------------------

## Lance la boucle de spawn de manière asynchrone.
func _spawn_wave_async() -> void:
	is_spawning = true
	_spawn_loop()


## Boucle principale de spawn : attend entre chaque ennemi et respecte la limite simultanée.
func _spawn_loop() -> void:
	await get_tree().create_timer(time_between_waves).timeout

	while enemies_to_spawn > 0:
		# Attend qu'un slot se libère si la limite d'ennemis simultanés est atteinte
		while alive_enemies >= max_enemies_alive_at_once:
			await get_tree().process_frame

		spawn_enemy()
		enemies_to_spawn -= 1

		await get_tree().create_timer(spawn_delay).timeout

	is_spawning = false
	_check_wave_completion()


# ---------------------------------------------------------------------------
# Spawn
# ---------------------------------------------------------------------------

## Instancie un ennemi à un point de spawn aléatoire et connecte son signal [signal BaseCreature.died].
func spawn_enemy() -> void:
	if enemy_scene == null:
		push_error("WaveManager: enemy_scene non assignée")
		return

	if spawn_points.is_empty():
		push_error("WaveManager: aucun spawn point valide")
		return

	var spawn: Node2D = spawn_points.pick_random()
	var enemy: Node = enemy_scene.instantiate()
	enemy.global_position = spawn.global_position

	get_tree().current_scene.add_child(enemy)
	alive_enemies += 1

	if enemy.has_signal("died"):
		enemy.died.connect(_on_enemy_died)


## Met en cache les points de spawn depuis le nœud référencé par [member spawn_root].
func _cache_spawn_points() -> void:
	var spawns_node: Node = get_node_or_null(spawn_root)

	if spawns_node == null:
		push_error("WaveManager: spawn_root introuvable")
		return

	if spawns_node.get_child_count() == 0:
		push_error("WaveManager: aucun point de spawn")
		return

	spawn_points = []
	for child: Node in spawns_node.get_children():
		if child is Node2D:
			spawn_points.append(child)

	if debug_enabled:
		print("Spawn points chargés : ", spawn_points.size())


# ---------------------------------------------------------------------------
# Signal callbacks
# ---------------------------------------------------------------------------

## Appelé à la mort d'un ennemi : décrémente le compteur et récompense le joueur.
func _on_enemy_died(reward: int) -> void:
	alive_enemies -= 1
	alive_enemies = max(alive_enemies, 0)

	if game_manager:
		game_manager.add_money(reward)

	_check_wave_completion()


## Vérifie si toute la vague est terminée et démarre la suivante si c'est le cas.
func _check_wave_completion() -> void:
	if enemies_to_spawn > 0:
		return
	if alive_enemies > 0:
		return
	if is_spawning:
		return

	if debug_enabled:
		print("Vague ", current_wave, " terminée")

	wave_completed.emit(current_wave)
	start_next_wave()
