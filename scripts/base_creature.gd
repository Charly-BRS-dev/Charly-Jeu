class_name BaseCreature
extends CharacterBody2D

## Classe de base pour toutes les créatures (joueur et ennemis).
## Gère les PV, les dégâts, le knockback, le stun, le hitstop global et les animations directionnelles.
## Les sous-classes doivent surcharger [method is_valid_attack_target], [method setup_basic_attack_hitbox]
## et [method setup_charged_hitbox].

signal damaged(amount: int, current_hp: int)
signal died(reward: int)
signal attack_started(action_name: String)
signal attack_finished(action_name: String)

# Variables de classe partagées pour synchroniser le hitstop entre toutes les créatures.
static var hitstop_active: bool = false
static var hitstop_request_id: int = 0

@export var creature_data: CreatureData

@export_group("Fallback Stats")
@export var move_speed: float = 100.0
@export var max_hp: int = 100
@export var basic_attack_damage: int = 10
@export var charged_attack_damage: int = 20
@export var invulnerability_duration: float = 0.4
@export var death_animation_name: String = "Die"
@export var reward_money: int = 0

@export_group("Fallback Attack Timing")
@export var basic_attack_startup: float = 0.08
@export var basic_attack_active_time: float = 0.10
@export var charged_attack_startup: float = 0.22
@export var charged_attack_active_time: float = 0.14

@export_group("Fallback Impact")
@export var basic_knockback_force: float = 55.0
@export var charged_knockback_force: float = 120.0
@export var knockback_duration: float = 0.10
@export var stun_duration: float = 0.08
@export var hitstop_basic: float = 0.035
@export var hitstop_charged: float = 0.06
@export var hitstop_kill: float = 0.08
@export var camera_shake_basic: float = 0.10
@export var camera_shake_charged: float = 0.18
@export var camera_shake_kill: float = 0.26

var current_hp: int
var last_direction: String = "DR"

var is_attacking: bool = false
var is_hurt: bool = false
var is_dead: bool = false
var is_invulnerable: bool = false
var pending_death: bool = false
var is_in_knockback: bool = false
var is_stunned: bool = false

var current_action: String = ""
var current_attack_damage: int = 0
var current_attack_knockback: float = 0.0
var current_attack_hitstop: float = 0.0
var current_attack_camera_shake: float = 0.0
var hit_targets: Array[Node] = []

var attack_sequence_id: int = 0
var knockback_velocity: Vector2 = Vector2.ZERO

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var charged_hitbox: Area2D = $ChargedHitbox


## Initialise les PV, connecte les signaux internes et désactive toutes les hitboxes.
func _ready() -> void:
	_apply_creature_data()
	current_hp = max_hp

	if animated_sprite:
		animated_sprite.animation_finished.connect(_on_animation_finished)

	if attack_hitbox:
		attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)

	if charged_hitbox:
		charged_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)

	disable_all_attack_hitboxes()
	play_idle()


## Copie les stats depuis la ressource [CreatureData] vers les propriétés de la créature.
## Sans ressource assignée, les valeurs d'export par défaut sont conservées.
func _apply_creature_data() -> void:
	if creature_data == null:
		return

	creature_data.validate()

	max_hp = creature_data.max_hp
	move_speed = creature_data.move_speed
	basic_attack_damage = creature_data.damage_basic
	charged_attack_damage = creature_data.damage_charged
	reward_money = creature_data.reward_money
	death_animation_name = creature_data.death_animation

	basic_attack_startup = creature_data.basic_attack_startup
	basic_attack_active_time = creature_data.basic_attack_active_time
	charged_attack_startup = creature_data.charged_attack_startup
	charged_attack_active_time = creature_data.charged_attack_active_time

	basic_knockback_force = creature_data.basic_knockback_force
	charged_knockback_force = creature_data.charged_knockback_force
	knockback_duration = creature_data.knockback_duration
	stun_duration = creature_data.stun_duration
	hitstop_basic = creature_data.hitstop_basic
	hitstop_charged = creature_data.hitstop_charged
	hitstop_kill = creature_data.hitstop_kill
	camera_shake_basic = creature_data.camera_shake_basic
	camera_shake_charged = creature_data.camera_shake_charged
	camera_shake_kill = creature_data.camera_shake_kill


## Joue l'animation d'inactivité dans la direction courante ([member last_direction]).
func play_idle() -> void:
	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return

	var anim: String = "Idle_" + last_direction
	if animated_sprite.sprite_frames.has_animation(anim):
		animated_sprite.play(anim)


