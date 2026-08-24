extends Node3D

const VERSION := "0.2.0"
const SAVE_PATH := "user://world.json"
const CHUNK_SIZE := 12
const LOAD_RADIUS := 2
const KEEP_RADIUS := 3
const MIN_TERRAIN_Y := -3
const MAX_BUILD_Y := 24
const SPEED := 5.0
const JUMP := 6.0
const REACH := 6.0
const LOOK_SENSITIVITY := 0.0032
const FALL_LIMIT := -12.0
const AUTO_SAVE_SECONDS := 30.0
const EMPTY_CELL := -1

const BLOCKS := [
    {"name":"Rumput", "color":Color("#6FAE63")},
    {"name":"Tanah", "color":Color("#936B4D")},
    {"name":"Batu", "color":Color("#8D949A")},
    {"name":"Kayu", "color":Color("#B7834E")},
    {"name":"Daun", "color":Color("#53975C")},
    {"name":"Kaca", "color":Color("#9BC9D4")},
    {"name":"Lampu", "color":Color("#F2CD6B")}
]

const MISSIONS := [
    {"title":"Jelajahi 3 area", "stat":"explored", "target":3},
    {"title":"Pasang 5 blok", "stat":"placed", "target":5},
    {"title":"Bongkar 3 blok", "stat":"broken", "target":3},
    {"title":"Pasang 2 lampu", "stat":"lights", "target":2}
]

var library := MeshLibrary.new()
var grid: GridMap
var player: CharacterBody3D
var head: Node3D
var camera: Camera3D
var noise := FastNoiseLite.new()
var world_seed := 0
var loaded_chunks := {}
var chunk_cells := {}
var overrides := {}
var visited_chunks := {}
var selected := 0
var move_touch := Vector2.ZERO
var yaw := 0.0
var pitch := -0.18
var stats := {"placed":0, "broken":0, "lights":0, "explored":0}
var mission_index := 0
var game_active := false
var paused := false
var save_elapsed := 0.0
var toast_left := 0.0
var last_player_chunk := Vector2i(999999, 999999)
var loaded_position_data = null

var hud: Control
var main_menu: Control
var pause_menu: Control
var continue_button: Button
var menu_status: Label
var mission_label: Label
var chosen_label: Label
var toast_label: Label


func _ready() -> void:
    _build_library()
    _build_environment()
    _build_ui()
    _show_main_menu()


func _build_library() -> void:
    for i in range(BLOCKS.size()):
        library.create_item(i)
        library.set_item_name(i, BLOCKS[i].name)
        var material := StandardMaterial3D.new()
        material.albedo_color = BLOCKS[i].color
        material.roughness = 0.92
        if i == 5:
            material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
            material.albedo_color.a = 0.62
        if i == 6:
            material.emission_enabled = true
            material.emission = BLOCKS[i].color
            material.emission_energy_multiplier = 1.15
        var mesh := BoxMesh.new()
        mesh.size = Vector3.ONE * 0.98
        mesh.material = material
        library.set_item_mesh(i, mesh)
        var shape := BoxShape3D.new()
        shape.size = Vector3.ONE
        library.set_item_shapes(i, [shape, Transform3D.IDENTITY])


func _build_environment() -> void:
    var world_environment := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_COLOR
    environment.background_color = Color("#83BCD9")
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color("#DCEAF1")
    environment.ambient_light_energy = 0.75
    world_environment.environment = environment
    add_child(world_environment)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-52, -28, 0)
    sun.light_energy = 1.0
    sun.shadow_enabled = true
    add_child(sun)


