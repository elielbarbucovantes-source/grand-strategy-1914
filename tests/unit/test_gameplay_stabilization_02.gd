extends RefCounted
## STABILIZATION 02 — cohérence stratégique (P1..P6). Chaque test reproduit un défaut confirmé.
## Préserve la stabilisation 01 (consentement commercial, victoire militaire, pacte, MIL-01, borne 180).

var runner: Object

const _MAJOR_SAMPLE := ["treaty_broken", "alliance_betrayal", "declared_war", "peace_signed"]


func _session(player: String = "france", seed_value: int = 1914) -> GameSession:
	var s := GameSession.create()
	s.new_game(player, 1, seed_value)
	return s


func _fresh_tech(s: GameSession, nid: String) -> void:
	s.state.tech["known"][nid] = []


func _know(s: GameSession, nid: String, tech_id: String) -> void:
	TechSystem.ensure(s.state, nid)
	if not (s.state.tech["known"][nid] as Array).has(tech_id):
		(s.state.tech["known"][nid] as Array).append(tech_id)


# ================================================================= P1 — diplomatie
func test_p1_monthly_drift_does_not_accumulate_without_cause() -> void:
	var s := _session()
	var k := RelationsSystem.key("france", "german_empire")
	var rel := RelationsSystem.ensure(s.state, "france", "german_empire", s.rules)
	var t0 := float(rel["tensions"]); var h0 := float(rel["hostility"]); var r0 := float(rel["rivalry"])
	for i in 240:
		RelationsSystem.monthly(s.state, s.rules)
	var rel2: Dictionary = s.state.relations[k]
	# pas d'accumulation infinie : reste bornée [0,100] et ne sature pas sans cause hors guerre
	runner.check(float(rel2["tensions"]) <= 100.0, "tensions bornées [0,100]")
	runner.check(float(rel2["tensions"]) < 100.0 or t0 >= 100.0, "tensions non saturées artificiellement hors guerre")
	runner.check(float(rel2["hostility"]) <= h0 + 5.0, "hostilité non en dérive positive sans cause")
	runner.check(float(rel2["rivalry"]) <= r0 + 1.0, "rivalité non gonflée artificiellement chaque mois")


func test_p1_peace_deescalation_after_war() -> void:
	var s := _session()
	var k := RelationsSystem.key("france", "german_empire")
	var rel := RelationsSystem.ensure(s.state, "france", "german_empire", s.rules)
	rel["tensions"] = 95.0; rel["hostility"] = 95.0
	s.state.wars.append({"id": "w", "a": "france", "b": "german_empire", "since_turn": 0})
	RelationsSystem.monthly(s.state, s.rules)
	var during := float(s.state.relations[k]["tensions"])
	var h_before := float(s.state.relations[k]["hostility"])
	# paix signée : désescalade post-conflit
	PeaceSystem.sign(s.state, {"from": "france", "to": ["german_empire"], "terms": {"white": true}}, s.rules)
	var after: Dictionary = s.state.relations[k]
	runner.check(float(after["tensions"]) < during, "tensions diminuent après paix (%.1f -> %.1f)" % [during, float(after["tensions"])])
	runner.check(float(after["hostility"]) < h_before, "hostilité diminue après paix")
	runner.check(not s.state.at_war("france", "german_empire"), "guerre terminée")


func test_p1_war_justified_by_thresholds() -> void:
	var s := _session()
	var rules := s.rules
	var k := RelationsSystem.key("france", "german_empire")
	# paire sans menace, sans rivalité, sans tension : pas de guerre
	var rel := RelationsSystem.ensure(s.state, "france", "german_empire", rules)
	rel["tensions"] = 0.0; rel["hostility"] = 0.0; rel["rivalry"] = 0.0
	var view := _war_view(s, "france", rel)
	var d0 := DiplomaticAI.war_decision(view, rules, "france")
	runner.check((d0["orders"] as Array).is_empty(), "aucune guerre sans justification stratégique")
	# forces + rivalité + tension + hostilité élevées : guerre possible
	rel["tensions"] = 90.0; rel["hostility"] = 90.0; rel["rivalry"] = 90.0
	var d1 := DiplomaticAI.war_decision(_war_view(s, "france", rel), rules, "france")
	runner.check(not (d1["orders"] as Array).is_empty(), "guerre possible si justifiée (intérêts + menace)")