## Met à jour l'animation de marche ou d'inactivité selon [param input_vector].
## Ne fait rien si la créature est dans un état prioritaire (mort, attaque, blessure…).
func update_animation(input_vector: Vector2) -> void:
	if is_dead or is_attacking or is_hurt or is_in_knockback or is_stunned:
		return

	if input_vector == Vector2.ZERO:
		play_idle()
		return

	last_direction = get_diagonal_direction(input_vector)

	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return

	var walk_anim: String = "Walk_" + last_direction
	if animated_sprite.sprite_frames.has_animation(walk_anim):
		if animated_sprite.animation != walk_anim:
			animated_sprite.play(walk_anim)


## Retourne vrai si la créature peut démarrer une nouvelle action de combat.
func can_start_action() -> bool:
	return not is_dead and not is_hurt and not is_attacking and not is_in_knockback and not is_stunned


## Démarre une action de combat ("Attack" ou "ChargedAttack"), configure la hitbox et les stats du coup.
func start_action(action_name: String, use_direction: bool) -> void:
	if not can_start_action():
		return

	var anim_name: String = get_animation_name(action_name, use_direction)
	if anim_name.is_empty():
		return

	is_attacking = true
	current_action = action_name
	hit_targets.clear()
	current_attack_damage = 0
	current_attack_knockback = 0.0
	current_attack_hitstop = 0.0
	current_attack_camera_shake = 0.0
	disable_all_attack_hitboxes()

	match action_name:
		"Attack":
			setup_basic_attack_hitbox()
			current_attack_damage = basic_attack_damage
			current_attack_knockback = basic_knockback_force
			current_attack_hitstop = hitstop_basic
			current_attack_camera_shake = camera_shake_basic
			_start_attack_window(attack_hitbox, basic_attack_startup, basic_attack_active_time)

		"ChargedAttack":
			setup_charged_hitbox()
			current_attack_damage = charged_attack_damage
			current_attack_knockback = charged_knockback_force
			current_attack_hitstop = hitstop_charged
			current_attack_camera_shake = camera_shake_charged
			_start_attack_window(charged_hitbox, charged_attack_startup, charged_attack_active_time)

		_:
			_reset_attack_state()
			current_action = ""
			return

	attack_started.emit(action_name)
	animated_sprite.play(anim_name)


## Retourne le nom d'animation pour [param base_name], avec ou sans suffixe directionnel.
func get_animation_name(base_name: String, use_direction: bool) -> String:
	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return ""

	if use_direction:
		var directional: String = base_name + "_" + last_direction
		if animated_sprite.sprite_frames.has_animation(directional):
			return directional

	if animated_sprite.sprite_frames.has_animation(base_name):
		return base_name

	return ""


## Lance une fenêtre d'attaque asynchrone en incrémentant l'ID de séquence pour invalider les précédentes.
func _start_attack_window(hitbox: Area2D, startup: float, active_time: float) -> void:
	if hitbox == null:
		return

	attack_sequence_id += 1
	var my_sequence_id: int = attack_sequence_id
	_run_attack_window(hitbox, startup, active_time, my_sequence_id)


## Coroutine : attend le startup, active la hitbox, attend la durée active, puis la désactive.
## S'interrompt si la séquence est invalidée entre-temps.
func _run_attack_window(hitbox: Area2D, startup: float, active_time: float, sequence_id: int) -> void:
	if startup > 0.0:
		await get_tree().create_timer(startup).timeout

	if not _is_attack_sequence_valid(sequence_id):
		return

	enable_area(hitbox)

	if active_time > 0.0:
		await get_tree().create_timer(active_time).timeout

	if not _is_attack_sequence_valid(sequence_id):
		return

	disable_area(hitbox)


## Retourne vrai si [param sequence_id] correspond à la séquence courante et que la créature est vivante.
func _is_attack_sequence_valid(sequence_id: int) -> bool:
	return (
		sequence_id == attack_sequence_id
		and is_instance_valid(self)
		and not is_dead
		and is_attacking
	)


## Applique des dégâts, déclenche les effets d'impact et l'animation de blessure.
## Ignoré si la créature est morte ou invulnérable.
func receive_damage(
	amount: int,
	attacker_position: Vector2 = global_position,
	knockback_force: float = 0.0,
	stun_time: float = -1.0,
	hitstop_amount: float = 0.0,
	camera_shake_amount: float = 0.0
) -> void:
	if is_dead or is_invulnerable:
		return

	current_hp -= amount
	current_hp = max(current_hp, 0)
	damaged.emit(amount, current_hp)

	var final_stun: float = stun_duration if stun_time < 0.0 else stun_time
	var is_killing_blow: bool = current_hp <= 0

	if is_killing_blow:
		pending_death = true
		current_hp = 0

	start_invulnerability()
	apply_impact(attacker_position, knockback_force, final_stun, hitstop_amount, camera_shake_amount, is_killing_blow)
	play_damage_animation(attacker_position)


