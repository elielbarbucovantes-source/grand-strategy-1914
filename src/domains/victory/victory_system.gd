class_name VictorySystem
extends RefCounted
## Phase VII.E — trois conditions de victoire : militaire (90 % contrôle), développement humain
## (IDH relatif) et diplomatique (Traité de Paix et d'Unité Internationale). Fin de partie.


static func cfg(rules: Dictionary) -> Dictionary:
	return rules.get("victory", {})


static func military_share(state: GameState, nid: String, rules: Dictionary) -> float:
	var total := state.regions.size()
	if total == 0:
		return 0.0
	var controlled := 0
	for rid: String in state.regions:
		var r: Dictionary = state.regions[rid]
		if str(r["controller"]) == nid:
			controlled += 1
	return float(controlled) / float(total)


static func hdi(state: GameState, nid: String, rules: Dictionary) -> Dictionary:
	var cfg_hdi: Dictionary = cfg(rules).get("hdi", {})
	var regions: Dictionary = state.economy.get("regions", {})
	var pop := 0
	var industry := IndustrySystem.capacity(state, nid)
	# P5 : `avg_food` corrigé — ne pas initialiser à 1,0 ni compter un +1 fantôme ;
	# moyenne réelle des `food_ratio`, `food` non ignoré.
	var food := 0.0
	var n := 0
	for rid: String in regions:
		var r: Dictionary = regions[rid]
		if str(r["nation"]) == nid:
			pop += int(r.get("population", 0))
			n += 1
			food += DemographySystem.food_ratio(r)
	var avg_food := 1.0
	if n > 0:
		avg_food = food / float(n)
	var p: Dictionary = PoliticalSystem.ensure(state, nid, rules.get("politics", {}))
	# P5 : composantes réalistes bornées [0,1] ; `life` et `education` peuvent atteindre leur maximum.
	var life := 45.0 + avg_food * 10.0 + float(p["stability"]) * 0.1
	# `life/85` : normalisé sur l'espérance de vie max plausible ; une nation en paix et bien nourrie reste <1
	# (honnêteté : pas de victoire artificielle). `education` croît avec les technologies + l'instruction.
	var education := 0.2 + float(state.tech["known"].get(nid, []).size()) * 0.02
	# MATURITY 04 : le revenu HDI mesure la capacité économique RÉELLE par habitant,
	# pas un stock monétaire cumulé proportionnel à la population (qui saturait à 1 pour tous).
	# La fiscalité mensuelle dérivée du travail et de l'industrie sert de flux de référence.
	var fiscal: Dictionary = (rules.get("economy_model", {}) as Dictionary).get("fiscal", {})
	var workers := 0.0
	for w: float in DemographySystem.summary(state, nid).get("workforce", {}).values():
		workers += w
	var annual_flow := (workers * float(fiscal.get("money_per_worker", 0.00002)) \
		+ industry * float(fiscal.get("money_per_industry", 0.5))) \
		* (1.0 - float(fiscal.get("maintenance_share", 0.15))) * 12.0
	var income := (industry * 0.35 + annual_flow * 0.001) / maxf(1.0, float(pop) / 1000000.0)
	# MATURITY 06 lot 3 (décision du directeur) : le revenu et les institutions varient selon
	# l'État. Revenu = niveau de développement réel : urbanisation historique (données de base,
	# pondérée par la population) + modernisation industrielle acquise (multiplicateur
	# `industry_mult` des technologies). Institutions = confiance, stabilité, tensions et guerre.
	# Le seuil (1,25), la durée (6 mois) et la médiane sont inchangés. Paramètres : victory.hdi.
	var inc_cfg: Dictionary = cfg_hdi.get("income_model", {})
	var urban_pop := 0.0
	for rid: String in regions:
		var r2: Dictionary = regions[rid]
		if str(r2["nation"]) == nid:
			urban_pop += float(r2.get("urban_share", 0.3)) * float(r2.get("population", 0))
	var urban := urban_pop / maxf(1.0, float(pop))
	var max_mult := maxf(1.0001, float(inc_cfg.get("modernisation_reference", 2.0)))
	var modern := clampf((TechSystem.has_multiplier(state, nid, "industry_mult") - 1.0) / (max_mult - 1.0), 0.0, 1.0)
	var c_income_dev := float(inc_cfg.get("urban_weight", 0.25)) * clampf(urban / maxf(0.01, float(inc_cfg.get("urban_reference", 0.8))), 0.0, 1.0) \
		+ float(inc_cfg.get("modernisation_weight", 0.3)) * modern
	var inst_cfg: Dictionary = cfg_hdi.get("institutions_model", {})
	var at_war := false
	for w: Dictionary in state.wars:
		if str(w["a"]) == nid or str(w["b"]) == nid:
			at_war = true
			break
	var inst := float(p["institution_trust"]) * float(inst_cfg.get("trust_weight", 0.5)) \
		+ float(p["stability"]) * float(inst_cfg.get("stability_weight", 0.5)) \
		- maxf(0.0, float(p["social_tension"]) - float(inst_cfg.get("tension_reference", 25.0))) * float(inst_cfg.get("tension_weight", 0.5))
	# Crédibilité institutionnelle : réputation réelle (traités respectés, guerres déclarées,
	# trahisons), bornée à ±100 → ±`reputation_weight` (0 par défaut : un poids positif fait
	# gagner l'IA structurellement dominante, mesuré au lot 3).
	var rep := clampf(float(state.reputation.get(nid, 0.0)), -100.0, 100.0) / 100.0
	var c_inst_dev := clampf(inst / 100.0 + rep * float(inst_cfg.get("reputation_weight", 0.0)) \
		- (float(inst_cfg.get("war_penalty", 0.1)) if at_war else 0.0), 0.0, 1.0)
	# MATURITY 06 : composantes exposées pour l'analyse ; rien de ceci n'est stocké dans l'état.
	var c_life := clampf(life / 85.0, 0.0, 1.0)
	var c_edu := clampf(education, 0.0, 1.0)
	var c_income := clampf(c_income_dev, 0.0, 1.0)
	var c_food := clampf(avg_food, 0.0, 1.2) / 1.2
	var c_inst := c_inst_dev
	# MATURITY 06 lot 3 (décision du directeur) : capital de développement cumulatif, accumulé
	# par les réformes sociales que l'État choisit de payer. Il s'ajoute au score moyen,
	# borné à `hdi_weight` ; le seuil relatif (1,25), la durée et la médiane sont inchangés.
	var dev_cfg: Dictionary = (rules.get("politics", {}) as Dictionary).get("development_capital", {})
	var dev_max := maxf(0.0001, float(dev_cfg.get("max", 100.0)))
	var c_dev := clampf(float(p.get("development_capital", 0.0)) / dev_max, 0.0, 1.0)
	var score := (c_life + c_edu + c_income + c_food + c_inst) / 5.0 + c_dev * float(dev_cfg.get("hdi_weight", 0.0))
	return {"score": score, "population": pop, "industry": industry, "food": avg_food,
		"components": {"life": c_life, "education": c_edu, "income": c_income, "food": c_food,
			"institutions": c_inst, "development_capital": c_dev, "income_raw": income, "urban": urban, "modernisation": modern, "techs": state.tech["known"].get(nid, []).size()}}


