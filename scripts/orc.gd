class_name Orc
extends BaseCreature

## IA de l'Orc : détecte, poursuit et attaque le joueur via une machine à états finis.
## Intègre un comportement de séparation pour éviter l'empilement des ennemis.

enum AIState {
	IDLE,
	CHASE,
	WINDUP,
	ATTACK,
	RECOVERY,
	KNOCKBACK,
	STUN,
}

@export_group("AI - Perception")
@export var aggro_range: float = 220.0
@export var lose_aggro_range: float = 280.0

@export_group("AI - Combat")
@export var attack_range: float = 28.0
@export var contact_enter_distance: float = 12.0
@export var attack_cooldown: float = 1.0
@export var use_charged_attack: bool = false
@export_range(0.0, 1.0, 0.01) var charge_attack_chance: float = 0.2
@export var windup_duration: float = 0.25
@export var recovery_duration: float = 0.18

@export_group("AI - Contact")
@export var ideal_contact_distance: float = 8.0
@export var contact_tolerance: float = 2.0
@export var disengage_speed: float = 22.0

@export_group("AI - Group")
@export var separation_radius: float = 12.0
@export var separation_strength: float = 0.18

@export_group("Debug")
@export var debug_enabled: bool = false

var target: Node2D = null
var can_attack: bool = true
var ai_state: AIState = AIState.IDLE


## Initialise l'Orc : rejoint le groupe "enemies", applique les données et entre en état IDLE.
func _ready() -> void:
	super._ready()
	attack_finished.connect(_on_attack_finished)
	add_to_group("enemies")

	if creature_data != null:
		_apply_creature_overrides_from_data()

	_set_state(AIState.IDLE)


## Surcharge les paramètres d'IA depuis la ressource [CreatureData] assignée.
func _apply_creature_overrides_from_data() -> void:
	if creature_data == null:
		return

	aggro_range = creature_data.aggro_range
	lose_aggro_range = creature_data.lose_aggro_range
	attack_range = creature_data.attack_range
	attack_cooldown = creature_data.attack_cooldown
	use_charged_attack = creature_data.use_charged_attack
	charge_attack_chance = creature_data.charge_attack_chance
	windup_duration = creature_data.windup_duration
	recovery_duration = creature_data.recovery_duration


## Évalue l'état de l'IA et applique le mouvement correspondant à chaque frame physique.
func _physics_process(_delta: float) -> void:
	if is_dead:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if is_in_knockback:
		_set_state(AIState.KNOCKBACK)
		velocity = get_external_velocity()
		move_and_slide()
		return

	if is_stunned or is_hurt:
		_set_state(AIState.STUN)
		velocity = get_external_velocity()
		move_and_slide()
		return

	if is_attacking:
		_set_state(AIState.ATTACK)
		velocity = Vector2.ZERO
		move_and_slide()
		return

	_update_target()

	if target == null:
		_handle_idle()
		move_and_slide()
		return

	var to_target: Vector2 = target.global_position - global_position
	var target_distance: float = to_target.length()

	if target_distance > lose_aggro_range:
		target = null
		_handle_idle()
		move_and_slide()
		return

	if to_target.length_squared() > 0.0001:
		last_direction = get_diagonal_direction(to_target.normalized())

	if target_distance <= contact_enter_distance:
		_handle_attack_state()
		move_and_slide()
		return

	_handle_chase_state()
	move_and_slide()


## Cherche et assigne la cible la plus proche ; efface la cible si elle sort de portée.
func _update_target() -> void:
	if target != null and is_instance_valid(target):
		var current_distance: float = global_position.distance_to(target.global_position)
		if current_distance <= lose_aggro_range:
			return

	target = find_closest_player()

	if target == null:
		return

	var dist: float = global_position.distance_to(target.global_position)
	if dist > aggro_range:
		target = null


## Passe en état IDLE et immobilise l'Orc.
func _handle_idle() -> void:
	_set_state(AIState.IDLE)
	velocity = Vector2.ZERO
	update_animation(Vector2.ZERO)