func _build_ui() -> void:
    var canvas := CanvasLayer.new()
    add_child(canvas)
    hud = Control.new()
    hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    canvas.add_child(hud)

    var calm_panel := ColorRect.new()
    calm_panel.color = Color(0.04, 0.08, 0.11, 0.66)
    calm_panel.position = Vector2(18, 16)
    calm_panel.size = Vector2(620, 62)
    calm_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud.add_child(calm_panel)
    mission_label = Label.new()
    mission_label.position = Vector2(32, 24)
    mission_label.size = Vector2(590, 45)
    mission_label.add_theme_font_size_override("font_size", 22)
    mission_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud.add_child(mission_label)

    var skip := _button("LEWATI", Vector2(650, 20), Vector2(120, 54))
    skip.pressed.connect(_skip_mission)
    hud.add_child(skip)
    var pause_button := _button("☰", Vector2(1190, 18), Vector2(70, 60))
    pause_button.pressed.connect(_open_pause)
    hud.add_child(pause_button)

    var look := Control.new()
    look.set_script(load("res://scripts/look_area.gd"))
    look.position = Vector2(500, 90)
    look.size = Vector2(780, 430)
    look.look_delta.connect(_look)
    hud.add_child(look)

    var cross := Label.new()
    cross.text = "+"
    cross.position = Vector2(620, 320)
    cross.size = Vector2(40, 40)
    cross.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    cross.add_theme_font_size_override("font_size", 34)
    cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud.add_child(cross)

    var joystick := Control.new()
    joystick.set_script(load("res://scripts/virtual_joystick.gd"))
    joystick.position = Vector2(24, 474)
    joystick.size = Vector2(210, 210)
    joystick.changed.connect(func(value): move_touch = value)
    hud.add_child(joystick)

    var jump := _button("LOMPAT", Vector2(1040, 510), Vector2(200, 72))
    jump.pressed.connect(_jump)
    hud.add_child(jump)
    var break_button := _button("BONGKAR", Vector2(820, 600), Vector2(200, 72))
    break_button.pressed.connect(_break_block)
    hud.add_child(break_button)
    var place_button := _button("PASANG", Vector2(1040, 600), Vector2(200, 72))
    place_button.pressed.connect(_place_block)
    hud.add_child(place_button)

    var hotbar := HBoxContainer.new()
    hotbar.position = Vector2(310, 620)
    hotbar.size = Vector2(470, 58)
    hotbar.alignment = BoxContainer.ALIGNMENT_CENTER
    hud.add_child(hotbar)
    for i in range(BLOCKS.size()):
        var block_button := Button.new()
        block_button.text = str(i + 1)
        block_button.tooltip_text = BLOCKS[i].name
        block_button.custom_minimum_size = Vector2(54, 54)
        block_button.pressed.connect(_select_block.bind(i))
        hotbar.add_child(block_button)
    chosen_label = Label.new()
    chosen_label.position = Vector2(350, 580)
    chosen_label.size = Vector2(380, 34)
    chosen_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    chosen_label.add_theme_font_size_override("font_size", 20)
    hud.add_child(chosen_label)

    toast_label = Label.new()
    toast_label.position = Vector2(390, 105)
    toast_label.size = Vector2(500, 50)
    toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    toast_label.add_theme_font_size_override("font_size", 22)
    toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    toast_label.visible = false
    hud.add_child(toast_label)
    _select_block(0)

    main_menu = _full_screen_panel()
    canvas.add_child(main_menu)
    main_menu.add_child(_center_label("KOTAK DUNIA", Vector2(390, 90), Vector2(500, 80), 42))
    main_menu.add_child(_center_label("Dunia blok yang tenang • v" + VERSION, Vector2(390, 165), Vector2(500, 42), 20))
    continue_button = _button("LANJUTKAN", Vector2(465, 250), Vector2(350, 70))
    continue_button.pressed.connect(_continue_world)
    main_menu.add_child(continue_button)
    var new_button := _button("DUNIA BARU", Vector2(465, 340), Vector2(350, 70))
    new_button.pressed.connect(_new_world)
    main_menu.add_child(new_button)
    var exit_button := _button("KELUAR APLIKASI", Vector2(465, 430), Vector2(350, 70))
    exit_button.pressed.connect(get_tree().quit)
    main_menu.add_child(exit_button)
    menu_status = _center_label("Offline • tanpa iklan • tersimpan otomatis", Vector2(315, 535), Vector2(650, 42), 18)
    main_menu.add_child(menu_status)

    pause_menu = _full_screen_panel()
    canvas.add_child(pause_menu)
    pause_menu.add_child(_center_label("ISTIRAHAT DULU", Vector2(390, 85), Vector2(500, 70), 36))
    pause_menu.add_child(_center_label("Dunia berhenti saat menu ini terbuka", Vector2(340, 150), Vector2(600, 42), 19))
    var resume := _button("LANJUT MAIN", Vector2(465, 225), Vector2(350, 64))
    resume.pressed.connect(_close_pause)
    pause_menu.add_child(resume)
    var save_button := _button("SIMPAN", Vector2(465, 305), Vector2(350, 64))
    save_button.pressed.connect(_save_from_pause)
    pause_menu.add_child(save_button)
    var home_button := _button("PULANG KE TEMPAT AMAN", Vector2(465, 385), Vector2(350, 64))
    home_button.pressed.connect(_recover_from_pause)
    pause_menu.add_child(home_button)
    var menu_button := _button("SIMPAN & MENU UTAMA", Vector2(465, 465), Vector2(350, 64))
    menu_button.pressed.connect(_save_and_menu)
    pause_menu.add_child(menu_button)


