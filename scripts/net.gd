extends Node
## Networking: host/join over ENet, every message between players, and lag compensation.
##
## Everything runs on the fixed 60 Hz simulation tick. Incoming messages are queued and
## handled at the start of a tick, never in the middle of a frame.
##
## Who decides what:
## - The host simulates the bomber, the fighters, hits and damage, and owns the
##   crew-station table. It sends a snapshot stamped with its tick number 20 times a second.
## - Clients draw the world INTERP ticks (100 ms) behind the newest snapshot, interpolating
##   between two snapshots, so other aircraft move smoothly whatever the packet timing.
## - A client in the pilot seat predicts the bomber: it flies it locally from its own
##   inputs, and when a snapshot says which input the host has reached, it rewinds to
##   that state and replays the inputs the host hasn't seen yet.
## - Each player simulates their own walking and gun aim. Gunners send aim and trigger
##   state with the tick they were looking at; the host rewinds the fighters to that
##   tick when it checks those bullets ("favour the shooter").
## Positions go over the network as absolute coordinates (64-bit X/Z), because each
## player's floating origin shifts independently.

const PORT := 24829
const MAX_PLAYERS := 6
const TICK := 1.0 / 60.0
const SNAP_EVERY := 3      # host sends 20 snapshots a second
const SEND_EVERY := 3      # crew and aim updates, 20 a second
const INTERP := 6.0        # clients render this many ticks behind the newest snapshot
const HIST := 64           # ticks of fighter history the host keeps for rewinding
const MAX_REWIND := 40     # never rewind more than about two thirds of a second

var g   # main.gd
var tick := 0              # host: the simulation tick. Clients: their own tick count.
var lag_ms := 0.0          # test option --lag=MS: delay every incoming message
var rewind := true         # test option --norewind: turn lag compensation off

# client: snapshot interpolation
var snaps = []
var est := -1.0            # host tick of the newest snapshot, advanced each local tick
var render_tick := 0.0
var _blend := 0.0
var _was_pred := false

# client pilot: prediction
var seq := 0
var inputs = []
var corr_max := 0.0        # largest prediction correction since the last log line

# host: input from a pilot on another machine
var pilot_inputs = {}
var pilot_ack := -1
var pilot_last := Vector4.ZERO

# host: lag compensation
var hist = []
var st_lag = [0, 0, 0, 0, 0, 0, 0]
var remote_hits := 0
var remote_shots := 0

var _queue = []


func _ready() -> void:
	hist.resize(HIST)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lag="):
			lag_ms = float(a.substr(6))
		elif a == "--norewind":
			rewind = false
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(func(id): _later(func(): _on_peer_disconnected(id), true))
	multiplayer.connected_to_server.connect(func(): g.on_connected())
	multiplayer.connection_failed.connect(func(): g.on_net_lost("Could not reach the host."))
	multiplayer.server_disconnected.connect(func(): g.on_net_lost("The host left the game."))


func online() -> bool:
	return not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)


func is_host() -> bool:
	return multiplayer.is_server()


func me() -> int:
	return multiplayer.get_unique_id()


func host() -> String:
	var peer = ENetMultiplayerPeer.new()
	var err = peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		return "Could not open port %d (error %d). Is another game already hosting?" % [PORT, err]
	multiplayer.multiplayer_peer = peer
	return ""


func join(address: String) -> String:
	var peer = ENetMultiplayerPeer.new()
	var err = peer.create_client(address, PORT)
	if err != OK:
		return "Could not start connecting (error %d)." % err
	multiplayer.multiplayer_peer = peer
	return ""


func leave() -> void:
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	snaps.clear()
	inputs.clear()
	est = -1.0
	_queue.clear()


func _sender() -> int:
	var s = multiplayer.get_remote_sender_id()
	return s if s != 0 else me()


# --- message queue ---------------------------------------------------------------------

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Every incoming message goes through here, so it is handled at the start of a tick.
func _later(f: Callable, remote := false) -> void:
	_queue.append([_now() + (lag_ms / 1000.0 if remote else 0.0), f])


