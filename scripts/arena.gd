class_name Arena
extends Node
## Everyone else on the pond (see CLAUDE.md, "Decision: the online arena").
##
## Online, this game joins the shared room on the site's server (ArenaNet): other players'
## penguins, and the CPU penguins another game runs, are puppets moved by the states that come in
## (Skater.puppet_step); when the server names this game the room's host, it runs the CPU penguins
## itself (SkaterBot heads on ordinary Skaters) and sends their states with its own. Offline (no
## server, or it drops), it runs its own CPU penguins. No goal and no score: free skating together.

const SERVER := "https://scareathon-v3-production.up.railway.app"
## States sent a second.
const SEND_RATE := 15.0

var world: Node3D
var player: Skater
var trails: IceTrails
var obstacles: Array = []
## How many CPU penguins to run when offline.
var offline_count := 6

var net: ArenaNet
var me := 0                        # this game's penguin's id in the room (0: offline)
var bots: Array[SkaterBot] = []    # heads of the CPU penguins this game runs
var puppets := {}                  # id -> Skater
var skaters: Array = []            # every penguin here: the player, this game's bots, the puppets
var _bot_ids := {}                 # SkaterBot -> its id in the room (0 offline)
var _clock := 0.0
var _send := 0.0
var _scratch_next := 1
var _seed := 100


## Starts with this game's own CPU penguins, and joins the room unless told not to.
func start(server: String) -> void:
	skaters.append(player)
	_offline_bots()
	if server == "":
		return
	net = ArenaNet.new()
	add_child(net)
	net.message.connect(_on_message)
	net.states.connect(_on_states)
	net.failed.connect(_on_failed)
	net.open(server, {"t": "join", "name": "PENGUIN", "look": Skater.look_to_net(player.look)})


## One physics step, after the player's: the CPU penguins, the puppets, nobody overlapping, and
## this game's states out to the room.
func step(delta: float) -> void:
	_clock += delta
	for bot in bots:
		var plan: Array = bot.think(delta)
		bot.skater.drive(delta, plan[0], plan[1], plan[2])
	for p in puppets.values():
		(p as Skater).puppet_step(delta, _clock)
	_separate()
	_send -= delta
	if net and net.is_in() and _send <= 0.0:
		_send = 1.0 / SEND_RATE
		var data := PackedByteArray([ArenaNet.K_STATE])
		data.append_array(player.net_state(me))
		for bot in bots:
			var id: int = _bot_ids.get(bot, 0)
			if id > 0:
				data.append_array(bot.skater.net_state(id))
		net.send_states(data)


func _new_skater(look: Dictionary, is_puppet: bool) -> Skater:
	var s := Skater.new()
	s.look = look
	s.puppet = is_puppet
	s.obstacles = obstacles
	s.scratch = trails.mark
	s.scratch_id = 3 * _scratch_next      # two feet and the belly
	s.cloth_number = _scratch_next + 1
	_scratch_next += 1
	world.add_child(s)
	if is_puppet:
		s.visible = false
	skaters.append(s)
	return s


## A spot on the open ice round the start (3-12 m out) for a CPU penguin to begin from.
func _spot(i: int, count: int) -> Array:
	var start := Vector3(0.1, 1.0, 0.25).normalized()
	var east := Vector3.UP.cross(start).normalized()
	var north := start.cross(east)
	var at := start * Planet.R_ICE
	var phi := 0.0
	for _try in 40:
		phi = TAU * (i + 0.5) / maxi(count, 1) + randf_range(-0.3, 0.3)
		var arc := randf_range(3.0, 12.0) / Planet.R_ICE
		var d := (start * cos(arc) + (east * cos(phi) + north * sin(phi)) * sin(arc)).normalized()
		at = d * Planet.R_ICE
		if Planet.inside_pond(at) > 1.5:
			break
	return [at, -east * sin(phi) + north * cos(phi)]


func _add_bot(id: int, look: Dictionary, at: Vector3, facing: Vector3) -> void:
	var s := _new_skater(look, false)
	s.place(at, facing)
	var bot := SkaterBot.new(s, 7 + _seed * 13)
	_seed += 1
	bot.others = skaters
	bots.append(bot)
	_bot_ids[bot] = id