func _full_screen_panel() -> ColorRect:
    var panel := ColorRect.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    panel.color = Color("#20343D")
    return panel


func _center_label(text_value: String, position_value: Vector2, size_value: Vector2, font_size: int) -> Label:
    var label := Label.new()
    label.text = text_value
    label.position = position_value
    label.size = size_value
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", font_size)
    return label


func _button(text_value: String, position_value: Vector2, size_value: Vector2) -> Button:
    var button := Button.new()
    button.text = text_value
    button.position = position_value
    button.size = size_value
    button.add_theme_font_size_override("font_size", 20)
    return button


func _new_world() -> void:
    if FileAccess.file_exists(SAVE_PATH):
        DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
    _reset_world_state()
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    world_seed = rng.randi_range(1, 2147483646)
    _start_world()


func _continue_world() -> void:
    _reset_world_state()
    if not _load_save():
        menu_status.text = "Save tidak bisa dibaca. Pilih DUNIA BARU."
        _show_main_menu()
        return
    _start_world(true)


func _reset_world_state() -> void:
    if is_instance_valid(player):
        player.queue_free()
    if is_instance_valid(grid):
        grid.queue_free()
    player = null
    grid = null
    loaded_chunks.clear()
    chunk_cells.clear()
    overrides.clear()
    visited_chunks.clear()
    stats = {"placed":0, "broken":0, "lights":0, "explored":0}
    mission_index = 0
    selected = 0
    yaw = 0.0
    pitch = -0.18
    loaded_position_data = null
    last_player_chunk = Vector2i(999999, 999999)
    save_elapsed = 0.0


func _start_world(from_save := false) -> void:
    noise.seed = world_seed
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    noise.frequency = 0.035
    grid = GridMap.new()
    grid.mesh_library = library
    grid.cell_size = Vector3.ONE
    add_child(grid)
    _create_player()
    var spawn := Vector3(0, float(_terrain_height(0, 2)) + 2.2, 2)
    if from_save and loaded_position_data != null:
        spawn = loaded_position_data
        loaded_position_data = null
    player.position = spawn
    player.rotation.y = yaw
    head.rotation.x = pitch
    _update_chunks(true)
    game_active = true
    paused = false
    main_menu.visible = false
    pause_menu.visible = false
    hud.visible = true
    _select_block(selected)
    _update_mission()
    _say("Dunia siap. Jelajahi pelan-pelan 🌿")


func _create_player() -> void:
    player = CharacterBody3D.new()
    add_child(player)
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.35
    capsule.height = 1.75
    collision.shape = capsule
    collision.position.y = 0.88
    player.add_child(collision)
    head = Node3D.new()
    head.position.y = 1.55
    player.add_child(head)
    camera = Camera3D.new()
    camera.current = true
    camera.fov = 72
    head.add_child(camera)


func _terrain_height(x: int, z: int) -> int:
    return clampi(roundi(noise.get_noise_2d(float(x), float(z)) * 2.0), -1, 2)


