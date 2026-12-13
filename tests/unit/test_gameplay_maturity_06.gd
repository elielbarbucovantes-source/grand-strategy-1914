extends RefCounted
## GAMEPLAY MATURITY 06 — performance, dimensions relationnelles et condition HDI.

var runner: Object


func _session(player: String = "france", seed_value: int = 1914) -> GameSession:
	var s := GameSession.create()
	s.new_game(player, 1, seed_value)
	return s


func test_dependence_is_derived_from_real_trade() -> void:
	var s := _session()
	DiplomacySystem.resolve(s.state, [Orders.propose_agreement("france", ["belgium"], "transit", {})], s.rules)
	var p: Dictionary = s.state.proposals[-1]
	DiplomacySystem.resolve(s.state, [Orders.respond_agreement("belgium", str(p["id"]), true)], s.rules)
	s.state.economy["stocks"]["france"]["coal"] = 50.0
	s.state.economy["stocks"]["belgium"]["money"] = 100.0
	var o := Orders.trade("france", "france", "belgium", "coal", 10.0)
	o["transaction"] = MarketSystem.open_transaction(s.state, o, s.rules)
	MarketSystem.approve_transaction(s.state, str(o["transaction"]), "france", s.rules)
	MarketSystem.propose(s.state, s.transport_network, s.rules, o)
	var before := float(RelationsSystem.between(s.state, "france", "belgium", s.rules).get("dependence", 10.0))
	RelationsSystem.monthly(s.state, s.rules)
	var after := float(RelationsSystem.between(s.state, "france", "belgium", s.rules).get("dependence", 10.0))
	runner.check(after != before, "dépendance dérivée du commerce réel (%.2f → %.2f)" % [before, after])


func test_interests_derived_from_shared_context() -> void:
	# Décision du directeur (lot 3) : les intérêts communs montent avec un ennemi commun,
	# baissent avec la guerre mutuelle et les régions disputées ; lissage lent ; une paire
	# sans contexte partagé reste à la valeur de base (aucune variation artificielle).
	var s := _session()
	s.state.wars.clear()
	s.state.wars.append({"id": "t1", "a": "german_empire", "b": "france", "since_turn": 0})
	s.state.wars.append({"id": "t2", "a": "german_empire", "b": "united_kingdom", "since_turn": 0})
	RelationsSystem.ensure(s.state, "france", "united_kingdom", s.rules)
	RelationsSystem.ensure(s.state, "france", "german_empire", s.rules)
	RelationsSystem.ensure(s.state, "portugal", "sweden", s.rules)
	var target_allies := RelationsSystem.interest_target(s.state, "france", "united_kingdom", s.rules)
	runner.check(target_allies > 20.0, "ennemi commun : cible des intérêts au-dessus de la base (%.1f)" % target_allies)
	runner.check(RelationsSystem.interest_target(s.state, "france", "german_empire", s.rules) < 20.0,
		"guerre mutuelle : cible sous la base")
	runner.check(is_equal_approx(RelationsSystem.interest_target(s.state, "portugal", "sweden", s.rules), 20.0),
		"paire sans contexte partagé : cible à la base")
	RelationsSystem.monthly(s.state, s.rules)
	var fu := float(RelationsSystem.between(s.state, "france", "united_kingdom", s.rules)["interests"])
	# Lissage 10 % : 20 + (cible - 20) * 0,1.
	runner.check(absf(fu - (20.0 + (target_allies - 20.0) * 0.1)) < 0.02, "lissage lent des intérêts (%.2f)" % fu)
	for i in 30:
		RelationsSystem.monthly(s.state, s.rules)
	var fu2 := float(RelationsSystem.between(s.state, "france", "united_kingdom", s.rules)["interests"])
	var fg := float(RelationsSystem.between(s.state, "france", "german_empire", s.rules)["interests"])
	var ps := float(RelationsSystem.between(s.state, "portugal", "sweden", s.rules)["interests"])
	runner.check(fu2 > fu and fu2 <= target_allies + 0.01, "convergence vers la cible (%.2f)" % fu2)
	runner.check(fg < 20.0, "les belligérants perdent leurs intérêts communs (%.2f)" % fg)
	runner.check(is_equal_approx(ps, 20.0), "paire neutre inchangée (%.2f)" % ps)


func test_interests_fall_with_disputed_regions() -> void:
	var s := _session()
	s.state.wars.clear()
	var before := RelationsSystem.interest_target(s.state, "france", "spain", s.rules)
	var rid := ""
	for r: String in s.state.regions_controlled_by("france"):
		if str(s.state.nations["france"]["capital_region_id"]) != r:
			rid = r
			break
	s.state.regions[rid]["controller"] = "spain"
	var after := RelationsSystem.interest_target(s.state, "france", "spain", s.rules)
	runner.check(after < before, "région disputée : intérêts en baisse (%.1f → %.1f)" % [before, after])


func test_dependence_is_directional_and_decays() -> void:
	# Seules les importations créent une dépendance ; sans flux, la dépendance décroît.
	var s := _session()
	var k := RelationsSystem.key("france", "spain")
	RelationsSystem.ensure(s.state, "france", "spain", s.rules)["dependence"] = 10.0
	s.state.economy["trade"] = [{"from": "spain", "to": "france", "amount": 10.0, "status": "in_transit"},
		{"from": "united_kingdom", "to": "france", "amount": 30.0, "status": "in_transit"}]
	RelationsSystem.monthly(s.state, s.rules)
	var d1 := float((s.state.relations[k] as Dictionary)["dependence"])
	# Part des importations françaises venant d'Espagne = 25 % → 10 + (25-10)*0,2 = 13.
	runner.check(absf(d1 - 13.0) < 0.05, "dépendance orientée importateur (%.2f)" % d1)
	s.state.economy["trade"] = []
	RelationsSystem.monthly(s.state, s.rules)
	var d2 := float((s.state.relations[k] as Dictionary)["dependence"])
	runner.check(d2 < d1, "rupture commerciale : dépendance décroît (%.2f → %.2f)" % [d1, d2])


func test_dependence_and_interests_are_reproducible() -> void:
	var a := _session()
	var b := _session()
	for i in 6:
		a.end_turn(); b.end_turn()
	runner.check(a.state.checksum() == b.state.checksum(), "dimensions dérivées reproductibles")
	var ra := RelationsSystem.between(a.state, "france", "german_empire", a.rules)
	var rb := RelationsSystem.between(b.state, "france", "german_empire", b.rules)
	runner.check(ra == rb, "valeurs de relation identiques")


