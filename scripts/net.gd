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
const PILOT_BUFFER := 3    # inputs from a new remote pilot to collect before using the first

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
var pilot_last := [Vector4.ZERO, Vector2.ZERO]   # stick and throttle, brakes

# host: lag compensation
var hist = []
var st_lag = []
var remote_hits := 0
var remote_shots := 0

var _queue = []
var _nav_seq := 0
var _nav_seen := {}
var _radio_seq := 0
var _radio_seen := {}


func _ready() -> void:
	hist.resize(HIST)
	st_lag = g._per_station(0)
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
	_nav_seen.clear()
	_radio_seen.clear()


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
		_welcome.rpc_id(id, g.owners, g.dead, g.combat.kills, g.combat.bombs_left, g.nav.pack(), g.radio.pack(), g.flying, g.dinghy.lit)


func _on_peer_disconnected(id: int) -> void:
	_nav_seen.erase(id)
	_radio_seen.erase(id)
	g.remove_avatar(id)
	if is_host():
		for i in g.owners.size():
			if g.owners[i] == id:
				_release(i)
		msg_all("A crewmate left")


@rpc("authority", "call_remote", "reliable")
func _welcome(owners: Array, dead: bool, kills: int, bombs: int, notebook: Array, watch: Array, flight: String, flare: float) -> void:
	_in(func(): _on_welcome(owners, dead, kills, bombs, notebook, watch, flight, flare))


func _on_welcome(owners: Array, dead: bool, kills: int, bombs: int, notebook: Array, watch: Array, flight: String, flare: float) -> void:
	g.flying = flight
	g.nav.unpack(notebook)
	g.radio.unpack(watch)
	g.owners = owners
	g.combat.kills = kills
	g.combat.bombs_left = bombs
	g.join_game(dead)
	g.dinghy.fire(flare)


# --- sending, once per tick --------------------------------------------------------------

func snapshot() -> Array:
	var b = g.bomber
	return [tick, b.pack_state(g.ox, g.oz), g.combat.pack(), pilot_ack,
		b.hp, b.eng, g.combat.kills, g.combat.bombs_left,
		g.norden.mark, g.norden.armed, g.norden.released, g.ammo[g.HATCH]]


func send() -> void:
	tick += 1
	if not online() or not g.started:
		return
	if is_host() and tick % SNAP_EVERY == 0:
		_snap.rpc(snapshot())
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
	g.norden.mark = s[8]
	g.norden.armed = s[9]
	g.norden.released = s[10]
	g.ammo[g.HATCH] = s[11]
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
	B.copy_controls(b.b if b != null else sa)
	var bs = Basis(q)
	B.vel = B.flight_velocity(bs, spd)
	var pos = Vector3(ax - g.ox, ay, az - g.oz) + B.vel * extra * TICK
	if _blend > 0.0:
		_blend -= TICK
		B.position = B.position.lerp(pos, 0.15)
		B.basis = Basis(B.basis.get_rotation_quaternion().slerp(q, 0.15))
	else:
		B.position = pos
		B.basis = bs
	B.speed = spd
	B.meet_air()


# --- client pilot: prediction and reconciliation ------------------------------------------

func pilot_tick(inp: Vector4, brakes: Vector2) -> void:
	seq += 1
	inputs.append([seq, inp, brakes])
	if inputs.size() > 120:
		inputs.pop_front()
	g.bomber.step(TICK, inp, true, false, true, brakes)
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
		B.step(TICK, e[1], true, false, false, e[2])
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
			pilot_inputs[e[0]] = [e[1], e[2].clamp(Vector2.ZERO, Vector2.ONE)]


## Host, each tick: the remote pilot's inputs to apply, one simulation step each.
## Usually one. None arrived: repeat the last. A backlog built up: take two, to catch up
## without throwing away inputs the pilot's own prediction has already used.
func host_pilot_inputs() -> Array:
	# A repeated input is a step the pilot never flew, and moves their view by a tick's travel.
	# Let a few collect before starting on a new pilot's, so that a late one isn't missed.
	if pilot_inputs.size() < (PILOT_BUFFER if pilot_ack < 0 else 1):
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
	if not is_host() or not g.started or g.dead or i < 0 or i >= g.owners.size():
		return
	var close = false
	if who == me():
		close = g.mode == "walk" and g.in_reach(i, g.crew.position)
	elif g.avatars.has(who):
		var a = g.avatars[who]
		# One 20 Hz crew sample plus a little jitter at walking speed.
		close = a.station < 0 and g.in_reach(i, a.tpos, 0.16)
	if g.owners[i] != 0 or g.owners.has(who) or not close:
		if who == me():
			g.station_denied(i)
		else:
			_denied.rpc_id(who, i)
		return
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
		g.bomber.autopilot = false   # empty-seat hold is independent of the pilot's switch
		if g.bomber.down:
			g.bomber.throttle = 0.0
	elif i == 1:
		g.norden.clear()
	elif i == g.RADIO:
		publish_radio(g.radio.edit("key", 0))
		# The set stays tuned and the log stays aboard. Loose copy does not.
		publish_radio([g.radio.revision + 1, "clear", 0])
	_set_owner(i, 0)