func _drop(s: Skater) -> void:
	skaters.erase(s)
	s.queue_free()


func _clear_bots() -> void:
	for bot in bots:
		_drop(bot.skater)
	bots.clear()
	_bot_ids.clear()


func _offline_bots() -> void:
	_clear_bots()
	for i in offline_count:
		var spot := _spot(i, offline_count)
		_add_bot(0, Skater.random_look(_seed), spot[0], spot[1])


func _add_puppet(e: Dictionary) -> void:
	var id := int(e.get("id", 0))
	if id == 0 or id == me or puppets.has(id) or _owns(id):
		return
	# a CPU penguin's look (species, clothes or none) comes from its id and name, the same in every
	# game in the room, so the game's own rules apply without the server knowing them
	var look := Skater.random_look(hash(str(e.get("name", "")) + str(id))) if e.get("bot", false) \
			else Skater.look_from_net(e.get("look"))
	puppets[id] = _new_skater(look, true)


func _owns(id: int) -> bool:
	return _bot_ids.values().has(id)


func _on_message(m: Dictionary) -> void:
	match m.get("t"):
		"welcome":
			me = int(m.get("you", 0))
			_clear_bots()                  # the room's CPU penguins take over from ours
			for e in m.get("ents", []):
				_add_puppet(e)
		"ent":
			_add_puppet(m)
		"gone":
			var id := int(m.get("id", 0))
			if puppets.has(id):
				_drop(puppets[id])
				puppets.erase(id)
			for bot in bots.duplicate():
				if _bot_ids.get(bot, 0) == id:
					_drop(bot.skater)
					bots.erase(bot)
					_bot_ids.erase(bot)
		"bots":
			# this game runs these now: any we had as puppets carry on from where they are
			var ids: Array = m.get("ids", [])
			var i := 0
			for raw in ids:
				var id := int(raw)
				i += 1
				if _owns(id):
					continue
				var look := Skater.random_look(_seed)
				var spot := _spot(i, ids.size())
				if puppets.has(id):
					var p: Skater = puppets[id]
					look = p.look
					if p.visible:
						spot = [p.position, p.fwd]
					_drop(p)
					puppets.erase(id)
				_add_bot(id, look, spot[0], spot[1])


func _on_states(data: PackedByteArray) -> void:
	var at := 1
	while at + Skater.NET_BYTES <= data.size():
		var p: Skater = puppets.get(data[at])
		if p:
			p.net_take(data, at, _clock)
		at += Skater.NET_BYTES


func _on_failed() -> void:
	# lost the room (or never got in): back to our own CPU penguins
	for p in puppets.values():
		_drop(p)
	puppets.clear()
	me = 0
	if net:
		net.queue_free()
		net = null
	_offline_bots()


## Penguins don't pass through each other: overlapping pairs are pushed apart and stop closing.
## Puppets are where their own games say, so only this game's penguins give way to them.
func _separate() -> void:
	for i in skaters.size():
		for j in range(i + 1, skaters.size()):
			var a: Skater = skaters[i]
			var b: Skater = skaters[j]
			if a.puppet and b.puppet:
				continue
			if a.mode == Skater.Mode.SLED or b.mode == Skater.Mode.SLED:
				continue                 # (riders sit close on their sled)
			var d := a.position - b.position
			var dist := d.length()
			if dist > 0.8 or dist < 0.0001:
				continue
			var n := d / dist
			var wa := 0.0 if a.puppet else (1.0 if b.puppet else 0.5)
			var wb := 0.0 if b.puppet else (1.0 if a.puppet else 0.5)
			a.position += n * (0.8 - dist) * wa
			b.position -= n * (0.8 - dist) * wb
			var closing := (b.vel - a.vel).dot(n)
			if closing > 0.0:
				if not a.puppet:
					a.vel += n * closing * wa
					a.vel -= a.up * a.vel.dot(a.up)
				if not b.puppet:
					b.vel -= n * closing * wb
					b.vel -= b.up * b.vel.dot(b.up)
