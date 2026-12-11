class_name RelationsSystem
extends RefCounted
## Phase III.A — relations bilatérales multidimensionnelles, historique et réputation.
## Aucune dépendance à l'interface. Tout est déterministe et sérialisable.


## P4 — politique de conservation mémoire diplomatique (bornée, sans amnésie).
## Événements MAJEURS : conservés intégralement à vie (ruptures, trahisons, engagements, paix, guerres…).
const MEMORY_MAJOR_KINDS := [
	"treaty_broken", "alliance_betrayal", "declared_war", "peace_signed", "universal_pact",
	"alliance_exit", "treaty_signed", "treaty_respected", "proposal_accepted", "mediation_accepted",
	"army_surrendered", "region_lost", "government_change", "capitulation",
]
## Événements alimentant la réputation : toujours conservés (cohérence confiance/réputation).
const MEMORY_REPUTATION_KINDS := [
	"treaty_broken", "alliance_betrayal", "declared_war", "alliance_exit",
	"treaty_signed", "treaty_respected", "proposal_accepted", "peace_signed", "mediation_accepted",
]
## Plafond dur d'événements DÉTAILLÉS (non majeurs) par observateur ; les plus anciens sont synthétisés.
const MEMORY_MAX_DETAILED_DEFAULT := 240
const MEMORY_SYNTHETIC_KIND := "memory_summary"


static func key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a


static func cfg(rules: Dictionary) -> Dictionary:
	var d: Variant = rules.get("diplomacy", {}).get("relations")
	return d if d is Dictionary else {}


## Fenêtre de mémoire (tours) pour les événements non majeurs ; `diplomacy.ai.memory_window_turns`.
static func memory_window_turns(rules: Dictionary) -> int:
	var dip: Dictionary = rules.get("diplomacy", {})
	var ai: Dictionary = dip.get("ai", {}) if dip.get("ai", {}) is Dictionary else {}
	return maxi(0, int(ai.get("memory_window_turns", 12)))


static func memory_max_detailed(rules: Dictionary) -> int:
	var c := cfg(rules)
	return maxi(16, int(c.get("memory_max_detailed", MEMORY_MAX_DETAILED_DEFAULT)))


static func is_major(kind: String) -> bool:
	return MEMORY_MAJOR_KINDS.has(kind)


static func is_reputation_kind(kind: String) -> bool:
	return MEMORY_REPUTATION_KINDS.has(kind)


static func ensure(state: GameState, a: String, b: String, rules: Dictionary) -> Dictionary:
	if a == b or not state.nations.has(a) or not state.nations.has(b):
		return {}
	var k := key(a, b)
	if not state.relations.has(k):
		var initial: Dictionary = cfg(rules).get("initial", {})
		var rel: Dictionary = {}
		for dim: String in initial:
			rel[dim] = float(initial[dim])
		rel["history"] = []
		state.relations[k] = rel
	return state.relations[k]


static func between(state: GameState, a: String, b: String, rules: Dictionary) -> Dictionary:
	return ensure(state, a, b, rules)


static func adjust(state: GameState, a: String, b: String, rules: Dictionary, changes: Dictionary, reason: String) -> void:
	var rel := ensure(state, a, b, rules)
	if rel.is_empty():
		return
	var c := cfg(rules)
	var lo := float(c.get("min", 0))
	var hi := float(c.get("max", 100))
	for dim: String in changes:
		if rel.has(dim):
			rel[dim] = clampf(float(rel[dim]) + float(changes[dim]), lo, hi)
	var hist: Array = rel["history"]
	hist.append({"turn": state.turn, "by": a, "reason": reason, "changes": changes.duplicate(true)})
	if hist.size() > 120:
		hist.remove_at(0)


## Effet d'un événement mémorisé sur la relation et sur la réputation de l'acteur.
static func record(state: GameState, observer: String, actor: String, kind: String, detail: String, rules: Dictionary) -> void:
	if not state.memory.has(observer):
		state.memory[observer] = []
	(state.memory[observer] as Array).append({"turn": state.turn, "about": actor, "kind": kind, "detail": detail})
	prune_memory(state, observer, rules)
	var c := cfg(rules)
	var changes := {}
	match kind:
		"treaty_broken":
			changes = {"trust": float(c.get("treaty_broken_trust", -35)),
				"tensions": float(c.get("treaty_broken_tensions", 20)), "hostility": 12.0}
		"treaty_signed", "proposal_accepted":
			changes = {"trust": float(c.get("treaty_signed_trust", 6)),
				"cooperation": float(c.get("treaty_signed_cooperation", 5)), "tensions": -4.0}
		"treaty_respected":
			changes = {"trust": float(c.get("treaty_respected_trust", 3))}
		"declared_war":
			changes = {"trust": float(c.get("declaration_of_war_trust", -25)),
				"hostility": 20.0, "tensions": 25.0}
		"proposal_rejected":
			changes = {"tensions": float(c.get("proposal_rejected_tensions", 3))}
		"alliance_exit":
			# RESTORATION 02 : quitter un engagement est une action observable et coûteuse.
			changes = {"trust": float(c.get("exit_trust", -8)), "tensions": float(c.get("exit_tensions", 8)),
				"hostility": float(c.get("exit_hostility", 5))}
	if not changes.is_empty():
		adjust(state, observer, actor, rules, changes, kind)


