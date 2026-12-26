class_name MatchResults
extends RefCounted
## End of a match: records, missions, achievements and the results screen.

var game: Game


func _init(match_game: Game) -> void:
	game = match_game


## Highlights of the match for the results screen: the biggest single item,
## the longest combo and swap chain (each only when worth mentioning).
func _append_highlights(lines: Array) -> void:
	if game._best_item > 0:
		lines.append(tr("BEST_ITEM") % game._best_item)
	if game.player.best_combo >= 2:
		lines.append(tr("BEST_COMBO") % game.player.best_combo)
	if game._shift_chain_max >= 2:
		lines.append(tr("BEST_CHAIN") % game._shift_chain_max)
	if game.player.leaders_eaten > 0:
		lines.append(tr("LEADERS_EATEN") % game.player.leaders_eaten)


## Shift summary for the results screen (holes eaten in Shift needs rivals,
## but the used-Shifts line is useful in Solo and the Daily too).
func _append_shift_stats(lines: Array) -> void:
	if game.player.shifts_used > 0:
		lines.append(tr("SHIFT_USED") % game.player.shifts_used)
		if game.player.holes_eaten_shifted > 0:
			lines.append(tr("SHIFT_KILLS") % game.player.holes_eaten_shifted)


func finish() -> void:
	Engine.time_scale = 1.0
	game.running = false
	for h in game.holes:
		h.move_dir = Vector2.ZERO
	game._update_hud()
	game.replay.finish()
	# Smoke runs must not touch the player's records; --save-run is for testing them.
	var save := not GameState.autoplay or "--save-run" in OS.get_cmdline_user_args()
	# A friend's Daily code must not touch the streak, missions or records.
	var records := save and ChallengeRules.counts_for_records(GameState.challenge)
	var stats_before := Skins.current_stats()
	var cosmetics_before := Cosmetics.current_stats()
	var ach_before := Achievements.current_stats()
	var key := GameState.record_key()
	var lines := []
	var title := tr("TIME_UP")
	var record := false
	match game.mode:
		GameState.Mode.SOLO:
			var pct := snappedf(game._percent(), 0.1)
			if GameState.daily:
				title = tr("DAILY_DONE")
			lines.append(tr("CITY_EATEN") % pct)
			if GameState.daily_mod() != DailyMods.Kind.NONE:
				lines.append(tr("DAILY_TWIST") % tr(DailyMods.NAMES[GameState.daily_mod()]))
			lines.append(SoloGoals.progress_line(pct))
			lines.append(tr("POINTS") % game.player.points)
			_append_shift_stats(lines)
			game.ghost.finish(lines, records)
			if records:
				record = Save.submit_record(key, pct)
				if GameState.daily:
					if DailyMods.counts_for_solo(GameState.daily_mod()):
						Save.submit_record("solo", pct)
					var next := DailyDate.streak_after(int(Save.get_setting("daily_last", 0)),
						int(Save.get_setting("daily_streak", 1)), GameState.daily_seed(), GameState.today())
					if not next.is_empty():
						Save.set_setting("daily_streak", next.streak)
						Save.set_setting("daily_last", next.last)
						Save.submit_record("best_daily_streak", next.streak)
					if game.player.shifts_used > 0:
						Save.add_counter(GameState.daily_shifts_key(), game.player.shifts_used)
		GameState.Mode.CLASSIC:
			var place := game._ranking().find(game.player) + 1
			title = tr("YOU_WIN") if place == 1 else tr("PLACE") % place
			lines.append(tr("POINTS") % game.player.points)
			_append_shift_stats(lines)
			if records:
				record = Save.submit_record(key, game.player.points)
		GameState.Mode.BATTLE:
			var place := 1
			if game.player.alive:
				for h in game.holes:
					if h != game.player and h.alive and h.points > game.player.points:
						place += 1
			else:
				# An eliminated player never wins, even if the last rival fell in the same tick.
				place = maxi(game._alive_count() + 1, 2)
			title = tr("YOU_WIN") if place == 1 else tr("PLACE") % place
			lines.append(tr("POINTS") % game.player.points)
			_append_shift_stats(lines)
			if records:
				if place == 1 and Perks.counts_for_wins(game.perk.id):
					Save.add_counter("battle_wins")
				record = Save.submit_record(key, game.player.points)
		GameState.Mode.TEAM:
			title = game.team.finish(lines, save and Perks.counts_for_wins(game.perk.id))
			_append_shift_stats(lines)
			if save:
				record = Save.submit_record(key, game.player.points)
	if record:
		lines.append(tr("NEW_RECORD"))
	game.perk.append_result(lines)
	lines.append(tr("EATEN_COUNT") % game.eaten_count)
	_append_highlights(lines)
	if save:
		Save.add_counter("total_eaten", game.eaten_count)
		Save.add_counter("matches")
		Save.add_counter("matches_" + GameState.mode_key())
		Save.add_counter("time_played", maxi(1, int(round(GameState.match_time() + game._time_bonus - game.time_left))))
		if game.player.holes_eaten_shifted > 0:
			Save.add_counter("shift_kills", game.player.holes_eaten_shifted)
		if game.player.leaders_eaten > 0:
			Save.add_counter("leaders_eaten", game.player.leaders_eaten)
		var missions := DailyMissions.for_seed(GameState.daily_seed()) if records else []
		var done_before := GameState.missions_mask()
		var match_stats := {"eaten": game.eaten_count, "combo": game.player.best_combo,
			"shift_kills": game.player.holes_eaten_shifted, "powerups": game.player.powerups_taken,
			"points": game.player.points, "shifts": game.player.shifts_used, "leaders": game.player.leaders_eaten}
		var done_now := done_before | DailyMissions.met_mask(missions, match_stats)
		# A newer day's mask is already stored: this late result leaves it alone.
		if DailyDate.is_superseded(int(Save.get_setting("missions_day", 0)), GameState.daily_seed(), GameState.today()):
			done_now = done_before
		var fresh := DailyMissions.newly_done(done_before, done_now)
		if fresh != 0:
			Save.set_setting("missions_day", GameState.daily_seed())
			Save.set_setting("missions_mask", done_now)
			for i in missions.size():
				if DailyMissions.is_done(fresh, i):
					Save.add_counter("missions_done")
					lines.append(tr("MISSION_DONE") % (tr(missions[i].text) % missions[i].need))
		lines.append_array(GameState.submit_weekly(match_stats))
		var before := Skins.unlocked_set(stats_before)
		for i in Skins.unlocked_set(Skins.current_stats()):
			if not before.has(i):
				lines.append(tr("NEW_SKIN") % tr(Skins.get_skin(i).name))
		lines.append_array(Cosmetics.new_lines(cosmetics_before, Cosmetics.current_stats()))
		for i in Achievements.new_set(ach_before, Achievements.current_stats()):
			var ach_name := Achievements.name_of(i)
			lines.append(tr("NEW_ACHIEVEMENT") % ach_name)
			GameState.pending_achievements.append(ach_name)
	if not GameState.daily:
		lines.append(tr("MAP_SEED") % GameState.map_seed)
	title = game.goal.finish(title, lines)
	Sfx.music("")
	Sfx.play("end")
	var letter := ShareCode.letter_for(GameState.mode_key(), GameState.daily or ChallengeRules.is_daily(GameState.challenge))
	var shared_score := ShareCode.score_of(game.mode == GameState.Mode.SOLO, game._percent(), game.player.points)
	var code := ShareCode.encode(letter, GameState.map_seed, shared_score, GameState.match_theme(),
		GameState.difficulty, game.holes.size() - 1 if letter == "T" else GameState.bot_count)
	# A friend plays a code without perks, so a score made with one is not a fair goal.
	var share_text := ""
	if game.perk.id == Perks.NONE:
		share_text = tr("SHARE_MESSAGE") % [ShareCode.score_text(letter, shared_score), code]
	# A random Solo map would never come back for the ghost: offer this one again.
	if game.mode == GameState.Mode.SOLO and not GameState.daily and GameState.random_seed:
		game.hud.on_same_map = func():
			GameState.replay_seed = true
			game.hud.play_again.emit()
	if game.replay.has_clip():
		game.hud.on_replay = game.replay.start
	game.hud.show_results(title, lines, share_text)
	var all_powerups := 0
	var bot_shifts := 0
	for h in game.holes:
		all_powerups += h.powerups_taken
		if h != game.player:
			bot_shifts += h.shifts_used
	print("MATCH_END mode=%s points=%d eaten=%d/%d city=%.1f%% items=%d value=%d/%d level=%d powerups=%d/%d movers_left=%d flung=%d best_item=%d fractured=%d debris_peak=%d frame_ms=%.2f shifts=%d shift_eats=%d chain_max=%d bot_shifts=%d" % [key,
		game.player.points, game.eaten_count, game.total_count, game._percent(), game.eaten_count, game.eaten_points, game.total_points, game.player.level, game.player.powerups_taken, all_powerups, game.traffic.movers.size(),
		game._flung.size(), game._best_item, game.demolition.fractured, game.demolition.debris_peak, game._frame_ms_sum / maxf(game._frames, 1),
		game.player.shifts_used, game.player.holes_eaten_shifted, game._shift_chain_max, bot_shifts])
	# A pending dev screenshot (of this very screen) quits the game itself.
	# `--replay` opens the best moment first; ReplayPlayer quits when it ends.
	if "--replay" in OS.get_cmdline_user_args() and game.replay.has_clip():
		game.replay.start()
	elif GameState.autoplay and not Array(OS.get_cmdline_user_args()).any(func(a: String): return a.begins_with("--screenshot=")):
		game.get_tree().quit()
