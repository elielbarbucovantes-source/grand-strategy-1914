class_name TransportRouter
extends RefCounted
## Phase IV — calcul d'itinéraires multimodaux déterministe (Dijkstra), avec capacités,
## état des liaisons, contrôle territorial, accords de transit et pénalités de changement de mode.

const MODE_TIME := {"rail": 0.25, "road": 1.0, "river": 0.7, "maritime": 0.5}
const MODE_CHANGE := 0.6


static func accessible(state: GameState, nation: String, rid: String) -> bool:
	var owner := state.controller(rid)
	if owner == nation or state.at_war(nation, owner) or state.has_transit(nation, owner):
		return true
	return LogisticsSystem.friendly(state, nation, rid)


## MATURITY 06 (perf) : ensemble des régions atteignables depuis `from` pour `nation`,
## avec EXACTEMENT les mêmes conditions de passage que `route` (mode, accès des deux
## extrémités, état de la liaison, capacité disponible, capacité portuaire maritime).
## `route(...).ok` vaut donc `from == to or (net.by_region.has(to) and reach.has(to))`.
## Parcours en largeur O(liaisons) au lieu d'un Dijkstra O(régions²) par destination.
static func reachable_from(net: TransportNetwork, state: GameState, from: String,
		nation: String, needed: int = 1) -> Dictionary:
	var reach := {from: true}
	if not net.by_region.has(from):
		return reach
	var queue: Array = [from]
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		for lid: String in net.by_region.get(cur, []):
			var l: Dictionary = net.links[lid]
			var a := str(l["a"])
			var b := str(l["b"])
			var nxt := b if a == cur else a
			if reach.has(nxt) or not MODE_TIME.has(str(l["mode"])):
				continue
			if not accessible(state, nation, nxt) or not accessible(state, nation, cur):
				continue
			if TransportNetwork.condition(state, lid) in ["interrupted", "repairing"]:
				continue
			if TransportNetwork.available(state, net, lid, nation) < needed:
				continue
			if str(l["mode"]) == "maritime" and not _has_port_capacity(net, state, cur):
				continue
			reach[nxt] = true
			queue.append(nxt)
	return reach


## Existence d'un itinéraire (même réponse que `route(...).ok`), mémorisée dans `cache`
## par tour, origine, nation et besoin : un cache partagé n'est valable que tant que
## l'état de transport, le contrôle des régions et les traités ne changent pas.
static func has_route(net: TransportNetwork, state: GameState, from: String, to: String,
		nation: String, needed: int = 1, cache: Dictionary = {}) -> bool:
	if from == to:
		return true
	if not net.by_region.has(from) or not net.by_region.has(to):
		return false
	var key := "reach|%d|%s|%s|%d" % [state.turn, from, nation, needed]
	if not cache.has(key):
		cache[key] = reachable_from(net, state, from, nation, needed)
	return (cache[key] as Dictionary).has(to)


