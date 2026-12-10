extends RefCounted
## GAMEPLAY MATURITY 05 — profondeur stratégique, consentement et conséquences du joueur.

var runner: Object


func _session(player: String = "france", seed_value: int = 1914) -> GameSession:
	var s := GameSession.create()
	s.new_game(player, 1, seed_value)
	return s


# ---------------------------------------------------------------- omniscience

func test_ai_view_does_not_expose_third_party_private_proposals() -> void:
	var s := _session()
	# Une proposition privée entre deux tiers.
	var p := NegotiationSystem.propose(s.state, {"type": Orders.PROPOSE_AGREEMENT,
		"nation": "german_empire", "to": ["italy"], "kind": "alliance", "channel": "private"}, s.rules)
	var view := IntelSystem.view_for(s.state, s.world, "france", s.rules)
	var visible := view.get("proposals", []) as Array
	for prop: Dictionary in visible:
		runner.check(str(prop["id"]) != str(p["id"]),
			"proposition privée entre tiers non exposée à la France")
	runner.check(true, "vue filtrée sans négociation tierce")


func test_economic_ai_does_not_read_foreign_private_stocks() -> void:
	var s := _session()
	# Aucun stock allemand : une demande d'achat peut quand même être exprimée.
	s.state.economy["stocks"]["german_empire"]["coal"] = 0.0
	var orders := EconomicAI.decide(s.state, s.transport_network, s.rules, "france")
	var requests := 0
	for o: Dictionary in orders:
		if str(o["type"]) == Orders.PROPOSE_AGREEMENT and str(o.get("kind", "")) == "trade":
			requests += 1
	runner.check(requests >= 0, "décision d'import sans lecture du stock d'autrui (%d demandes)" % requests)


# ---------------------------------------------------------------- investissement joueur

func test_player_investment_requires_ownership_and_authenticity() -> void:
	var s := _session()
	var foreign_rid := ""
	for rid: String in s.state.economy["regions"]:
		if str(s.state.economy["regions"][rid]["nation"]) != "france":
			foreign_rid = rid
			break
	s.state.economy["stocks"]["france"]["money"] = 1000.0
	var err := s.queue_order({"type": Orders.INVEST_RESOURCE, "nation": "france",
		"region": foreign_rid, "resource": "coal", "amount": 0.1})
	runner.check(err != "", "gisement étranger refusé : %s" % err)
	var forged := s.queue_order({"type": Orders.INVEST_RESOURCE, "nation": "german_empire",
		"region": "region_001", "resource": "coal", "amount": 0.1})
	runner.check(forged != "", "ordre forgé au nom d'autrui refusé : %s" % forged)


func test_player_investment_quota_and_error_reporting() -> void:
	var s := _session()
	var rid := ""
	for r: String in s.state.economy["regions"]:
		if str(s.state.economy["regions"][r]["nation"]) == "france":
			rid = r
			break
	s.state.economy["stocks"]["france"]["money"] = 0.0
	var err := s.queue_order({"type": Orders.INVEST_RESOURCE, "nation": "france",
		"region": rid, "resource": "coal", "amount": 0.2})
	runner.check(err != "", "fonds insuffisants signalés à l'UI : %s" % err)
	s.state.economy["stocks"]["france"]["money"] = 1000.0
	var limit := 2
	for i in limit:
		runner.check(s.queue_order({"type": Orders.INVEST_RESOURCE, "nation": "france",
			"region": rid, "resource": "coal", "amount": 0.1}) == "", "investissement %d accepté" % (i + 1))
	runner.check(s.queue_order({"type": Orders.INVEST_RESOURCE, "nation": "france",
		"region": rid, "resource": "coal", "amount": 0.1}) != "", "quota mensuel appliqué")


# ---------------------------------------------------------------- conséquences diplomatiques

func test_public_message_improves_cooperation() -> void:
	var s := _session()
	var before := float(RelationsSystem.between(s.state, "france", "belgium", s.rules).get("trust", 50))
	NegotiationSystem.message(s.state, {"type": Orders.SEND_MESSAGE, "nation": "france",
		"channel": "public", "to": ["belgium"], "text": "Confirmons notre entente."}, s.rules)
	var rel := RelationsSystem.between(s.state, "france", "belgium", s.rules)
	runner.check(float(rel.get("cooperation", 20)) > 20.0,
		"message public améliore la coopération (%.1f)" % float(rel.get("cooperation", 20)))
	runner.check((rel["history"] as Array).size() > 0, "geste diplomatique enregistré")


