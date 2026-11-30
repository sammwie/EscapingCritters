extends Node
## Runs tests/level4_driver.gd: an automated playthrough of Level 4
## (lair opening -> maze -> boss fight -> ending). Open this scene and press F6,
## then read the PASS / FAIL lines in the Output panel.
func _ready() -> void:
	var d: Node = preload("res://tests/level4_driver.gd").new()
	get_tree().root.add_child.call_deferred(d)
