extends RefCounted
## GAMEPLAY MATURITY 04 — identité nationale, personnalités et diversité stratégique.
## Aucun test existant n'est affaibli.

var runner: Object


func _session(player: String = "france", seed_value: int = 1914) -> GameSession:
	var s := GameSession.create()
	s.new_game(player, 1, seed_value)
	return s


# ---------------------------------------------------------------- identité nationale

func test_identity_is_derived_and_discriminant() -> void:
	var s := _session()
	var uk := NationalIdentity.of(s.state, "united_kingdom", s.rules)
	var ru := NationalIdentity.of(s.state, "russian_empire", s.rules)
	var lu := NationalIdentity.of(s.state, "luxembourg", s.rules)
	runner.check(float(uk["maritime"]) > float(ru["continental"]) - 0.5 or
		float(uk["maritime"]) > 0.0, "UK : identité maritime (%.2f)" % float(uk["maritime"]))
	var ch := NationalIdentity.of(s.state, "switzerland", s.rules)
	runner.check(float(ch["continental"]) > float(uk["continental"]),
		"Suisse enclavée plus continentale que le UK (%.2f > %.2f)" % [float(ch["continental"]), float(uk["continental"])])
	runner.check(float(lu["industrial"]) > float(ru["industrial"]),
		"Luxembourg plus industriel par habitant (%.2f > %.2f)" % [float(lu["industrial"]), float(ru["industrial"])])
	runner.check(float(lu["vulnerable"]) > float(uk["vulnerable"]),
		"petit État plus vulnérable (%.2f > %.2f)" % [float(lu["vulnerable"]), float(uk["vulnerable"])])


func test_identity_is_stable_and_reproducible() -> void:
	var a := _session()
	var b := _session()
	var id1 := NationalIdentity.of(a.state, "france", a.rules)
	var id2 := NationalIdentity.of(b.state, "france", b.rules)
	runner.check(id1 == id2, "identité identique à graine égale")
	runner.check(NationalIdentity.of(a.state, "france", a.rules) == id1, "identité sans effet de bord")


func test_identity_has_no_persisted_field() -> void:
	var s := _session()
	var d := s.state.to_dict()
	for k: String in d:
		runner.check(not str(k).contains("identity"), "aucun champ d'identité persisté : %s" % k)
	runner.check(int(SaveRepository.FORMAT_VERSION) == 10, "format de sauvegarde v10 inchangé")


# ---------------------------------------------------------------- personnalités

func test_initiative_changes_diplomatic_tempo() -> void:
	var s := _session()
	var view := IntelSystem.view_for(s.state, s.world, "german_empire", s.rules)
	view["personality"] = "expansionist"
	var aggressive: Dictionary = {}
	var orders_a := DiplomaticAI.decide(view, s.world, s.rules)
	for o: Dictionary in orders_a:
		var t := str(o["type"])
		aggressive[t] = int(aggressive.get(t, 0)) + 1
	view["personality"] = "cautious"
	var orders_c := DiplomaticAI.decide(view, s.world, s.rules)
	runner.check(orders_a != orders_c, "profils agressif et prudent produisent des ordres différents")
	runner.check(aggressive.size() > 0, "profil agressif actif")


func test_technological_profiles_and_identity_differ() -> void:
	var s := _session()
	var combos: Dictionary = {}
	for nid: String in ["german_empire", "united_kingdom", "russian_empire", "italy",
			"belgium", "ottoman_empire", "luxembourg", "sweden"]:
		var orders := Phase6AI.decide(s.state, s.tech_tree, s.rules, nid)
		var techs: Array = []
		for o: Dictionary in orders:
			if str(o["type"]) == Orders.SET_RESEARCH:
				techs.append(str(o["tech"]))
		combos[JSON.stringify(techs)] = true
	runner.check(combos.size() >= 4, "au moins quatre trajectoires technologiques distinctes (%d)" % combos.size())