## Retourne {"ok":bool,"path":[regions],"links":[ids],"modes":[],"time":float,
##          "bottleneck":id,"reason":String}._CACHE est propre à l'instance réseau.
static func route(net: TransportNetwork, state: GameState, from: String, to: String,
		nation: String, needed: int = 1, allow_modes: Array = []) -> Dictionary:
	if from == to:
		return {"ok": true, "path": [from], "links": [], "modes": [], "time": 0.0,
			"bottleneck": "", "reason": ""}
	if not net.by_region.has(from) or not net.by_region.has(to):
		return {"ok": false, "reason": "région absente du réseau"}
	var modes: Array = allow_modes if not allow_modes.is_empty() else MODE_TIME.keys()
	var dist: Dictionary = {from: 0.0}
	var prev: Dictionary = {}
	var prev_link: Dictionary = {}
	var prev_mode: Dictionary = {}
	var visited: Dictionary = {}
	while true:
		var cur := ""
		var best := INF
		for rid: String in dist:
			if visited.has(rid):
				continue
			if float(dist[rid]) < best:
				best = float(dist[rid])
				cur = rid
		if cur == "":
			break
		if cur == to:
			break
		visited[cur] = true
		for lid: String in net.by_region.get(cur, []):
			var l: Dictionary = net.links[lid]
			var a := str(l["a"])
			var b := str(l["b"])
			var nxt := b if a == cur else a
			if visited.has(nxt) or not modes.has(str(l["mode"])):
				continue
			if not accessible(state, nation, nxt) or not accessible(state, nation, cur):
				continue
			if TransportNetwork.condition(state, lid) in ["interrupted", "repairing"]:
				continue
			if TransportNetwork.available(state, net, lid, nation) < needed:
				continue
			if str(l["mode"]) == "maritime" and not _has_port_capacity(net, state, cur):
				continue
			var cost := float(l.get("distance_km", 0)) * float(MODE_TIME[str(l["mode"])]) / 100.0
			# P2 : `road_speed` accélère la route, `rail_capacity` ne change pas le temps mais la capacité (ci-dessus).
			if str(l["mode"]) == "road":
				cost /= maxf(0.0001, TransportNetwork.road_speed_multiplier(state, nation))
			cost += float(l.get("difficulty", 1.0)) * 0.2
			if str(l["mode"]) != str(prev_mode.get(cur, "")):
				cost += MODE_CHANGE
			if str(TransportNetwork.condition(state, lid)) == "degraded":
				cost *= 1.8
			# P2 : `logistics_efficiency` réduit le temps logistique total, appliqué une seule fois.
			cost /= maxf(0.0001, TransportNetwork.logistics_multiplier(state, nation))
			var nd := best + cost
			if not dist.has(nxt) or nd < float(dist[nxt]) - 0.000001:
				dist[nxt] = nd
				prev[nxt] = cur
				prev_link[nxt] = lid
				prev_mode[nxt] = str(l["mode"])
	if not dist.has(to):
		return {"ok": false, "reason": "aucun itinéraire disponible"}
	var path: Array = [to]
	var used: Array = []
	var mds: Array = []
	var node := to
	var guard := 0
	while node != from and guard < 200:
		guard += 1
		used.append(prev_link.get(node, ""))
		mds.append(prev_mode.get(node, ""))
		node = prev.get(node, from)
		path.append(node)
	path.reverse()
	used.reverse()
	mds.reverse()
	var bottleneck := ""
	var low := INF
	for lid: String in used:
		var av := TransportNetwork.available(state, net, lid, nation)
		if av < low:
			low = float(av)
			bottleneck = lid
	return {"ok": true, "path": path, "links": used, "modes": mds,
		"time": float(dist[to]), "bottleneck": bottleneck, "reason": ""}


## MATURITY 06 (perf) : Dijkstra COMPLET depuis `from` (mêmes coûts, mêmes conditions et
## même ordre d'extraction que `route`). Comme `route` s'arrête à l'extraction de `to`, et
## qu'un nœud extrait n'est plus modifié, l'arbre complet donne pour chaque destination le
## même chemin, le même temps et le même goulot que `route` (voir `route_in_tree`).
static func route_tree(net: TransportNetwork, state: GameState, from: String,
		nation: String, needed: int = 1, allow_modes: Array = []) -> Dictionary:
	var modes: Array = allow_modes if not allow_modes.is_empty() else MODE_TIME.keys()
	var dist: Dictionary = {from: 0.0}
	var prev: Dictionary = {}
	var prev_link: Dictionary = {}
	var prev_mode: Dictionary = {}
	var visited: Dictionary = {}
	while true:
		var cur := ""
		var best := INF
		for rid: String in dist:
			if visited.has(rid):
				continue
			if float(dist[rid]) < best:
				best = float(dist[rid])
				cur = rid
		if cur == "":
			break
		visited[cur] = true
		for lid: String in net.by_region.get(cur, []):
			var l: Dictionary = net.links[lid]
			var a := str(l["a"])
			var b := str(l["b"])
			var nxt := b if a == cur else a
			if visited.has(nxt) or not modes.has(str(l["mode"])):
				continue
			if not accessible(state, nation, nxt) or not accessible(state, nation, cur):
				continue
			if TransportNetwork.condition(state, lid) in ["interrupted", "repairing"]:
				continue
			if TransportNetwork.available(state, net, lid, nation) < needed:
				continue
			if str(l["mode"]) == "maritime" and not _has_port_capacity(net, state, cur):
				continue
			var cost := float(l.get("distance_km", 0)) * float(MODE_TIME[str(l["mode"])]) / 100.0
			# P2 : `road_speed` accélère la route, `rail_capacity` ne change pas le temps mais la capacité (ci-dessus).
			if str(l["mode"]) == "road":
				cost /= maxf(0.0001, TransportNetwork.road_speed_multiplier(state, nation))
			cost += float(l.get("difficulty", 1.0)) * 0.2
			if str(l["mode"]) != str(prev_mode.get(cur, "")):
				cost += MODE_CHANGE
			if str(TransportNetwork.condition(state, lid)) == "degraded":
				cost *= 1.8
			# P2 : `logistics_efficiency` réduit le temps logistique total, appliqué une seule fois.
			cost /= maxf(0.0001, TransportNetwork.logistics_multiplier(state, nation))
			var nd := best + cost
			if not dist.has(nxt) or nd < float(dist[nxt]) - 0.000001:
				dist[nxt] = nd
				prev[nxt] = cur
				prev_link[nxt] = lid
				prev_mode[nxt] = str(l["mode"])
	return {"from": from, "dist": dist, "prev": prev, "prev_link": prev_link, "prev_mode": prev_mode}