## Gère le comportement en portée d'attaque : maintien de la distance idéale et déclenchement.
func _handle_attack_state() -> void:
	_set_state(AIState.ATTACK)

	if target == null or not is_instance_valid(target):
		velocity = Vector2.ZERO
		update_animation(Vector2.ZERO)
		return

	var to_player: Vector2 = target.global_position - global_position
	var distance: float = to_player.length()

	if distance <= 0.001:
		velocity = Vector2.ZERO
		update_animation(Vector2.ZERO)
		return

	var dir_to_player: Vector2 = to_player.normalized()
	var dir_away: Vector2 = -dir_to_player
	var min_distance: float = ideal_contact_distance - contact_tolerance

	# Trop collé : on se dégage légèrement
	if distance < min_distance:
		velocity = dir_away * disengage_speed
		update_animation(velocity.normalized())
		return

	# Zone stable : on reste en place et on tente de frapper
	velocity = Vector2.ZERO

	if can_attack and distance <= attack_range + 2.0:
		try_attack()
	else:
		update_animation(Vector2.ZERO)


## Poursuit la cible en combinant la direction vers elle et la séparation d'avec les autres Orcs.
func _handle_chase_state() -> void:
	_set_state(AIState.CHASE)

	if target == null:
		velocity = Vector2.ZERO
		update_animation(Vector2.ZERO)
		return

	var to_target: Vector2 = target.global_position - global_position
	var direct_distance: float = to_target.length()

	var desired_direction: Vector2 = Vector2.ZERO

	if direct_distance > 10.0 and to_target.length_squared() > 0.0001:
		desired_direction = to_target.normalized()

	var separation: Vector2 = _compute_separation_vector()
	var final_direction: Vector2 = desired_direction + separation * separation_strength

	if final_direction.length_squared() > 0.0001:
		final_direction = final_direction.normalized()
		velocity = final_direction * move_speed
		update_animation(final_direction)
	else:
		velocity = Vector2.ZERO
		update_animation(Vector2.ZERO)


## Calcule un vecteur de répulsion vis-à-vis des autres ennemis dans le rayon de séparation.
func _compute_separation_vector() -> Vector2:
	var push: Vector2 = Vector2.ZERO
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")

	for enemy: Node in enemies:
		if enemy == self:
			continue
		if not is_instance_valid(enemy):
			continue
		if not (enemy is Node2D):
			continue
		if "is_dead" in enemy and enemy.is_dead:
			continue

		var enemy_node: Node2D = enemy
		var offset: Vector2 = global_position - enemy_node.global_position
		var distance: float = offset.length()

		if distance <= 0.001:
			push += Vector2.RIGHT.rotated(randf() * TAU)
			continue

		if distance < separation_radius:
			var weight: float = 1.0 - (distance / separation_radius)
			push += offset.normalized() * weight

	return push


## Change l'état courant de l'IA et affiche la transition si le debug est activé.
func _set_state(new_state: AIState) -> void:
	if ai_state == new_state:
		return

	ai_state = new_state

	if debug_enabled:
		print("%s -> %s" % [name, _state_to_string(ai_state)])


## Convertit une valeur de l'enum [AIState] en chaîne lisible pour le debug.
func _state_to_string(state: AIState) -> String:
	match state:
		AIState.IDLE:     return "IDLE"
		AIState.CHASE:    return "CHASE"
		AIState.WINDUP:   return "WINDUP"
		AIState.ATTACK:   return "ATTACK"
		AIState.RECOVERY: return "RECOVERY"
		AIState.KNOCKBACK: return "KNOCKBACK"
		AIState.STUN:     return "STUN"
		_:                return "UNKNOWN"


