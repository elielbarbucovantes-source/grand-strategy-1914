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
	# MATURITY 06 : composantes exposées pour l'analyse (diagnostic seulement) ; le score,
	# le seuil 1,25 et la durée de 6 mois sont inchangés, et rien de ceci n'est stocké dans l'état.
	var c_life := clampf(life / 85.0, 0.0, 1.0)
	var c_edu := clampf(education, 0.0, 1.0)
	var c_income := clampf(income / 2.0, 0.0, 1.0)
	var c_food := clampf(avg_food, 0.0, 1.2) / 1.2
	var c_inst := float(p["institution_trust"]) / 100.0
	var score := (c_life + c_edu + c_income + c_food + c_inst) / 5.0
	return {"score": score, "population": pop, "industry": industry, "food": avg_food,
		"components": {"life": c_life, "education": c_edu, "income": c_income, "food": c_food,
			"institutions": c_inst, "income_raw": income, "techs": state.tech["known"].get(nid, []).size()}}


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