func _chunk_for_cell(x: int, z: int) -> Vector2i:
    return Vector2i(floori(float(x) / CHUNK_SIZE), floori(float(z) / CHUNK_SIZE))


func _chunk_key(chunk: Vector2i) -> String:
    return "%d,%d" % [chunk.x, chunk.y]


func _cell_key(cell: Vector3i) -> String:
    return "%d,%d,%d" % [cell.x, cell.y, cell.z]


func _parse_cell_key(key: String) -> Vector3i:
    var parts := key.split(",")
    return Vector3i(int(parts[0]), int(parts[1]), int(parts[2]))


func _load_chunk(chunk: Vector2i) -> void:
    var key := _chunk_key(chunk)
    if loaded_chunks.has(key):
        return
    var cells := {}
    var start_x := chunk.x * CHUNK_SIZE
    var start_z := chunk.y * CHUNK_SIZE
    for x in range(start_x, start_x + CHUNK_SIZE):
        for z in range(start_z, start_z + CHUNK_SIZE):
            var top := _terrain_height(x, z)
            for y in range(MIN_TERRAIN_Y, top + 1):
                var cell := Vector3i(x, y, z)
                var block_type := 2 if y <= top - 2 else (1 if y < top else 0)
                var override_key := _cell_key(cell)
                if overrides.has(override_key):
                    block_type = int(overrides[override_key])
                if block_type != EMPTY_CELL:
                    grid.set_cell_item(cell, block_type)
                    cells[cell] = true
    for override_key in overrides:
        var cell := _parse_cell_key(override_key)
        if _chunk_for_cell(cell.x, cell.z) == chunk and cell.y > _terrain_height(cell.x, cell.z):
            var block_type := int(overrides[override_key])
            if block_type != EMPTY_CELL:
                grid.set_cell_item(cell, block_type)
                cells[cell] = true
    chunk_cells[key] = cells
    loaded_chunks[key] = chunk


func _unload_chunk(key: String) -> void:
    if not chunk_cells.has(key):
        return
    for cell in chunk_cells[key]:
        grid.set_cell_item(cell, EMPTY_CELL)
    chunk_cells.erase(key)
    loaded_chunks.erase(key)


func _update_chunks(force := false) -> void:
    if not is_instance_valid(player):
        return
    var current := _chunk_for_cell(roundi(player.position.x), roundi(player.position.z))
    if not force and current == last_player_chunk:
        return
    last_player_chunk = current
    var visit_key := _chunk_key(current)
    if not visited_chunks.has(visit_key):
        visited_chunks[visit_key] = true
        stats.explored = visited_chunks.size()
        _check_mission()
    for cx in range(current.x - LOAD_RADIUS, current.x + LOAD_RADIUS + 1):
        for cz in range(current.y - LOAD_RADIUS, current.y + LOAD_RADIUS + 1):
            _load_chunk(Vector2i(cx, cz))
    var unload_keys: Array = []
    for key in loaded_chunks:
        var chunk: Vector2i = loaded_chunks[key]
        if abs(chunk.x - current.x) > KEEP_RADIUS or abs(chunk.y - current.y) > KEEP_RADIUS:
            unload_keys.append(key)
    for key in unload_keys:
        _unload_chunk(key)


func _physics_process(delta: float) -> void:
    if not game_active or paused or not is_instance_valid(player):
        return
    var keys := Vector2.ZERO
    if Input.is_key_pressed(KEY_A): keys.x -= 1
    if Input.is_key_pressed(KEY_D): keys.x += 1
    if Input.is_key_pressed(KEY_W): keys.y -= 1
    if Input.is_key_pressed(KEY_S): keys.y += 1
    if keys.length() > 1.0:
        keys = keys.normalized()
    var input_vector: Vector2 = move_touch if move_touch.length() > 0.05 else keys
    var forward := -player.global_transform.basis.z
    forward.y = 0
    forward = forward.normalized()
    var right := player.global_transform.basis.x
    right.y = 0
    right = right.normalized()
    var direction := right * input_vector.x + forward * -input_vector.y
    if direction.length() > 1.0:
        direction = direction.normalized()
    player.velocity.x = direction.x * SPEED
    player.velocity.z = direction.z * SPEED
    if not player.is_on_floor():
        player.velocity.y -= 16.0 * delta
    player.move_and_slide()
    if player.position.y < FALL_LIMIT:
        _recover_player("Kamu kembali ke tempat aman 👍")
    _update_chunks()
    save_elapsed += delta
    if save_elapsed >= AUTO_SAVE_SECONDS:
        _save_world(false)
    if toast_left > 0.0:
        toast_left -= delta
        if toast_left <= 0.0:
            toast_label.visible = false