## P4 — applique la politique de conservation à un observateur : borne le détail, synthétise l'ancien.
static func prune_memory(state: GameState, observer: String, rules: Dictionary) -> void:
	var arr: Array = state.memory.get(observer, [])
	if arr.size() <= memory_max_detailed(rules):
		# même sous le plafond, purge les non-majeurs hors fenêtre.
		_trim_window(state, observer, arr, rules)
		return
	_trim_window(state, observer, arr, rules)
	var arr2: Array = state.memory.get(observer, [])
	# plafond dur : évince les plus anciens NON majeurs, les synthétise.
	while _count_non_major(arr2) > memory_max_detailed(rules):
		var idx := _oldest_non_major_index(arr2)
		if idx < 0:
			break
		var ev: Dictionary = arr2[idx]
		_aggregate(state, observer, ev)
		arr2.remove_at(idx)
	state.memory[observer] = arr2


static func _trim_window(state: GameState, observer: String, arr: Array, rules: Dictionary) -> void:
	var window := memory_window_turns(rules)
	if window <= 0:
		return
	var cutoff := state.turn - window
	var kept: Array = []
	for m: Dictionary in arr:
		var kind := str(m.get("kind", ""))
		if kind == MEMORY_SYNTHETIC_KIND or is_major(kind) or is_reputation_kind(kind) or int(m.get("turn", 0)) >= cutoff:
			kept.append(m)
		else:
			_aggregate(state, observer, m)
	state.memory[observer] = kept


static func _count_non_major(arr: Array) -> int:
	var n := 0
	for m: Dictionary in arr:
		if not is_major(str(m.get("kind", ""))) and not is_reputation_kind(str(m.get("kind", ""))) and str(m.get("kind", "")) != MEMORY_SYNTHETIC_KIND:
			n += 1
	return n


static func _oldest_non_major_index(arr: Array) -> int:
	var best := -1
	var best_turn := 999999999
	for i: int in arr.size():
		var m: Dictionary = arr[i]
		var kind := str(m.get("kind", ""))
		if is_major(kind) or is_reputation_kind(kind) or kind == MEMORY_SYNTHETIC_KIND:
			continue
		if int(m.get("turn", 0)) < best_turn:
			best_turn = int(m.get("turn", 0))
			best = i
	return best


## Synthèse : compte les événements retirés par observateur/acteur/genre (jamais supprimés).
static func _aggregate(state: GameState, observer: String, ev: Dictionary) -> void:
	if not (state.memory_stats is Dictionary):
		state.memory_stats = {}
	if not state.memory_stats.has(observer):
		state.memory_stats[observer] = {}
	var stats: Dictionary = state.memory_stats[observer]
	var actor := str(ev.get("about", ""))
	var kind := str(ev.get("kind", ""))
	if not stats.has(actor):
		stats[actor] = {}
	var kinds: Dictionary = stats[actor]
	kinds[kind] = int(kinds.get(kind, 0)) + 1
	kinds["total"] = int(kinds.get("total", 0)) + 1
	kinds["first_turn"] = mini(int(kinds.get("first_turn", 999999999)), int(ev.get("turn", 0)))
	kinds["last_turn"] = maxi(int(kinds.get("last_turn", 0)), int(ev.get("turn", 0)))


## Synthèse lisible par l'IA pour un observateur (événements anciens agrégés).
static func memory_summary_for(state: GameState, observer: String) -> Dictionary:
	return (state.memory_stats.get(observer, {}) as Dictionary).duplicate(true)