func _set_owner(i: int, who: int) -> void:
	g.owners[i] = who
	st_lag[i] = 0
	g.st_fire[i] = false
	if i == g.HATCH:
		g.st_aim[i] = Vector2(g.Model.HATCH_REST, PI)
	if i == 0:
		pilot_inputs.clear()
		pilot_ack = -1
		pilot_last = [Vector4.ZERO, Vector2.ZERO]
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
	if i < 0 or i >= g.STATIONS.size() or not g.STATIONS[i].has("yaw") or g.owners[i] != who:
		return
	if i == g.HATCH:
		var st: Dictionary = g.STATIONS[i]
		if not is_finite(pitch) or not is_finite(yaw) or pitch < st.pmin - 0.00001 or pitch > st.pmax + 0.00001 or absf(yaw - st.yaw) > st.yaw_r + 0.00001:
			g.st_fire[i] = false
			return
	g.st_aim[i] = Vector2(pitch, yaw)
	g.st_fire[i] = fire
	if is_host():
		st_lag[i] = clampi(tick - view, 0, mini(MAX_REWIND, HIST - 1)) if rewind else 0


# --- events ---------------------------------------------------------------------------------

## Chart edits and interphone traffic are ordered with the seat grants/releases.
func request_nav(op: String, a := Vector2.ZERO, b := Vector2.ZERO, value := 0, base := 0) -> void:
	_nav_seq += 1
	_req_nav.rpc_id(1, g.nav.epoch, _nav_seq, op, a, b, value, base)


@rpc("any_peer", "call_local", "reliable")
func _req_nav(epoch: int, serial: int, op: String, a: Vector2, b: Vector2, value: int, base: int) -> void:
	var who = _sender()
	_in(func(): _on_nav(who, epoch, serial, op, a, b, value, base))


func _on_nav(who: int, epoch: int, serial: int, op: String, a: Vector2, b: Vector2, value: int, base: int) -> void:
	if not is_host() or not g.started or g.dead or who == 0 or epoch != g.nav.epoch:
		return
	if who != g.owners[0 if op == "ack" else g.NAV] or serial <= _nav_seen.get(who, 0):
		return
	_nav_seen[who] = serial
	var e: Array = g.nav.edit(op, a, b, value, base, g.nav_time(), g.compass(), roundi(g.bomber.speed / 0.44704))
	if not e.is_empty():
		g.nav.apply(e)
		if online():
			_ink.rpc(epoch, e)


@rpc("authority", "call_remote", "reliable")
func _ink(epoch: int, e: Array) -> void:
	_in(func():
		if g.nav.epoch == epoch:
			g.nav.apply(e))


## Only the operator may work the set. The other two positions can confirm
## hearing the current interphone call, independently of the navigator's K.
func request_radio(op: String, value := 0) -> void:
	_radio_seq += 1
	_req_radio.rpc_id(1, g.nav.epoch, _radio_seq, op, value)


@rpc("any_peer", "call_local", "reliable")
func _req_radio(epoch: int, serial: int, op: String, value: int) -> void:
	var who = _sender()
	_in(func(): _on_radio(who, epoch, serial, op, value))


func _on_radio(who: int, epoch: int, serial: int, op: String, value: int) -> void:
	if not is_host() or not g.started or g.dead or who == 0 or epoch != g.nav.epoch:
		return
	var seat: int = 0 if op == "pilot" else g.NAV if op == "navigator" else g.RADIO
	if who != g.owners[seat] or serial <= _radio_seen.get(who, 0):
		return
	_radio_seen[who] = serial
	var kc: int = g.radio.kc
	publish_radio(g.radio.edit(op, value, g.air_tick()))
	if g.radio.kc != kc and g.radio.key_at >= 0:   # whoever was listening has lost it, so the dash begins again
		publish_radio([g.radio.revision + 1, "key", g.air_tick()])