func _in(f: Callable) -> void:
	_later(f, _sender() != me())


func drain() -> void:
	var now = _now()
	while _queue.size() > 0 and _queue[0][0] <= now:
		_queue.pop_front()[1].call()


# --- connection events -----------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if is_host():
		_welcome.rpc_id(id, g.owners, g.dead, g.combat.kills, g.combat.bombs_left)


func _on_peer_disconnected(id: int) -> void:
	g.remove_avatar(id)
	if is_host():
		for i in g.owners.size():
			if g.owners[i] == id:
				_release(i)
		msg_all("A crewmate left")


@rpc("authority", "call_remote", "reliable")
func _welcome(owners: Array, dead: bool, kills: int, bombs: int) -> void:
	_in(func(): _on_welcome(owners, dead, kills, bombs))


func _on_welcome(owners: Array, dead: bool, kills: int, bombs: int) -> void:
	g.owners = owners
	g.combat.kills = kills
	g.combat.bombs_left = bombs
	g.join_game(dead)


# --- sending, once per tick --------------------------------------------------------------

func send() -> void:
	tick += 1
	if not online() or not g.started:
		return
	if is_host() and tick % SNAP_EVERY == 0:
		var b = g.bomber
		_snap.rpc([tick, b.pack_state(g.ox, g.oz), g.combat.pack(), pilot_ack,
			b.hp, b.eng, g.combat.kills, g.combat.bombs_left])
	if tick % SEND_EVERY == 0:
		_crew.rpc(g.pack_crew())


# --- client: snapshots and interpolation ---------------------------------------------------

@rpc("authority", "call_remote", "unreliable_ordered")
func _snap(s: Array) -> void:
	_in(func(): _on_snap(s))


func _on_snap(s: Array) -> void:
	var t: int = s[0]
	if snaps.size() > 0 and t <= snaps[snaps.size() - 1].tick:
		return
	var f = g.combat.unpack(s[2], s[1])
	snaps.append({"tick": t, "b": s[1], "f": f})
	if snaps.size() > 30:
		snaps.pop_front()
	var b = g.bomber
	b.hp = s[4]
	b.eng = s[5]
	g.combat.kills = s[6]
	g.combat.bombs_left = s[7]
	if est < 0.0:
		est = t
		b.unpack_state(s[1], g.ox, g.oz)
		b.reset_physics_interpolation()
	elif t > est:
		est = t
	elif est - t > SNAP_EVERY + 6:
		est -= 0.5   # our clock has run ahead of the host's; ease back
	if predicting():
		_reconcile(s[1], s[3])


func predicting() -> bool:
	return not is_host() and g.started and not g.dead and g.owners[0] == me()


## Client, each tick: place the bomber (unless predicting) and the fighters at render_tick.
func client_tick() -> void:
	if est < 0.0:
		return
	est += 1.0
	render_tick = est - INTERP
	var pred = predicting()
	if _was_pred != pred:
		_blend = 0.6   # switching between predicted and interpolated: glide, don't jump
		_was_pred = pred
	var a = snaps[0]
	var b = null
	for i in snaps.size():
		if snaps[i].tick <= render_tick:
			a = snaps[i]
			b = snaps[i + 1] if i + 1 < snaps.size() else null
	var k := 0.0
	var extra := 0.0
	if b != null:
		k = clampf((render_tick - a.tick) / float(b.tick - a.tick), 0.0, 1.0)
	else:
		extra = clampf(render_tick - a.tick, 0.0, 15.0)   # snapshots late: extrapolate briefly
	if not pred:
		_place_bomber(a, b, k, extra)
	g.combat.interp(a, b, k, extra, g.ox, g.oz)


