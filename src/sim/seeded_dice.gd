class_name SeededDice
extends Dice
## Dice for tests and simulations: real chance, but the same seed always gives the same rolls.


func _init(seed_number: int) -> void:
	_generator.seed = seed_number
