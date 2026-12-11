extends SceneTree
## MATURITY 06 — profilage par système et trace des composantes HDI d'une campagne autonome.
## Usage : godot --headless --path . --script tools/m06_profile.gd -- <graine> <tours>
## Le profileur (SimProfiler) ne modifie pas la simulation : le checksum final doit être
## identique à celui d'une campagne non profilée (mêmes graine et tours).

var seed_value: int = 1914
var target: int = 480
var s: GameSession
var checkpoints: Array = [120, 240, 360, 480]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: seed_value = int(args[0])
	if args.size() > 1: target = int(args[1])
	SimProfiler.enabled = true
	SimProfiler.reset()
	s = GameSession.create()
	s.new_game("france", 1, seed_value)
	var guard := 0
	var seg_start := Time.get_ticks_msec()
	var seg_turns := 0
	var prev_totals: Dictionary = {}
	var prev_cp := 0
	while s.state.turn < target and guard < target * 5:
		guard += 1
		var t0 := Time.get_ticks_usec()
		var r := s.end_turn()
		SimProfiler.add("_tour_complet", t0)
		if r.has("error") and not s.state.active_battles.is_empty():
			s.state.active_battles.clear()
			continue
		seg_turns += 1
		if s.state.turn in checkpoints or s.state.turn == target:
			var wall := Time.get_ticks_msec() - seg_start
			print("SEGMENT seed=%d t=%d..%d tours=%d ms_par_tour=%d" % [seed_value, prev_cp, s.state.turn,
				seg_turns, wall / maxi(1, seg_turns)])
			_segment_profile(prev_totals, seg_turns)
			_hdi_trace()
			prev_totals = SimProfiler.totals.duplicate()
			prev_cp = s.state.turn
			seg_start = Time.get_ticks_msec()
			seg_turns = 0
	print("PROFIL_TOTAL seed=%d tours=%d" % [seed_value, s.state.turn])
	for row: Dictionary in SimProfiler.report():
		print("  %-28s %10.0f ms  %6.1f %%  appels=%d" % [row["label"], row["total_ms"], float(row["share"]) * 100.0, row["calls"]])
	print("CHECKSUM seed=%d tours=%d %s victoire=%s" % [seed_value, s.state.turn, s.state.checksum(),
		str(s.state.victory.get("status", "ongoing"))])
	quit()


## Coût moyen par tour de chaque poste sur le segment écoulé (fait apparaître ce qui croît).
func _segment_profile(prev: Dictionary, turns: int) -> void:
	var rows: Array = []
	for k: String in SimProfiler.totals:
		var d := int(SimProfiler.totals[k]) - int(prev.get(k, 0))
		rows.append([k, float(d) / 1000.0 / maxf(1.0, float(turns))])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	for r: Array in rows.slice(0, 9):
		print("  SEG %-28s %8.1f ms/tour" % [r[0], r[1]])


func _hdi_trace() -> void:
	var rows: Array = []
	for nid: String in s.state.nation_order:
		var h := VictorySystem.hdi(s.state, nid, s.rules["phase7"])
		rows.append([float(h["score"]), nid, h.get("components", {})])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var med: Array = rows[rows.size() / 2]
	var lead: Array = rows[0]
	print("HDI t=%d leader=%s %.4f mediane=%s %.4f ratio=%.4f (seuil 1,25)" % [s.state.turn, lead[1],
		lead[0], med[1], med[0], float(lead[0]) / maxf(0.0001, float(med[0]))])
	for r: Array in [lead, med]:
		var c: Dictionary = r[2]
		print("  HDI_COMP %s vie=%.3f education=%.3f revenu=%.3f (brut %.3f) alimentation=%.3f institutions=%.3f technos=%d" % [
			r[1], float(c.get("life", 0)), float(c.get("education", 0)), float(c.get("income", 0)),
			float(c.get("income_raw", 0)), float(c.get("food", 0)), float(c.get("institutions", 0)), int(c.get("techs", 0))])