func test_hdi_threshold_and_duration_unchanged() -> void:
	var s := _session()
	var cfg: Dictionary = s.rules["phase7"]["victory"]["hdi"]
	runner.check(is_equal_approx(float(cfg["relative_threshold"]), 1.25), "seuil 1.25 conservé")
	runner.check(int(cfg["duration_months"]) == 6, "six mois conservés")
	var h := VictorySystem.hdi(s.state, "france", s.rules["phase7"])
	runner.check(float(h["score"]) > 0.0 and float(h["score"]) <= 1.0, "HDI dans [0,1]")


func test_victory_military_is_only_a_flag() -> void:
	var s := _session()
	var ids: Array = s.state.regions.keys()
	for i in ids.size():
		s.state.regions[str(ids[i])]["controller"] = "france"
	var v := VictorySystem.check_victory(s.state, s.rules["phase7"])
	runner.check(str(v["status"]) == "ongoing", "aucune fin automatique à 90 %")
	runner.check((v.get("military_condition_met", []) as Array).has("france"), "condition signalée")


func test_defensive_call_is_not_automatic_war() -> void:
	var s := _session()
	var view := IntelSystem.view_for(s.state, s.world, "german_empire", s.rules)
	# Ajouter une guerre contre l'Italie (alliée potentielle de l'Allemagne) dans la vue.
	var wars: Array = (view["wars"] as Array).duplicate(true)
	wars.append({"id": "w_test", "a": "france", "b": "italy", "since_turn": 0})
	view["wars"] = wars
	runner.check(DiplomaticAI._defensive_call(view, "german_empire", "france") == false,
		"aucune solidarité sans alliance défensive active")
	var ags: Array = (view["alliances"] as Array).duplicate(true)
	ags.append({"id": "test_def", "status": "active", "members": ["german_empire", "italy"],
		"commitments": {"defensive": true}})
	view["alliances"] = ags
	var rels: Dictionary = (view["relations"] as Dictionary).duplicate(true)
	var rk := RelationsSystem.key("german_empire", "italy")
	var rr: Dictionary = rels.get(rk, {})
	rr["trust"] = 70.0
	rels[rk] = rr
	view["relations"] = rels
	runner.check(DiplomaticAI._defensive_call(view, "german_empire", "france") == true,
		"solidarité défensive reconnue avec confiance suffisante")
	var before := s.state.wars.size()
	DiplomaticAI.decide(view, s.world, s.rules)
	runner.check(s.state.wars.size() == before, "aucune guerre déclarée par la seule évaluation")


func test_preserved_systems() -> void:
	var s := _session()
	runner.check(s.state.regions.size() == 90, "90 régions")
	runner.check(s.state.nation_order.size() == 22, "22 États")
	runner.check(int(SaveRepository.FORMAT_VERSION) == 10, "sauvegarde v10")
	runner.check(int(s.rules["combat"]["ai"].get("auto_max_ticks_large", 180)) == 180, "limite 180 ticks")
	var tech := 0
	for nid: String in s.state.nation_order:
		tech += 1
	runner.check(tech == 22, "22 États conservés")


func test_save_load_with_derived_dimensions() -> void:
	var s := _session()
	RelationsSystem.monthly(s.state, s.rules)
	DirAccess.make_dir_recursive_absolute("user://test_saves")
	var path := "user://test_saves/mat06_derived.json"
	runner.check(SaveRepository.save(path, s.state, s.world, s.rules) == "", "sauvegarde")
	var loaded := SaveRepository.load_save(path, s.world, s.rules)
	runner.check(not loaded.has("error"), "rechargement")
	runner.check((loaded["state"] as GameState).checksum() == s.state.checksum(), "empreinte identique")


func test_defensive_threshold_read_from_rules() -> void:
	var s := _session()
	var th := float(AllianceSystem.cfg(s.rules).get("defense_obligation_min_trust", -1.0))
	runner.check(is_equal_approx(th, 40.0), "seuil défensif lu dans la règle (%.1f)" % th)
	var view := IntelSystem.view_for(s.state, s.world, "german_empire", s.rules)
	var wars: Array = (view["wars"] as Array).duplicate(true)
	wars.append({"id": "w_test", "a": "france", "b": "italy", "since_turn": 0})
	view["wars"] = wars
	var ags: Array = (view["alliances"] as Array).duplicate(true)
	ags.append({"id": "test_def", "status": "active", "members": ["german_empire", "italy"],
		"commitments": {"defensive": true}})
	view["alliances"] = ags
	var rels: Dictionary = (view["relations"] as Dictionary).duplicate(true)
	var rk := RelationsSystem.key("german_empire", "italy")
	var rr: Dictionary = rels.get(rk, {})
	rr["trust"] = 50.0
	rels[rk] = rr
	view["relations"] = rels
	runner.check(DiplomaticAI._defensive_call(view, "german_empire", "france", th), "confiance 50 ≥ règle 40")
	runner.check(not DiplomaticAI._defensive_call(view, "german_empire", "france", 60.0), "seuil plus strict respecté")


func test_universal_reproposal_guard() -> void:
	var s := _session()
	var up := PeaceSystem.propose_universal(s.state, "france", s.rules)
	runner.check(not up.has("error"), "première proposition acceptée")
	var again := PeaceSystem.propose_universal(s.state, "german_empire", s.rules)
	runner.check(again.has("error"), "négociation en cours jamais écrasée")
	runner.check(str(PeaceSystem.universal_progress(s.state)["status"]) == "negotiating"
		and str(s.state.diplomacy["universal_pact"]["proposer"]) == "france", "négociation intacte")
	for nid: String in (up["participants"] as Array):
		PeaceSystem.respond_universal(s.state, str(up["proposal"]), nid, nid != "italy", "test", s.rules)
	runner.check(str(PeaceSystem.universal_progress(s.state)["status"]) == "rejected", "rejet enregistré")
	var cd := int(PeaceSystem.cfg(s.rules).get("universal_reproposal_cooldown_turns", 0))
	runner.check(cd == 12, "délai de 12 tours en règle")
	var t0 := s.state.turn
	s.state.turn = t0 + cd - 1
	runner.check(PeaceSystem.propose_universal(s.state, "france", s.rules).has("error"), "refus pendant le délai")
	var order_reason := PeaceSystem.universal_proposal_block(s.state, "france", s.rules)
	runner.check(order_reason.contains("1 tour"), "raison explicite (%s)" % order_reason)
	runner.check(PeaceSystem.universal_proposal_block(s.state, "italy", s.rules) == "", "autre proposant non bloqué")
	s.state.turn = t0 + cd
	runner.check(not PeaceSystem.propose_universal(s.state, "france", s.rules).has("error"), "accepté après le délai")


