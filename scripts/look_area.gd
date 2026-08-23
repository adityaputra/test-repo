extends Control

signal look_delta(delta: Vector2)
var finger := -1

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_PASS

func _gui_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed and finger == -1:
            finger = event.index
        elif not event.pressed and event.index == finger:
            finger = -1
    elif event is InputEventScreenDrag and event.index == finger:
        look_delta.emit(event.relative)
    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
        look_delta.emit(event.relative)
