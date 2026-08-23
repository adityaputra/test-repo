extends Node3D

const R := 7
const SPEED := 5.0
const JUMP := 6.0
const REACH := 6.0
const SENS := 0.0032
const BLOCKS := [
    {"name":"Rumput","color":Color("#6fbf5f")},
    {"name":"Tanah","color":Color("#9b6b43")},
    {"name":"Batu","color":Color("#8f969e")},
    {"name":"Kayu","color":Color("#b7834e")},
    {"name":"Daun","color":Color("#4d9f58")},
    {"name":"Kaca","color":Color("#9bd7e8")},
    {"name":"Lampu","color":Color("#ffd66b")}
]

var mats: Array[StandardMaterial3D] = []
var blocks := {}
var selected := 0
var move_touch := Vector2.ZERO
var yaw := 0.0
var pitch := -0.18
var placed := 0
var player: CharacterBody3D
var head: Node3D
var cam: Camera3D
var mission: Label
var chosen: Label
var toast: Label
var toast_left := 0.0

func _ready() -> void:
    _materials()
    _environment()
    _world()
    _player()
    _ui()

func _materials() -> void:
    for b in BLOCKS:
        var m := StandardMaterial3D.new()
        m.albedo_color = b.color
        m.roughness = 0.9
        if b.name == "Kaca":
            m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            m.albedo_color.a = 0.6
        if b.name == "Lampu":
            m.emission_enabled = true
            m.emission = b.color
            m.emission_energy_multiplier = 1.2
        mats.append(m)

func _environment() -> void:
    var we := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#86c9f4")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#d9ecff")
    env.ambient_light_energy = 0.7
    we.environment = env
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-52,-28,0)
    sun.light_energy = 1.1
    sun.shadow_enabled = true
    add_child(sun)

func _world() -> void:
    for x in range(-R,R+1):
        for z in range(-R,R+1):
            _add(Vector3i(x,-2,z),2)
            _add(Vector3i(x,-1,z),1)
            _add(Vector3i(x,0,z),0)
    for y in range(1,4): _add(Vector3i(4,y,3),3)
    for x in range(3,6):
        for z in range(2,5): _add(Vector3i(x,4,z),4)
    for y in range(1,4): _add(Vector3i(-4,y,-3),6)

func _add(pos: Vector3i, typ: int) -> bool:
    if blocks.has(pos): return false
    var body := StaticBody3D.new()
    body.position = Vector3(pos)
    body.set_meta("block_pos",pos)
    var mi := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = Vector3.ONE * 0.98
    mi.mesh = mesh
    mi.material_override = mats[typ]
    body.add_child(mi)
    var cs := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3.ONE
    cs.shape = shape
    body.add_child(cs)
    add_child(body)
    blocks[pos] = body
    return true

func _remove(pos: Vector3i) -> void:
    if pos.y <= -2:
        _say("Yang paling bawah jangan dibongkar 😄")
        return
    if blocks.has(pos):
        blocks[pos].queue_free()
        blocks.erase(pos)
        _say("Blok dibongkar ✨")

func _player() -> void:
    player = CharacterBody3D.new()
    player.position = Vector3(0,2.2,5)
    add_child(player)
    var cs := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.35
    cap.height = 1.75
    cs.shape = cap
    cs.position.y = 0.88
    player.add_child(cs)
    head = Node3D.new()
    head.position.y = 1.55
    player.add_child(head)
    cam = Camera3D.new()
    cam.current = true
    cam.fov = 72
    head.add_child(cam)