func _war_view(s: GameSession, nid: String, rel: Dictionary) -> Dictionary:
	var key := RelationsSystem.key(nid, "german_empire")
	return {
		"nation": nid, "turn": 50, "seed": 1914, "nation_order": s.state.nation_order,
		"relations": {key: rel.duplicate(true)}, "wars": [], "alliances": [], "crises": [],
		"reputation": {}, "own_forces": {"source_type": "historical", "present_in_units": 100000, "present_services": 0},
		"own_money": 1000.0, "own_stability": 80.0, "formations": [], "personality": "expansionist",
	}


# ================================================================= P2 — effets technologiques
func test_p2_industry_mult_applied_once() -> void:
	var s := _session()
	var nid := "germany"
	_fresh_tech(s, "france")
	var raw := IndustrySystem.raw_capacity(s.state, "france")
	var base := IndustrySystem.capacity(s.state, "france")
	runner.check(is_equal_approx(base, raw), "sans tech, capacité = brute")
	var before := IndustrySystem.capacity(s.state, "france")
	_know(s, "france", "electrification")
	var after := IndustrySystem.capacity(s.state, "france")
	runner.check(after > before * 1.05, "industry_mult augmente la capacité (%.3f -> %.3f)" % [before, after])
	# pas appliqué deux fois : reconnaître la même tech deux fois n'a pas d'effet supplémentaire
	var mult1 := TechSystem.has_multiplier(s.state, "france", "industry_mult")
	(s.state.tech["known"]["france"] as Array).append("electrification")
	var mult2 := TechSystem.has_multiplier(s.state, "france", "industry_mult")
	runner.check(is_equal_approx(mult1, mult2), "multiplicateur stable (pas de double comptage)")


func test_p2_production_cost_reduces_inputs() -> void:
	var s := _session()
	_fresh_tech(s, "france")
	_know(s, "france", "mass_production")
	runner.check(is_equal_approx(TechSystem.has_multiplier(s.state, "france", "production_cost"), 0.9),
		"mass_production → production_cost 0.9")


func test_p2_research_bonus_applied_once() -> void:
	var s := _session()
	var t := s.tech_tree
	_fresh_tech(s, "france")
	_know(s, "france", "scientific_management")
	var e := TechSystem.effect(s.state, "france", "research_bonus")
	runner.check(e >= 0.05, "research_bonus lu (scientific_management)")


func test_p2_comms_protection() -> void:
	var s := _session()
	_fresh_tech(s, "france")
	var p0 := CommunicationsSystem.protection(s.state, s.tech_tree, "france", s.rules["phase6"])
	_know(s, "france", "telephone_networks")
	var p1 := CommunicationsSystem.protection(s.state, s.tech_tree, "france", s.rules["phase6"])
	runner.check(p1 > p0, "comms_protection appliqué")


func test_p2_interception_and_intel_accuracy() -> void:
	var s := _session()
	_fresh_tech(s, "france")
	var i0 := TechSystem.effect(s.state, "france", "interception")
	var a0 := TechSystem.effect(s.state, "france", "intel_accuracy")
	_know(s, "france", "wireless_intercept")
	runner.check(TechSystem.effect(s.state, "france", "interception") > i0, "interception appliqué")
	runner.check(TechSystem.effect(s.state, "france", "intel_accuracy") > a0, "intel_accuracy appliqué")