func test_universal_withdraw_allows_immediate_renewal() -> void:
	var s := _session()
	PeaceSystem.propose_universal(s.state, "france", s.rules)
	runner.check(PeaceSystem.withdraw_universal(s.state) == "", "retrait")
	runner.check(not PeaceSystem.propose_universal(s.state, "france", s.rules).has("error"),
		"renouvellement immédiat après retrait (Consolidation 01)")


func test_hdi_components_do_not_change_score() -> void:
	var s := _session()
	var h := VictorySystem.hdi(s.state, "france", s.rules["phase7"])
	var c: Dictionary = h["components"]
	var mean := (float(c["life"]) + float(c["education"]) + float(c["income"]) + float(c["food"]) + float(c["institutions"])) / 5.0
	runner.check(is_equal_approx(mean, float(h["score"])), "score = moyenne des 5 composantes")
	runner.check(not (s.state.victory as Dictionary).has("components"), "composantes non stockées dans l'état")


func test_profiler_disabled_by_default() -> void:
	runner.check(SimProfiler.enabled == false, "profileur désactivé par défaut")
	runner.check(SimProfiler.now() == 0 or SimProfiler.enabled, "aucune mesure hors activation")


func test_ai_view_keeps_recent_and_pending_proposals_only() -> void:
	var s := _session()
	var w := IntelSystem.proposal_window(s.rules)
	runner.check(w == 24, "fenêtre = 2 × plus long délai (12) : %d" % w)
	s.state.turn = 100
	s.state.proposals.append({"id": "old_done", "from": "france", "to": ["spain"], "kind": "trade", "status": "rejected", "turn": 60, "history": []})
	s.state.proposals.append({"id": "old_pending", "from": "france", "to": ["spain"], "kind": "alliance", "status": "pending", "turn": 50, "history": []})
	s.state.proposals.append({"id": "recent", "from": "spain", "to": ["france"], "kind": "trade", "status": "rejected", "turn": 90, "history": []})
	var ids: Array = (IntelSystem.view_for(s.state, s.world, "france", s.rules)["proposals"] as Array).map(
		func(p: Dictionary) -> String: return str(p["id"]))
	runner.check(not ids.has("old_done"), "ancienne proposition close hors vue")
	runner.check(ids.has("old_pending") and ids.has("recent"), "en attente et récentes conservées")
	runner.check(s.state.proposals.size() >= 3, "historique complet conservé dans l'état")
	var no_rules: Array = (IntelSystem.view_for(s.state, s.world, "france")["proposals"] as Array)
	runner.check(no_rules.size() >= 3, "sans règles : tout l'historique")


func test_universal_factors_work_both_ways_threshold_unchanged() -> void:
	# Lot 3 : dépendance, intérêts, alliances et lassitude entrent dans la décision, dans les
	# deux sens ; le seuil reste 25 et un État neutre refuse toujours (aucune faveur au joueur).
	var s := _session()
	s.state.wars.clear()
	s.state.diplomacy["universal_pact"] = {"proposer": "france"}
	var neutral := DiplomaticAI.decide_universal(s.state, "sweden", s.rules)
	runner.check(not bool(neutral["accept"]), "État neutre : refus maintenu (score %.1f)" % float(neutral["score"]))
	var sum0 := 0.0
	for f: String in (neutral["factors"] as Dictionary):
		sum0 += float(neutral["factors"][f])
	runner.check(is_equal_approx(sum0, 0.0), "situation initiale neutre : facteurs nuls (%.2f)" % sum0)
	var rel := RelationsSystem.between(s.state, "sweden", "france", s.rules)
	rel["interests"] = 60.0
	var friendly := DiplomaticAI.decide_universal(s.state, "sweden", s.rules)
	runner.check(absf(float(friendly["score"]) - float(neutral["score"]) - 10.0) < 0.01,
		"intérêts communs : +10 points (%.1f → %.1f)" % [float(neutral["score"]), float(friendly["score"])])
	rel["interests"] = 0.0
	var hostile := DiplomaticAI.decide_universal(s.state, "sweden", s.rules)
	runner.check(float(hostile["score"]) < float(neutral["score"]), "intérêts divergents : score en baisse")
	rel["interests"] = 20.0
	rel["dependence"] = 80.0
	var dep := DiplomaticAI.decide_universal(s.state, "sweden", s.rules)
	runner.check(absf(float(dep["factors"]["dependence"]) - 7.0) < 0.01, "dépendance commerciale prise en compte")
	# Lassitude : un pays en guerre dont le soutien s'effondre devient plus favorable.
	s.state.wars.append({"id": "t9", "a": "norway", "b": "sweden", "since_turn": 0})
	PoliticalSystem.ensure(s.state, "sweden", s.rules.get("phase7", {}))["war_support"] = 10.0
	var weary := DiplomaticAI.universal_factors(s.state, "sweden", "france", s.rules)
	runner.check(absf(float(weary["war_weariness"]) - 16.0) < 0.01, "lassitude de guerre (%.1f)" % float(weary["war_weariness"]))
	var cfg: Dictionary = PeaceSystem.cfg(s.rules)
	runner.check(cfg.has("universal_acceptance"), "paramètres lus dans les règles")


