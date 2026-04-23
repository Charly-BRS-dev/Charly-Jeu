class_name GameManager
extends Node

## Gestionnaire global de l'état de la partie : argent du joueur et numéro de vague courante.
## Émet des signaux à chaque changement pour permettre au HUD de se mettre à jour.

signal money_changed(value: int)
signal wave_changed(value: int)

var money: int = 0
var current_wave: int = 0


## Ajoute [param amount] au total d'argent et notifie les abonnés via [signal money_changed].
func add_money(amount: int) -> void:
	money += amount
	money_changed.emit(money)


## Définit la vague courante à [param value] et notifie les abonnés via [signal wave_changed].
func set_wave(value: int) -> void:
	current_wave = value
	wave_changed.emit(current_wave)