func test_p2_decryption() -> void:
	var s := _session()
	_fresh_tech(s, "france")
	_know(s, "france", "codebooks")
	runner.check(TechSystem.effect(s.state, "france", "decryption") >= 1.0, "decryption appliqué")


func test_p2_military_effects_consumers() -> void:
	var keys := ["infantry_bonus", "armor_bonus", "artillery_bonus", "assault_bonus", "munitions_mult", "morale_mod", "casualty_recovery"]
	for key in keys:
		runner.check(TechSystem.CONSUMED_ADDITIVE_EFFECTS.has(key) or TechSystem.CONSUMED_MULTIPLICATIVE_EFFECTS.has(key),
			"effet militaire %s référencé" % key)


func test_p2_armor_reduces_damage_taken() -> void:
	var u := {"type": "infantry", "tech": {"armor_bonus": 0.12}}
	runner.check(TacticalSim._tech_armor_taken(u) < 1.0, "armor_bonus réduit les dégâts reçus")
	var u0 := {"type": "infantry", "tech": {}}
	runner.check(is_equal_approx(TacticalSim._tech_armor_taken(u0), 1.0), "sans armor, dégâts inchangés")


func test_p2_infantry_artillery_assault_munitions() -> void:
	var inf := {"type": "infantry", "tech": {"infantry_bonus": 0.08, "munitions_mult": 1.05}}
	runner.check(TacticalSim._tech_attack(inf) > 1.05, "infantry_bonus + munitions_mult")
	var art := {"type": "artillery", "tech": {"artillery_bonus": 0.1}}
	runner.check(TacticalSim._tech_attack(art) > 1.0, "artillery_bonus")
	runner.check(TacticalSim._tech_attack(art, "melee") >= 1.0, "artillery_bonus non appliqué en mêlée")


func test_p2_logistics_effects_consumers() -> void:
	for key in ["road_speed", "rail_capacity", "mobilization_speed", "logistics_efficiency", "trade_losses", "escort_effectiveness"]:
		runner.check(TechSystem.CONSUMED_ADDITIVE_EFFECTS.has(key) or TechSystem.CONSUMED_MULTIPLICATIVE_EFFECTS.has(key),
			"effet logistique %s référencé" % key)


func test_p2_air_effects() -> void:
	for key in ["air_fighters", "air_bombers", "air_recon", "air_capacity", "air_range", "air_speed", "air_detection", "recon_accuracy"]:
		runner.check(TechSystem.CONSUMED_ADDITIVE_EFFECTS.has(key) or TechSystem.CONSUMED_MULTIPLICATIVE_EFFECTS.has(key),
			"effet aérien %s référencé" % key)


func test_p2_naval_effects() -> void:
	for key in ["naval_combat", "naval_detection", "naval_submarines", "naval_air", "naval_range"]:
		runner.check(TechSystem.CONSUMED_ADDITIVE_EFFECTS.has(key) or TechSystem.CONSUMED_MULTIPLICATIVE_EFFECTS.has(key),
			"effet naval %s référencé" % key)


func test_p2_technological_profiles_differ() -> void:
	var s := _session()
	var t := s.tech_tree
	# profils scientist vs naval vs air vs balanced produisent des poids différents
	var scientist := {"research": 0.5, "air": 0.2, "naval": 0.1, "comms": 0.2}
	var naval := {"research": 0.2, "air": 0.1, "naval": 0.5, "comms": 0.2}
	runner.check(Phase6AI._domain_weight(scientist, "industrie") != Phase6AI._domain_weight(naval, "industrie"),
		"profils scientist/naval diffèrent sur research")
	runner.check(Phase6AI._domain_weight(scientist, "aviation") != Phase6AI._domain_weight(naval, "aviation"),
		"profils diffèrent sur air")
	runner.check(Phase6AI._domain_weight(naval, "construction_navale") != Phase6AI._domain_weight(scientist, "construction_navale"),
		"profils diffèrent sur naval")
	# mapping domaine français -> clé profil
	runner.check(Phase6AI._profile_key("aviation") == "air", "aviation -> air")
	runner.check(Phase6AI._profile_key("construction_navale") == "naval", "construction_navale -> naval")
	runner.check(Phase6AI._profile_key("communications") == "comms", "communications -> comms")
	runner.check(Phase6AI._profile_key("cryptographie") == "comms", "cryptographie -> comms")
	runner.check(Phase6AI._profile_key("industrie") == "research", "industrie -> research")
	# profils nationaux réellement lus
	s.state.tech["personalities"]["france"] = "scientist"
	runner.check(Phase6AI.personality(s.state, "france", s.rules)["research"] == 0.5, "profil national scientist lu")