## MATURITY 06 lot 3 : progression IDH lisible par le joueur (lecture seule, aucun état modifié
## hormis la création paresseuse de l'état politique par `hdi`, déjà existante).
static func hdi_progress(state: GameState, nid: String, rules: Dictionary) -> Dictionary:
	var mine := float(hdi(state, nid, rules)["score"])
	var others: Array = []
	for oid: String in state.nation_order:
		if oid != nid:
			others.append(float(hdi(state, oid, rules)["score"]))
	others.sort()
	var median := 0.5
	if others.size() > 0:
		median = float(others[others.size() / 2])
	return {"score": mine, "median": median, "ratio": mine / maxf(0.0001, median),
		"streak": int(state.victory.get(nid + "_hdi_streak", 0))}


static func check_victory(state: GameState, rules: Dictionary) -> Dictionary:
	if str(state.victory.get("status", "ongoing")) != "ongoing":
		return state.victory.duplicate(true)
	var cfg_v: Dictionary = cfg(rules)
	# 1. Militaire : > 90 % de régions contrôlées, occupation ≠ souveraineté.
	var mil: Dictionary = cfg_v.get("military", {})
	var threshold := float(mil.get("threshold", 0.9))
	# STABILIZATION 01 : la règle validée dit « affiché, sans fin de partie automatique ».
	# On ne déclare plus de victoire ici ; on signale seulement l'état de la condition.
	var leaders: Array = []
	for nid: String in state.nation_order:
		if military_share(state, nid, rules) >= threshold:
			leaders.append(nid)
	if not leaders.is_empty():
		state.victory["military_condition_met"] = leaders.duplicate()
	else:
		state.victory.erase("military_condition_met")
	# Aucun retour `_declare` : le joueur conserve la décision de terminer la campagne.
	# 2. IDH relatif maintenu sur la durée.
	var hdi_cfg: Dictionary = cfg_v.get("hdi", {})
	var rel := float(hdi_cfg.get("relative_threshold", 1.25))
	var duration := int(hdi_cfg.get("duration_months", 6))
	# MATURITY 06 (perf) : chaque IDH est calculé UNE fois par tour (et non une fois par
	# nation comparée) ; même ordre de calcul que la nation testée, mêmes valeurs.
	var all_hdi: Dictionary = {}
	for oid: String in state.nation_order:
		all_hdi[oid] = hdi(state, oid, rules)
	for nid: String in state.nation_order:
		var mine: Dictionary = all_hdi[nid]
		if int(mine["population"]) < int(hdi_cfg.get("min_population", 5000000)) or float(mine["industry"]) < float(hdi_cfg.get("min_industry", 0.3)):
			# P5 : une chute sous une condition structurelle réinitialise la progression.
			state.victory[nid + "_hdi_streak"] = 0
			continue
		var others: Array = []
		for oid: String in state.nation_order:
			if oid != nid:
				others.append(float((all_hdi[oid] as Dictionary)["score"]))
		others.sort()
		var median := 0.5
		if others.size() > 0:
			median = float(others[others.size() / 2])
		var streak_key := nid + "_hdi_streak"
		if median > 0.0 and float(mine["score"]) / median >= rel:
			# P5 : condition maintenue pendant `duration_months` mois consécutifs.
			var streak := int(state.victory.get(streak_key, 0)) + 1
			state.victory[streak_key] = streak
			if streak >= duration:
				return _declare(state, nid, "human_development")
		else:
			# P5 : une chute sous le seuil réinitialise la progression.
			state.victory[streak_key] = 0
	# 3. Diplomatique : pacte universel (Phase III).
	for t: Dictionary in state.diplomacy.get("peace_treaties", []):
		if str(t.get("type", "")) == "universal" and str(t.get("status", "")) == "active":
			# Le proposant est enregistré explicitement ; l'ordre des membres est indifférent.
			var winner := str(t.get("proposer", ""))
			if winner == "" and not (t.get("members", []) as Array).is_empty():
				winner = str((t.get("members", []) as Array)[0])
			return _declare(state, winner, "diplomatic")
	return state.victory.duplicate(true)


