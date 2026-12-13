class_name PlayerGuide
extends RefCounted
## MATURITY 06 — guidage du joueur. LECTURE SEULE : chaque valeur provient des systèmes
## existants (victoire, politique, diplomatie, paix) ; rien n'est stocké dans l'état, aucune
## règle n'est modifiée et aucun conseil ne promet un effet que la simulation ne produit pas.

const DECISION_LABELS := {
	"social_reform": "Réforme sociale",
	"fiscal_reform": "Réforme fiscale",
	"public_spending": "Dépenses publiques",
	"cohesion_campaign": "Campagne de cohésion",
	"political_concession": "Concession politique",
	"mobilization_effort": "Effort de mobilisation",
}

## Leviers réels de chaque composante de l'IDH (cf. VictorySystem.hdi).
const HDI_LEVERS := {
	"life": "espérance de vie : sécurité alimentaire (grain) et stabilité intérieure",
	"education": "éducation : chaque technologie acquise compte (onglet Recherche)",
	"income": "revenu : urbanisation et technologies de modernisation industrielle",
	"food": "sécurité alimentaire : stocks et approvisionnement en grain (onglet Économie)",
	"institutions": "institutions : confiance, stabilité, tensions sociales basses, et la paix (la guerre pénalise)",
	"development_capital": "capital de développement : réformes sociales régulières (onglet Politique)",
}

const COMPONENT_LABELS := {
	"life": "espérance de vie", "education": "éducation", "income": "revenu",
	"food": "sécurité alimentaire", "institutions": "institutions",
	"development_capital": "capital de développement",
}


static func decision_label(kind: String) -> String:
	return str(DECISION_LABELS.get(kind, kind.replace("_", " ")))


static func status_label(status: String) -> String:
	return str({"ongoing": "en cours", "finished": "terminée"}.get(status, status))


static func condition_label(condition: String) -> String:
	return str({"human_development": "développement humain", "diplomatic": "traité universel",
		"military": "militaire", "military_tie": "militaire collective"}.get(condition, condition))


## Mois restant avant qu'une réforme sociale soit de nouveau acceptée (0 = possible ce mois).
static func reform_wait(state: GameState, nid: String, p7: Dictionary) -> int:
	return decision_wait(state, nid, "social_reform", p7)


## Mois restant avant qu'une décision soit de nouveau acceptée (délai lu dans la règle).
static func decision_wait(state: GameState, nid: String, kind: String, p7: Dictionary) -> int:
	var cooldown := PoliticalSystem.cooldown_months(kind, p7.get("politics", {}))
	var wait := 0
	for d: Dictionary in state.politics.get("decisions", []):
		if str(d["nation"]) == nid and str(d["kind"]) == kind:
			wait = maxi(wait, cooldown - (state.turn - int(d["turn"])))
	return maxi(0, wait)


static func _queued(session: GameSession, type: String, kind: String = "") -> bool:
	for o: Dictionary in session.player_orders():
		if str(o.get("type", "")) == type and (kind == "" or str(o.get("kind", "")) == kind):
			return true
	return false


