class_name Barbare
extends BaseCreature

## Classe Barbare : guerrier mêlée brutal.
## Attaque de base (clic gauche), Sol Brisé (clic droit),
## Cri de Guerre (E / ability_1), Lame de Tonnerre (R / ability_2),
## Lancer d'Ennemis (F / ability_3).
##
## Convention d'animations : noms en minuscules sans préfixe directionnel pour
## idle, suffixe _DL/DR/UL/UR pour toutes les autres.

@export_group("Barbare - Contrôles")
@export var input_deadzone: float = 0.1

@export_group("Barbare - Mouvement")
@export var acceleration: float = 1200.0
@export var friction: float = 1000.0

@export_group("Barbare - Combat")
@export var allow_input_buffer: bool = true
@export var input_buffer_time: float = 0.15

@export_group("Barbare - Cri de Guerre")
@export var war_cry_radius: float = 80.0
@export var war_cry_damage: int = 20
@export var war_cry_stun: float = 0.5
@export var war_cry_cooldown: float = 6.0

@export_group("Barbare - Lame de Tonnerre")
@export var thunder_blade_damage: int = 45
@export var thunder_blade_startup: float = 0.2
@export var thunder_blade_active: float = 0.3
@export var thunder_blade_cooldown: float = 8.0

@export_group("Barbare - Lancer d'Ennemis")
@export var throw_damage: int = 35
@export var throw_knockback: float = 280.0
@export var throw_radius: float = 32.0
@export var throw_cooldown: float = 10.0

var input_vector: Vector2 = Vector2.ZERO
var _buffered_attack: String = ""
var _buffer_timer: float = 0.0

var _war_cry_timer: float = 0.0
var _thunder_blade_timer: float = 0.0
var _throw_timer: float = 0.0


func _ready() -> void:
	super._ready()
	add_to_group("players")
	death_animation_name = "die"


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
	_update_cooldowns(delta)


func _handle_attack_input() -> void:
	if is_dead or is_hurt or is_stunned or is_in_knockback:
		return

	if Input.is_action_just_pressed("attack_basic"):
		_try_attack("Attack", true)
	elif Input.is_action_just_pressed("attack_charged"):
		_try_attack("ChargedAttack", true)
	elif Input.is_action_just_pressed("ability_1"):
		_try_war_cry()
	elif Input.is_action_just_pressed("ability_2"):
		_try_thunder_blade()
	elif Input.is_action_just_pressed("ability_3"):
		_try_throw_enemies()


## Déclenche [param action_name] immédiatement ou le met en buffer si le joueur est occupé.
func _try_attack(action_name: String, use_direction: bool) -> void:
	if not is_attacking and not is_stunned and not is_in_knockback:
		start_action(action_name, use_direction)
		return

	if allow_input_buffer:
		_buffered_attack = action_name
		_buffer_timer = input_buffer_time


func _update_input_buffer(delta: float) -> void:
	if _buffered_attack == "":
		return

	_buffer_timer -= delta

	if _buffer_timer <= 0.0:
		_buffered_attack = ""
		return

	if not is_attacking and not is_hurt and not is_stunned and not is_in_knockback:
		start_action(_buffered_attack, true)
		_buffered_attack = ""


func _update_cooldowns(delta: float) -> void:
	_war_cry_timer = max(0.0, _war_cry_timer - delta)
	_thunder_blade_timer = max(0.0, _thunder_blade_timer - delta)
	_throw_timer = max(0.0, _throw_timer - delta)


func _handle_movement(delta: float) -> void:
	if input_vector != Vector2.ZERO:
		var target_velocity: Vector2 = input_vector * move_speed
		velocity = velocity.move_toward(target_velocity, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)


func is_valid_attack_target(body: Node) -> bool:
	return body.is_in_group("enemies")


# ---------------------------------------------------------------------------
# Hitboxes
# ---------------------------------------------------------------------------

## Attaque de base : hitbox miroir selon la direction courante.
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


## Sol Brisé (ChargedAttack) : cercle centré sur le Barbare.
func setup_charged_hitbox() -> void:
	if charged_hitbox == null:
		return

	charged_hitbox.position = Vector2.ZERO
	charged_hitbox.rotation = 0.0
	charged_hitbox.scale = Vector2.ONE


# ---------------------------------------------------------------------------
# Surcharge des animations (convention Barbare : minuscules, idle sans direction)
# ---------------------------------------------------------------------------

func play_idle() -> void:
	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return

	if animated_sprite.sprite_frames.has_animation("idle"):
		animated_sprite.play("idle")


func update_animation(direction: Vector2) -> void:
	if is_dead or is_attacking or is_hurt or is_in_knockback or is_stunned:
		return

	if direction == Vector2.ZERO:
		play_idle()
		return

	last_direction = get_diagonal_direction(direction)

	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return

	var walk_anim: String = "walk_" + last_direction
	if animated_sprite.sprite_frames.has_animation(walk_anim):
		if animated_sprite.animation != walk_anim:
			animated_sprite.play(walk_anim)


## Mappe les noms d'actions internes vers les noms d'animations du Barbare.
func get_animation_name(action_name: String, use_direction: bool) -> String:
	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return ""

	var base: String = _map_action_to_anim(action_name)

	if use_direction:
		var directional: String = base + "_" + last_direction
		if animated_sprite.sprite_frames.has_animation(directional):
			return directional

	if animated_sprite.sprite_frames.has_animation(base):
		return base

	return ""