## Itinéraire vers `to` lu dans un arbre `route_tree` : résultat identique à
## `route(net, state, from, to, nation, needed)` pour la même origine.
static func route_in_tree(net: TransportNetwork, state: GameState, tree: Dictionary, to: String,
		nation: String) -> Dictionary:
	var from := str(tree["from"])
	if from == to:
		return {"ok": true, "path": [from], "links": [], "modes": [], "time": 0.0,
			"bottleneck": "", "reason": ""}
	if not net.by_region.has(from) or not net.by_region.has(to):
		return {"ok": false, "reason": "région absente du réseau"}
	var dist: Dictionary = tree["dist"]
	var prev: Dictionary = tree["prev"]
	var prev_link: Dictionary = tree["prev_link"]
	var prev_mode: Dictionary = tree["prev_mode"]
	if not dist.has(to):
		return {"ok": false, "reason": "aucun itinéraire disponible"}
	var path: Array = [to]
	var used: Array = []
	var mds: Array = []
	var node := to
	var guard := 0
	while node != from and guard < 200:
		guard += 1
		used.append(prev_link.get(node, ""))
		mds.append(prev_mode.get(node, ""))
		node = prev.get(node, from)
		path.append(node)
	path.reverse()
	used.reverse()
	mds.reverse()
	var bottleneck := ""
	var low := INF
	for lid: String in used:
		var av := TransportNetwork.available(state, net, lid, nation)
		if av < low:
			low = float(av)
			bottleneck = lid
	return {"ok": true, "path": path, "links": used, "modes": mds,
		"time": float(dist[to]), "bottleneck": bottleneck, "reason": ""}


static func _has_port_capacity(net: TransportNetwork, state: GameState, rid: String) -> bool:
	for pid: String in net.ports_by_region.get(rid, []):
		var p: Dictionary = net.ports[pid]
		if str(p.get("status", "operational")) == "operational" and int(p.get("capacity", 0)) > 0:
			return true
	return false


## Consomme la capacité de chaque liaison d'un itinéraire. Retourne false si une liaison sature.
static func commit(net: TransportNetwork, state: GameState, result: Dictionary, amount: int, nation: String = "") -> bool:
	for lid: String in result.get("links", []):
		if not TransportNetwork.consume(state, net, lid, amount, nation):
			return false
	return true


static func summary(result: Dictionary) -> String:
	if not bool(result.get("ok", false)):
		return "itinéraire indisponible : %s" % str(result.get("reason", ""))
	return " → ".join(PackedStringArray(result["path"])) + " | %s | temps %.2f" % [
		str(result["modes"]), float(result["time"])]
