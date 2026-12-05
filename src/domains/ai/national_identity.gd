class_name NationalIdentity
extends RefCounted
## GAMEPLAY MATURITY 04 — identité stratégique DÉRIVÉE, non persistée.
##
## L'identité n'est pas un bonus permanent : elle est recalculée à partir des faits déjà
## présents dans l'état (population, capacité industrielle, gisements, ports, frontières,
## forces, stabilité) et ne sert qu'à moduler des PRÉFÉRENCES de décision. Aucun champ
## nouveau n'est ajouté à GameState : les sauvegardes v10 restent compatibles.
##
## Tout est déterministe, sans tirage aléatoire. Une nation peut changer d'identité si ses
## capacités changent (défaite, industrialisation, perte de ports) : l'identité reste adaptative.



const PORTS_PATH := "res://data/game/transport_network.json"
static var _ports_cache: Dictionary = {}


## Donnée de ports statique : identique entre une partie et son rechargement.
static func _port_counts() -> Dictionary:
	if not _ports_cache.is_empty():
		return _ports_cache
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PORTS_PATH))
	if data is Dictionary:
		for p: Dictionary in data.get("ports", []):
			var rid := str(p.get("region_id", ""))
			_ports_cache[rid] = int(_ports_cache.get(rid, 0)) + 1
	return _ports_cache


## Vecteur de préférences. Chaque valeur est bornée [-1, 1] et signifie une tendance, pas un bonus.
static func of(state: GameState, nid: String, rules: Dictionary) -> Dictionary:
	var regions: Dictionary = state.economy.get("regions", {})
	var pop := 0.0
	var capacity := 0.0
	var deposits: Dictionary = {}
	var owned: Array = []
	for rid: String in regions:
		var r: Dictionary = regions[rid]
		if str(r.get("nation", "")) != nid:
			continue
		owned.append(rid)
		pop += float(r.get("population", 0))
		capacity += float(r.get("industry_capacity", 0))
		var dkeys: Array = (r.get("deposits", {}) as Dictionary).keys()
		dkeys.sort()
		for res: String in dkeys:
			deposits[res] = float(deposits.get(res, 0.0)) + float((r["deposits"] as Dictionary)[res])
	var ports := 0
	for rid: String in owned:
		ports += int(_port_counts().get(rid, 0))
	var forces: Dictionary = MobilizationSystem.summary(state, nid)
	var soldiers := int(forces.get("present_in_units", 0)) + int(forces.get("present_services", 0))
	var pol: Dictionary = state.politics["states"].get(nid, {})
	var stability := float(pol.get("stability", 65.0))
	var pop_m := maxf(1.0, pop / 1000000.0)
	var industry_per_capita := capacity / pop_m
	owned.sort()
	var deposit_total := 0.0
	var rkeys: Array = deposits.keys()
	rkeys.sort()
	for res: String in rkeys:
		deposit_total += float(deposits[res])
	deposit_total = snappedf(deposit_total, 0.01)
	# Préférences structurelles (tendances, jamais des bonus d'état).
	var out := {
		"nation": nid,
		"population_m": snappedf(pop_m, 0.01),
		"industry_per_capita": snappedf(industry_per_capita, 0.001),
		"ports": ports,
		"deposits": snappedf(deposit_total, 0.01),
		# Échelles centrées sur la dispersion réelle de economic_baseline.json :
		# industrie/capita 0,004 (Russie) à 0,35 (Luxembourg), dépôts 3 à 322, ports 0 à 13.
		"industrial": clampf((industry_per_capita - 0.035) / 0.12, -1.0, 1.0),
		"maritime": clampf(float(ports) / 8.0 - 0.5, -1.0, 1.0),
		"resource": clampf(log(float(deposit_total) + 1.0) / 5.8 - 0.5, -1.0, 1.0),
		"continental": clampf(0.5 - float(ports) / 8.0, -1.0, 1.0),
		"vulnerable": clampf(0.9 - log(float(soldiers) + 1.0) / 15.0 - stability / 400.0, -1.0, 1.0),
		"research": clampf((industry_per_capita - 0.035) / 0.16, -1.0, 1.0)
	}
	return out


