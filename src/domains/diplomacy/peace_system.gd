class_name PeaceSystem
extends RefCounted
## Phase III.E — traités de paix fonctionnels : fin réelle des hostilités, conditions négociables,
## cohérence des formations et des ordres, rapatriement des prisonniers et paix universelle.


static func cfg(rules: Dictionary) -> Dictionary:
	var d: Variant = rules.get("diplomacy", {}).get("peace")
	return d if d is Dictionary else {}


static func by_id(state: GameState, tid: String) -> Dictionary:
	for t: Dictionary in state.diplomacy["peace_treaties"]:
		if str(t["id"]) == tid:
			return t
	return {}


static func normalize_terms(terms: Dictionary, rules: Dictionary) -> Dictionary:
	var out := {}
	var allowed: Array = cfg(rules).get("terms", [])
	for k: String in terms:
		if allowed.has(k):
			out[k] = terms[k]
	if not out.has("white"):
		out["white"] = true
	return out


static func propose(state: GameState, order: Dictionary, rules: Dictionary) -> Dictionary:
	var dest: Variant = order.get("to", order.get("target", ""))
	var recipients: Array = dest if dest is Array else [dest]
	var p := {
		"id": state.new_id("proposal"), "turn": state.turn, "from": order["nation"], "to": recipients.duplicate(true),
		"kind": "peace", "status": "pending", "terms": normalize_terms(order.get("terms", {}), rules),
		"channel": "private", "expires_turn": state.turn + int(cfg(rules).get("valid_turns", 3)),
		"counters": [],
		"history": [{"turn": state.turn, "action": "proposed", "by": order["nation"]}]
	}
	state.proposals.append(p)
	state.log_event("paix", "%s propose une paix à %s." % [
		state.nations[order["nation"]]["name_fr"], str(recipients)], recipients)
	return p


static func sign(state: GameState, proposal: Dictionary, rules: Dictionary) -> Dictionary:
	var parties: Array = (proposal["to"] as Array).duplicate(true)
	parties.append(str(proposal["from"]))
	var terms: Dictionary = proposal.get("terms", {"white": true})
	var t := {
		"id": state.new_id("peace_treaty"), "signed_turn": state.turn, "parties": parties,
		"terms": terms.duplicate(true), "status": "active",
		"history": [{"turn": state.turn, "action": "signed"}]
	}
	(state.diplomacy["peace_treaties"] as Array).append(t)
	var white := bool(terms.get("white", false))
	# 1. Fin effective des hostilités entre les parties.
	for a: String in parties:
		for b: String in parties:
			if a == b:
				continue
			state.wars = state.wars.filter(func(w: Dictionary) -> bool:
				return not ((str(w["a"]) == a and str(w["b"]) == b) or (str(w["a"]) == b and str(w["b"]) == a)))
	# 2. Ordres en cours devenus invalides (un ordre offensif contre un ancien ennemi).
	for nid: String in state.nation_order:
		var kept: Array = []
		for o: Dictionary in state.pending_orders.get(nid, []):
			var target := str(o.get("target", o.get("to", "")))
			var invalid := false
			if (o.get("type", "")) == Orders.MOVE:
				for a: String in parties:
					if a != nid and state.regions.has(target) and str(state.regions[target].get("controller", "")) == a:
						invalid = true
			if not invalid:
				kept.append(o)
		state.pending_orders[nid] = kept
	# 3. Territoires : paix blanche = aucun transfert ; sinon transfert borné et documenté.
	if not white and terms.has("territorial"):
		_apply_territorial(state, parties, terms, rules)
	# 4. Aucune téléportation de formation : elles restent où elles sont, avec un statut d'occupation
	#    cohérent avec le nouveau contrôle (le contrôle suit la souveraineté après paix blanche).
	for rid: String in state.regions:
		var r: Dictionary = state.regions[rid]
		if white and parties.has(str(r.get("controller", ""))):
			r["controller"] = str(r.get("sovereign", ""))
	# 5. Prisonniers.
	if not terms.has("no_pow_repatriation"):
		for i: int in parties.size():
			for j: int in parties.size():
				if i == j:
					continue
				PowSystem.repatriate_on_peace(state, str(parties[i]), str(parties[j]), rules)
	# 6. Relations et mémoire.
	for i: int in parties.size():
		for j: int in parties.size():
			if i == j:
				continue
			RelationsSystem.record(state, str(parties[i]), str(parties[j]), "peace_signed", t["id"], rules)
			# P1 : désescalade post-conflit — les tensions et l'hostilité reviennent partiellement à l'équilibre.
			RelationsSystem.adjust(state, str(parties[i]), str(parties[j]), rules,
				{"tensions": float(cfg(rules).get("peace_tension_reset", -25.0)),
				 "hostility": float(cfg(rules).get("peace_hostility_reset", -15.0))}, "peace_signed")
	state.log_event("paix", "Traité de paix %s signé entre %s (blank=%s)." % [
		t["id"], str(parties), str(white)], parties)
	return t


