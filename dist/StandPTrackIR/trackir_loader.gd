extends Node
## Standard Procedures TrackIR mod.
## Loads the sptrackir GDExtension from outside the PCK, then applies the head pose
## to the local player's camera just before each frame is drawn. The game's own
## camera node is never modified, so aim, networking and game logic are unaffected.

const RECENTER_KEY := KEY_F12
const TOGGLE_KEY := KEY_F11

## Cosmetic only: patch the head rotation in the *outgoing* body-pose packet so that
## other players (who do not need this mod) see your head follow TrackIR. Your own
## aim, camera and physics are untouched. Set to false to send vanilla data only.
const NETWORK_HEAD := true
const NETWORK_HEAD_MAX_DEG := 75.0     # max extra head turn shown to others
const SKELETON_SCRIPT := "res://human/skeleton_manager.gd"
const SKELETON_EXT_SRC := """extends "res://human/skeleton_manager.gd"

var _sptir: Node   # set by the TrackIR loader right after the script swap

func vector3_to_float(vectors: PackedVector3Array) -> PackedFloat32Array:
	var v := vectors
	if v.size() == 6 and _sptir != null:
		v = _sptir.patch_head_vectors(human, v)
	return super(v)
"""

var tir: RefCounted
var enabled := true
var _cam: Camera3D                 # camera currently carrying our offset
var _player_cache := {}            # camera instance id -> owning Player node (or null)
var _last_skip := ""
var _last_state := ""
var _recenter_down := false
var _toggle_down := false
var net_off := Basis.IDENTITY          # current TrackIR offset (camera frame)
var net_frame := Basis.IDENTITY        # camera basis the offset is applied in (before offset)
var net_human: Node = null             # Human the offset currently applies to
var _net_ext: GDScript
var _net_log_t := 0.0

func _ready() -> void:
	var dir := OS.get_executable_path().get_base_dir().path_join("StandPTrackIR")
	var status := GDExtensionManager.load_extension(dir.path_join("sptrackir.gdextension"))
	if not ClassDB.class_exists("SPTrackIR"):
		push_error("[SPTrackIR] extension failed to load (status %s)" % status)
		return
	tir = ClassDB.instantiate("SPTrackIR")
	var hwnd := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)
	if not tir.start(hwnd, dir.path_join("SPTrackIR.ini")):
		push_error("[SPTrackIR] start failed: " + tir.get_last_error())
		tir = null
		return
	print("[SPTrackIR] started (F12 recenter, F11 toggle)")
	RenderingServer.frame_pre_draw.connect(_apply_offset)
	if NETWORK_HEAD:
		_setup_network_head()

func _exit_tree() -> void:
	_restore()
	if tir:
		tir.stop()

func _process(_delta: float) -> void:
	if tir == null:
		return
	var r := Input.is_key_pressed(RECENTER_KEY)
	if r and not _recenter_down and DisplayServer.window_is_focused():
		tir.recenter()
		print("[SPTrackIR] recenter")
	_recenter_down = r
	var t := Input.is_key_pressed(TOGGLE_KEY)
	if t and not _toggle_down and DisplayServer.window_is_focused():
		enabled = not enabled
		print("[SPTrackIR] enabled=", enabled)
	_toggle_down = t

func _setup_network_head() -> void:
	_net_ext = GDScript.new()
	_net_ext.source_code = SKELETON_EXT_SRC
	var err := _net_ext.reload()
	if err != OK:
		push_error("[SPTrackIR] network head extension failed to compile (%s)" % err)
		_net_ext = null
		return
	get_tree().node_added.connect(_on_node_added)
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		_on_node_added(n)
		stack.append_array(n.get_children())
	print("[SPTrackIR] network head hook installed")

func _on_node_added(node: Node) -> void:
	var s = node.get_script()
	if s != null and s != _net_ext and s.resource_path == SKELETON_SCRIPT:
		node.set_script(_net_ext)
		node.set("_sptir", self)
		print("[SPTrackIR] swapped skeleton_manager on ", node.get_path())