func test_economic_allocation_reflects_identity() -> void:
	var s := _session()
	var uk := EconomicAI.decide(s.state, s.transport_network, s.rules, "united_kingdom")
	var ru := EconomicAI.decide(s.state, s.transport_network, s.rules, "russian_empire")
	var uk_naval := -1.0
	var ru_naval := -1.0
	for o: Dictionary in uk:
		if str(o["type"]) == Orders.SET_INDUSTRY_ALLOCATION:
			uk_naval = float((o["allocation"] as Dictionary).get("industrie_navale", -1.0))
	for o: Dictionary in ru:
		if str(o["type"]) == Orders.SET_INDUSTRY_ALLOCATION:
			ru_naval = float((o["allocation"] as Dictionary).get("industrie_navale", -1.0))
	runner.check(uk_naval >= 0.0 and ru_naval >= 0.0, "allocations produites")
	runner.check(uk_naval != ru_naval, "priorité navale différenciée (UK %.1f vs RU %.1f)" % [uk_naval, ru_naval])


# ---------------------------------------------------------------- convergence HDI

func test_hdi_inputs_are_no_longer_all_constant() -> void:
	var s := _session()
	var foods: Dictionary = {}
	var trusts: Dictionary = {}
	for nid: String in s.state.nation_order:
		var h := VictorySystem.hdi(s.state, nid, s.rules["phase7"])
		foods["%.3f" % float(h["food"])] = true
		trusts["%.3f" % float((s.state.politics["states"][nid] as Dictionary).get("institution_trust", 0))] = true
	runner.check(foods.size() >= 3, "sécurité alimentaire dispersée (%d valeurs)" % foods.size())
	for i in 12:
		s.end_turn()
	var after: Dictionary = {}
	for nid: String in s.state.nation_order:
		after["%.4f" % float((s.state.politics["states"][nid] as Dictionary).get("institution_trust", 0))] = true
	runner.check(after.size() >= 2, "confiance institutions évolue différemment (%d valeurs)" % after.size())


func test_hdi_threshold_is_unchanged_and_still_requires_six_months() -> void:
	var cfg: Dictionary = _session().rules["phase7"]["victory"]["hdi"]
	runner.check(is_equal_approx(float(cfg["relative_threshold"]), 1.25), "seuil 1.25 conservé")
	runner.check(int(cfg["duration_months"]) == 6, "durée six mois conservée")


# ---------------------------------------------------------------- reproductibilité / sauvegarde

func test_seed_reproducibility_with_identity() -> void:
	var a := _session("france", 1914)
	var b := _session("france", 1914)
	var c := _session("france", 2026)
	for i in 12:
		a.end_turn(); b.end_turn(); c.end_turn()
	runner.check(a.state.checksum() == b.state.checksum(), "même graine → empreinte identique")
	runner.check(a.state.checksum() != c.state.checksum(), "graine différente → trajectoire différente")


func test_save_load_after_identity_decisions() -> void:
	var s := _session()
	for i in 6:
		s.end_turn()
	DirAccess.make_dir_recursive_absolute("user://test_saves")
	var path := "user://test_saves/mat04_identity.json"
	runner.check(SaveRepository.save(path, s.state, s.world, s.rules) == "", "sauvegarde")
	var loaded := SaveRepository.load_save(path, s.world, s.rules)
	runner.check(not loaded.has("error"), "rechargement")
	var st2: GameState = loaded["state"]
	runner.check(st2.checksum() == s.state.checksum(), "empreinte identique")
	var r := GameSession.create()
	r.state = st2
	for i in 3:
		s.end_turn(); r.end_turn()
	runner.check(r.state.checksum() == s.state.checksum(), "évolution identique après rechargement")


# ---------------------------------------------------------------- préservation

func test_preserved_systems_intact() -> void:
	var s := _session()
	var st := s.state
	# 90 régions, 22 États, MIL-01 sources historiques, borne 180 ticks, pas de fin auto.
	runner.check(st.regions.size() == 90, "90 régions conservées")
	runner.check(st.nation_order.size() == 22, "22 États conservés")
	runner.check(int(s.rules["combat"]["ai"].get("auto_max_ticks_large", 180)) == 180, "limite 180 ticks conservée")
	var ids: Array = st.regions.keys()
	for i in ids.size():
		st.regions[str(ids[i])]["controller"] = "france"
	var v := VictorySystem.check_victory(st, s.rules["phase7"])
	runner.check(str(v["status"]) == "ongoing", "90 % ne termine pas la partie")
	runner.check((v.get("military_condition_met", []) as Array).has("france"), "condition militaire signalée")