static func _apply_territorial(state: GameState, parties: Array, terms: Dictionary, rules: Dictionary) -> void:
	var maxn := int(cfg(rules).get("territorial_max_regions", 3))
	var winner := str(parties[0])
	var loser := str(parties[1])
	var regions: Array = terms.get("regions", [])
	var moved := 0
	for rid: String in regions:
		if moved >= maxn or not state.regions.has(rid):
			continue
		var r: Dictionary = state.regions[rid]
		if str(r.get("sovereign", "")) != loser or str(r.get("controller", "")) != winner:
			continue
		r["sovereign"] = winner
		r["controller"] = winner
		moved += 1
	terms["transferred_regions"] = moved


## Consolidation 01 — négociation universelle : proposition puis acceptation État par État.
## Aucune signature n'est produite tant que tous les participants requis n'ont pas répondu favorablement.
static func propose_universal(state: GameState, proposer: String, rules: Dictionary) -> Dictionary:
	# MATURITY 06 : protection contre les réémissions — une négociation en cours n'est jamais
	# écrasée, et un proposant dont le traité a été REJETÉ attend `universal_reproposal_cooldown_turns`
	# tours (comptés depuis la dernière réponse). Un retrait volontaire permet toujours un
	# renouvellement immédiat (comportement validé en Consolidation 01). Les critères
	# d'acceptation des États ne changent pas.
	var refusal := universal_proposal_block(state, proposer, rules)
	if refusal != "":
		return {"error": refusal}
	var participants: Array = []
	for nid: String in state.nation_order:
		if nid != proposer:
			participants.append(nid)
	var p := NegotiationSystem.propose(state, {
		"type": Orders.PROPOSE_AGREEMENT, "nation": proposer, "to": participants,
		"kind": "universal_pact", "channel": "public",
		"terms": {"name": "Traité de Paix et d'Unité Internationale"}
	}, rules)
	state.diplomacy["universal_pact"] = {
		"proposal": str(p["id"]), "proposer": proposer, "participants": participants,
		"responses": {}, "status": "negotiating", "history": [{"turn": state.turn, "event": "proposed", "by": proposer}]
	}
	state.log_event("paix", "%s propose le Traité de Paix et d'Unité Internationale." % [
		state.nations[proposer]["name_fr"]], [proposer])
	return state.diplomacy["universal_pact"]


## Raison du refus d'une nouvelle proposition universelle par `proposer`, ou "" si permise.
static func universal_proposal_block(state: GameState, proposer: String, rules: Dictionary) -> String:
	var up: Dictionary = state.diplomacy.get("universal_pact", {})
	if up.is_empty():
		return ""
	var status := str(up.get("status", ""))
	if status == "negotiating":
		return "une négociation universelle est déjà en cours"
	if status == "signed":
		return "le traité universel est déjà signé"
	if status == "rejected" and str(up.get("proposer", "")) == proposer:
		var last := 0
		for h: Dictionary in (up.get("history", []) as Array):
			last = maxi(last, int(h.get("turn", 0)))
		var cooldown := int(cfg(rules).get("universal_reproposal_cooldown_turns", 12))
		var wait := cooldown - (state.turn - last)
		if wait > 0:
			return "traité rejeté récemment : nouvelle proposition possible dans %d tour(s)" % wait
	return ""