## Called from the skeleton_manager extension with the 6 torso vectors
## (hips pos, hips/tummy/midsection/shoulders/head global euler). Returns them with
## the head rotation turned by the same world rotation as the TrackIR camera offset
## (camera * offset * camera^-1).
func patch_head_vectors(human: Node, v: PackedVector3Array) -> PackedVector3Array:
	if human != net_human or not is_instance_valid(human):
		return v
	# Use the real camera frame, not the eyespoint: the eyespoint faces +Z, which would
	# flip pitch and roll.
	var e := net_frame
	var h := Basis.from_euler(v[5])
	var hn: Basis = (e * net_off * e.inverse()) * h
	var q := Quaternion((h.inverse() * hn).orthonormalized())
	var ang := rad_to_deg(q.get_angle())
	var lim := NETWORK_HEAD_MAX_DEG
	if ang > lim:
		q = Quaternion.IDENTITY.slerp(q, lim / ang)
	v[5] = (h * Basis(q)).get_euler()
	if Time.get_ticks_msec() - int(_net_log_t) > 3000:
		_net_log_t = float(Time.get_ticks_msec())
		print("[SPTrackIR] net head: turned %.1f deg (sent)" % minf(ang, lim))
	return v

func _find_player(cam: Camera3D) -> Node:
	var id := cam.get_instance_id()
	var cached = _player_cache.get(id)
	if cached != null and is_instance_valid(cached):
		return cached
	_player_cache.erase(id)
	# Only positive results are cached, so a camera that is checked before its
	# Player has finished _ready() is looked up again on the next frame.
	var n: Node = cam.get_parent()
	while n != null and n != get_tree().root:
		if "input_camera_rotation" in n and "camera" in n and n.get("camera") == cam:
			_player_cache[id] = n
			return n
		n = n.get_parent()
	return null

## Returns "" when tracking should be applied, otherwise the reason it is skipped.
func _skip_reason(player: Node) -> String:
	var avatar = player.get("avatar")
	if avatar == null or not is_instance_valid(avatar):
		return "no avatar"
	# Admin free-fly camera (Cinecam avatar).
	var scr: Script = avatar.get_script()
	if ("possessing_human" in avatar and "path_speed" in avatar) or (scr != null and scr.get_global_name() == &"Cinecam"):
		return "cinecam"
	# Allow-list: only a living Human body gets head tracking. Spectators and dead
	# players are given a LevelCamera / security-camera avatar, which has no
	# "alive"/"max_freelook_degrees", so everything that is not a Human is skipped.
	if not ("alive" in avatar and "max_freelook_degrees" in avatar):
		return "not a human (spectator / level camera)"
	# Spectating another player's body: the avatar belongs to someone else.
	if "player" in avatar and avatar.get("player") != player:
		return "spectating"
	# Dead: our own human is no longer alive.
	if not avatar.get("alive"):
		return "dead"
	return ""

func _restore() -> void:
	if is_instance_valid(_cam):
		RenderingServer.camera_set_transform(_cam.get_camera_rid(), _cam.get_camera_transform())
	_cam = null

func _apply_offset() -> void:
	var cam := get_viewport().get_camera_3d()
	var player: Node = null
	if cam != null and enabled and DisplayServer.window_is_focused():
		player = _find_player(cam)
	var skip := "" if player != null else "not player camera"
	if player != null:
		skip = _skip_reason(player)
	if skip != _last_skip:
		_last_skip = skip
		if skip != "" and skip != "not player camera":
			print("[SPTrackIR] tracking off: ", skip)
	if skip != "":
		net_human = null
		_restore()
		return
	if cam != _cam:
		_restore()
		print("[SPTrackIR] applying to player camera ", cam.get_path())
	var s: Dictionary = tir.get_snapshot()
	var state: String = s.get("state", "")
	if state != _last_state:
		_last_state = state
		print("[SPTrackIR] state=", state)
	var base := cam.get_camera_transform()
	if state != "Tracking" and state != "Stale":
		net_human = null
		_cam = cam
		RenderingServer.camera_set_transform(cam.get_camera_rid(), base)
		return
	# TrackIR: +yaw left, +pitch down, +roll left; +x left, +y up, +z back.
	# Godot:   +Y rotation turns left, +X rotation pitches up, +Z rotation rolls left.
	var yaw := deg_to_rad(s["yaw"])
	var pitch := -deg_to_rad(s["pitch"])
	var roll := deg_to_rad(s["roll"])
	var off := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
	# Rotation only: positional (lean) tracking is intentionally not supported (PvP).
	net_off = off
	net_frame = base.basis.orthonormalized()
	net_human = player.get("avatar")
	var xf := Transform3D(base.basis * off, base.origin)
	_cam = cam
	RenderingServer.camera_set_transform(cam.get_camera_rid(), xf)
