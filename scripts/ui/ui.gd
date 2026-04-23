class_name UI
extends CanvasLayer

## HUD du jeu : affiche la barre de vie du joueur et le numéro de vague courante.
## Se connecte aux signaux du joueur et du WaveManager pour rester synchronisé.

@export var player_path: NodePath
@export var wave_manager_path: NodePath

var player: Node = null
var wave_manager: Node = null
var max_bar_width: float = 0.0

@onready var bar_fill: TextureRect = $HPBar/BarFill
@onready var hp_label: Label = $HPBar/HPLabel
@onready var wave_label: Label = $WaveLabel


## Résout les références, initialise l'affichage et connecte les signaux du joueur et du WaveManager.
func _ready() -> void:
	player = get_node_or_null(player_path)
	wave_manager = get_node_or_null(wave_manager_path)

	if player == null:
		push_error("UI: player_path non assigné ou joueur introuvable")
		return

	max_bar_width = bar_fill.size.x
	update_hp(player.current_hp, player.max_hp)

	if player.has_signal("damaged"):
		player.damaged.connect(_on_player_damaged)

	if player.has_signal("died"):
		player.died.connect(_on_player_died)

	if wave_manager and wave_manager.has_signal("wave_started"):
		wave_manager.wave_started.connect(_on_wave_started)

	if wave_manager and "current_wave" in wave_manager:
		update_wave(wave_manager.current_wave)


## Met à jour la barre de vie et le label HP en fonction des PV courants et maximum.
func update_hp(current_hp: int, max_hp: int) -> void:
	var ratio: float = 0.0
	if max_hp > 0:
		ratio = float(current_hp) / float(max_hp)

	ratio = clamp(ratio, 0.0, 1.0)
	bar_fill.size.x = max_bar_width * ratio
	hp_label.text = "%d / %d" % [current_hp, max_hp]


## Met à jour le label affichant le numéro de vague courante.
func update_wave(wave: int) -> void:
	wave_label.text = "Vague %d" % wave


# ---------------------------------------------------------------------------
# Signal callbacks
# ---------------------------------------------------------------------------

## Appelé quand le joueur reçoit des dégâts : met à jour la barre de vie.
func _on_player_damaged(_amount: int, current_hp: int) -> void:
	update_hp(current_hp, player.max_hp)


## Appelé à la mort du joueur : vide la barre de vie.
func _on_player_died(_reward: int = 0) -> void:
	update_hp(0, player.max_hp)


## Appelé au début d'une nouvelle vague : met à jour l'affichage du compteur.
func _on_wave_started(wave: int) -> void:
	update_wave(wave)