static func monthly(state: GameState, rules: Dictionary) -> void:
	var c := cfg(rules)
	# MATURITY 06 : dépendance commerciale dérivée des échanges réels, calculée UNE fois par
	# tour (une seule passe sur les expéditions en cours). Flux ORIENTÉS : seules les
	# importations de X en provenance de Y créent une dépendance de X envers Y.
	# Aucun champ persistant supplémentaire.
	var flows_in: Dictionary = {}
	var imports: Dictionary = {}
	for tr: Dictionary in state.economy.get("trade", []):
		if str(tr.get("status", "")) != "in_transit":
			continue
		var src := str(tr["from"])
		var dst := str(tr["to"])
		var vol := float(tr.get("amount", 0.0))
		var fk := src + ">" + dst
		flows_in[fk] = float(flows_in.get(fk, 0.0)) + vol
		imports[dst] = float(imports.get(dst, 0.0)) + vol
	var interest_ctx := _interest_context(state)
	var drift: Dictionary = c.get("monthly_drift", {})
	for k: String in state.relations:
		var parts := k.split("|")
		if parts.size() != 2:
			continue
		var rel: Dictionary = state.relations[k]
		for dim: String in drift:
			if rel.has(dim):
				rel[dim] = clampf(float(rel[dim]) + float(drift[dim]), float(c.get("min", 0)), float(c.get("max", 100)))
		var a := parts[0]
		var b := parts[1]
		var lo := float(c.get("min", 0))
		if state.at_war(a, b):
			# Pendant la guerre : pression hostile/tensions, mais bornée (pas de dérive non justifiée).
			rel["hostility"] = clampf(float(rel.get("hostility", 10)) + float(c.get("war_hostility_per_month", 4)), lo, 100.0)
			rel["tensions"] = clampf(float(rel.get("tensions", 0)) + float(c.get("war_tensions_per_month", 6)), lo, 100.0)
		else:
			# P1 : désescalade hors guerre — la rivalité décroît lentement, la confiance dérive
			# doucement vers la baseline. Aucune accumulation artificielle. (Pas de reset auto des
			# tensions ici : la désescalade post-conflit est appliquée lors de la paix signée.)
			var rivalry_rec := float(c.get("peace_rivalry_recovery", 0.1))
			var tension_rec := float(c.get("peace_tension_recovery", 0.2))
			var trust_base := float(c.get("trust_baseline", 50.0))
			var trust_pull := float(c.get("trust_toward_baseline", 0.05))
			rel["rivalry"] = clampf(float(rel.get("rivalry", 20.0)) - rivalry_rec, lo, 100.0)
			rel["tensions"] = clampf(float(rel.get("tensions", 0.0)) - tension_rec, lo, 100.0)
			var tr := float(rel.get("trust", trust_base))
			rel["trust"] = clampf(tr + (trust_base - tr) * trust_pull, lo, 100.0)
		# Dépendance réelle : la relation a|b est unique (clé symétrique), elle porte donc la
		# dépendance la plus forte des deux sens — part des importations de a venant de b, ou
		# de b venant de a. Lissage 20 %/tour : une rupture commerciale la fait décroître.
		var dep_a := 0.0
		if float(imports.get(a, 0.0)) > 0.0:
			dep_a = float(flows_in.get(b + ">" + a, 0.0)) / float(imports[a])
		var dep_b := 0.0
		if float(imports.get(b, 0.0)) > 0.0:
			dep_b = float(flows_in.get(a + ">" + b, 0.0)) / float(imports[b])
		var target_dep := clampf(100.0 * maxf(dep_a, dep_b), 0.0, 100.0)
		var old_dep := float(rel.get("dependence", 10.0))
		rel["dependence"] = snappedf(old_dep + (target_dep - old_dep) * 0.2, 0.01)
		# MATURITY 06 lot 3 : intérêts communs dérivés de la situation réelle (ennemis et
		# alliés partagés, régions disputées, guerre mutuelle), lissés lentement.
		var target_int := interest_target(state, a, b, rules, interest_ctx)
		var old_int := float(rel.get("interests", target_int))
		var smooth := float(interest_cfg(rules).get("smoothing", 0.1))
		rel["interests"] = snappedf(clampf(old_int + (target_int - old_int) * smooth, lo, 100.0), 0.01)
	for nid: String in state.nation_order:
		state.reputation[nid] = reputation(state, nid, rules)
	# P4 : applique la conservation mémoire à tous les observateurs.
	for observer: String in state.memory.keys():
		prune_memory(state, observer, rules)


static func interest_cfg(rules: Dictionary) -> Dictionary:
	var v: Variant = cfg(rules).get("interests_model", {})
	return v if v is Dictionary else {}