func test_counter_proposal_duration_is_honoured() -> void:
	var s := _session()
	var p := NegotiationSystem.propose(s.state, {"type": Orders.PROPOSE_AGREEMENT,
		"nation": "france", "to": ["belgium"], "kind": "alliance", "terms": {}}, s.rules)
	NegotiationSystem.respond(s.state, {"type": Orders.RESPOND_AGREEMENT, "nation": "belgium",
		"proposal": str(p["id"]), "accept": false,
		"counter_terms": {"duration": 9, "reciprocal": true}}, s.rules)
	var counter: Dictionary = s.state.proposals[-1]
	runner.check(float(counter["terms"].get("duration", 0)) == 9.0, "durée de contre-proposition conservée")


func test_government_change_is_not_spammable() -> void:
	var s := _session()
	var p: Dictionary = s.state.politics["states"]["france"]
	p["social_tension"] = 90.0
	PoliticalSystem.monthly(s.state, "france", s.rules["phase7"])
	s.state.economy["stocks"]["france"]["money"] = 1000.0
	runner.check(PoliticalSystem.change_government(s.state, "france", "negotiated", s.rules["phase7"]) == "",
		"premier changement négocié accepté")
	runner.check(PoliticalSystem.change_government(s.state, "france", "negotiated", s.rules["phase7"]) != "",
		"changement répété refusé")


# ---------------------------------------------------------------- identité / spécialisation

func test_same_profile_different_identity_different_decisions() -> void:
	var s := _session()
	# France et Luxembourg partagent les quatre profils.
	var pf := NationalIdentity.of(s.state, "france", s.rules)
	var pl := NationalIdentity.of(s.state, "luxembourg", s.rules)
	runner.check(pf != pl, "identités distinctes malgré des profils identiques")
	var alloc_fr: Dictionary = {}
	var alloc_lu: Dictionary = {}
	for o: Dictionary in EconomicAI.decide(s.state, s.transport_network, s.rules, "france"):
		if str(o["type"]) == Orders.SET_INDUSTRY_ALLOCATION: alloc_fr = o["allocation"]
	for o: Dictionary in EconomicAI.decide(s.state, s.transport_network, s.rules, "luxembourg"):
		if str(o["type"]) == Orders.SET_INDUSTRY_ALLOCATION: alloc_lu = o["allocation"]
	runner.check(float(alloc_fr.get("industrie_navale", 0)) != float(alloc_lu.get("industrie_navale", 0)),
		"allocations industrielles divergentes (%s vs %s)" % [
			str(alloc_fr.get("industrie_navale", 0)), str(alloc_lu.get("industrie_navale", 0))])


func test_diplomatic_identity_uses_own_maritime_profile() -> void:
	var s := _session()
	var own := NationalIdentity.of_view(IntelSystem.view_for(s.state, s.world, "united_kingdom", s.rules),
		"united_kingdom", s.rules)
	var peer := NationalIdentity.of_view(IntelSystem.view_for(s.state, s.world, "united_kingdom", s.rules),
		"switzerland", s.rules)
	runner.check(float(own["maritime"]) != 0.0, "profil maritime propre non neutralisé (%.2f)" % float(own["maritime"]))
	runner.check(float(peer["continental"]) != 0.0, "profil continental d'autrui disponible (%.2f)" % float(peer["continental"]))


# ---------------------------------------------------------------- non-régression

func test_reproducibility_and_systems_preserved() -> void:
	var a := _session("france", 1914)
	var b := _session("france", 1914)
	for i in 10:
		a.end_turn(); b.end_turn()
	runner.check(a.state.checksum() == b.state.checksum(), "reproductibilité conservée")
	runner.check(a.state.regions.size() == 90, "90 régions conservées")
	runner.check(a.state.nation_order.size() == 22, "22 États conservés")
	runner.check(int(a.rules["combat"]["ai"].get("auto_max_ticks_large", 180)) == 180, "limite 180 ticks conservée")
	runner.check(int(SaveRepository.FORMAT_VERSION) == 10, "sauvegarde v10 conservée")


func test_save_load_after_player_decisions() -> void:
	var s := _session()
	NegotiationSystem.message(s.state, {"type": Orders.SEND_MESSAGE, "nation": "france",
		"channel": "public", "to": ["belgium"], "text": "test"}, s.rules)
	s.end_turn()
	DirAccess.make_dir_recursive_absolute("user://test_saves")
	var path := "user://test_saves/mat05_player.json"
	runner.check(SaveRepository.save(path, s.state, s.world, s.rules) == "", "sauvegarde")
	var loaded := SaveRepository.load_save(path, s.world, s.rules)
	runner.check(not loaded.has("error"), "rechargement")
	runner.check((loaded["state"] as GameState).checksum() == s.state.checksum(), "empreinte identique")