func _unhandled_input(event: InputEvent) -> void:
    if event.is_action_pressed("ui_cancel") and game_active:
        if paused:
            _close_pause()
        else:
            _open_pause()


func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
        if game_active:
            _save_world(false)


func _look(delta_value: Vector2) -> void:
    if not game_active or paused:
        return
    yaw -= delta_value.x * LOOK_SENSITIVITY
    pitch = clamp(pitch - delta_value.y * LOOK_SENSITIVITY, -1.25, 1.1)
    player.rotation.y = yaw
    head.rotation.x = pitch


func _jump() -> void:
    if game_active and not paused and player.is_on_floor():
        player.velocity.y = JUMP


func _ray() -> Dictionary:
    if not is_instance_valid(camera):
        return {}
    var end := camera.global_position + -camera.global_transform.basis.z * REACH
    var query := PhysicsRayQueryParameters3D.create(camera.global_position, end)
    query.exclude = [player.get_rid()]
    return get_world_3d().direct_space_state.intersect_ray(query)


func _break_block() -> void:
    if paused:
        return
    var hit := _ray()
    if hit.is_empty():
        _say("Dekati blok dulu")
        return
    var cell := grid.local_to_map(grid.to_local(hit.position - hit.normal * 0.03))
    if cell.y <= MIN_TERRAIN_Y:
        _say("Lapisan aman tidak bisa dibongkar")
        return
    if grid.get_cell_item(cell) == EMPTY_CELL:
        return
    grid.set_cell_item(cell, EMPTY_CELL)
    overrides[_cell_key(cell)] = EMPTY_CELL
    stats.broken += 1
    _check_mission()
    _say("Blok dibongkar")


func _place_block() -> void:
    if paused:
        return
    var hit := _ray()
    if hit.is_empty():
        _say("Arahkan + ke blok")
        return
    var cell := grid.local_to_map(grid.to_local(hit.position + hit.normal * 0.03))
    if cell.y > MAX_BUILD_Y:
        _say("Sudah terlalu tinggi")
        return
    if grid.get_cell_item(cell) != EMPTY_CELL:
        return
    var player_cell := grid.local_to_map(grid.to_local(player.position))
    if cell.x == player_cell.x and cell.z == player_cell.z and cell.y in [player_cell.y, player_cell.y + 1]:
        _say("Jangan pasang di badan 😄")
        return
    grid.set_cell_item(cell, selected)
    overrides[_cell_key(cell)] = selected
    var chunk_key := _chunk_key(_chunk_for_cell(cell.x, cell.z))
    if chunk_cells.has(chunk_key):
        chunk_cells[chunk_key][cell] = true
    stats.placed += 1
    if selected == 6:
        stats.lights += 1
    _check_mission()
    _say("Blok terpasang")


func _select_block(index: int) -> void:
    selected = clampi(index, 0, BLOCKS.size() - 1)
    if chosen_label:
        chosen_label.text = "Blok: " + BLOCKS[selected].name


func _mission_value() -> int:
    if mission_index >= MISSIONS.size():
        return 0
    return int(stats[MISSIONS[mission_index].stat])


func _check_mission() -> void:
    if mission_index >= MISSIONS.size():
        _update_mission()
        return
    if _mission_value() >= int(MISSIONS[mission_index].target):
        mission_index += 1
        _say("Bagus! Misi selesai ⭐")
    _update_mission()


