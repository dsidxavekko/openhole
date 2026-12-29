class_name StatsPanel
extends VBoxContainer
## Player profile: lifetime counters, per-mode records and achievements.

## Sized by the menu to fit the screen (UiTheme.fit_scroll).
var scroll: ScrollContainer


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	add_child(UiTheme.label(tr("STATS"), 44, HORIZONTAL_ALIGNMENT_CENTER, 800))

	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiTheme.make_key_scrollable(scroll)
	add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	scroll.add_child(body)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	body.add_child(box)

	_row(box, tr("STATS_MATCHES") % int(Save.get_record("matches")))
	_row(box, tr("STATS_CITY") % int(Save.get_record("total_eaten")))
	_row(box, tr("STATS_SHIFT_KILLS") % int(Save.get_record("shift_kills")))
	_row(box, tr("STATS_BATTLE_WINS") % int(Save.get_record("battle_wins")))
	_row(box, tr("STATS_TEAM_WINS") % int(Save.get_record("team_wins")))
	_row(box, tr("STATS_BEST_TEAM") % int(Save.get_record("team")))
	_row(box, tr("STATS_BEST_CLASSIC") % int(Save.get_record("classic")))
	_row(box, tr("STATS_BEST_SOLO") % Save.get_record("solo"))
	_row(box, tr("STATS_STREAK") % GameState.daily_streak())
	_row(box, tr("STATS_MISSIONS") % int(Save.get_record("missions_done")))
	var played := int(Save.get_record("time_played"))
	_row(box, tr("STATS_TIME") % [played / 3600, (played % 3600) / 60])

	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.1)
	line.custom_minimum_size.y = 2
	body.add_child(line)
	body.add_child(UiTheme.label(tr("MISSIONS_TODAY"), 32, HORIZONTAL_ALIGNMENT_CENTER, 800))
	var missions := DailyMissions.for_seed(GameState.daily_seed())
	var done := GameState.missions_mask()
	for i in missions.size():
		var ok := DailyMissions.is_done(done, i)
		var m := UiTheme.label(("✓  " if ok else "•  ") + tr(missions[i].text) % missions[i].need, 24,
			HORIZONTAL_ALIGNMENT_LEFT, 600 if ok else 500)
		m.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		m.modulate = Color.WHITE if ok else Color(1, 1, 1, 0.6)
		body.add_child(m)
	_add_weekly(body)
	var line2 := ColorRect.new()
	line2.color = Color(1, 1, 1, 0.1)
	line2.custom_minimum_size.y = 2
	body.add_child(line2)
	body.add_child(UiTheme.label(tr("STATS_ACHIEVEMENTS"), 32, HORIZONTAL_ALIGNMENT_CENTER, 800))

	var stats := Achievements.current_stats()
	var earned := Achievements.earned_set(stats)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	body.add_child(list)
	for i in Achievements.count():
		var got := earned.has(i)
		var hidden := Achievements.is_hidden(i, stats)
		var text := ("✓  " if got else "•  ") + ("???" if hidden else Achievements.name_of(i))
		if not got and not hidden:
			text += "   " + Achievements.progress_text(i, stats)
		var row := UiTheme.label(text, 24, HORIZONTAL_ALIGNMENT_LEFT, 600 if got else 500)
		row.modulate = Color.WHITE if got else Color(1, 1, 1, 0.55)
		list.add_child(row)


func _add_weekly(body: VBoxContainer) -> void:
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.1)
	line.custom_minimum_size.y = 2
	body.add_child(line)
	body.add_child(UiTheme.label(tr("WEEKLY_TITLE"), 32, HORIZONTAL_ALIGNMENT_CENTER, 800))
	var goal := GameState.weekly_status()
	var ok: bool = goal.progress >= goal.need
	_weekly_line(body, ("✓  " if ok else "•  ") + tr(goal.text) % goal.need, ok)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 16
	bar.max_value = goal.need
	bar.value = goal.progress
	bar.add_theme_stylebox_override("background", UiTheme.rounded(Color(1, 1, 1, 0.12), 8))
	bar.add_theme_stylebox_override("fill", UiTheme.rounded(UiTheme.ACCENT, 8))
	body.add_child(bar)
	_weekly_line(body, "%d / %d  ·  %s" % [goal.progress, goal.need,
		tr("WEEKLY_DAYS_LEFT") % WeeklyChallenge.days_left(GameState.daily_seed())], true)
	var done := int(Save.get_record("weekly_done"))
	var reward := tr("WEEKLY_DONE_COUNT") % done
	# The first weekly skin still locked, if any.
	for i in Skins.count():
		var need: Array = Skins.get_skin(i).need
		if need[0] == "weekly_done" and done < int(need[1]):
			reward = tr("WEEKLY_REWARD") % [tr(Skins.get_skin(i).name), done, need[1]]
			break
	_weekly_line(body, reward, false)


func _weekly_line(body: VBoxContainer, text: String, bright: bool) -> void:
	var label := UiTheme.label(text, 24, HORIZONTAL_ALIGNMENT_LEFT, 600 if bright else 500)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = Color.WHITE if bright else Color(1, 1, 1, 0.6)
	body.add_child(label)


func _row(box: VBoxContainer, text: String) -> void:
	var label := UiTheme.label(text, 28, HORIZONTAL_ALIGNMENT_LEFT, 600)
	box.add_child(label)