## Contexte partagé du calcul des intérêts, construit en une passe : ennemis (guerres),
## alliés (traités d'alliance actifs) et régions disputées (souverain ≠ contrôleur).
static func _interest_context(state: GameState) -> Dictionary:
	var enemies: Dictionary = {}
	for w: Dictionary in state.wars:
		var wa := str(w["a"])
		var wb := str(w["b"])
		if not enemies.has(wa): enemies[wa] = {}
		if not enemies.has(wb): enemies[wb] = {}
		enemies[wa][wb] = true
		enemies[wb][wa] = true
	var allies: Dictionary = {}
	for t: Dictionary in state.treaties:
		if str(t.get("status", "")) != "active" or str(t.get("type", "")) != "alliance":
			continue
		for m: Variant in (t.get("members", []) as Array):
			for o: Variant in (t.get("members", []) as Array):
				if str(m) == str(o):
					continue
				if not allies.has(str(m)): allies[str(m)] = {}
				allies[str(m)][str(o)] = true
	var contested: Dictionary = {}
	for rid: String in state.regions:
		var r: Dictionary = state.regions[rid]
		var sov := str(r.get("sovereign", ""))
		var ctl := str(r.get("controller", sov))
		if sov == "" or ctl == "" or sov == ctl:
			continue
		var ck := key(sov, ctl)
		contested[ck] = int(contested.get(ck, 0)) + 1
	return {"enemies": enemies, "allies": allies, "contested": contested}


## Cible des intérêts communs de a et b (0–100). Monte avec des ennemis ou alliés communs,
## baisse avec des régions disputées entre eux et la guerre mutuelle. Paramètres :
## diplomacy_rules.relations.interests_model. Aucun bonus envers le joueur.
static func interest_target(state: GameState, a: String, b: String, rules: Dictionary,
		ctx: Dictionary = {}) -> float:
	var ic := interest_cfg(rules)
	if ctx.is_empty():
		ctx = _interest_context(state)
	var cap := int(ic.get("max_counted", 2))
	var en_a: Dictionary = (ctx["enemies"] as Dictionary).get(a, {})
	var en_b: Dictionary = (ctx["enemies"] as Dictionary).get(b, {})
	var common_enemies := 0
	for x: String in en_a:
		if x != b and en_b.has(x):
			common_enemies += 1
	var al_a: Dictionary = (ctx["allies"] as Dictionary).get(a, {})
	var al_b: Dictionary = (ctx["allies"] as Dictionary).get(b, {})
	var common_allies := 0
	for x: String in al_a:
		if x != b and al_b.has(x):
			common_allies += 1
	var disputed := int((ctx["contested"] as Dictionary).get(key(a, b), 0))
	var target := float(ic.get("baseline", 20.0))
	target += float(ic.get("common_enemy", 15.0)) * mini(common_enemies, cap)
	target += float(ic.get("common_ally", 8.0)) * mini(common_allies, cap)
	target -= float(ic.get("contested_region", 8.0)) * mini(disputed, int(ic.get("max_contested", 3)))
	if en_a.has(b):
		target -= float(ic.get("mutual_war", 20.0))
	return clampf(target, 0.0, 100.0)


## Réputation : engagements respectés positifs, trahisons et déclarations négatives.
static func reputation(state: GameState, nid: String, rules: Dictionary) -> float:
	var c := cfg(rules)
	var w := float(c.get("reputation_weight", 0.6))
	var score := 0.0
	var observers: Array = (state.memory as Dictionary).keys()
	observers.sort()
	for observer: String in observers:
		if observer == nid or not (state.memory[observer] is Array):
			continue
		for m: Dictionary in state.memory[observer]:
			if m.get("about", "") != nid:
				continue
			match str(m.get("kind", "")):
				"treaty_broken", "declared_war", "alliance_betrayal":
					score -= 8.0 * w
				"alliance_exit":
					score -= 4.0 * w
				"treaty_signed", "treaty_respected", "proposal_accepted":
					score += 2.0 * w
				"mediation_accepted", "peace_signed":
					score += 3.0 * w
	# RESTORATION 02 : la dégradation liée à un changement de gouvernement est persistante
	# (elle n'est pas écrasée par le recalcul mensuel de la réputation).
	var pol: Dictionary = (state.politics.get("states", {}) as Dictionary).get(nid, {})
	score -= float(pol.get("government_penalty", 0.0))
	return snappedf(clampf(score, -100.0, 100.0), 0.0001)


static func summary(state: GameState, a: String, b: String, rules: Dictionary) -> String:
	var r := between(state, a, b, rules)
	if r.is_empty():
		return "aucune relation"
	return "confiance %.0f | hostilité %.0f | coopération %.0f | rivalité %.0f | tensions %.0f" % [
		float(r.get("trust", 50)), float(r.get("hostility", 10)), float(r.get("cooperation", 20)),
		float(r.get("rivalry", 20)), float(r.get("tensions", 0))]