## Orchestre les effets d'impact : knockback, stun, hitstop et secousse de caméra.
## Amplifie le hitstop et la secousse si le coup est fatal.
func apply_impact(
	attacker_position: Vector2,
	knockback_force: float,
	stun_time: float,
	hitstop_amount: float,
	camera_shake_amount: float,
	is_killing_blow: bool
) -> void:
	if knockback_force > 0.0:
		apply_knockback(attacker_position, knockback_force)

	if stun_time > 0.0:
		apply_stun(stun_time)

	var final_hitstop: float = hitstop_amount
	var final_shake: float = camera_shake_amount

	if is_killing_blow:
		final_hitstop = max(final_hitstop, hitstop_kill)
		final_shake = max(final_shake, camera_shake_kill)

	if final_hitstop > 0.0:
		apply_hitstop(final_hitstop)

	if final_shake > 0.0:
		apply_camera_shake(final_shake)


## Propulse la créature à l'opposé de [param attacker_position] pendant [member knockback_duration].
func apply_knockback(attacker_position: Vector2, force: float) -> void:
	if force <= 0.0:
		return

	var direction: Vector2 = global_position - attacker_position
	if direction.length_squared() <= 0.0001:
		direction = Vector2.RIGHT.rotated(randf() * TAU)
	else:
		direction = direction.normalized()

	_cancel_current_attack()
	is_in_knockback = true
	knockback_velocity = direction * force
	_end_knockback_after_delay(knockback_duration)


## Coroutine : attend [param duration] secondes puis réinitialise la vélocité de knockback.
func _end_knockback_after_delay(duration: float) -> void:
	await get_tree().create_timer(duration).timeout
	if not is_instance_valid(self) or is_dead:
		return
	is_in_knockback = false
	knockback_velocity = Vector2.ZERO


## Immobilise la créature pendant [param duration] secondes.
func apply_stun(duration: float) -> void:
	if duration <= 0.0:
		return

	is_stunned = true
	_end_stun_after_delay(duration)


## Coroutine : attend [param duration] secondes puis libère la créature du stun.
func _end_stun_after_delay(duration: float) -> void:
	await get_tree().create_timer(duration).timeout
	if not is_instance_valid(self) or is_dead:
		return
	is_stunned = false


## Ralentit globalement le temps (time_scale à 6%) pendant [param duration] secondes réelles.
## Seul le dernier hitstop en cours est autorisé à restaurer le time_scale normal.
func apply_hitstop(duration: float) -> void:
	if duration <= 0.0:
		return

	BaseCreature.hitstop_request_id += 1
	var request_id: int = BaseCreature.hitstop_request_id

	# Si aucun hitstop actif → on l'active
	if not BaseCreature.hitstop_active:
		BaseCreature.hitstop_active = true
		Engine.time_scale = 0.06

	await get_tree().create_timer(duration * 0.06, true, false, true).timeout

	# Seul le dernier hitstop peut restaurer le temps
	if request_id == BaseCreature.hitstop_request_id:
		Engine.time_scale = 1.0
		BaseCreature.hitstop_active = false


## Transmet une impulsion de secousse à la [CameraFollow] du joueur.
func apply_camera_shake(amount: float) -> void:
	var player: Node = get_tree().get_first_node_in_group("players")
	if player == null:
		return

	var camera: Node = player.get_node_or_null("Camera2D")
	if camera and camera.has_method("add_shake"):
		camera.add_shake(amount)


## Active l'invulnérabilité temporaire pour éviter les dégâts consécutifs immédiats.
func start_invulnerability() -> void:
	is_invulnerable = true
	var timer: SceneTreeTimer = get_tree().create_timer(invulnerability_duration)
	timer.timeout.connect(func(): is_invulnerable = false)


## Joue l'animation de blessure dans la direction de l'attaquant.
## Annule l'attaque en cours si nécessaire.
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

	var anim: String = "Damage_" + last_direction
	if animated_sprite.sprite_frames.has_animation(anim):
		animated_sprite.play(anim)
	else:
		_finish_damage_state_without_animation()


## Termine l'état de blessure manuellement quand aucune animation de dégâts n'existe.
func _finish_damage_state_without_animation() -> void:
	is_hurt = false
	current_action = ""

	if pending_death:
		pending_death = false
		die()
	else:
		play_idle()