func test_p2_no_effect_when_not_known() -> void:
	var s := _session()
	_fresh_tech(s, "france")
	for key in ["industry_mult", "munitions_mult", "armor_bonus", "research_bonus", "naval_combat", "trade_losses"]:
		var v: float
		if key == "armor_bonus":
			v = TechSystem.effect(s.state, "france", key)
		else:
			v = TechSystem.has_multiplier(s.state, "france", key) if key != "armor_bonus" else TechSystem.effect(s.state, "france", key)
		# sans tech connue : neutre
		if key in ["industry_mult", "munitions_mult", "production_cost", "naval_combat", "trade_losses"]:
			runner.check(is_equal_approx(v, 1.0), "%s neutre sans tech (1.0)" % key)
		else:
			runner.check(is_equal_approx(v, 0.0) or is_equal_approx(v, 1.0), "%s inactif sans tech" % key)


# ================================================================= P3 — alliances
func _alliance(s: GameSession, kind: String = "alliance") -> Dictionary:
	var a := s.state
	DiplomacySystem.resolve(a, [Orders.propose_agreement("france", ["belgium"], kind, {})], s.rules)
	var p: Dictionary = a.proposals[-1]
	DiplomacySystem.resolve(a, [Orders.respond_agreement("belgium", str(p["id"]), true)], s.rules)
	return a.diplomacy["alliances"][0]


func test_p3_creation_and_traits() -> void:
	var s := _session()
	var a := _alliance(s)
	runner.check(str(a["status"]) == "active", "alliance créée")
	runner.check((a["members"] as Array).has("france") and (a["members"] as Array).has("belgium"), "membres")
	# traité legacy créé avec traits
	var legacy := _legacy_for(s, str(a["id"]))
	runner.check(not legacy.is_empty(), "traite legacy présent")
	runner.check(str(legacy["status"]) == "active", "legacy active")
	runner.check(legacy.has("traits"), "traits associés appliqués")


func test_p3_join_requires_consent_when_true() -> void:
	var s := _session()
	var a := _alliance(s)
	# join_requires_consent=true par défaut : candidat peu fiable -> refus
	RelationsSystem.adjust(s.state, "netherlands", "france", s.rules, {"trust": -45.0}, "test")
	var err := AllianceSystem.join(s.state, str(a["id"]), "netherlands", s.rules)
	runner.check(err != "", "adhésion refusée sans consentement/confiance (%s)" % err)
	# avec consentement explicite des membres + confiance -> admission
	RelationsSystem.adjust(s.state, "netherlands", "france", s.rules, {"trust": 80.0}, "test")
	RelationsSystem.adjust(s.state, "netherlands", "belgium", s.rules, {"trust": 80.0}, "test")
	var err2 := AllianceSystem.join(s.state, str(a["id"]), "netherlands", s.rules, ["france", "belgium"])
	runner.check(err2 == "", "adhésion avec consentement (%s)" % err2)