## Trois voies de victoire, avec progression [0, 1], état chiffré et conseils réels.
static func objectives(session: GameSession) -> Array:
	var st := session.state
	var me := st.player_nation
	var p7: Dictionary = session.rules["phase7"]
	var rules_v: Dictionary = p7["victory"]
	var out: Array = []
	# 1. Militaire.
	var share := VictorySystem.military_share(st, me, p7)
	var mil_thr := float(rules_v["military"]["threshold"])
	var enemies: Array = []
	for w: Dictionary in st.wars:
		if str(w["a"]) == me:
			enemies.append(str(st.nations[str(w["b"])]["name_fr"]))
		elif str(w["b"]) == me:
			enemies.append(str(st.nations[str(w["a"])]["name_fr"]))
	var mil_adv: Array = []
	mil_adv.append("En guerre contre : %s." % (", ".join(enemies) if not enemies.is_empty() else "personne"))
	mil_adv.append("Seules les régions que vous contrôlez comptent ; il faut en tenir %d sur %d." % [
		ceili(mil_thr * st.regions.size()), st.regions.size()])
	mil_adv.append("La condition est affichée lorsqu'elle est remplie, sans fin de partie automatique.")
	out.append({"id": "military", "title": "Victoire militaire",
		"progress": clampf(share / maxf(0.0001, mil_thr), 0.0, 1.0),
		"status": "contrôle %.1f %% des régions (objectif %.0f %%)" % [100.0 * share, 100.0 * mil_thr],
		"advice": mil_adv})
	# 2. Développement humain.
	var hdi := VictorySystem.hdi(st, me, p7)
	var prog := VictorySystem.hdi_progress(st, me, p7)
	var hcfg: Dictionary = rules_v["hdi"]
	var thr := float(hcfg["relative_threshold"])
	var dur := int(hcfg["duration_months"])
	var hdi_adv: Array = []
	if int(hdi["population"]) < int(hcfg.get("min_population", 5000000)) or float(hdi["industry"]) < float(hcfg.get("min_industry", 0.3)):
		hdi_adv.append("Conditions structurelles NON remplies (population ≥ %s et industrie ≥ %.2f) : cette voie est fermée tant qu'elles manquent." % [
			str(int(hcfg.get("min_population", 5000000))), float(hcfg.get("min_industry", 0.3))])
	var comps: Dictionary = hdi["components"]
	var weakest := ""
	for k: String in ["life", "education", "income", "food", "institutions"]:
		if weakest == "" or float(comps[k]) < float(comps[weakest]):
			weakest = k
	hdi_adv.append("Composante la plus faible : %s (%.2f) — levier : %s." % [
		COMPONENT_LABELS[weakest], float(comps[weakest]), HDI_LEVERS[weakest]])
	var wait := reform_wait(st, me, p7)
	var dev_cfg: Dictionary = p7["politics"].get("development_capital", {})
	hdi_adv.append("Capital de développement %.0f / %.0f : %s" % [
		float(PoliticalSystem.summary(st, me)["development_capital"]), float(dev_cfg.get("max", 100.0)),
		"réforme sociale possible ce mois-ci." if wait == 0 else "prochaine réforme sociale dans %d mois." % wait])
	out.append({"id": "hdi", "title": "Développement humain (IDH)",
		"progress": clampf(float(prog["ratio"]) / maxf(0.0001, thr), 0.0, 1.0),
		"status": "IDH %.3f ; %.2f × la médiane des autres États (objectif %.2f ×, tenu %d mois : %d / %d)" % [
			float(prog["score"]), float(prog["ratio"]), thr, dur, int(prog["streak"]), dur],
		"advice": hdi_adv})
	# 3. Traité universel.
	var up := PeaceSystem.universal_progress(st)
	var total := st.nation_order.size() - 1
	var accepted := (up["accepted"] as Array).size()
	var treaty_adv: Array = []
	var signed := false
	for t: Dictionary in st.diplomacy.get("peace_treaties", []):
		if str(t.get("type", "")) == "universal" and str(t.get("status", "")) == "active":
			signed = true
	var ustatus := str(up["status"])
	if signed:
		treaty_adv.append("Traité signé.")
	elif ustatus == "negotiating":
		treaty_adv.append("Négociation en cours : %d acceptation(s), %d refus, %d en attente." % [
			accepted, (up["refused"] as Array).size(), (up["pending"] as Array).size()])
		if (up["pending"] as Array).has(me):
			treaty_adv.append("Votre réponse est attendue (onglet Diplomatie).")
	else:
		var block := PeaceSystem.universal_proposal_block(st, me, session.rules)
		treaty_adv.append(("Proposition possible depuis l'onglet Diplomatie." if block == "" else "Proposition impossible : %s." % block))
	var sig: Dictionary = PeaceSystem.cfg(session.rules).get("universal_signature", {})
	var need := ceili(float(sig.get("min_acceptance_share", 1.0)) * total - 0.000001)
	treaty_adv.append("Il faut %d acceptations sur %d%s ; seuls les États qui acceptent signent." % [need, total,
		", dont toutes les grandes puissances" if bool(sig.get("great_powers_required", true)) else ""])
	treaty_adv.append("Les signataires doivent aussi détenir au moins %.0f %% des régions." % (100.0 * float(PeaceSystem.cfg(session.rules).get("universal_peace_requires_regions", 0.9))))
	treaty_adv.append("Les États en guerre ou méfiants refusent : la confiance se construit par les accords tenus.")
	out.append({"id": "treaty", "title": "Traité de Paix et d'Unité Internationale",
		"progress": 1.0 if signed else (minf(1.0, float(accepted) / maxf(1.0, float(need))) if ustatus == "negotiating" else 0.0),
		"status": "signé" if signed else ("%d / %d acceptations requises" % [accepted, need] if ustatus == "negotiating" else "non proposé" if ustatus == "none" else "dernière tentative : %s" % ustatus),
		"advice": treaty_adv})
	return out