func publish_radio(e: Array) -> void:
	if e.is_empty():
		return
	g.radio.apply(e)
	if online():
		_watch.rpc(g.nav.epoch, e)


@rpc("authority", "call_remote", "reliable")
func _watch(epoch: int, e: Array) -> void:
	_in(func():
		if epoch == g.nav.epoch:
			g.radio.apply(e))


func request_control(action: String) -> void:
	_control.rpc_id(1, action)


@rpc("any_peer", "call_local", "reliable")
func _control(action: String) -> void:
	var who = _sender()
	_in(func(): _on_control(who, action))


func _on_control(who: int, action: String) -> void:
	if is_host() and g.started and not g.dead and g.owners[0] == who:
		g.bomber.operate(action)


## The pilot calls Sable tower on the command set. The whole crew hears the answer.
func request_tower() -> void:
	_tower.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _tower() -> void:
	var who = _sender()
	_in(func():
		if is_host() and g.started and not g.dead and g.owners[0] == who:
			msg_all(g.landing.tower()))


## The men in the dinghy have fired one of their flares.
func flare() -> void:
	if online():
		_flare.rpc()
	else:
		g.dinghy.fire()


@rpc("authority", "call_local", "reliable")
func _flare() -> void:
	_in(func(): g.dinghy.fire())


func report(lines: PackedStringArray) -> void:
	if online():
		_report.rpc(lines)
	else:
		_on_report(lines)


@rpc("authority", "call_local", "reliable")
func _report(lines: PackedStringArray) -> void:
	_in(func(): _on_report(lines))


func _on_report(lines: PackedStringArray) -> void:
	g.report = lines
	g.report_t = 30.0


func _bombardier(who: int) -> bool:
	return is_host() and g.started and not g.dead and who != 0 and g.owners[1] == who


func request_mark(mark: PackedFloat64Array) -> void:
	_mark.rpc_id(1, mark)


@rpc("any_peer", "call_local", "reliable")
func _mark(mark: PackedFloat64Array) -> void:
	var who = _sender()
	_in(func(): _on_mark(who, mark))


func _on_mark(who: int, mark: PackedFloat64Array) -> void:
	if not _bombardier(who):
		return
	var sight = g.norden
	sight.clear()
	if mark.size() != 2 or not is_finite(mark[0]) or not is_finite(mark[1]):
		return
	var b = g.bomber
	var delta = Vector3(mark[0] - g.ox, 0, mark[1] - g.oz) - b.position
	if delta.length() <= b.position.y * 3.0 + 100 and delta.dot(b.vel.slide(Vector3.UP)) > 0:
		sight.mark = mark
		sight.tick(g)


func request_arm() -> void:
	_arm.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _arm() -> void:
	var who = _sender()
	_in(func(): _on_arm(who))


func _on_arm(who: int) -> void:
	var sight = g.norden
	if _bombardier(who) and sight.tracking() and not sight.released:
		sight.armed = not sight.armed and sight.seconds > 0 and g.combat.can_bomb()


func request_bomb() -> void:
	_req_bomb.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _req_bomb() -> void:
	var who = _sender()
	_in(func(): _on_req_bomb(who))


func _on_req_bomb(who: int) -> void:
	if _bombardier(who) and g.combat.can_bomb():
		release_bomb()


## Called during the host tick. Reserve the rack immediately, even if two requests
## landed in the same queue. All peers see the host's release point and velocity.
func release_bomb() -> void:
	if not _bombardier(g.owners[1]) or not g.combat.can_bomb():
		return
	g.norden.armed = false
	g.norden.released = g.norden.tracking()
	g.combat.bombs_left -= 1
	var p: Vector3 = g.bomber.to_global(g.combat.RACK + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.6, 0.6)))
	g.combat.spawn_bomb(p, g.bomber.vel)
	if online():
		_bomb.rpc(PackedFloat64Array([g.ox + p.x, p.y, g.oz + p.z]), g.bomber.vel)


@rpc("authority", "call_remote", "reliable")
func _bomb(p: PackedFloat64Array, velocity: Vector3) -> void:
	_in(func(): g.combat.spawn_bomb(Vector3(p[0] - g.ox, p[1], p[2] - g.oz), velocity))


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
		_restart.rpc(tick)
	else:
		g.restart()


@rpc("authority", "call_local", "reliable")
func _restart(epoch: int) -> void:
	_in(func(): g.restart(epoch))