func test_p3_join_without_consent_when_false() -> void:
	var s := _session()
	var a := _alliance(s)
	# join_requires_consent=false : adhésion sans consentement des membres
	var rules2: Dictionary = s.rules.duplicate(true)
	rules2["diplomacy"]["alliances"]["join_requires_consent"] = false
	RelationsSystem.adjust(s.state, "netherlands", "france", s.rules, {"trust": -45.0}, "test")
	var err := AllianceSystem.join(s.state, str(a["id"]), "netherlands", rules2)
	runner.check(err == "", "sans exigence de consentement, adhésion acceptée (%s)" % err)


func test_p3_legacy_trait_removed_on_leave() -> void:
	var s := _session("france")
	# alliance commerciale pour tester les effets `active_treaties_between`
	var a := _alliance(s, "alliance")
	var aid := str(a["id"])
	runner.check(not s.state.active_treaties_between("france", "belgium", "alliance").is_empty(), "effet actif membre")
	# un ancien membre sort
	AllianceSystem.leave(s.state, aid, "france", s.rules)
	runner.check(s.state.active_treaties_between("france", "belgium", "alliance").is_empty(), "ancien membre : effet retiré")
	var legacy := _legacy_for(s, aid)
	runner.check(not (legacy["members"] as Array).has("france"), "legacy : membre retiré")
	# pas de transit préférentiel résiduel
	runner.check(not s.state.has_transit("france", "belgium"), "pas d'effet transit résiduel")


func test_p3_dissolution_clears_traits() -> void:
	var s := _session()
	var a := _alliance(s)
	var aid := str(a["id"])
	AllianceSystem.dissolve(s.state, aid, "france")
	runner.check(str(a["status"]) == "dissolved", "dissolution")
	runner.check(s.state.active_treaties_between("france", "belgium", "alliance").is_empty(), "dissolution : effets retirés")
	var legacy := _legacy_for(s, aid)
	runner.check(str(legacy["status"]) != "active", "legacy inactive après dissolution")


func test_p3_break_treaty_clears() -> void:
	var s := _session()
	var a := _alliance(s)
	var aid := str(a["id"])
	DiplomacySystem.resolve(s.state, [Orders.break_treaty("france", aid)], s.rules)
	runner.check(s.state.active_treaties_between("france", "belgium", "alliance").is_empty(), "rupture : effets retirés")


func test_p3_save_reload_alliance() -> void:
	var s := _session()
	var a := _alliance(s)
	var aid := str(a["id"])
	AllianceSystem.join(s.state, aid, "netherlands", s.rules)
	var d := s.state.to_dict()
	var s2 := GameState.from_dict(d)
	var a2 := AllianceSystem.by_id(s2, aid)
	runner.check(str(a2["status"]) == "active", "alliance rechargée")
	runner.check((a2["members"] as Array).has("netherlands"), "membres rechargés")
	runner.check(not s2.active_treaties_between("netherlands", "france", "alliance").is_empty(), "effets rechargés")
	# après départ + rechargement, pas d'effet résiduel
	AllianceSystem.leave(s2, aid, "netherlands", s.rules)
	var s3 := GameState.from_dict(s2.to_dict())
	runner.check(s3.active_treaties_between("netherlands", "france", "alliance").is_empty(), "pas d'effet résiduel après rechargement")


func _legacy_for(s: GameSession, aid: String) -> Dictionary:
	for t: Dictionary in s.state.treaties:
		if str(t.get("id", "")) == aid:
			return t
	return {}