## Déclenche la mort : désactive la physique, émet [signal died] et joue l'animation de mort.
func die() -> void:
	if is_dead:
		return

	is_dead = true
	_cancel_current_attack()
	is_hurt = false
	is_in_knockback = false
	is_stunned = false
	current_action = death_animation_name
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO

	disable_all_collisions()
	set_physics_process(false)

	died.emit(reward_money)

	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation(death_animation_name):
		animated_sprite.play(death_animation_name)
	else:
		queue_free()


## Désactive toutes les collisions physiques et les Area2D enfants via deferred.
func disable_all_collisions() -> void:
	# Désactive la collision physique
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)

	# Désactive les hitboxes d'attaque
	disable_all_attack_hitboxes()

	# Désactive toutes les Area2D enfants (sécurité)
	for child: Node in get_children():
		if child is Area2D:
			child.set_deferred("monitoring", false)
			child.set_deferred("monitorable", false)


## Annule l'attaque en cours en invalidant la séquence et en réinitialisant l'état de combat.
func _cancel_current_attack() -> void:
	attack_sequence_id += 1
	_reset_attack_state()
	disable_all_attack_hitboxes()


## Remet à zéro toutes les variables d'état de l'attaque et émet [signal attack_finished] si nécessaire.
func _reset_attack_state() -> void:
	var finished_action: String = current_action
	is_attacking = false
	current_attack_damage = 0
	current_attack_knockback = 0.0
	current_attack_hitstop = 0.0
	current_attack_camera_shake = 0.0
	hit_targets.clear()

	if finished_action == "Attack" or finished_action == "ChargedAttack":
		attack_finished.emit(finished_action)


## Convertit un vecteur 2D en code directionnel diagonal : "UR", "UL", "DR" ou "DL".
func get_diagonal_direction(input_vector: Vector2) -> String:
	if input_vector.x >= 0 and input_vector.y < 0:
		return "UR"
	elif input_vector.x < 0 and input_vector.y < 0:
		return "UL"
	elif input_vector.x >= 0 and input_vector.y >= 0:
		return "DR"
	else:
		return "DL"


## Active le monitoring d'une [Area2D] via deferred (sûr pendant la physique).
func enable_area(area: Area2D) -> void:
	if area:
		area.set_deferred("monitoring", true)
		area.set_deferred("monitorable", true)


## Désactive le monitoring d'une [Area2D] via deferred (sûr pendant la physique).
func disable_area(area: Area2D) -> void:
	if area:
		area.set_deferred("monitoring", false)
		area.set_deferred("monitorable", false)


## Désactive la hitbox basique et la hitbox chargée.
func disable_all_attack_hitboxes() -> void:
	disable_area(attack_hitbox)
	disable_area(charged_hitbox)


## Retourne vrai si [param body] est une cible d'attaque valide. À surcharger dans les sous-classes.
func is_valid_attack_target(_body: Node) -> bool:
	return false


## Configure la hitbox de l'attaque basique selon la direction. À surcharger dans les sous-classes.
func setup_basic_attack_hitbox() -> void:
	pass


## Configure la hitbox de l'attaque chargée. À surcharger dans les sous-classes.
func setup_charged_hitbox() -> void:
	pass


## Retourne la vélocité externe (knockback) à ajouter au mouvement de la créature.
func get_external_velocity() -> Vector2:
	return knockback_velocity


# ---------------------------------------------------------------------------
# Signal callbacks
# ---------------------------------------------------------------------------

## Gère la fin d'animation : déclenche la mort, sort de l'état blessé ou termine l'attaque.
func _on_animation_finished() -> void:
	if is_dead:
		if current_action == death_animation_name:
			queue_free()
		return

	if is_hurt:
		is_hurt = false

		if pending_death:
			pending_death = false
			die()
			return

		current_action = ""
		play_idle()
		return

	if is_attacking:
		_cancel_current_attack()
		current_action = ""
		play_idle()


## Appelé quand une hitbox touche un corps : inflige les dégâts si la cible est valide et non déjà touchée.
func _on_attack_hitbox_body_entered(body: Node) -> void:
	if not is_attacking or is_dead:
		return

	if body == self:
		return

	if body in hit_targets:
		return

	if not is_valid_attack_target(body):
		return

	hit_targets.append(body)

	if body.has_method("receive_damage"):
		body.receive_damage(
			current_attack_damage,
			global_position,
			current_attack_knockback,
			stun_duration,
			current_attack_hitstop,
			current_attack_camera_shake
		)