func _skip_mission() -> void:
    if not game_active or paused:
        return
    if mission_index < MISSIONS.size():
        mission_index += 1
        _update_mission()
        _say("Misi dilewati. Bebas pilih cara mainmu.")


func _update_mission() -> void:
    if not mission_label:
        return
    if mission_index >= MISSIONS.size():
        mission_label.text = "MODE BEBAS • Bangun apa saja yang kamu suka"
        return
    var mission = MISSIONS[mission_index]
    mission_label.text = "%s  •  %d/%d" % [mission.title, min(_mission_value(), int(mission.target)), mission.target]


func _recover_player(message: String) -> void:
    if not is_instance_valid(player):
        return
    var x := roundi(player.position.x)
    var z := roundi(player.position.z)
    player.position = Vector3(x, float(_terrain_height(x, z)) + 2.2, z)
    player.velocity = Vector3.ZERO
    _say(message)


func _open_pause() -> void:
    if not game_active:
        return
    paused = true
    move_touch = Vector2.ZERO
    pause_menu.visible = true


func _close_pause() -> void:
    pause_menu.visible = false
    paused = false


func _save_from_pause() -> void:
    _save_world(true)


func _recover_from_pause() -> void:
    _recover_player("Kembali ke tanah yang aman")
    _close_pause()


func _save_and_menu() -> void:
    _save_world(false)
    game_active = false
    paused = false
    if is_instance_valid(player):
        player.queue_free()
    if is_instance_valid(grid):
        grid.queue_free()
    player = null
    grid = null
    _show_main_menu()


func _show_main_menu() -> void:
    game_active = false
    paused = false
    hud.visible = false
    pause_menu.visible = false
    main_menu.visible = true
    continue_button.disabled = not FileAccess.file_exists(SAVE_PATH)
    if continue_button.disabled:
        menu_status.text = "Pilih DUNIA BARU untuk mulai • offline • tanpa iklan"
    else:
        menu_status.text = "Dunia tersimpan • tekan LANJUTKAN kapan saja"


func _save_world(show_message := true) -> bool:
    if not game_active or not is_instance_valid(player):
        return false
    var data := {
        "version": VERSION,
        "seed": world_seed,
        "player": [player.position.x, player.position.y, player.position.z],
        "yaw": yaw,
        "pitch": pitch,
        "selected": selected,
        "mission_index": mission_index,
        "stats": stats,
        "visited_chunks": visited_chunks.keys(),
        "overrides": overrides
    }
    var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if file == null:
        if show_message:
            _say("Belum bisa menyimpan")
        return false
    file.store_string(JSON.stringify(data))
    file.close()
    save_elapsed = 0.0
    if show_message:
        _say("Dunia sudah disimpan ✓")
    return true


func _load_save() -> bool:
    if not FileAccess.file_exists(SAVE_PATH):
        return false
    var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
    if file == null:
        return false
    var data = JSON.parse_string(file.get_as_text())
    file.close()
    if typeof(data) != TYPE_DICTIONARY or not data.has("seed"):
        return false
    world_seed = int(data.seed)
    yaw = float(data.get("yaw", 0.0))
    pitch = float(data.get("pitch", -0.18))
    selected = clampi(int(data.get("selected", 0)), 0, BLOCKS.size() - 1)
    mission_index = clampi(int(data.get("mission_index", 0)), 0, MISSIONS.size())
    var saved_stats = data.get("stats", {})
    for key in stats:
        stats[key] = int(saved_stats.get(key, 0))
    overrides = data.get("overrides", {})
    for chunk_key in data.get("visited_chunks", []):
        visited_chunks[str(chunk_key)] = true
    stats.explored = visited_chunks.size()
    var position_data = data.get("player", [])
    if position_data.size() == 3:
        loaded_position_data = Vector3(float(position_data[0]), float(position_data[1]), float(position_data[2]))
    return true


func _say(text_value: String) -> void:
    if toast_label:
        toast_label.text = text_value
        toast_label.visible = true
        toast_left = 2.0