static func _declare(state: GameState, winner: String, condition: String) -> Dictionary:
	state.victory = {"status": "finished", "winner": winner, "condition": condition,
		"turn": state.turn, "history": (state.victory.get("history", []) as Array).duplicate(true)}
	(state.victory["history"] as Array).append({"turn": state.turn, "winner": winner, "condition": condition})
	state.log_event("victoire", "Victoire %s de %s." % [condition, winner], [winner] if winner != "" else [])
	return state.victory.duplicate(true)


static func _declare_tie(state: GameState, leaders: Array) -> Dictionary:
	state.victory = {"status": "finished", "winner": "coalition", "condition": "military_tie",
		"leaders": leaders.duplicate(true), "turn": state.turn,
		"history": (state.victory.get("history", []) as Array).duplicate(true)}
	state.log_event("victoire", "Victoire militaire collective : %s." % str(leaders), leaders)
	return state.victory.duplicate(true)


static func final_summary(state: GameState, rules: Dictionary) -> Dictionary:
	var standings: Array = []
	for nid: String in state.nation_order:
		standings.append({"nation": nid, "military": military_share(state, nid, rules),
			"hdi": hdi(state, nid, rules)["score"],
			"stability": PoliticalSystem.summary(state, nid)["stability"]})
	standings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["military"]) > float(b["military"]))
	return {"victory": state.victory.duplicate(true), "turn": state.turn,
		"major_events": (state.events as Array).slice(-12), "standings": standings}