func _place_bomber(a: Dictionary, b, k: float, extra: float) -> void:
	var B = g.bomber
	var sa: Array = a.b
	var ax: float = sa[0]
	var ay: float = sa[1]
	var az: float = sa[2]
	var q: Quaternion = sa[3]
	var spd: float = sa[4]
	if b != null:
		var sb: Array = b.b
		ax = lerpf(ax, sb[0], k)
		ay = lerpf(ay, sb[1], k)
		az = lerpf(az, sb[2], k)
		q = q.slerp(sb[3], k)
		spd = lerpf(spd, sb[4], k)
		B.throttle = sb[5]
	B.copy_controls(b.b if b != null else sa)
	var bs = Basis(q)
	var pos = Vector3(ax - g.ox, ay, az - g.oz) - bs.z * spd * extra * TICK
	if _blend > 0.0:
		_blend -= TICK
		B.position = B.position.lerp(pos, 0.15)
		B.basis = Basis(B.basis.get_rotation_quaternion().slerp(q, 0.15))
	else:
		B.position = pos
		B.basis = bs
	B.speed = spd
	B.vel = -bs.z * spd


# --- client pilot: prediction and reconciliation ------------------------------------------

func pilot_tick(inp: Vector4) -> void:
	seq += 1
	inputs.append([seq, inp])
	if inputs.size() > 120:
		inputs.pop_front()
	g.bomber.step(TICK, inp, true)
	# Send the last few inputs every tick, so a lost packet costs nothing.
	_pilot.rpc_id(1, inputs.slice(maxi(0, inputs.size() - 4)))


func _reconcile(state: Array, ack: int) -> void:
	if ack < 0:
		return
	while inputs.size() > 0 and inputs[0][0] <= ack:
		inputs.pop_front()
	var B = g.bomber
	var before = B.position
	B.unpack_state(state, g.ox, g.oz)
	for e in inputs:
		B.step(TICK, e[1], true, false, false)
	corr_max = maxf(corr_max, before.distance_to(B.position))


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _pilot(list: Array) -> void:
	var who = _sender()
	_in(func(): _on_pilot(who, list))


func _on_pilot(who: int, list: Array) -> void:
	if not is_host() or g.owners[0] != who:
		return
	for e in list:
		if e[0] > pilot_ack:
			pilot_inputs[e[0]] = e[1]


## Host, each tick: the remote pilot's inputs to apply, one simulation step each.
## Usually one. None arrived: repeat the last. A backlog built up: take two, to catch up
## without throwing away inputs the pilot's own prediction has already used.
func host_pilot_inputs() -> Array:
	if pilot_inputs.is_empty():
		return [pilot_last]
	var keys = pilot_inputs.keys()
	keys.sort()
	if pilot_ack < 0:
		pilot_ack = keys[0] - 1
	var out = []
	for n in (2 if keys.size() > 4 else 1):
		if keys.is_empty():
			break
		var key = keys.pop_front()   # lowest; anything missing before it was lost for good
		pilot_last = pilot_inputs[key]
		pilot_inputs.erase(key)
		pilot_ack = key
		out.append(pilot_last)
	return out


# --- host: lag compensation ---------------------------------------------------------------

## Host, each tick: remember where the bomber and every live fighter were.
func record() -> void:
	var f = {}
	for e in g.combat.fighters:
		if not e.dead:
			f[e.id] = e.node.position
	hist[tick % HIST] = {"t": tick, "b": g.bomber.position, "f": f}


## Where fighter `id` was `lag` ticks ago, relative to where the bomber is now:
## the picture a remote gunner was aiming at. Returns null if unknown.
func rewound(id: int, lag: int):
	var t = tick - lag
	var h = hist[posmod(t, HIST)]
	if h == null or h.t != t or not h.f.has(id):
		return null
	return h.f[id] + (g.bomber.position - h.b)


func shift(d: Vector3) -> void:
	for h in hist:
		if h != null:
			h.b -= d
			for id in h.f:
				h.f[id] -= d


# --- crew -----------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _crew(s: Array) -> void:
	var who = _sender()
	_in(func(): g.update_avatar(who, s))


# --- stations -------------------------------------------------------------------------------

func request_station(i: int) -> void:
	_req_station.rpc_id(1, i)


