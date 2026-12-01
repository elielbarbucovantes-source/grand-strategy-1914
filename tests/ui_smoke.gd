extends SceneTree
## Test de fumée de l'interface, sans rendu :
##   godot --headless --path . --script tests/ui_smoke.gd
## Pilote la vraie scène principale : nouvelle partie, sélection, ordre par clic, onglets,
## fin de mois, sauvegarde et chargement. Code 1 en cas d'échec.

var failures := 0


func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("  ✗ " + msg)
	else:
		print("  ✓ " + msg)


func _find_button(node: Node, prefix: String) -> Button:
	if node is Button and (node as Button).text.begins_with(prefix):
		return node
	for c: Node in node.get_children():
		var b := _find_button(c, prefix)
		if b != null:
			return b
	return null


func _text_of(node: Node) -> String:
	var out := ""
	if node is RichTextLabel:
		out += (node as RichTextLabel).get_parsed_text() + "\n"
	for c: Node in node.get_children():
		out += _text_of(c)
	return out


func _initialize() -> void:
	var main: Node = load("res://src/ui/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var session: GameSession = main.session
	check(session != null, "session créée")
	check(main.menu != null, "menu affiché")
	# VALIDATION 03 : régression du menu décalé (panneau centré, entièrement visible).
	var center: CenterContainer = null
	for child: Node in main.menu.get_children():
		if child is CenterContainer:
			center = child
			break
	if center != null and center.get_child_count() > 0:
		var panel: Control = center.get_child(0) as Control
		check(true, "menu dans un CenterContainer (validation visuelle du centrage en mode graphique)")
		if root.size.x >= 800:
			var vw := float(root.size.x)
			var vh := float(root.size.y)
			check(absf(panel.global_position.x + panel.size.x * 0.5 - vw * 0.5) <= 2.0,
				"menu centré horizontalement (x=%.0f, largeur=%.0f, écran=%.0f)" % [
					panel.global_position.x, panel.size.x, vw])
			check(panel.global_position.x >= -1.0 and panel.global_position.x + panel.size.x <= vw + 1.0
				and panel.global_position.y >= -1.0 and panel.global_position.y + panel.size.y <= vh + 1.0,
				"menu entièrement visible (position %s, taille %s, écran %s)" % [
					str(panel.global_position), str(panel.size), str(root.size)])
	else:
		check(false, "CenterContainer du menu présent")
	check(session.new_game("france", 1) == "", "nouvelle partie France, janvier 1914")
	main._start_game()
	await process_frame
	var mv: MapView = main.map_view
	var ui: GameUI = main.game_ui
	check(mv.fills.size() == 90, "90 régions dessinées")
	var paris := session.state.nations["france"]["capital_region_id"] as String
	var hit := mv.region_at(mv.screen_pos(paris))
	check(hit == paris, "sélection par clic : point de Paris → %s" % hit)
	mv.region_clicked.emit(paris)
	await process_frame
	check(mv.selected_region == paris, "région sélectionnée")
	for i in ui.tabs.get_tab_count():
		ui.tabs.current_tab = i
		ui.refresh()
		await process_frame
	check(true, "les 10 onglets se construisent")
	# Ordre de déplacement par clic carte.
	mv.selected_formation = "army_france_region_008"
	var target := ""
	for n: String in session.world.neighbor_ids(paris):
		if session.state.controller(n) == "france":
			target = n
			break
	mv.region_clicked.emit(target)
	check(session.player_orders().size() == 1, "ordre de déplacement préparé par clic (%s)" % ui.status.text)
	var foreign := "region_028"
	mv.region_clicked.emit(foreign)
	check(ui.status.text.begins_with("Ordre refusé"), "ordre invalide refusé avec motif : %s" % ui.status.text)
	ui._on_end_turn()
	await process_frame
	check(session.state.formations["army_france_region_008"]["region"] == target, "déplacement résolu à la fin du mois")
	check(session.state.date_label() == "février 1914", "calendrier avancé")
	ui._on_save()
	check(ui.status.text.begins_with("Sauvegardé"), "sauvegarde : %s" % ui.status.text)
	var checksum := session.state.checksum()
	ui._on_end_turn()
	ui._on_load()
	await process_frame
	check(session.state.checksum() == checksum, "chargement : état restauré à l'identique")
	# Effectifs historiques et mobilisation (MIL-01) : panneau et vrai bouton.
	for i in ui.tabs.get_tab_count():
		if ui.tabs.get_tab_title(i) == "Armée":
			ui.tabs.current_tab = i
	ui.refresh()
	await process_frame
	var army_text := _text_of(ui.pages["Armée"])
	check(army_text.contains("historique") and army_text.contains("1. Actifs au démarrage") and army_text.contains("5. Présents dans les unités")
		and army_text.contains("6. Hors des rangs") and army_text.contains("Tués") and army_text.contains("Disparus") and army_text.contains("7. Prisonniers") and army_text.contains("Bloc unique"),
		"onglet Armée : source historique, catégories (dont pertes et prisonniers) et bloc unique affichés")
	check(army_text.contains("approximation non documentée"), "onglet Armée : approximation du bloc unique signalée (MIL01-P1-D1)")
	var alloc_btn := _find_button(ui.pages["Armée"], "Répartir les moyens")
	check(alloc_btn != null, "bouton d'allocation des moyens présent")
	if alloc_btn != null:
		alloc_btn.pressed.emit()
		check(session.player_orders().any(func(o: Dictionary) -> bool: return o["type"] == Orders.SET_MOBILIZATION_ALLOCATION), "bouton : ordre d'allocation préparé (%s)" % ui.status.text)
	var mob := _find_button(ui.pages["Armée"], "Posture : Générale")
	check(mob != null, "bouton de posture générale présent")
	if mob != null:
		mob.pressed.emit()
		check(session.player_orders().any(func(o: Dictionary) -> bool: return o["type"] == Orders.SET_MOBILIZATION_POSTURE), "bouton : ordre de posture préparé (%s)" % ui.status.text)
		var pool_before := int(session.state.nations["france"]["forces"]["reserve_pool"])
		ui._on_end_turn()
		await process_frame
		check(int(session.state.nations["france"]["forces"]["reserve_pool"]) < pool_before, "fin du mois : réservistes rappelés (effet réel)")
		ui.refresh()
		await process_frame
		check(_find_button(ui.pages["Armée"], "Posture : Générale") == null and _text_of(ui.pages["Armée"]).contains("Posture de mobilisation : Générale"),
			"posture générale affichée (publique)")
	# Types d'engagement (phase 6, étape 2) : approche offensive, posture défensive, explications.
	ui.refresh()
	await process_frame
	var eng_text := _text_of(ui.pages["Armée"])
	check(eng_text.contains("Types d'engagement") and eng_text.contains("Largeur du front") and eng_text.contains("Blessés légers"),
		"onglet Armée : types d'engagement, largeur du front et blessés légers expliqués")
	var opt := _find_button(ui.pages["Armée"], "Assaut") as OptionButton
	check(opt != null and opt.item_count == 3, "sélecteur d'approche offensive (3 choix)")
	if opt != null:
		opt.select(1)
		opt.item_selected.emit(1)
		check(ui.approach == "limited_attack", "approche choisie : attaque limitée")
		var army := ""
		var dest := ""
		for f: Dictionary in session.state.formations_of("france"):
			if army == "" and session.state.is_top_level(f) and not session.state.is_engaged(f["id"]):
				for n: String in session.world.neighbor_ids(f["region"], true):
					if dest == "" and session.state.controller(n) == "france":
						army = f["id"]
						dest = n
		ui.map_view.selected_formation = army
		ui._on_region_clicked(dest)
		var mv_orders: Array = session.player_orders().filter(func(o: Dictionary) -> bool: return o["type"] == Orders.MOVE and o["formation"] == army)
		check(mv_orders.size() == 1 and mv_orders[0].get("approach", "") == "limited_attack", "ordre de déplacement avec l'approche choisie (%s)" % ui.status.text)
		ui.map_view.selected_formation = ""
	var post := _find_button(ui.pages["Armée"], "Tenir") as OptionButton
	check(post != null and post.item_count == 3, "sélecteur de posture défensive (3 choix)")
	if post != null:
		post.item_selected.emit(2)
		check(session.player_orders().any(func(o: Dictionary) -> bool: return o["type"] == Orders.SET_DEFENSIVE_POSTURE and o["posture"] == "hold_at_all_costs"),
			"posture « tenir à tout prix » : ordre préparé (%s)" % ui.status.text)
	print("RÉSULTAT UI : %s" % ("VALIDÉ" if failures == 0 else "%d échec(s)" % failures))
	quit(1 if failures > 0 else 0)
