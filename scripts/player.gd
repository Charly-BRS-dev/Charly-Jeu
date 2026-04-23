class_name Player
extends BaseCreature

## Contrôleur du joueur : gère les entrées clavier/manette, le mouvement avec accélération
## et les attaques avec système de buffer d'input.

@export_group("Player - Controls")
@export var input_deadzone: float = 0.1

@export_group("Player - Movement")
@export var acceleration: float = 1200.0
@export var friction: float = 1000.0

@export_group("Player - Combat")
@export var allow_input_buffer: bool = true
@export var input_buffer_time: float = 0.15

var input_vector: Vector2 = Vector2.ZERO
var _buffered_attack: String = ""
var _buffer_timer: float = 0.0


## Initialise le joueur : rejoint le groupe "players" et définit l'animation de mort.
func _ready() -> void:
	super._ready()
	add_to_group("players")
	death_animation_name = "SoulDie"


## Traite les entrées et applique le mouvement à chaque frame physique.
func _physics_process(delta: float) -> void:
	_handle_input(delta)

	if is_dead:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if is_hurt or is_stunned:
		velocity = get_external_velocity()
		move_and_slide()
		return

	if is_in_knockback:
		velocity = get_external_velocity()
		move_and_slide()
		return

	if is_attacking:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	_handle_movement(delta)
	velocity += get_external_velocity()
	move_and_slide()
	update_animation(input_vector)


## Lit le vecteur de déplacement depuis les actions d'entrée et applique la deadzone analogique.
func _handle_input(delta: float) -> void:
	input_vector = Vector2(
		Input.get_action_strength("ui_right") - Input.get_action_strength("ui_left"),
		Input.get_action_strength("ui_down") - Input.get_action_strength("ui_up")
	)

	if input_vector.length() < input_deadzone:
		input_vector = Vector2.ZERO
	else:
		input_vector = input_vector.normalized()

	_handle_attack_input()
	_update_input_buffer(delta)


## Détecte les pressions d'attaque et tente de les déclencher immédiatement.
func _handle_attack_input() -> void:
	if is_dead or is_hurt or is_stunned or is_in_knockback:
		return

	if Input.is_action_just_pressed("attack_basic"):
		_try_attack("Attack", true)
	elif Input.is_action_just_pressed("attack_charged"):
		_try_attack("ChargedAttack", false)


## Déclenche [param action_name] immédiatement ou le met en buffer si le joueur est occupé.
func _try_attack(action_name: String, use_direction: bool) -> void:
	if not is_attacking and not is_stunned and not is_in_knockback:
		start_action(action_name, use_direction)
		return

	if allow_input_buffer:
		_buffered_attack = action_name
		_buffer_timer = input_buffer_time


## Décrémente le timer du buffer et déclenche l'attaque en attente dès que le joueur est libre.
func _update_input_buffer(delta: float) -> void:
	if _buffered_attack == "":
		return

	_buffer_timer -= delta

	if _buffer_timer <= 0.0:
		_buffered_attack = ""
		return

	if not is_attacking and not is_hurt and not is_stunned and not is_in_knockback:
		start_action(_buffered_attack, _buffered_attack == "Attack")
		_buffered_attack = ""


## Accélère vers la vitesse cible ou applique la friction si aucune direction n'est donnée.
func _handle_movement(delta: float) -> void:
	if input_vector != Vector2.ZERO:
		var target_velocity: Vector2 = input_vector * move_speed
		velocity = velocity.move_toward(target_velocity, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)


## Retourne vrai si [param body] appartient au groupe "enemies".
func is_valid_attack_target(body: Node) -> bool:
	return body.is_in_group("enemies")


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