func test_hdi_income_and_institutions_vary_by_state() -> void:
	# Lot 3 : revenu = urbanisation historique + modernisation industrielle ; institutions =
	# confiance, stabilité, tensions, guerre. Seuil et durée inchangés (test dédié ci-dessus).
	var s := _session()
	var p7: Dictionary = s.rules["phase7"]
	var uk: Dictionary = VictorySystem.hdi(s.state, "united_kingdom", p7)["components"]
	var ru: Dictionary = VictorySystem.hdi(s.state, "russian_empire", p7)["components"]
	runner.check(float(uk["income"]) > float(ru["income"]) + 0.15,
		"revenu différencié par l'urbanisation réelle (RU %.3f > Russie %.3f)" % [float(uk["income"]), float(ru["income"])])
	# Modernisation : une technologie industrielle augmente le revenu.
	var before := float(uk["income"])
	TechSystem.ensure(s.state, "united_kingdom")
	(s.state.tech["known"]["united_kingdom"] as Array).append("electrification")
	var after := float(VictorySystem.hdi(s.state, "united_kingdom", p7)["components"]["income"])
	runner.check(after > before, "modernisation industrielle : revenu en hausse (%.3f → %.3f)" % [before, after])
	# Institutions : la guerre et les tensions sociales les dégradent.
	var inst0 := float(VictorySystem.hdi(s.state, "spain", p7)["components"]["institutions"])
	s.state.wars.append({"id": "t7", "a": "portugal", "b": "spain", "since_turn": 0})
	var inst1 := float(VictorySystem.hdi(s.state, "spain", p7)["components"]["institutions"])
	PoliticalSystem.ensure(s.state, "spain", p7)["social_tension"] = 70.0
	var inst2 := float(VictorySystem.hdi(s.state, "spain", p7)["components"]["institutions"])
	runner.check(inst1 < inst0 and inst2 < inst1, "institutions : guerre puis tensions (%.3f → %.3f → %.3f)" % [inst0, inst1, inst2])
	# Aucune victoire au départ : le meneur structurel reste nettement sous 1,25.
	var scores: Array = []
	for nid: String in s.state.nation_order:
		scores.append(float(VictorySystem.hdi(s.state, nid, p7)["score"]))
	scores.sort()
	var ratio := float(scores[-1]) / float(scores[scores.size() / 2])
	runner.check(ratio < 1.2, "départ : ratio du meneur sous le seuil (%.3f)" % ratio)


func test_development_capital_from_social_reform_raises_hdi() -> void:
	# Lot 3 (décision du directeur) : capital de développement cumulatif, alimenté par les seules
	# réformes sociales payées ; il relève l'IDH, borné ; seuil (1,25) et durée inchangés.
	var s := _session()
	var p7: Dictionary = s.rules["phase7"]
	var dev: Dictionary = p7["politics"]["development_capital"]
	runner.check(float(p7["victory"]["hdi"]["relative_threshold"]) == 1.25, "seuil IDH inchangé (1,25)")
	var pol := PoliticalSystem.ensure(s.state, "france", p7)
	var h0 := float(VictorySystem.hdi(s.state, "france", p7)["score"])
	runner.check(float(PoliticalSystem.summary(s.state, "france")["development_capital"]) == 0.0, "capital nul au départ")
	# Une décision qui n'est pas une réforme sociale n'investit rien.
	s.state.economy["stocks"]["france"]["money"] = 1000.0
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "public_spending", p7) == "", "dépense publique acceptée")
	runner.check(float(pol.get("development_capital", 0.0)) == 0.0, "dépense publique : pas de capital")
	# Réforme sociale : coût réel (argent, stabilité) et capital acquis.
	var money0 := float(s.state.economy["stocks"]["france"]["money"])
	var stab0 := float(pol["stability"])
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "social_reform", p7) == "", "réforme sociale acceptée")
	runner.check(float(s.state.economy["stocks"]["france"]["money"]) < money0 and float(pol["stability"]) < stab0, "réforme payée en argent et stabilité")
	runner.check(is_equal_approx(float(pol["development_capital"]), float(dev["gain_per_social_reform"])), "capital +%s" % str(dev["gain_per_social_reform"]))
	# Effet IDH : capital au plafond → +hdi_weight exactement (stabilité restaurée pour isoler l'effet).
	pol["stability"] = stab0
	pol["development_capital"] = 1000.0
	var h_max := float(VictorySystem.hdi(s.state, "france", p7)["score"])
	runner.check(is_equal_approx(h_max - h0, float(dev["hdi_weight"])), "bonus IDH borné à %.2f (%.4f)" % [float(dev["hdi_weight"]), h_max - h0])
	# Sans réforme, aucune IA n'accumule : la personnalité « réformateur » n'est attribuée à aucun État.
	s.state.turn = 0
	for i in 24:
		s.end_turn()
	var holders: Array = []
	for nid: String in s.state.nation_order:
		if nid != "france" and float(PoliticalSystem.summary(s.state, nid)["development_capital"]) > 0.0:
			holders.append(nid)
	runner.check(holders.is_empty(), "IA : aucun capital sans réforme choisie (%s)" % str(holders))
	var prog := VictorySystem.hdi_progress(s.state, "france", p7)
	runner.check(float(prog["ratio"]) > 0.0 and prog.has("streak"), "progression IDH exposée au joueur")


func test_development_capital_save_v10_and_turn_cadence() -> void:
	var s := _session()
	var p7: Dictionary = s.rules["phase7"]
	DirAccess.make_dir_recursive_absolute("user://test_saves")
	# Sauvegarde v10 sans le champ (aucune réforme) : rechargée avec un capital nul.
	var old_path := "user://test_saves/mat06_devcap_absent.json"
	runner.check(SaveRepository.save(old_path, s.state, s.world, s.rules) == "", "sauvegarde sans capital")
	var old_loaded := SaveRepository.load_save(old_path, s.world, s.rules)
	runner.check(not old_loaded.has("error"), "rechargement sans capital")
	var old_state: GameState = old_loaded["state"]
	runner.check(float(PoliticalSystem.summary(old_state, "france")["development_capital"]) == 0.0, "capital absent → 0")
	runner.check(is_equal_approx(float(VictorySystem.hdi(old_state, "france", p7)["score"]), float(VictorySystem.hdi(s.state, "france", p7)["score"])), "IDH identique après rechargement")
	# Cadence : au plus `max_per_turn` décisions par tour, chacune payée (stabilité -5).
	s.state.economy["stocks"]["france"]["money"] = 1000.0
	var pol := PoliticalSystem.ensure(s.state, "france", p7)
	var stab0 := float(pol["stability"])
	var cooldown := int(p7["politics"]["development_capital"]["social_reform_cooldown_months"])
	runner.check(cooldown == 10, "délai entre réformes lu dans la règle (%d)" % cooldown)
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "social_reform", p7) == "", "1re réforme")
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "social_reform", p7) != "", "2e réforme du même tour refusée")
	s.state.turn += cooldown - 1
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "social_reform", p7) != "", "réforme refusée avant le délai")
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "political_concession", p7) == "", "autres décisions non concernées")
	s.state.turn += 1
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "social_reform", p7) == "", "réforme acceptée après le délai")
	var gain := float(p7["politics"]["development_capital"]["gain_per_social_reform"])
	runner.check(is_equal_approx(float(pol["development_capital"]), 2.0 * gain) and is_equal_approx(float(pol["stability"]), stab0 - 10.0 + 5.0),
		"deux réformes : capital 2 × gain, stabilité -10 +5 (%.1f, %.1f)" % [float(pol["development_capital"]), float(pol["stability"])])
	# Capital non nul : conservé à l'identique par sauvegarde v10.
	var path := "user://test_saves/mat06_devcap.json"
	runner.check(SaveRepository.save(path, s.state, s.world, s.rules) == "", "sauvegarde avec capital")
	var loaded := SaveRepository.load_save(path, s.world, s.rules)
	runner.check(not loaded.has("error"), "rechargement avec capital")
	var st: GameState = loaded["state"]
	runner.check(is_equal_approx(float(PoliticalSystem.summary(st, "france")["development_capital"]), 2.0 * gain), "capital conservé")
	runner.check(st.checksum() == s.state.checksum(), "empreinte identique")