func _map_action_to_anim(action_name: String) -> String:
	match action_name:
		"Attack":        return "attack"
		"ChargedAttack": return "attackBrockenGround"
		"WarCry":        return "battleCry"
		"ThunderBlade":  return "thunderBlade"
		"ThrowEnemies":  return "throwThings"
	return action_name


func play_damage_animation(attacker_position: Vector2) -> void:
	if is_dead:
		return

	_cancel_current_attack()
	is_hurt = true
	current_action = "Damage"

	var hit_direction: Vector2 = global_position - attacker_position
	if hit_direction.length() > 0.0:
		last_direction = get_diagonal_direction(hit_direction.normalized())

	if animated_sprite == null or animated_sprite.sprite_frames == null:
		_finish_damage_state_without_animation()
		return

	var anim: String = "damage_" + last_direction
	if animated_sprite.sprite_frames.has_animation(anim):
		animated_sprite.play(anim)
	else:
		_finish_damage_state_without_animation()


# ---------------------------------------------------------------------------
# Capacité Niv 3 : Cri de Guerre — AOE dégâts + stun autour du Barbare
# ---------------------------------------------------------------------------

func _try_war_cry() -> void:
	if _war_cry_timer > 0.0 or is_attacking or is_stunned or is_in_knockback:
		return

	_war_cry_timer = war_cry_cooldown
	_run_war_cry()


func _run_war_cry() -> void:
	is_attacking = true
	current_action = "WarCry"
	hit_targets.clear()
	disable_all_attack_hitboxes()

	var anim_name: String = get_animation_name("WarCry", true)
	if not anim_name.is_empty():
		animated_sprite.play(anim_name)

	attack_started.emit("WarCry")

	# Startup : le Barbare prépare son cri
	await get_tree().create_timer(0.15).timeout

	if not is_instance_valid(self) or is_dead or current_action != "WarCry":
		return

	_apply_war_cry_aoe()


func _apply_war_cry_aoe() -> void:
	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy in hit_targets:
			continue
		if not enemy.has_method("receive_damage"):
			continue
		if global_position.distance_to(enemy.global_position) > war_cry_radius:
			continue

		hit_targets.append(enemy)
		enemy.receive_damage(
			war_cry_damage,
			global_position,
			80.0,
			war_cry_stun,
			hitstop_charged,
			camera_shake_charged
		)

	if not hit_targets.is_empty():
		apply_hitstop(hitstop_charged)
		apply_camera_shake(camera_shake_charged)


# ---------------------------------------------------------------------------
# Capacité Niv 5 : Lame de Tonnerre — attaque directionnelle puissante
# ---------------------------------------------------------------------------

func _try_thunder_blade() -> void:
	if _thunder_blade_timer > 0.0 or not can_start_action():
		return

	_thunder_blade_timer = thunder_blade_cooldown

	is_attacking = true
	current_action = "ThunderBlade"
	current_attack_damage = thunder_blade_damage
	current_attack_knockback = charged_knockback_force * 1.4
	current_attack_hitstop = hitstop_charged
	current_attack_camera_shake = camera_shake_charged + 0.08
	hit_targets.clear()
	disable_all_attack_hitboxes()

	setup_basic_attack_hitbox()

	var anim_name: String = get_animation_name("ThunderBlade", true)
	if not anim_name.is_empty():
		animated_sprite.play(anim_name)

	attack_started.emit("ThunderBlade")
	_start_attack_window(attack_hitbox, thunder_blade_startup, thunder_blade_active)


# ---------------------------------------------------------------------------
# Capacité Niv 8 : Lancer d'Ennemis — propulse violemment les ennemis proches
# ---------------------------------------------------------------------------

func _try_throw_enemies() -> void:
	if _throw_timer > 0.0 or is_attacking or is_stunned or is_in_knockback:
		return

	_throw_timer = throw_cooldown
	_run_throw_enemies()


func _run_throw_enemies() -> void:
	is_attacking = true
	current_action = "ThrowEnemies"
	hit_targets.clear()
	disable_all_attack_hitboxes()

	var anim_name: String = get_animation_name("ThrowEnemies", true)
	if not anim_name.is_empty():
		animated_sprite.play(anim_name)

	attack_started.emit("ThrowEnemies")

	# Startup : le Barbare attrape
	await get_tree().create_timer(0.2).timeout

	if not is_instance_valid(self) or is_dead or current_action != "ThrowEnemies":
		return

	_apply_throw_aoe()


func _apply_throw_aoe() -> void:
	var throw_dir: Vector2 = _direction_to_vector(last_direction)

	for enemy: Node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy) or enemy in hit_targets:
			continue
		if not enemy.has_method("receive_damage"):
			continue
		if global_position.distance_to(enemy.global_position) > throw_radius:
			continue

		hit_targets.append(enemy)
		# On simule l'attaquant derrière l'ennemi pour que le knockback parte en avant
		var fake_attacker: Vector2 = enemy.global_position - throw_dir * throw_radius
		enemy.receive_damage(
			throw_damage,
			fake_attacker,
			throw_knockback,
			0.1,
			hitstop_charged,
			camera_shake_charged
		)

	if not hit_targets.is_empty():
		apply_hitstop(hitstop_charged)
		apply_camera_shake(camera_shake_charged + 0.1)


func _direction_to_vector(dir: String) -> Vector2:
	match dir:
		"DR": return Vector2(1.0, 1.0).normalized()
		"DL": return Vector2(-1.0, 1.0).normalized()
		"UR": return Vector2(1.0, -1.0).normalized()
		"UL": return Vector2(-1.0, -1.0).normalized()
	return Vector2.RIGHT