func _ui() -> void:
    var ui := CanvasLayer.new(); add_child(ui)
    mission = Label.new()
    mission.position = Vector2(24,20); mission.size = Vector2(580,56)
    mission.add_theme_font_size_override("font_size",24); ui.add_child(mission)
    _update_mission()

    var look := Control.new()
    look.set_script(load("res://scripts/look_area.gd"))
    look.position = Vector2(520,0); look.size = Vector2(760,720)
    look.look_delta.connect(_look); ui.add_child(look)

    var cross := Label.new()
    cross.text = "+"; cross.position = Vector2(620,320); cross.size = Vector2(40,40)
    cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    cross.add_theme_font_size_override("font_size",34); cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
    ui.add_child(cross)

    var joy := Control.new()
    joy.set_script(load("res://scripts/virtual_joystick.gd"))
    joy.position = Vector2(28,465); joy.size = Vector2(220,220)
    joy.changed.connect(func(v): move_touch = v); ui.add_child(joy)

    var jump := _button("LOMPAT",Vector2(1030,520),Vector2(190,70)); jump.pressed.connect(_jump); ui.add_child(jump)
    var brk := _button("HANCURKAN",Vector2(815,605),Vector2(195,70)); brk.pressed.connect(_break); ui.add_child(brk)
    var put := _button("PASANG",Vector2(1030,605),Vector2(190,70)); put.pressed.connect(_place); ui.add_child(put)

    var hot := HBoxContainer.new(); hot.position = Vector2(330,625); hot.size = Vector2(450,60); hot.alignment = BoxContainer.ALIGNMENT_CENTER; ui.add_child(hot)
    for i in range(BLOCKS.size()):
        var b := Button.new(); b.text = str(i+1); b.custom_minimum_size = Vector2(48,48)
        b.pressed.connect(_select.bind(i)); hot.add_child(b)
    chosen = Label.new(); chosen.position = Vector2(390,580); chosen.size = Vector2(340,34); chosen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; chosen.add_theme_font_size_override("font_size",20); ui.add_child(chosen); _select(0)

    toast = Label.new(); toast.position = Vector2(390,110); toast.size = Vector2(500,50); toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; toast.add_theme_font_size_override("font_size",22); toast.visible = false; ui.add_child(toast)

func _button(txt:String,pos:Vector2,sz:Vector2) -> Button:
    var b := Button.new(); b.text = txt; b.position = pos; b.size = sz; b.add_theme_font_size_override("font_size",20); return b

func _physics_process(delta: float) -> void:
    var keys := Vector2.ZERO
    if Input.is_key_pressed(KEY_A): keys.x -= 1
    if Input.is_key_pressed(KEY_D): keys.x += 1
    if Input.is_key_pressed(KEY_W): keys.y -= 1
    if Input.is_key_pressed(KEY_S): keys.y += 1
    if keys.length() > 1: keys = keys.normalized()
    var inp := move_touch if move_touch.length() > 0.05 else keys
    var f := -player.global_transform.basis.z; f.y = 0; f = f.normalized()
    var r := player.global_transform.basis.x; r.y = 0; r = r.normalized()
    var d := r * inp.x + f * -inp.y
    if d.length() > 1: d = d.normalized()
    player.velocity.x = d.x * SPEED; player.velocity.z = d.z * SPEED
    if not player.is_on_floor(): player.velocity.y -= 16.0 * delta
    player.move_and_slide()
    if toast_left > 0:
        toast_left -= delta
        if toast_left <= 0: toast.visible = false

func _look(d: Vector2) -> void:
    yaw -= d.x * SENS; pitch = clamp(pitch - d.y * SENS,-1.25,1.1)
    player.rotation.y = yaw; head.rotation.x = pitch

func _jump() -> void:
    if player.is_on_floor(): player.velocity.y = JUMP

func _ray() -> Dictionary:
    var q := PhysicsRayQueryParameters3D.create(cam.global_position,cam.global_position + -cam.global_transform.basis.z * REACH)
    q.exclude = [player.get_rid()]
    return get_world_3d().direct_space_state.intersect_ray(q)

func _break() -> void:
    var h := _ray()
    if h.is_empty(): _say("Dekati blok dulu"); return
    var c = h.collider
    if c != null and c.has_meta("block_pos"): _remove(c.get_meta("block_pos"))

func _place() -> void:
    var h := _ray()
    if h.is_empty(): _say("Arahkan + ke blok"); return
    var c = h.collider
    if c == null or not c.has_meta("block_pos"): return
    var n: Vector3 = h.normal
    var p: Vector3i = c.get_meta("block_pos") + Vector3i(roundi(n.x),roundi(n.y),roundi(n.z))
    var pc := Vector3i(roundi(player.position.x),floori(player.position.y),roundi(player.position.z))
    if p.x == pc.x and p.z == pc.z and p.y in [pc.y,pc.y+1]: _say("Jangan pasang di badan 😄"); return
    if _add(p,selected):
        placed += 1; _update_mission(); _say("MISI SELESAI! ⭐" if placed == 10 else "+1 blok")

func _select(i:int) -> void:
    selected = clampi(i,0,BLOCKS.size()-1)
    if chosen: chosen.text = "Blok: " + BLOCKS[selected].name

func _update_mission() -> void:
    if mission: mission.text = "⭐ MISI: Pasang 10 blok • %d/10" % placed if placed < 10 else "⭐ MISI SELESAI! Bebas membangun 😄"

func _say(t:String) -> void:
    if toast: toast.text = t; toast.visible = true; toast_left = 1.7