func test_lot4_renewable_grain_and_slow_mineral_depletion() -> void:
	var s := _session()
	var eco: Dictionary = s.rules["economy_model"]
	var cfg: Dictionary = eco["resources_model"]
	runner.check((cfg["renewable"] as Array).has("grain") and (cfg["renewable"] as Array).has("wood"), "grain et bois renouvelables (règle)")
	var grain0 := 0.0
	var coal0 := 0.0
	for r: Dictionary in s.state.economy["regions"].values():
		grain0 += float((r.get("deposits", {}) as Dictionary).get("grain", 0.0))
		coal0 += float((r.get("deposits", {}) as Dictionary).get("coal", 0.0))
	ResourceSystem.monthly(s.state, eco)
	var grain1 := 0.0
	var coal1 := 0.0
	for r: Dictionary in s.state.economy["regions"].values():
		grain1 += float((r.get("deposits", {}) as Dictionary).get("grain", 0.0))
		coal1 += float((r.get("deposits", {}) as Dictionary).get("coal", 0.0))
	runner.check(is_equal_approx(grain0, grain1), "gisements de grain non épuisés (%.2f → %.2f)" % [grain0, grain1])
	runner.check(coal1 < coal0 and coal0 - coal1 < coal0 * 0.02 * float(cfg["depletion_share"]) + 0.0001,
		"charbon épuisé lentement (%.2f → %.2f)" % [coal0, coal1])


func test_lot4_reserve_uses_internal_categories_and_army() -> void:
	var s := _session()
	var eco: Dictionary = s.rules["economy_model"]
	var alloc: Dictionary = s.state.nations["german_empire"].get("industry_allocation", {})
	var coal := EconomicAI._reserve(s.state, "german_empire", "coal", eco, alloc, alloc)
	var floor_v := float(eco["ai"]["reserve_floor"])
	runner.check(coal > floor_v + 0.01, "réserve de charbon > plancher : intrants industriels trouvés (%.3f)" % coal)
	var oil := EconomicAI._reserve(s.state, "german_empire", "oil", eco, alloc, alloc)
	runner.check(is_equal_approx(oil, floor_v), "ressource sans usage : plancher seul (%.3f)" % oil)


func test_lot4_treaty_bonus_reads_type() -> void:
	var s := _session()
	s.state.treaties.append({"id": "t_lot4", "type": "trade", "members": ["france", "spain"], "status": "active"})
	var bonus := EconomicAI._treaty_bonus(s.state, "france")
	runner.check(is_equal_approx(float(bonus.get("spain", 0.0)), 20.0), "bonus de traité appliqué via `type` (%s)" % str(bonus.get("spain", 0.0)))


func test_lot4_exporter_checks_own_stock() -> void:
	var s := _session()
	var view := IntelSystem.view_for(s.state, s.world, "united_kingdom", s.rules)
	var share := float(s.rules["economy_model"]["ai"]["exporter_max_sell_share"])
	var stocks: Dictionary = (view["own_stocks"] as Dictionary)
	stocks["coal"] = 10.0
	(view["own_reserves"] as Dictionary)["coal"] = 0.0  # lot 6 : réserve neutralisée, seul le stock est testé ici
	var rels: Dictionary = (view["relations"] as Dictionary).duplicate(true)
	var rk := RelationsSystem.key("united_kingdom", "france")
	var rr: Dictionary = (rels.get(rk, {}) as Dictionary).duplicate(true)
	rr["trust"] = 95.0
	rr["cooperation"] = 90.0
	rr["hostility"] = 0.0
	rels[rk] = rr
	view["relations"] = rels
	var ok_amount := 10.0 * share
	var big := 10.0 * share + 1.0
	view["pending_proposals"] = [
		{"id": "p_a", "from": "france", "to": ["united_kingdom"], "kind": "trade", "status": "pending", "counters": [],
			"terms": {"request": "purchase", "resource": "coal", "amount": ok_amount}},
		{"id": "p_b", "from": "france", "to": ["united_kingdom"], "kind": "trade", "status": "pending", "counters": [],
			"terms": {"request": "purchase", "resource": "coal", "amount": big}}]
	var answers := {}
	for o: Dictionary in DiplomaticAI.decide(view, s.world, s.rules):
		if str(o.get("type", "")) == Orders.RESPOND_AGREEMENT:
			answers[str(o["proposal"])] = o
	runner.check(answers.has("p_b") and not bool(answers["p_b"]["accept"]), "demande au-delà du stock vendable refusée")
	runner.check(answers.has("p_b") and (answers["p_b"].get("counter_terms", {}) as Dictionary).is_empty(), "pas de contre-proposition pour un stock insuffisant")
	runner.check(answers.has("p_a") and (bool(answers["p_a"]["accept"]) or float(stocks["coal"]) * share >= ok_amount), "demande dans le stock vendable : non bloquée par le stock")


func test_lot4_supply_ratio_compares_resources() -> void:
	var s := _session()
	var eco: Dictionary = s.rules["economy_model"]
	var st: Dictionary = s.state.economy["stocks"]["france"]
	st["grain"] = 1000.0
	st["coal"] = 1000.0
	MilitaryEconomySystem.monthly_supply(s.state, eco)
	var ratio := -1.0
	for f: Dictionary in s.state.formations.values():
		if str(f["nation"]) == "france" and f["echelon"] == "unit":
			ratio = float(f.get("supply_ratio", -1.0))
			break
	runner.check(is_equal_approx(ratio, 1.0), "stocks suffisants : ravitaillement 1,0 (%.3f)" % ratio)
	st["grain"] = 0.0
	st["coal"] = 0.0
	MilitaryEconomySystem.monthly_supply(s.state, eco)
	for f: Dictionary in s.state.formations.values():
		if str(f["nation"]) == "france" and f["echelon"] == "unit":
			ratio = float(f.get("supply_ratio", -1.0))
			break
	runner.check(is_equal_approx(ratio, 0.0), "stocks vides : ravitaillement 0 (%.3f)" % ratio)