## Identité publique d'un État, dérivée de la vue filtrée. Pour soi-même, l'état courant est
## utilisé ; pour un tiers, seules les données structurelles initiales (publiques) sont prises
## en compte — aucun stock, effectif ou secret n'est révélé.
static func of_view(view: Dictionary, nid: String, rules: Dictionary) -> Dictionary:
	if str(view.get("nation", "")) == nid and view.has("own_forces"):
		# Les décisions IA reçoivent une vue, pas un GameState : on reconstruit les tendances
		# à partir des champs publics de cette même vue.
		var own := {
			"nation": nid,
			"ports": 0,
			"deposits": 0.0,
			"population_m": 0.0,
			"industry_per_capita": 0.0,
			"industrial": 0.0,
			"maritime": 0.0,
			"resource": 0.0,
			"continental": 0.0,
			"vulnerable": 0.0,
			"research": 0.0
		}
		var forced: Dictionary = view.get("own_forces", {})
		var soldiers := int(forced.get("present_in_units", 0)) + int(forced.get("present_services", 0))
		own["vulnerable"] = clampf(0.9 - log(float(soldiers) + 1.0) / 15.0, -1.0, 1.0)
		var stocks: Dictionary = view.get("own_stocks", {})
		var money := 0.0
		for v: float in stocks.values():
			money += v
		own["resource"] = clampf(log(money + 1.0) / 12.0 - 0.5, -1.0, 1.0)
		return own
	return baseline_identity(nid)


## Identité structurelle initiale (données historiques publiques du jeu).
static var _baseline_cache: Dictionary = {}


static func baseline_identity(nid: String) -> Dictionary:
	if _baseline_cache.has(nid):
		return _baseline_cache[nid]
	var pop := 0.0
	var capacity := 0.0
	var grain := 0.0
	var ports := 0
	var path := "res://data/game/economic_baseline.json"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		for r: Dictionary in (data.get("regions", {}) as Dictionary).values():
			if str(r.get("nation", "")) != nid:
				continue
			pop += float(r.get("population", 0))
			capacity += float(r.get("industry_capacity", 0))
			grain += float((r.get("deposits", {}) as Dictionary).get("grain", 0.0))
			ports += int(_port_counts().get(str(r.get("id", "")), 0))
	var pop_m := maxf(1.0, pop / 1000000.0)
	var per_capita := capacity / pop_m
	var out := {
		"nation": nid,
		"ports": ports,
		"industrial": clampf((per_capita - 0.035) / 0.12, -1.0, 1.0),
		"maritime": clampf(float(ports) / 8.0 - 0.5, -1.0, 1.0),
		"continental": clampf(0.5 - float(ports) / 8.0, -1.0, 1.0),
		"resource": clampf(grain / 100.0 - 0.5, -1.0, 1.0),
		"vulnerable": clampf(0.6 - log(pop_m + 1.0) / 6.0, -1.0, 1.0),
		"research": clampf((per_capita - 0.035) / 0.16, -1.0, 1.0)
	}
	_baseline_cache[nid] = out
	return out


## Poids de préférence d'un partenaire : complémentarité maritime / continentale et
## besoin de sécurité. Ne modifie jamais le consentement ni les seuils de confiance.
static func partner_preference(state: GameState, me: String, other: String, rules: Dictionary) -> float:
	var a := of(state, me, rules)
	var b := of(state, other, rules)
	var score := 0.0
	# Un État maritime recherche plutôt des partenaires maritimes (commerce) ; un État
	# continental plutôt des voisins (profondeur stratégique).
	score += float(a["maritime"]) * float(b["maritime"]) * 2.0
	score += float(a["continental"]) * float(b["continental"]) * 2.0
	# Un État vulnérable valorise un partenaire solide ; un État solide peut se permettre
	# un partenaire plus faible sans pour autant l'agresser.
	score -= float(a["vulnerable"]) * float(b["continental"]) * 1.5
	return snappedf(score, 0.01)
