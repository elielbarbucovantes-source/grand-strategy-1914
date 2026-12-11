class_name SimProfiler
extends RefCounted
## MATURITY 06 — chronométrage par système, DÉSACTIVÉ par défaut.
## Instrumentation pure : ne lit ni n'écrit l'état de simulation, n'est pas sérialisée et
## n'influence aucune décision (les checksums de campagne restent identiques).
## Usage (outil) : SimProfiler.enabled = true ; SimProfiler.reset() ; … ; SimProfiler.report()

static var enabled: bool = false
static var totals: Dictionary = {}
static var calls: Dictionary = {}


static func now() -> int:
	return Time.get_ticks_usec() if enabled else 0


## Ajoute la durée écoulée depuis `since` (valeur de `now()`) au poste `label`.
static func add(label: String, since: int) -> void:
	if not enabled:
		return
	totals[label] = int(totals.get(label, 0)) + (Time.get_ticks_usec() - since)
	calls[label] = int(calls.get(label, 0)) + 1


static func reset() -> void:
	totals = {}
	calls = {}


## Postes triés par coût décroissant : [{label, total_ms, calls, share}].
static func report() -> Array:
	var grand := 0
	for k: String in totals:
		grand += int(totals[k])
	var out: Array = []
	for k: String in totals:
		out.append({"label": k, "total_ms": float(totals[k]) / 1000.0, "calls": int(calls.get(k, 0)),
			"share": float(totals[k]) / maxf(1.0, float(grand))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["total_ms"]) > float(b["total_ms"]))
	return out
