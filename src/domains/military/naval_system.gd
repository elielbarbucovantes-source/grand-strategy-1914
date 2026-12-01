class_name NavalSystem
extends RefCounted
## Phase VI.G/H/I — marine stratégique abstraite : flottes, zones maritimes, opérations.


## Règles navales : accepte `phase6`, le bloc `naval`, ou le dictionnaire complet.
static func naval_cfg(rules: Dictionary) -> Dictionary:
	if rules.has("naval") and rules["naval"] is Dictionary:
		return rules["naval"]
	var p6: Dictionary = rules.get("phase6", {}) if rules.get("phase6", {}) is Dictionary else {}
	if p6.has("naval") and p6["naval"] is Dictionary:
		return p6["naval"]
	return {}


static func ensure(state: GameState, nid: String) -> void:
	if not state.tech["naval"]["fleets"].has(nid):
		state.tech["naval"]["fleets"][nid] = []


static func create_fleet(state: GameState, nid: String, port_city: String, composition: Dictionary, rules: Dictionary) -> String:
	ensure(state, nid)
	var net: TransportNetwork = rules.get("transport_network") as TransportNetwork
	var port: Dictionary = net.ports.get(port_city, {}) if net != null else {}
	if port.is_empty():
		return "port inconnu"
	if not state.regions.has(str(port.get("region_id", ""))) or state.controller(str(port["region_id"])) != nid:
		return "port hors contrôle"
	var cfg: Dictionary = naval_cfg(rules)
	if cfg.is_empty() and rules.has("production_cost"):
		cfg = rules
	# P2 : `naval_submarines` réduit le coût de construction des sous-marins, appliqué une seule fois.
	var sub_discount := 1.0
	if TechSystem.effect(state, nid, "naval_submarines") > 0.0:
		sub_discount = 1.0 / (1.0 + TechSystem.effect(state, nid, "naval_submarines"))
	for cat: String in composition:
		var costs: Dictionary = cfg.get("production_cost", {}).get(cat, {})
		var n := int(composition[cat])
		var cat_factor := sub_discount if cat == "submarine" else 1.0
		for res: String in costs:
			if ResourceSystem.available(state, nid, res) < float(costs[res]) * float(n) * cat_factor:
				return "ressource insuffisante : " + res
	for cat: String in composition:
		var costs: Dictionary = cfg.get("production_cost", {}).get(cat, {})
		var cat_factor := sub_discount if cat == "submarine" else 1.0
		for res: String in costs:
			ResourceSystem.consume(state, nid, res, float(costs[res]) * float(composition[cat]) * cat_factor)
	(state.tech["naval"]["fleets"][nid] as Array).append({"id": state.new_id("fleet"), "owner": nid,
		"port": port_city, "region": port["region_id"], "composition": composition.duplicate(true),
		"status": "operational", "autonomy": int(cfg.get("base_autonomy", 3)), "created": state.turn})
	return ""


static func operation(state: GameState, nid: String, fleet_id: String, kind: String, target_zone: String, rules: Dictionary) -> Dictionary:
	ensure(state, nid)
	var cfg: Dictionary = naval_cfg(rules)
	var fleet: Dictionary = {}
	for f: Dictionary in state.tech["naval"]["fleets"][nid]:
		if str(f["id"]) == fleet_id:
			fleet = f
			break
	if fleet.is_empty() or str(fleet["status"]) != "operational":
		return {"ok": false, "reason": "flotte indisponible"}
	var allowed := ["patrol", "reconnaissance", "escort", "intercept", "blockade", "transport", "amphibious"]
	if not allowed.has(kind):
		return {"ok": false, "reason": "opération inconnue"}
	if int(fleet["autonomy"]) <= 0:
		return {"ok": false, "reason": "autonomie épuisée"}
	fleet["autonomy"] = int(fleet["autonomy"]) - 1
	var result := {"ok": true, "kind": kind, "zone": target_zone, "fleet": fleet_id, "turn": state.turn}
	(state.tech["naval"]["operations"] as Array).append(result)
	match kind:
		"escort":
			result["effect"] = "trade_losses_reduction"
		"blockade":
			result["effect"] = "trade_reduction"
		"transport", "amphibious":
			result["effect"] = "transport_capacity"
	state.log_event("marine", "%s : opération %s en %s." % [
		state.nations[nid]["name_fr"], kind, target_zone], [nid])
	return result


static func escort_benefit(state: GameState, nid: String, rules: Dictionary) -> float:
	var cfg: Dictionary = naval_cfg(rules)
	var benefit := 0.0
	for o: Dictionary in state.tech["naval"]["operations"]:
		if str(o.get("kind", "")) == "escort" and int(o.get("turn", -1)) == state.turn:
			benefit += float(cfg.get("escort_effectiveness", 1.0)) * 0.1
	# P2 : `escort_effectiveness`, `naval_combat`, `naval_air`, `naval_detection` appliqués une seule fois.
	benefit *= TechSystem.has_multiplier(state, nid, "escort_effectiveness") * TechSystem.has_multiplier(state, nid, "naval_combat")
	benefit += TechSystem.effect(state, nid, "naval_air") * 0.1 + TechSystem.effect(state, nid, "naval_detection") * 0.1
	return benefit


static func blockade_penalty(state: GameState, target: String, rules: Dictionary) -> float:
	var cfg: Dictionary = naval_cfg(rules)
	var penalty := 0.0
	for o: Dictionary in state.tech["naval"]["operations"]:
		if str(o.get("kind", "")) == "blockade" and int(o.get("turn", -1)) == state.turn:
			penalty += float(cfg.get("blockade_trade_reduction", 0.4))
	# P2 : `trade_losses` (ex. convoy_doctrine) réduit les pertes commerciales subies, appliqué une seule fois.
	penalty *= TechSystem.has_multiplier(state, target, "trade_losses")
	return clampf(penalty, 0.0, 0.8)


static func monthly(state: GameState, nid: String) -> void:
	ensure(state, nid)
	for f: Dictionary in state.tech["naval"]["fleets"][nid]:
		if str(f["status"]) == "operational":
			# P2 : `naval_range` augmente l'autonomie maximale ; plafond `base_autonomy` + `naval_range`.
			var base_autonomy := 3
			var cap := base_autonomy + TechSystem.effect(state, nid, "naval_range")
			f["autonomy"] = mini(cap, int(f.get("autonomy", 0)) + 1)  # ravitaillement au port, borné
