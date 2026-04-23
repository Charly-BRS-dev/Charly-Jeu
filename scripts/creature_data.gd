class_name CreatureData
extends Resource

## Ressource de données pour une créature : stats, timings d'attaque, impact et IA.
## Assigner cette ressource à une BaseCreature surcharge ses valeurs d'export par défaut.

@export var creature_name: String = "Orc"

@export_group("Stats")
@export var max_hp: int = 50
@export var move_speed: float = 80.0

@export_group("Attacks")
@export var damage_basic: int = 10
@export var damage_charged: int = 20
@export var attack_range: float = 30.0
@export var attack_cooldown: float = 1.2

@export_group("Attack Timing")
@export var basic_attack_startup: float = 0.08
@export var basic_attack_active_time: float = 0.10
@export var charged_attack_startup: float = 0.22
@export var charged_attack_active_time: float = 0.14

@export_group("Impact")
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

@export_group("AI")
@export var aggro_range: float = 200.0
@export var lose_aggro_range: float = 260.0
@export var use_charged_attack: bool = false
@export_range(0.0, 1.0, 0.01) var charge_attack_chance: float = 0.2
@export var windup_duration: float = 0.25
@export var recovery_duration: float = 0.18

@export_group("Rewards")
@export var reward_money: int = 20
@export var reward_xp: int = 0

@export_group("Animation")
@export var death_animation: String = "SoulDie"

@export_group("Debug")
@export var debug_color: Color = Color.WHITE


## Valide et corrige toutes les stats pour éviter les valeurs invalides
## (négatif, zéro interdit, incohérences de portée, etc.).
func validate() -> void:
	max_hp = max(1, max_hp)
	move_speed = max(0.0, move_speed)

	damage_basic = max(0, damage_basic)
	damage_charged = max(0, damage_charged)

	attack_range = max(0.0, attack_range)
	attack_cooldown = max(0.01, attack_cooldown)

	basic_attack_startup = max(0.0, basic_attack_startup)
	basic_attack_active_time = max(0.01, basic_attack_active_time)
	charged_attack_startup = max(0.0, charged_attack_startup)
	charged_attack_active_time = max(0.01, charged_attack_active_time)

	basic_knockback_force = max(0.0, basic_knockback_force)
	charged_knockback_force = max(0.0, charged_knockback_force)
	knockback_duration = max(0.01, knockback_duration)
	stun_duration = max(0.0, stun_duration)
	hitstop_basic = max(0.0, hitstop_basic)
	hitstop_charged = max(0.0, hitstop_charged)
	hitstop_kill = max(0.0, hitstop_kill)
	camera_shake_basic = max(0.0, camera_shake_basic)
	camera_shake_charged = max(0.0, camera_shake_charged)
	camera_shake_kill = max(0.0, camera_shake_kill)

	aggro_range = max(0.0, aggro_range)
	lose_aggro_range = max(aggro_range, lose_aggro_range)
	charge_attack_chance = clamp(charge_attack_chance, 0.0, 1.0)
	windup_duration = max(0.0, windup_duration)
	recovery_duration = max(0.0, recovery_duration)

	reward_money = max(0, reward_money)
	reward_xp = max(0, reward_xp)