func release_station() -> void:
	_req_release.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _req_station(i: int) -> void:
	var who = _sender()
	_in(func(): _on_req_station(who, i))


func _on_req_station(who: int, i: int) -> void:
	if not is_host():
		return
	if g.owners[i] != 0 and g.owners[i] != who:
		if who == me():
			g.station_denied(i)
		else:
			_denied.rpc_id(who, i)
		return
	for k in g.owners.size():
		if g.owners[k] == who and k != i:
			_release(k)
	_set_owner(i, who)
	if who == me():
		g.enter_station(i)
	else:
		_granted.rpc_id(who, i)


@rpc("any_peer", "call_local", "reliable")
func _req_release() -> void:
	var who = _sender()
	_in(func(): _on_req_release(who))


func _on_req_release(who: int) -> void:
	if not is_host():
		return
	for k in g.owners.size():
		if g.owners[k] == who:
			_release(k)


func _release(i: int) -> void:
	if i == 0:
		g.bomber.ap_alt = g.bomber.position.y
	_set_owner(i, 0)


func _set_owner(i: int, who: int) -> void:
	g.owners[i] = who
	st_lag[i] = 0
	g.st_fire[i] = false
	if i == 0:
		pilot_inputs.clear()
		pilot_ack = -1
		pilot_last = Vector4.ZERO
	if online():
		_owners.rpc(g.owners)


@rpc("authority", "call_remote", "reliable")
func _owners(o: Array) -> void:
	_in(func(): g.owners = o)


@rpc("authority", "call_remote", "reliable")
func _granted(i: int) -> void:
	_in(func(): g.enter_station(i))


@rpc("authority", "call_remote", "reliable")
func _denied(i: int) -> void:
	_in(func(): g.station_denied(i))


## Gunner aim and trigger, with the host tick this player was looking at.
func send_aim(i: int, pitch: float, yaw: float, fire: bool) -> void:
	if online():
		_aim.rpc(i, pitch, yaw, fire, tick if is_host() else int(render_tick))


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _aim(i: int, pitch: float, yaw: float, fire: bool, view: int) -> void:
	var who = _sender()
	_in(func(): _on_aim(who, i, pitch, yaw, fire, view))


func _on_aim(who: int, i: int, pitch: float, yaw: float, fire: bool, view: int) -> void:
	if g.owners[i] != who:
		return
	g.st_aim[i] = Vector2(pitch, yaw)
	g.st_fire[i] = fire
	if is_host():
		st_lag[i] = clampi(tick - view, 0, mini(MAX_REWIND, HIST - 1)) if rewind else 0


# --- events ---------------------------------------------------------------------------------

func request_bomb() -> void:
	_req_bomb.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _req_bomb() -> void:
	var who = _sender()
	_in(func(): _on_req_bomb(who))


func _on_req_bomb(who: int) -> void:
	if is_host() and g.owners[1] == who and g.combat.can_bomb():
		g.combat.bombs_left -= 1
		_bomb.rpc(Vector3(randf_range(-0.3, 0.3), -1.75, randf_range(-5.6, -4.4)))


@rpc("authority", "call_local", "reliable")
func _bomb(local: Vector3) -> void:
	_in(func(): g.combat.spawn_bomb(local))


func msg_all(text: String) -> void:
	if online():
		_msg.rpc(text)
	else:
		g.msg(text)


@rpc("authority", "call_local", "reliable")
func _msg(text: String) -> void:
	_in(func(): g.msg(text))


func lost(text: String) -> void:
	if online():
		_lost.rpc(text, g.combat.kills)
	else:
		g.show_lost(text, g.combat.kills)


@rpc("authority", "call_local", "reliable")
func _lost(text: String, kills: int) -> void:
	_in(func(): g.show_lost(text, kills))


func restart() -> void:
	if online():
		_restart.rpc()
	else:
		g.restart()


@rpc("authority", "call_local", "reliable")
func _restart() -> void:
	_in(func(): g.restart())
