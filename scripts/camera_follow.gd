class_name CameraFollow
extends Camera2D

## Caméra 2D avec effet de secousse (camera shake) basé sur un système de trauma.
## Le trauma se décroît au fil du temps ; l'offset et la rotation sont proportionnels à trauma².

@export var trauma_decay: float = 2.5
@export var max_offset: Vector2 = Vector2(5.0, 5.0)
@export var max_rotation: float = 0.03

var trauma: float = 0.0
var _noise_time: float = 0.0


## Décroît le trauma chaque frame et applique le décalage/rotation si nécessaire.
func _process(delta: float) -> void:
	if trauma > 0.0:
		trauma = max(trauma - trauma_decay * delta, 0.0)
		_noise_time += delta * 40.0

		var intensity: float = trauma * trauma
		offset = Vector2(
			randf_range(-max_offset.x, max_offset.x),
			randf_range(-max_offset.y, max_offset.y)
		) * intensity
		rotation = randf_range(-max_rotation, max_rotation) * intensity
	else:
		offset = Vector2.ZERO
		rotation = 0.0


## Ajoute de la secousse en fixant le trauma au maximum entre sa valeur actuelle et [param amount].
## [param amount] doit être compris entre 0.0 et 1.0.
func add_shake(amount: float) -> void:
	trauma = max(trauma, clamp(amount, 0.0, 1.0))