static func respond_universal(state: GameState, proposal_id: String, nation: String,
		accept: bool, reason: String, rules: Dictionary) -> Dictionary:
	var up: Dictionary = state.diplomacy.get("universal_pact", {})
	if up.is_empty() or str(up.get("proposal", "")) != proposal_id or str(up.get("status", "")) != "negotiating":
		return {"ok": false, "reason": "aucune négociation universelle en cours"}
	var participants: Array = up["participants"]
	if not participants.has(nation):
		return {"ok": false, "reason": "État non participant"}
	var responses: Dictionary = up["responses"]
	if responses.has(nation):
		return {"ok": false, "reason": "réponse déjà enregistrée"}
	responses[nation] = {"accept": accept, "reason": reason, "turn": state.turn}
	(up["history"] as Array).append({"turn": state.turn, "nation": nation, "accept": accept, "reason": reason})
	# Historique diplomatique persistant (Phase III).
	RelationsSystem.record(state, nation, str(up["proposer"]), "proposal_accepted" if accept else "proposal_rejected", "universal_pact", rules)
	state.log_event("paix", "%s %s le traité universel%s" % [
		state.nations[nation]["name_fr"], "accepte" if accept else "refuse",
		(" : " + reason) if reason != "" else "."], [nation])
	if responses.size() == participants.size():
		var verdict := universal_verdict(state, up, rules)
		if bool(verdict["ok"]):
			# STABILIZATION 01 : inclure le proposant comme signataire — l'ordre interne des
			# participants ne doit pas déterminer le vainqueur. MATURITY 06 lot 6 : seuls les
			# États qui ont accepté signent ; aucun État n'est signataire sans son consentement.
			var signatories: Array = [str(up["proposer"])] + (verdict["accepted"] as Array)
			var result := universal_pact(state, signatories, rules)
			if bool(result.get("ok", false)):
				up["status"] = "signed"
				(up["history"] as Array).append({"turn": state.turn, "event": "signed", "treaty": result["treaty"]["id"]})
				return {"ok": true, "signed": true}
			up["status"] = "blocked"
			return {"ok": false, "reason": str(result.get("reason", "conditions non réunies")), "signed": false}
		up["status"] = "rejected"
		return {"ok": false, "reason": str(verdict["reason"]), "signed": false}
	return {"ok": true, "signed": false}


## MATURITY 06 lot 6 (décision du directeur) : majorité qualifiée. Le traité est adopté si la part
## d'acceptations atteint `min_acceptance_share` des participants ET, si `great_powers_required`,
## si toutes les grandes puissances participantes (États jouables) ont accepté. Sans configuration,
## l'unanimité historique s'applique. Les critères d'acceptation de chaque État ne changent pas.
static func universal_verdict(state: GameState, up: Dictionary, rules: Dictionary) -> Dictionary:
	var sig: Dictionary = cfg(rules).get("universal_signature", {})
	var min_share := float(sig.get("min_acceptance_share", 1.0))
	var gp_required := bool(sig.get("great_powers_required", true))
	var participants: Array = up.get("participants", [])
	var responses: Dictionary = up.get("responses", {})
	var accepted: Array = []
	var gp_refused: Array = []
	for p: String in participants:
		var yes := responses.has(p) and bool((responses[p] as Dictionary).get("accept", false))
		if yes:
			accepted.append(p)
		elif gp_required and bool((state.nations.get(p, {}) as Dictionary).get("playable", false)):
			gp_refused.append(p)
	var share := float(accepted.size()) / maxf(1.0, float(participants.size()))
	var reason := ""
	if not gp_refused.is_empty():
		reason = "grande(s) puissance(s) opposée(s) : %s" % ", ".join(gp_refused.map(
			func(n: String) -> String: return str(state.nations[n]["name_fr"])))
	elif share + 0.000001 < min_share:
		reason = "majorité qualifiée non atteinte (%d / %d, %.0f %% requis)" % [accepted.size(), participants.size(), 100.0 * min_share]
	return {"ok": reason == "", "reason": reason, "accepted": accepted, "share": share,
		"required": ceili(min_share * participants.size() - 0.000001), "great_powers_refused": gp_refused}


## Une réponse IA par tour au plus, pour une signature progressive et observable.
static func tick_universal(state: GameState, rules: Dictionary) -> void:
	var up: Dictionary = state.diplomacy.get("universal_pact", {})
	if up.is_empty() or str(up.get("status", "")) != "negotiating":
		return
	var responses: Dictionary = up["responses"]
	for p: String in up["participants"]:
		if responses.has(p):
			continue
		if state.human_nations.has(p):
			continue  # le joueur répond via l'interface
		var decision := DiplomaticAI.decide_universal(state, p, rules)
		respond_universal(state, str(up["proposal"]), p, bool(decision["accept"]),
			str(decision["reason"]), rules)
		return