## Retourne le joueur le plus proche dans le groupe "players", ou null si aucun n'est présent.
func find_closest_player() -> Node2D:
	var players: Array[Node] = get_tree().get_nodes_in_group("players")
	var closest: Node2D = null
	var closest_distance: float = INF

	for player: Node in players:
		if not is_instance_valid(player):
			continue
		if not (player is Node2D):
			continue

		var player_node: Node2D = player
		var dist: float = global_position.distance_to(player_node.global_position)

		if dist < closest_distance:
			closest_distance = dist
			closest = player_node

	return closest


## Déclenche une attaque basique ou chargée si le cooldown est disponible et la cible à portée.
func try_attack() -> void:
	if not can_attack:
		return

	if target == null or not is_instance_valid(target):
		return

	var distance_to_target: float = global_position.distance_to(target.global_position)
	if distance_to_target > attack_range + 2.0:
		return

	can_attack = false

	if use_charged_attack and randf() < charge_attack_chance:
		_start_charged_sequence()
	else:
		start_action("Attack", true)

	_start_attack_cooldown()


## Lance la séquence d'attaque chargée : entre en état WINDUP puis exécute le windup.
func _start_charged_sequence() -> void:
	_set_state(AIState.WINDUP)
	_run_charged_windup()


## Joue l'animation de windup puis déclenche l'attaque chargée si les conditions restent valides.
func _run_charged_windup() -> void:
	var stored_direction: String = last_direction
	var windup_anim: String = "Idle_" + stored_direction

	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation(windup_anim):
		animated_sprite.play(windup_anim)

	await get_tree().create_timer(windup_duration).timeout

	if not is_instance_valid(self):
		return
	if is_dead or is_hurt or is_stunned or is_in_knockback or is_attacking:
		return
	if target == null or not is_instance_valid(target):
		return

	var distance_to_target: float = global_position.distance_to(target.global_position)
	if distance_to_target > attack_range + 4.0:
		return

	start_action("ChargedAttack", false)


## Démarre le timer de cooldown d'attaque et connecte sa fin via callback.
func _start_attack_cooldown() -> void:
	var timer: SceneTreeTimer = get_tree().create_timer(attack_cooldown)
	timer.timeout.connect(_on_attack_cooldown_finished)


## Retourne vrai si [param body] appartient au groupe "players".
func is_valid_attack_target(body: Node) -> bool:
	return body.is_in_group("players")


## Configure la hitbox d'attaque basique en miroir selon la direction courante.
func setup_basic_attack_hitbox() -> void:
	if attack_hitbox == null:
		return

	attack_hitbox.position = Vector2.ZERO
	attack_hitbox.rotation = 0.0

	match last_direction:
		"DL":
			attack_hitbox.scale = Vector2(1, 1)
		"DR":
			attack_hitbox.scale = Vector2(-1, 1)
		"UL":
			attack_hitbox.scale = Vector2(1, -1)
		"UR":
			attack_hitbox.scale = Vector2(-1, -1)


## Réinitialise la hitbox chargée au centre sans rotation ni mise à l'échelle.
func setup_charged_hitbox() -> void:
	if charged_hitbox == null:
		return

	charged_hitbox.position = Vector2.ZERO
	charged_hitbox.rotation = 0.0
	charged_hitbox.scale = Vector2.ONE


# ---------------------------------------------------------------------------
# Signal callbacks
# ---------------------------------------------------------------------------

## Réactive le flag d'attaque après l'expiration du cooldown.
func _on_attack_cooldown_finished() -> void:
	can_attack = true


## Déclenche la phase de récupération à la fin de chaque attaque.
func _on_attack_finished(action_name: String) -> void:
	if action_name == "Attack" or action_name == "ChargedAttack":
		_start_recovery()


## Passe en état RECOVERY et lance la coroutine de récupération.
func _start_recovery() -> void:
	_set_state(AIState.RECOVERY)
	_run_recovery()


## Attend la durée de récupération avant de rendre le contrôle à la boucle principale de l'IA.
func _run_recovery() -> void:
	await get_tree().create_timer(recovery_duration).timeout
	if not is_instance_valid(self) or is_dead:
		return