## Points d'attention du mois, tirés de l'état réel (aucun n'est inventé).
static func checklist(session: GameSession) -> Array:
	var st := session.state
	var me := st.player_nation
	var p7: Dictionary = session.rules["phase7"]
	var out: Array = []
	if not session.current_battle().is_empty():
		out.append("Une bataille est en cours : elle doit être jouée ou résolue avant la fin du mois.")
	var pending := DiplomacySystem.pending_for(st, me)
	if not pending.is_empty():
		out.append("%d proposition(s) diplomatique(s) attendent votre réponse (onglet Diplomatie)." % pending.size())
	var up := PeaceSystem.universal_progress(st)
	if str(up["status"]) == "negotiating" and (up["pending"] as Array).has(me):
		out.append("Le traité universel attend votre réponse (onglet Diplomatie).")
	var pol := PoliticalSystem.summary(st, me)
	if str(pol["crisis"]) != "":
		out.append("Crise intérieure active : %s (onglet Politique)." % str(pol["crisis"]))
	var costs: Dictionary = p7["politics"]["decisions"]["costs"]
	var reform_cost := float((costs.get("social_reform", {}) as Dictionary).get("money", 0.0))
	var money := float((st.economy["stocks"].get(me, {}) as Dictionary).get("money", 0.0))
	# Décisions déjà préparées ce mois : elles comptent dans `max_per_turn` et engagent le trésor
	# avant la réforme (résolution dans l'ordre de la file, cf. PoliticalSystem.apply_decision).
	var max_per_turn := int((p7["politics"]["decisions"] as Dictionary).get("max_per_turn", 2))
	var n_decisions := 0
	for d: Dictionary in st.politics.get("decisions", []):
		if str(d["nation"]) == me and int(d["turn"]) == st.turn:
			n_decisions += 1
	for o: Dictionary in session.player_orders():
		if str(o.get("type", "")) == Orders.POLITICAL_DECISION:
			n_decisions += 1
			money -= float((costs.get(str(o.get("kind", "")), {}) as Dictionary).get("money", 0.0))
	if _queued(session, Orders.POLITICAL_DECISION, "social_reform"):
		out.append("Réforme sociale ordonnée ce mois-ci.")
	elif reform_wait(st, me, p7) == 0:
		if n_decisions >= max_per_turn:
			out.append("Réforme sociale permise, mais le maximum de %d décisions politiques ce mois est déjà atteint." % max_per_turn)
		elif money >= reform_cost:
			out.append("Une réforme sociale est possible (coût %.0f, trésor %.0f) : elle accroît durablement l'IDH." % [reform_cost, money])
		else:
			out.append("Réforme sociale permise, mais trésor insuffisant (%.0f / %.0f)." % [money, reform_cost])
	var orders := session.player_orders().size()
	out.append("%d ordre(s) préparé(s) ce mois. « Fin du mois ▶ » résout le tour (un tour = un mois)." % orders)
	return out


static func help_text() -> String:
	return "[b]Bienvenue.[/b] Vous dirigez un pays de 1914 ; les 21 autres États sont gouvernés par l'IA et ne vous obéissent pas.\n\n" \
		+ "[b]Un tour = un mois.[/b] Préparez vos ordres dans les onglets du panneau de droite, puis cliquez sur « Fin du mois ▶ ». Tous les pays agissent en même temps.\n\n" \
		+ "[b]Trois façons de gagner[/b] (onglet [b]Victoire[/b], qui indique votre progression et la prochaine étape) :\n" \
		+ "  1. [b]Militaire[/b] : contrôler 90 % des régions.\n" \
		+ "  2. [b]Développement humain[/b] : un IDH d'au moins 1,25 × la médiane des autres États, tenu 6 mois. Voie longue (plusieurs décennies) : réformes sociales régulières, recherche, stabilité, paix.\n" \
		+ "  3. [b]Traité universel[/b] : faire accepter le Traité de Paix et d'Unité Internationale par une large majorité des autres États, dont toutes les grandes puissances.\n\n" \
		+ "[b]Où agir[/b] : Politique (réformes, stabilité), Recherche (technologies), Économie (commerce, priorités industrielles), Diplomatie (accords, guerre, paix, traité), Armée (mobilisation ; déplacer une armée : la sélectionner sur la carte puis cliquer une région).\n\n" \
		+ "La barre d'état en bas indique le résultat de chaque ordre et du mois écoulé. Cette aide reste accessible par le bouton « Aide »."