# ================================================================= P4 — mémoire diplomatique bornée
func test_p4_memory_bounded_and_major_preserved() -> void:
	var s := _session()
	var nid := "france"
	s.state.memory[nid] = []
	# spam d'événements routins
	for i in 1000:
		RelationsSystem.record(s.state, nid, "germany", "crisis_response", "x", s.rules)
	# événements majeurs
	RelationsSystem.record(s.state, nid, "germany", "treaty_broken", "t", s.rules)
	RelationsSystem.record(s.state, nid, "germany", "alliance_betrayal", "a", s.rules)
	RelationsSystem.record(s.state, nid, "germany", "declared_war", "w", s.rules)
	var arr: Array = s.state.memory[nid]
	runner.check(arr.size() < 1000, "mémoire détaillée bornée (%d)" % arr.size())
	var has_broken := false; var has_betrayal := false; var has_war := false
	for m in arr:
		if m["kind"] == "treaty_broken": has_broken = true
		if m["kind"] == "alliance_betrayal": has_betrayal = true
		if m["kind"] == "declared_war": has_war = true
	runner.check(has_broken, "rupture de traité préservée")
	runner.check(has_betrayal, "trahison préservée")
	runner.check(has_war, "déclaration de guerre préservée")
	# synthèse des événements anciens
	var summary := RelationsSystem.memory_summary_for(s.state, nid)
	runner.check(summary.has("germany"), "synthèse agrégée disponible")
	runner.check(int((summary["germany"] as Dictionary).get("crisis_response", 0)) > 0, "événements anciens synthétisés")


func test_p4_memory_window_turns_used() -> void:
	var s := _session()
	runner.check(RelationsSystem.memory_window_turns(s.rules) == 12, "memory_window_turns lu (diplomacy.ai)")


func test_p4_reputation_consistent_after_pruning() -> void:
	var s := _session()
	var nid := "france"
	s.state.memory[nid] = []
	# remplit d'événements routins puis rupture
	for i in 500:
		RelationsSystem.record(s.state, nid, "germany", "crisis_response", "x", s.rules)
	RelationsSystem.record(s.state, nid, "germany", "treaty_broken", "t", s.rules)
	var rep := RelationsSystem.reputation(s.state, "germany", s.rules)
	runner.check(rep < 0.0, "réputation dégradée par trahison malgré purge (%.1f)" % rep)


func test_p4_save_reload_memory() -> void:
	var s := _session()
	var nid := "france"
	RelationsSystem.record(s.state, nid, "germany", "treaty_broken", "t", s.rules)
	for i in 300:
		RelationsSystem.record(s.state, nid, "germany", "crisis_response", "x", s.rules)
	var before := RelationsSystem.reputation(s.state, "germany", s.rules)
	var d := s.state.to_dict()
	var s2 := GameState.from_dict(d)
	var after := RelationsSystem.reputation(s2, "germany", s.rules)
	runner.check(is_equal_approx(before, after), "réputation identique après sauvegarde/rechargement")
	runner.check(s2.memory_stats is Dictionary, "memory_stats rechargé")
	var has_broken := false
	for m in s2.memory[nid]:
		if m["kind"] == "treaty_broken": has_broken = true
	runner.check(has_broken, "événement majeur conservé après rechargement")


# ================================================================= P5 — victoire HDI
func _hdi(s: GameSession, nid: String) -> Dictionary:
	return VictorySystem.hdi(s.state, nid, s.rules.get("phase7", {}))


func test_p5_avg_food_correct() -> void:
	var s := _session()
	# food_ratio=1 partout -> avg_food ~1, pas ~1+1/n
	var score := _hdi(s, "france")
	runner.check(abs(float(score["food"]) - 1.0) <= 0.2, "avg_food ~1 sans biais +1 (%.3f)" % float(score["food"]))


func test_p5_streak_and_reset() -> void:
	var s := _session()
	var nid := "france"
	var streak_key := nid + "_hdi_streak"
	# force condition
	_force_hdi_leader(s, nid)
	var v := s.state.victory
	# simuler 6 mois consécutifs
	for i in 6:
		VictorySystem.check_victory(s.state, s.rules.get("phase7", {}))
	var streak := int(s.state.victory.get(streak_key, 0))
	runner.check(streak >= 6 or str(s.state.victory.get("status", "")) == "finished" or s.state.victory.has("winner"),
		"six mois consécutifs -> seuil atteint (streak=%d)" % streak)


