extends Control

signal changed(value: Vector2)

var value := Vector2.ZERO
var finger := -1
var center := Vector2.ZERO
var radius := 76.0
var knob := Vector2.ZERO

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    center = size * 0.5
    radius = min(size.x, size.y) * 0.36
    queue_redraw()

func _notification(what: int) -> void:
    if what == NOTIFICATION_RESIZED:
        center = size * 0.5
        radius = min(size.x, size.y) * 0.36
        queue_redraw()

func _gui_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed and finger == -1:
            finger = event.index
            _set_value(event.position)
            accept_event()
        elif not event.pressed and event.index == finger:
            _release()
            accept_event()
    elif event is InputEventScreenDrag and event.index == finger:
        _set_value(event.position)
        accept_event()
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            finger = 999
            _set_value(event.position)
        else:
            _release()
        accept_event()
    elif event is InputEventMouseMotion and finger == 999:
        _set_value(event.position)
        accept_event()

func _release() -> void:
    finger = -1
    value = Vector2.ZERO
    knob = Vector2.ZERO
    changed.emit(value)
    queue_redraw()

func _set_value(pos: Vector2) -> void:
    var d := pos - center
    if d.length() > radius:
        d = d.normalized() * radius
    knob = d
    value = d / radius
    if value.length() < 0.10:
        value = Vector2.ZERO
    changed.emit(value)
    queue_redraw()

func _draw() -> void:
    draw_circle(center, radius, Color(1,1,1,0.13))
    draw_circle(center + knob, radius * 0.38, Color(1,1,1,0.38))