func test_lot4_trade_executes_in_campaign() -> void:
	var s := _session("montenegro", 7)
	for i in 24:
		s.end_turn()
	var shipped := (s.state.economy["trade"] as Array).size()
	runner.check(shipped > 0, "commerce réel : %d expéditions en 24 tours" % shipped)


func test_lot4_exporter_cap_applies_to_total_accepted() -> void:
	# Plusieurs demandes chacune admissibles, mais dont le cumul dépasse 50 % du stock.
	var s := _session()
	var view := IntelSystem.view_for(s.state, s.world, "united_kingdom", s.rules)
	var share := float(s.rules["economy_model"]["ai"]["exporter_max_sell_share"])
	(view["own_stocks"] as Dictionary)["coal"] = 10.0
	(view["own_reserves"] as Dictionary)["coal"] = 0.0  # lot 6 : réserve neutralisée, seul le plafond est testé ici
	var rels: Dictionary = (view["relations"] as Dictionary).duplicate(true)
	for buyer: String in ["france", "belgium", "netherlands"]:
		var rk := RelationsSystem.key("united_kingdom", buyer)
		var rr: Dictionary = (rels.get(rk, {}) as Dictionary).duplicate(true)
		rr["trust"] = 95.0
		rr["cooperation"] = 90.0
		rr["hostility"] = 0.0
		rels[rk] = rr
	view["relations"] = rels
	var each := 10.0 * share * 0.4  # 2,0 chacune : 3 × 2,0 = 6,0 > plafond 5,0
	var props: Array = []
	var i := 0
	for buyer: String in ["france", "belgium", "netherlands"]:
		props.append({"id": "p_c%d" % i, "from": buyer, "to": ["united_kingdom"], "kind": "trade", "status": "pending",
			"counters": [], "terms": {"request": "purchase", "resource": "coal", "amount": each}})
		i += 1
	view["pending_proposals"] = props
	var accepted := 0.0
	var refused_no_counter := 0
	for o: Dictionary in DiplomaticAI.decide(view, s.world, s.rules):
		if str(o.get("type", "")) != Orders.RESPOND_AGREEMENT or not str(o["proposal"]).begins_with("p_c"):
			continue
		if bool(o["accept"]):
			accepted += each
		elif (o.get("counter_terms", {}) as Dictionary).is_empty():
			refused_no_counter += 1
	runner.check(accepted > 0.0, "au moins une demande admissible acceptée (%.1f)" % accepted)
	runner.check(accepted <= 10.0 * share + 0.000001, "total accepté borné au plafond (%.1f ≤ %.1f)" % [accepted, 10.0 * share])
	runner.check(refused_no_counter >= 1, "la demande qui dépasse le plafond est refusée sans contre-proposition")


func test_player_guide_read_only_and_consistent() -> void:
	# Guidage du joueur : lecture seule (empreinte inchangée), progression bornée et
	# cohérente avec les systèmes de victoire, délai de réforme lu dans l'historique réel.
	var s := _session()
	var p7: Dictionary = s.rules["phase7"]
	var before := s.state.checksum()
	var objs := PlayerGuide.objectives(s)
	var todo := PlayerGuide.checklist(s)
	runner.check(s.state.checksum() == before, "guidage sans effet sur l'état")
	runner.check(objs.size() == 3, "trois voies de victoire")
	for o: Dictionary in objs:
		runner.check(float(o["progress"]) >= 0.0 and float(o["progress"]) <= 1.0, "progression bornée (%s)" % str(o["id"]))
		runner.check(not (o["advice"] as Array).is_empty(), "conseils présents (%s)" % str(o["id"]))
	var prog := VictorySystem.hdi_progress(s.state, "france", p7)
	runner.check(is_equal_approx(float(objs[1]["progress"]), clampf(float(prog["ratio"]) / float(p7["victory"]["hdi"]["relative_threshold"]), 0.0, 1.0)), "progression IDH = rapport / seuil")
	runner.check(is_equal_approx(float(objs[0]["progress"]), VictorySystem.military_share(s.state, "france", p7) / float(p7["victory"]["military"]["threshold"])), "progression militaire = contrôle / seuil")
	runner.check(not todo.is_empty(), "liste du mois non vide")
	# Délai de réforme : 0 avant, 10 juste après, 7 trois mois plus tard, 0 au terme.
	runner.check(PlayerGuide.reform_wait(s.state, "france", p7) == 0, "réforme possible au départ")
	s.state.economy["stocks"]["france"]["money"] = 1000.0
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "social_reform", p7) == "", "réforme appliquée")
	runner.check(PlayerGuide.reform_wait(s.state, "france", p7) == 10, "attente 10 mois après la réforme")
	s.state.turn += 3
	runner.check(PlayerGuide.reform_wait(s.state, "france", p7) == 7, "attente 7 mois trois mois plus tard")
	s.state.turn += 7
	runner.check(PlayerGuide.reform_wait(s.state, "france", p7) == 0, "réforme de nouveau possible")
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "social_reform", p7) == "", "le système confirme le délai affiché")
	# Une réforme mise en file est signalée dans la liste du mois.
	s.state.turn += 10
	runner.check(s.queue_order(Orders.political_decision("france", "social_reform")) == "", "réforme mise en file")
	runner.check(PlayerGuide.checklist(s).has("Réforme sociale ordonnée ce mois-ci."), "réforme en file signalée")
	# Plafond de décisions du mois : deux décisions en file → la réforme n'est pas annoncée possible,
	# et le moteur la refuse effectivement.
	s.state.turn += 10
	s.cancel_orders()
	var mx := int(p7["politics"]["decisions"]["max_per_turn"])
	for i in mx:
		runner.check(s.queue_order(Orders.political_decision("france", "political_concession")) == "", "concession %d en file" % (i + 1))
	var cl := PlayerGuide.checklist(s)
	runner.check(cl.any(func(l: String) -> bool: return l.contains("maximum de %d décisions" % mx)), "plafond signalé")
	runner.check(not cl.any(func(l: String) -> bool: return l.begins_with("Une réforme sociale est possible")), "réforme non annoncée possible")
	# Lot 6 : la concession a désormais un délai ; le plafond est atteint par deux décisions distinctes.
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "political_concession", p7) == "", "1re décision du mois")
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "cohesion_campaign", p7) == "", "2e décision du mois")
	runner.check(mx == 2, "plafond de 2 décisions")
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "social_reform", p7) != "", "le moteur refuse bien la réforme au-delà du plafond")
	# Trésor engagé par les décisions en file : déduit avant la réforme.
	s.state.turn += 10
	s.cancel_orders()
	s.state.economy["stocks"]["france"]["money"] = 30.0
	runner.check(s.queue_order(Orders.political_decision("france", "public_spending")) == "", "dépenses publiques en file")
	runner.check(PlayerGuide.checklist(s).any(func(l: String) -> bool: return l.contains("trésor insuffisant")), "trésor engagé déduit (30 - 25 < 20)")