static func withdraw_universal(state: GameState) -> String:
	var up: Dictionary = state.diplomacy.get("universal_pact", {})
	if up.is_empty() or str(up.get("status", "")) != "negotiating":
		return "aucune négociation à retirer"
	up["status"] = "withdrawn"
	(up["history"] as Array).append({"turn": state.turn, "event": "withdrawn"})
	var pid := str(up.get("proposal", ""))
	for p: Dictionary in state.proposals:
		if str(p["id"]) == pid:
			p["status"] = "withdrawn"
	return ""


static func universal_progress(state: GameState) -> Dictionary:
	var up: Dictionary = state.diplomacy.get("universal_pact", {})
	if up.is_empty():
		return {"status": "none", "accepted": [], "refused": [], "pending": [], "reasons": {}}
	var responses: Dictionary = up["responses"]
	var accepted: Array = []
	var refused: Array = []
	var pending: Array = []
	var reasons := {}
	for p: String in up["participants"]:
		if responses.has(p):
			var r: Dictionary = responses[p]
			if bool(r.get("accept", false)):
				accepted.append(p)
			else:
				refused.append(p)
			reasons[p] = str(r.get("reason", ""))
		else:
			pending.append(p)
	return {"status": str(up["status"]), "proposer": str(up.get("proposer", "")),
		"accepted": accepted, "refused": refused, "pending": pending, "reasons": reasons}


## P6 — pacte universel. Règles impératives préservées :
## - tous les États doivent signer (`nations` = proposant + tous les participants consentants) ;
## - le proposant reste le vainqueur indépendamment de l'ordre ;
## - aucun État n'est signataire sans son consentement ;
## - l'historique du traité reste consultable.
## Concernant l'occupation : la condition `universal_peace_requires_regions` porte sur la SOUVERAINETÉ,
## pas sur l'absence d'occupation militaire. Un État occupé (contrôle ≠ souveraineté) reste souverain et
## peut signer ; seule la perte de souveraineté territoriale (régions dont le souverain n'est pas un
## signataire) pénalise. Une occupation ne contourne pas les règles de souveraineté ni le consentement.
static func universal_pact(state: GameState, nations: Array, rules: Dictionary, proposer_override: String = "") -> Dictionary:
	var threshold := float(cfg(rules).get("universal_peace_requires_regions", 0.9))
	var total := state.regions.size()
	var sovereign_ok := 0
	var occupied_sovereign := 0
	for rid: String in state.regions:
		var sov := str(state.regions[rid].get("sovereign", ""))
		var con := str(state.regions[rid].get("controller", ""))
		# souveraineté intacte ET souverain signataire ; l'occupation militaire n'est PAS exigée d'être levée.
		if nations.has(sov):
			sovereign_ok += 1
			if con != sov:
				occupied_sovereign += 1
	if total == 0 or float(sovereign_ok) / float(total) < threshold:
		return {"ok": false, "reason": "souveraineté insuffisante pour la paix universelle"}
	var proposer := proposer_override
	var up: Dictionary = state.diplomacy.get("universal_pact", {})
	if proposer == "" and not up.is_empty():
		proposer = str(up.get("proposer", ""))
	# le proposant reste vainqueur ; ordre indifférent. (STABILIZATION 01 / P6)
	var t := {"id": state.new_id("universal_pact"), "signed_turn": state.turn,
		"type": "universal", "proposer": proposer, "members": nations.duplicate(true), "status": "active",
		"note": "Pacte universel — distinct d'un traité bilatéral (condition de victoire diplomatique).",
		"occupied_regions_at_signing": occupied_sovereign,
		"sovereign_regions": sovereign_ok, "total_regions": total,
		"history": [{"turn": state.turn, "action": "signed", "by": proposer}]}
	(state.diplomacy["peace_treaties"] as Array).append(t)
	# paix universelle : cesse les hostilités entre signataires ; la souveraineté territoriale n'est
	# PAS transférée ici. MATURITY 06 lot 6 : un non-signataire n'est pas engagé par le traité.
	state.wars = state.wars.filter(func(w: Dictionary) -> bool:
		return not (nations.has(str(w["a"])) and nations.has(str(w["b"]))))
	state.log_event("paix", "Pacte universel d'unité internationale signé par %s." % str(nations), nations)
	return {"ok": true, "treaty": t}