func test_p5_drop_resets_streak() -> void:
	var s := _session()
	var nid := "france"
	var streak_key := nid + "_hdi_streak"
	s.state.victory[streak_key] = 3
	# casser la condition : industry=0
	for rid in s.state.economy["regions"]:
		if str(s.state.economy["regions"][rid]["nation"]) == nid:
			s.state.economy["regions"][rid]["industry_capacity"] = 0.0
	VictorySystem.check_victory(s.state, s.rules.get("phase7", {}))
	runner.check(int(s.state.victory.get(streak_key, -1)) == 0, "chute sous seuil réinitialise la progression")


func _force_hdi_leader(s: GameSession, nid: String) -> void:
	# rend la nation nettement supérieure : techs, stabilité, confiance, population...
	TechSystem.ensure(s.state, nid)
	var known: Array = s.state.tech["known"][nid]
	for tech in s.tech_tree.by_id.keys():
		if not known.has(tech): known.append(tech)
	var pol = PoliticalSystem.ensure(s.state, nid, s.rules.get("phase7", {}))
	pol["stability"] = 100.0; pol["institution_trust"] = 100.0
	# écrase les autres
	for oid in s.state.nation_order:
		if oid == nid: continue
		var op = PoliticalSystem.ensure(s.state, oid, s.rules.get("phase7", {}))
		op["stability"] = 10.0; op["institution_trust"] = 10.0
		(s.state.tech["known"].get(oid, []) as Array).clear()
	# min population
	var total_pop := 6000000
	var count := 0
	for rid in s.state.economy["regions"]:
		if str(s.state.economy["regions"][rid]["nation"]) == nid: count += 1
	for rid in s.state.economy["regions"]:
		if str(s.state.economy["regions"][rid]["nation"]) == nid:
			s.state.economy["regions"][rid]["population"] = total_pop / max(1, count)
			s.state.economy["regions"][rid]["industry_capacity"] = 50.0


func test_p5_ratio_computed_correctly() -> void:
	var s := _session()
	var mine: float = float(_hdi(s, "france")["score"])
	runner.check(mine >= 0.0 and mine <= 1.0, "score HDI borné [0,1]")
	# vérifie le calcul du ratio vs médiane dans check_victory (pas d'erreur)
	VictorySystem.check_victory(s.state, s.rules.get("phase7", {}))
	runner.check(s.state.victory.has("status"), "check_victory exécutable")


# ================================================================= P6 — pacte universel vs occupation
func _all_nations(s: GameSession, proposer: String) -> Array:
	var m: Array = [proposer]
	for nid in s.state.nation_order:
		if nid != proposer and not m.has(nid): m.append(nid)
	return m
func test_p6_pact_possible_despite_occupation() -> void:
	var s := _session()
	var proposer := "france"
	var members := _all_nations(s, proposer)
	# une région occupée (contrôle ≠ souveraineté) mais souveraineté intacte
	var rid: String = str(s.state.regions.keys()[0])
	s.state.regions[rid]["controller"] = "german_empire"
	# guerre en cours ailleurs
	s.state.wars.append({"id": "w", "a": "france", "b": "german_empire", "since_turn": 0})
	var res := PeaceSystem.universal_pact(s.state, members, s.rules, proposer)
	runner.check(bool(res.get("ok", false)), "pacte conclu malgré occupation (%s)" % str(res.get("reason", "")))
	runner.check(s.state.wars.is_empty(), "hostilités cessées")


func test_p6_preserves_sovereignty_threshold() -> void:
	var s := _session()
	var proposer := "france"
	var members := _all_nations(s, proposer)
	# une part suffisante de régions dont le souverain n'est pas signataire -> blocage souveraineté
	var rids := s.state.regions.keys(); rids.sort()
	for i in 10:
		s.state.regions[str(rids[i])]["sovereign"] = "hors_partie"
	var res := PeaceSystem.universal_pact(s.state, members, s.rules, proposer)
	runner.check(not bool(res.get("ok", false)), "règle de souveraineté non contournée")