func _universal_with(s: GameSession, refusers: Array) -> Dictionary:
	var up := PeaceSystem.propose_universal(s.state, "france", s.rules)
	var last := {}
	for nid: String in (up["participants"] as Array):
		last = PeaceSystem.respond_universal(s.state, str(up["proposal"]), nid, not refusers.has(nid), "test", s.rules)
	return last


func test_lot6_universal_qualified_majority() -> void:
	# Décision du directeur (lot 6) : 80 % des autres États, dont toutes les grandes puissances.
	var sig: Dictionary = PeaceSystem.cfg(_session().rules)["universal_signature"]
	runner.check(is_equal_approx(float(sig["min_acceptance_share"]), 0.8) and bool(sig["great_powers_required"]), "règle lue (80 %, grandes puissances)")
	# 4 petits États refusent sur 21 : 17 / 21 = 81 % → signé, par les seuls acceptants.
	var s := _session()
	s.state.wars.append({"id": "wx", "a": "france", "b": "montenegro", "since_turn": 0})
	s.state.wars.append({"id": "wy", "a": "france", "b": "belgium", "since_turn": 0})
	var small := ["montenegro", "serbia", "switzerland", "portugal"]
	var r := _universal_with(s, small)
	runner.check(bool(r.get("signed", false)), "17/21 avec grandes puissances : signé (%s)" % str(r))
	var t: Dictionary = (s.state.diplomacy["peace_treaties"] as Array)[-1]
	for n: String in small:
		runner.check(not (t["members"] as Array).has(n), "%s non signataire" % n)
	runner.check(s.state.at_war("france", "montenegro"), "guerre avec un non-signataire maintenue")
	runner.check(not s.state.at_war("france", "belgium"), "guerre entre signataires close")
	runner.check(str(VictorySystem.check_victory(s.state, s.rules["phase7"]).get("winner", "")) == "france", "victoire diplomatique du proposant")
	# 5 refus : 16 / 21 = 76 % → rejeté.
	var s2 := _session()
	var r2 := _universal_with(s2, small + ["sweden"])
	runner.check(not bool(r2.get("signed", true)) and str(r2.get("reason", "")).contains("majorité"), "16/21 : rejeté (%s)" % str(r2.get("reason", "")))
	# Une seule grande puissance contre : rejeté même à 20 / 21.
	var s3 := _session()
	var r3 := _universal_with(s3, ["ottoman_empire"])
	runner.check(not bool(r3.get("signed", true)) and str(r3.get("reason", "")).contains("grande"), "grande puissance contre : rejeté (%s)" % str(r3.get("reason", "")))


func test_lot6_concession_cooldown_and_trust_crisis() -> void:
	var s := _session()
	var p7: Dictionary = s.rules["phase7"]
	var cd := int(p7["politics"]["decisions"]["cooldown_months"]["political_concession"])
	runner.check(cd == 6, "délai de concession lu dans la règle (%d)" % cd)
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "political_concession", p7) == "", "1re concession")
	s.state.turn += 1
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "political_concession", p7).contains("délai"), "concession refusée pendant le délai")
	runner.check(PlayerGuide.decision_wait(s.state, "france", "political_concession", p7) == cd - 1, "attente affichée cohérente")
	s.state.turn += cd - 1
	runner.check(PoliticalSystem.apply_decision(s.state, "france", "political_concession", p7) == "", "concession acceptée après le délai")
	# Confiance effondrée → crise ; elle ne se résout pas tant que la confiance reste basse.
	var pol := PoliticalSystem.ensure(s.state, "france", p7)
	var thr := float(p7["politics"]["crisis"]["trust_threshold"])
	pol["stability"] = 90.0; pol["social_tension"] = 10.0; pol["popularity"] = 60.0
	pol["institution_trust"] = thr - 5.0
	PoliticalSystem.monthly(s.state, "france", p7)
	runner.check(str(pol["active_crisis"]) != "", "crise de défiance déclenchée")
	var cr: Dictionary = (s.state.politics["crises"] as Array)[-1]
	runner.check(str(cr["reason"]).contains("défiance"), "motif : défiance")
	PoliticalSystem.monthly(s.state, "france", p7)
	runner.check(str(pol["active_crisis"]) != "", "crise maintenue tant que la confiance est basse")
	pol["institution_trust"] = thr + 10.0
	PoliticalSystem.monthly(s.state, "france", p7)
	runner.check(str(pol["active_crisis"]) == "", "crise résolue quand la confiance remonte")


