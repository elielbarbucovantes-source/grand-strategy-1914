class_name Phase6AI
extends RefCounted
## Phase VI.J — IA technologique : choix de recherche, protection des communications,
## missions aériennes et opérations navales. Bornée, déterministe, sans ressources gratuites.


static func personality(state: GameState, nid: String, rules: Dictionary) -> Dictionary:
	# Accepte soit le bloc phase6, soit le dictionnaire de règles complet.
	var phase6: Dictionary = rules.get("phase6", {})
	var cfg: Dictionary = phase6.get("ai", {}) if phase6.has("ai") else rules.get("ai", {})
	var profiles: Dictionary = cfg.get("personalities", {})
	var id := str(state.tech.get("personalities", {}).get(nid, cfg.get("default_personality", "balanced")))
	var p: Variant = profiles.get(id, profiles.get("balanced", {}))
	return p if p is Dictionary else {}


## P2 : mappe un domaine technologique (français) vers la clé de poids du profil (research/air/naval/comms).
static func _profile_key(domain: String) -> String:
	match domain:
		"aviation":
			return "air"
		"construction_navale":
			return "naval"
		"communications", "cryptographie":
			return "comms"
	return "research"


## Poids de recherche d'un domaine pour un profil : clé mappée, repli `research`, repli 0.2.
static func _domain_weight(p: Dictionary, domain: String, ident: Dictionary = {}) -> float:
	var key := _profile_key(domain)
	var base := 0.2
	if p.has(key):
		base = float(p[key])
	elif p.has("research"):
		base = float(p["research"])
	if ident.is_empty():
		return base
	# Préférences dérivées de l'identité : industrie → recherche civile, maritime → naval,
	# ressources → énergie/métallurgie, vulnérabilité → armement. Borné à ±0,2.
	var bias := 0.0
	# MATURITY 05 : les domaines spécifiques sont testés AVANT le repli « research »,
	# sinon leurs biais étaient inatteignables (accent erroné sur « énergie » inclus).
	if domain in ["energie", "metallurgie"]:
		bias = float(ident.get("resource", 0.0)) * 0.20
	elif domain == "armement_terrestre":
		bias = float(ident.get("vulnerable", 0.0)) * 0.20
	elif key == "naval":
		bias = float(ident.get("maritime", 0.0)) * 0.20
	elif key == "research":
		bias = float(ident.get("industrial", 0.0)) * 0.20
	return clampf(base + bias, 0.0, 1.0)


static func decide(state: GameState, t: TechSystem, rules: Dictionary, nid: String) -> Array:
	var out: Array = []
	var p := personality(state, nid, rules)
	# MATURITY 04 : l'identité nationale module la priorité des domaines, sans modifier
	# les coûts, prérequis, effets ni le cache TechSystem.
	var ident := NationalIdentity.of(state, nid, rules)
	var cfg: Dictionary = (rules.get("phase6", {}) as Dictionary) if rules.has("phase6") else rules
	# 1. Recherche : choisir une technologie réalisable selon la personnalité.
	var max_research := int(cfg.get("ai", {}).get("max_research_projects", 2))
	var active := (state.tech["projects"].get(nid, []) as Array).size()
	var candidates: Array = t.tree.get("technologies", [])
	# RESTORATION 02 + P2 : préférences par personnalité ET bruit déterministe par graine — deux
	# États ne découvrent pas nécessairement les mêmes technologies au même rythme.
	# BUG corrigé : les domaines technologiques (français) sont mappés vers les clés de profil
	# (research/air/naval/comms). Les profils nationaux (scientist/naval/air/balanced) sont réellement lus.
	var scored: Array = []
	for tech: Dictionary in candidates:
		var weight := _domain_weight(p, str(tech["domain"]), ident)
		var jitter := ControlledVariation.jitter(state, "research", nid + "|" + str(tech["id"]))
		scored.append([tech, weight + jitter * 0.15])
	scored.sort_custom(func(a: Array, b: Array) -> bool:
		if not is_equal_approx(float(a[1]), float(b[1])):
			return float(a[1]) > float(b[1])
		return str((a[0] as Dictionary)["id"]) < str((b[0] as Dictionary)["id"]))
	candidates = []
	for entry: Array in scored:
		candidates.append(entry[0])
	var started := 0
	for tech: Dictionary in candidates:
		if active + started >= max_research:
			break
		var weight := _domain_weight(p, str(tech["domain"]), ident)
		if weight < 0.15:
			continue
		if TechSystem.can_research(state, t, nid, str(tech["id"])) != "":
			continue
		out.append({"type": Orders.SET_RESEARCH, "nation": nid, "tech": tech["id"]})
		started += 1
	# 2. Protection des communications : passer à un chiffrement supérieur si disponible.
	if TechSystem.known(state, nid, "codebooks"):
		out.append({"type": Orders.SET_COMMS_PROTECTION, "nation": nid, "level": 2})
	# 3. Mission de reconnaissance aérienne vers une région voisine observée.
	var aircraft: Dictionary = state.tech["air"]["aircraft"].get(nid, {})
	var max_air := int(cfg.get("ai", {}).get("max_air_missions", 2))
	if int(aircraft.get("recon", 0)) > 0 and max_air > 0:
		var rid: String = state.nations[nid].get("capital_region_id", "")
		var neighbors: Array = state.world.neighbor_ids(rid, true) if state.world != null else []
		neighbors.sort()
		for nrid: String in neighbors:
			if str(state.regions[nrid].get("controller", "")) != nid:
				out.append({"type": Orders.AIR_RECON, "nation": nid, "region": nrid})
				break
	# 4. Opération navale : patrouille si une flotte existe.
	var fleets: Array = state.tech["naval"]["fleets"].get(nid, [])
	var max_naval := int(cfg.get("ai", {}).get("max_naval_operations", 2))
	if not fleets.is_empty() and max_naval > 0:
		var f: Dictionary = fleets[0]
		out.append({"type": Orders.NAVAL_OPERATION, "nation": nid, "fleet": str(f["id"]),
			"kind": "patrol", "zone": str(f["region"])})
	return out