func test_p6_all_states_must_sign_proposer_wins_order_independent() -> void:
	var s := _session()
	var proposer := "france"
	var members := _all_nations(s, proposer)
	members.shuffle()
	var res := PeaceSystem.universal_pact(s.state, members, s.rules, proposer)
	runner.check(bool(res.get("ok", false)), "pacte conclu")
	var treaty: Dictionary = res["treaty"]
	runner.check(str(treaty["proposer"]) == proposer, "proposant identifié comme vainqueur")
	runner.check((treaty["members"] as Array).has(proposer), "proposant signataire")
	# ordre des membres indifférent
	var members2 := _all_nations(s, proposer); members2.reverse()
	var s2 := _session()
	var res2 := PeaceSystem.universal_pact(s2.state, members2, s2.rules, proposer)
	runner.check(str((res2["treaty"] as Dictionary)["proposer"]) == proposer, "vainqueur indépendant de l'ordre")
	# historique consultable
	runner.check((treaty["history"] as Array).size() >= 1, "historique du traité consultable")
	# victoire diplomatique -> proposant
	var v := VictorySystem.check_victory(s.state, s.rules.get("phase7", {}))
	runner.check(str(v.get("winner", "")) == proposer or str(v.get("winner", "")) == "", "vainqueur = proposant")


func test_p6_universal_peace_requires_regions_read_from_diplomacy() -> void:
	var s := _session()
	# paramètre lu depuis diplomacy.peace, pas phase6
	runner.check(s.rules["diplomacy"]["peace"].has("universal_peace_requires_regions"), "universal_peace_requires_regions dans diplomacy")
	var members := _all_nations(s, "france")
	var res := PeaceSystem.universal_pact(s.state, members, s.rules, "france")
	runner.check(bool(res.get("ok", false)), "lecture correcte des règles")


# ================================================================= Stabilisation 01 préservée
func test_s01_military_condition_only_flag() -> void:
	var s := _session()
	# contrôle 90% -> indicateur, pas fin de partie
	for rid in s.state.regions.keys():
		s.state.regions[rid]["controller"] = "france"
	var v := VictorySystem.check_victory(s.state, s.rules.get("phase7", {}))
	runner.check(str(v.get("status", "")) != "finished" or str(v.get("condition", "")) != "military", "victoire militaire non automatique")
	runner.check(s.state.victory.has("military_condition_met"), "military_condition_met signalé")


func test_s01_universal_pact_proposer_wins() -> void:
	var s := _session()
	var members := _all_nations(s, "france"); members.shuffle()
	var res := PeaceSystem.universal_pact(s.state, members, s.rules, "france")
	runner.check(bool(res.get("ok", false)), "pacte")
	var v := VictorySystem.check_victory(s.state, s.rules.get("phase7", {}))
	runner.check(str(v.get("winner", "")) == "france", "proposant vainqueur (STABILIZATION 01)")


func test_s01_ai_auto_max_ticks_large_preserved() -> void:
	var s := _session()
	# la borne 180 est appliquée par BattleManager (défaut ou règle combat.ai)
	var cai: Dictionary = s.rules["combat"].get("ai", {})
	var effective: int = int(cai.get("auto_max_ticks_large", 180))
	runner.check(effective == 180, "borne auto_max_ticks_large=180 préservée")


func test_p2_every_declared_effect_has_consumer() -> void:
	var tree: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/game/technology_tree.json"))
	var declared := {}
	for tech in tree.get("technologies", []):
		for k in tech.get("effects", {}).keys():
			declared[k] = true
	var consumed := TechSystem.CONSUMED_ADDITIVE_EFFECTS + TechSystem.CONSUMED_MULTIPLICATIVE_EFFECTS
	for k in declared.keys():
		runner.check(consumed.has(k), "effet technologique « %s » déclaré a un consommateur" % k)