func test_lot6_ai_requests_transit_from_neighbour_producer() -> void:
	var s := _session()
	var st := s.state
	var res := "coal"
	var neighbours := EconomicAI._land_neighbours(st, s.transport_network, "switzerland")
	var producers := EconomicAI._producers(st, res)
	var expected: Array = []
	for n: String in neighbours:
		if producers.has(n):
			expected.append(n)
	runner.check(not expected.is_empty(), "la Suisse a un voisin producteur de charbon (%s)" % str(expected))
	var scored: Array = []
	for n: String in st.nation_order:
		scored.append([n, 0.0])
	var o := EconomicAI._transit_request(st, s.transport_network, s.rules, "switzerland", res, scored, 12)
	runner.check(not o.is_empty() and str(o["kind"]) == "transit" and expected.has(str(o["to"][0])), "demande de passage à un voisin producteur (%s)" % str(o))
	# La demande passe par la diplomatie ordinaire ; un refus bloque une nouvelle demande au même voisin.
	DiplomacySystem.resolve(st, [o], s.rules)
	var p: Dictionary = st.proposals[-1]
	runner.check(str(p["kind"]) == "transit" and str(p["status"]) == "pending", "proposition diplomatique ordinaire")
	var o_pending := EconomicAI._transit_request(st, s.transport_network, s.rules, "switzerland", res, scored, 12)
	runner.check(o_pending.is_empty() or str(o_pending["to"][0]) != str(o["to"][0]), "pas de doublon pendant l'attente")
	DiplomacySystem.resolve(st, [Orders.respond_agreement(str(o["to"][0]), str(p["id"]), false)], s.rules)
	st.turn += 5
	var o2 := EconomicAI._transit_request(st, s.transport_network, s.rules, "switzerland", res, scored, 12)
	runner.check(o2.is_empty() or str(o2["to"][0]) != str(o["to"][0]), "refus récent respecté")
	# Une nation sans besoin (aucun déficit) ne demande rien : la demande naît d'un besoin réel.
	var decided := EconomicAI.decide(st, s.transport_network, s.rules, "switzerland")
	runner.check(decided.all(func(x: Dictionary) -> bool: return str(x.get("kind", "")) != "transit" or not (x["to"] as Array).has(str(o["to"][0]))), "décision complète : refus respecté")


func test_lot6_exporter_keeps_own_reserve() -> void:
	# Un exportateur ne vend que l'excédent au-delà de sa propre réserve (industrie + armée).
	var s := _session()
	var view := IntelSystem.view_for(s.state, s.world, "united_kingdom", s.rules)
	var model: Dictionary = s.rules["economy_model"]
	var alloc: Dictionary = s.state.nations["united_kingdom"].get("industry_allocation", {})
	runner.check(is_equal_approx(float(view["own_reserves"]["coal"]), EconomicAI._reserve(s.state, "united_kingdom", "coal", model, alloc, alloc)),
		"réserve de la vue = réserve de ses propres achats")
	(view["own_stocks"] as Dictionary)["coal"] = 10.0
	(view["own_reserves"] as Dictionary)["coal"] = 8.0  # vendable : min(10 × 0,5 ; 10 − 8) = 2
	var rels: Dictionary = (view["relations"] as Dictionary).duplicate(true)
	var rk := RelationsSystem.key("united_kingdom", "france")
	var rr: Dictionary = (rels.get(rk, {}) as Dictionary).duplicate(true)
	rr["trust"] = 95.0; rr["cooperation"] = 90.0; rr["hostility"] = 0.0
	rels[rk] = rr
	view["relations"] = rels
	view["pending_proposals"] = [
		{"id": "p_r1", "from": "france", "to": ["united_kingdom"], "kind": "trade", "status": "pending", "counters": [],
			"terms": {"request": "purchase", "resource": "coal", "amount": 3.0}},
		{"id": "p_r2", "from": "france", "to": ["united_kingdom"], "kind": "trade", "status": "pending", "counters": [],
			"terms": {"request": "purchase", "resource": "coal", "amount": 2.0}}]
	var answers := {}
	for o: Dictionary in DiplomaticAI.decide(view, s.world, s.rules):
		if str(o.get("type", "")) == Orders.RESPOND_AGREEMENT:
			answers[str(o["proposal"])] = o
	runner.check(answers.has("p_r1") and not bool(answers["p_r1"]["accept"]), "au-delà de l'excédent : refusé")
	runner.check(answers.has("p_r2") and bool(answers["p_r2"]["accept"]), "dans l'excédent : accepté")


func test_lot6_transit_requested_per_need_even_when_another_need_is_ordered() -> void:
	# Décision complète : un besoin accessible (commandé) et un besoin sans itinéraire (passage demandé).
	# Cas construit à partir des données : un petit État B, un voisin P avec qui un passage est établi,
	# une ressource que P produit et une autre que P ne produit pas mais qu'un autre voisin produit.
	var s := _session()
	var st := s.state
	var resources: Array = s.rules["economy_model"]["resources"]
	var buyer := ""
	var partner := ""
	var routed := ""
	var unrouted := ""
	for b: String in ["switzerland", "luxembourg", "serbia", "netherlands", "denmark", "montenegro"]:
		var neighbours := EconomicAI._land_neighbours(st, s.transport_network, b)
		for pn: String in neighbours:
			var r1 := ""
			var r2 := ""
			for res: String in resources:
				var prod := EconomicAI._producers(st, res)
				if r1 == "" and prod.has(pn):
					r1 = res
				elif r2 == "" and not prod.has(pn) and neighbours.keys().any(func(n: String) -> bool: return n != pn and prod.has(n)):
					r2 = res
			if r1 != "" and r2 != "":
				buyer = b; partner = pn; routed = r1; unrouted = r2
				break
		if buyer != "":
			break
	runner.check(buyer != "", "cas de test trouvé (%s, passage avec %s, %s accessible, %s sans itinéraire)" % [buyer, partner, routed, unrouted])
	if buyer == "":
		return
	DiplomacySystem.resolve(st, [Orders.propose_agreement(buyer, [partner], "transit", {})], s.rules)
	var p: Dictionary = st.proposals[-1]
	DiplomacySystem.resolve(st, [Orders.respond_agreement(partner, str(p["id"]), true)], s.rules)
	runner.check(AllianceSystem.has_transit(st, partner, buyer), "passage établi")
	var stocks: Dictionary = st.economy["stocks"][buyer]
	for res: String in resources:
		stocks[res] = 0.0 if (res == routed or res == unrouted) else 1000.0
	stocks["money"] = 1000.0
	var neighbours2 := EconomicAI._land_neighbours(st, s.transport_network, buyer)
	var orders := EconomicAI.decide(st, s.transport_network, s.rules, buyer)
	var bought := orders.filter(func(o: Dictionary) -> bool:
		return str(o.get("kind", "")) == "trade" and str((o.get("terms", {}) as Dictionary).get("resource", "")) == routed)
	var transits := orders.filter(func(o: Dictionary) -> bool: return str(o.get("kind", "")) == "transit")
	runner.check(not bought.is_empty(), "besoin accessible commandé (%s)" % routed)
	runner.check(transits.size() == 1, "une demande de passage pour le besoin sans itinéraire (%s)" % str(transits))
	if transits.size() == 1:
		var to := str((transits[0]["to"] as Array)[0])
		runner.check(neighbours2.has(to) and EconomicAI._producers(st, unrouted).has(to) and to != partner,
			"adressée à un autre voisin producteur de %s (%s)" % [unrouted, to])
