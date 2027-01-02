class_name LevelGenerator
extends RefCounted

const STYLE_THEMES := ["space", "neon", "wood", "fight", "day", "war", "candy", "casino", "stage", "city", "park", "gem", "road", "temple", "dirt", "brick", "mud"]

static func theme_for(style_id: int) -> String:
	return STYLE_THEMES[style_id % STYLE_THEMES.size()]

static func generate(style_id: int, level_seed: int, floor: int) -> LevelData:
	var data := LevelData.new()
	data.style_id = style_id
	data.seed = level_seed
	data.floor = floor
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:%d" % [style_id, level_seed, floor])
	var maze_cols := 19 + 4 * rng.randi_range(0, 1)
	var maze_rows := 11 + 4 * rng.randi_range(0, 1)
	var tunnels: Array = []
	for i in rng.randi_range(0, 2):
		tunnels.append(int(lerp(2.0, maze_rows - 3.0, rng.randf())))
	var theme := theme_for(style_id)
	data.params = {
		"theme": theme,
		"duration": 45.0,
		"enemy_speed": 80.0 + rng.randf() * 140.0,
		"spawn_interval": max(0.25, 1.4 - rng.randf() * 0.6),
		"player_hits": 3,
		"palette": _make_palette(rng, theme),
		"maze_cols": maze_cols,
		"maze_rows": maze_rows,
		"tunnels": tunnels,
		"soko_cols": 9 + 2 * rng.randi_range(0, 1),
		"soko_rows": 7 + rng.randi_range(0, 2),
		"boxes": 3 + rng.randi_range(0, 1),
		"max_moves": 60 + rng.randi_range(0, 40),
		"hp": 100.0,
		"round_time": 60.0,
		"plat_width": 110 + rng.randi_range(0, 60),
		"rungun_time": 60.0,
		"rungun_spawn": max(0.4, 1.6 - rng.randf() * 0.8),
		"brick_cols": 10 + rng.randi_range(0, 5),
		"brick_rows": 4 + rng.randi_range(0, 3),
		"rhythm_bpm": 90.0 + rng.randf() * 70.0,
		"rhythm_beats": 8 + rng.randi_range(0, 9),
		"beatnup_enemies": 6 + rng.randi_range(0, 9),
		"beatnup_spawn": max(0.5, 1.6 - rng.randf() * 0.7),
		"beatnup_hp": 100.0 + rng.randf() * 50.0,
		"beatnup_time": 110.0 + rng.randf() * 30.0,
		"skate_time": 60.0 + rng.randf() * 30.0,
		"skate_features": 6 + rng.randi_range(0, 6),
		"match3_moves": 18 + rng.randi_range(0, 12),
		"match3_target": 800 + rng.randi_range(0, 900),
		"match3_types": 5 + rng.randi_range(0, 2),
		"car_enemies": 2 + rng.randi_range(0, 2),
		"car_time": 90.0 + rng.randf() * 40.0,
		"car_hp": 100.0 + rng.randf() * 50.0,
		"solomon_time": 60.0 + rng.randf() * 40.0,
		"solomon_blocks": 3 + rng.randi_range(0, 4),
		"solomon_spikes": 2 + rng.randi_range(0, 5),
		"dig_time": 75.0 + rng.randf() * 40.0,
		"dig_enemies": 4 + rng.randi_range(0, 2),
		"dig_gems": 6 + rng.randi_range(0, 6),
		"lr_time": 75.0 + rng.randf() * 40.0,
		"lr_gold": 5 + rng.randi_range(0, 5),
		"lr_enemies": 2 + rng.randi_range(0, 1),
		"mx_time": 55.0 + rng.randf() * 35.0,
		"ts_waves": 2 + rng.randi_range(0, 3),
		"ts_hp": 100.0 + rng.randf() * 50.0,
		"ts_time": 100.0 + rng.randf() * 40.0,
		"bm_time": 100.0 + rng.randf() * 40.0,
		"bm_enemies": 3 + rng.randi_range(0, 2),
		"sv_time": 55.0 + rng.randf() * 30.0,
		"sv_kills": 20 + rng.randi_range(0, 15),
		"rb_time": 80.0 + rng.randf() * 40.0,
		"rb_dist": 4500.0 + rng.randf() * 3000.0,
		"rb_hp": rng.randf() * 50.0,
		"gg_waves": 2 + rng.randi_range(0, 3),
		"gg_time": 100.0 + rng.randf() * 40.0,
		"ab_shots": 4 + rng.randi_range(0, 3),
		"ab_time": 80.0 + rng.randf() * 30.0,
		"sp_time": 50.0 + rng.randf() * 30.0,
		"mm_time": 55.0 + rng.randf() * 30.0,
		"mm_foes": 2 + rng.randi_range(0, 3),
		"wp_shots": 18 + rng.randi_range(0, 8),
		"wp_quota": 10 + rng.randi_range(0, 8),
		"wp_time": 50.0 + rng.randf() * 30.0,
		"sh_goal": 3 + rng.randi_range(0, 4),
		"sh_time": 100.0 + rng.randf() * 40.0,
		"sh2_time": 80.0 + rng.randf() * 40.0,
		"sh2_dist": 4000.0 + rng.randf() * 3000.0,
		"har_time": 80.0 + rng.randf() * 40.0,
		"har_dist": 4000.0 + rng.randf() * 3000.0,
		"po_time": 80.0 + rng.randf() * 30.0,
		"po_hp": 100.0 + rng.randf() * 50.0,
		"tt_lines": 8 + rng.randi_range(0, 10),
		"tt_speed": 0.5 + rng.randf() * 0.4,
		"sol_time": 240.0 + rng.randf() * 120.0,
		"dm_mines": 20 + rng.randi_range(0, 20),
		"dm_time": 100.0 + rng.randf() * 60.0,
		"sl_time": 70.0 + rng.randf() * 40.0,
		"sl_loot": 4 + rng.randi_range(0, 4),
		"mp_time": 80.0 + rng.randf() * 40.0,
		"mp_dist": 4000.0 + rng.randf() * 3000.0,
		"en_time": 70.0 + rng.randf() * 30.0,
		"en_dist": 5000.0 + rng.randf() * 3000.0,
		"pb_time": 80.0 + rng.randf() * 30.0,
		"pb_quota": 10 + rng.randi_range(0, 6),
		"bc_time": 80.0 + rng.randf() * 40.0,
		"st_time": 80.0 + rng.randf() * 40.0,
		"st_guards": 4 + rng.randi_range(0, 4),
		"pp_time": 100.0 + rng.randf() * 50.0,
		"rd_time": 80.0 + rng.randf() * 40.0,
		"ca_time": 100.0 + rng.randf() * 50.0,
		"ou_time": 55.0 + rng.randf() * 35.0,
		"ou_len": 50 + rng.randi_range(0, 40),
		"ct_time": 80.0 + rng.randf() * 40.0,
		"as_time": 80.0 + rng.randf() * 40.0,
		"as_captives": 4 + rng.randi_range(0, 5),
		"ho_time": 45.0 + rng.randf() * 30.0,
		"ho_len": 40 + rng.randi_range(0, 40),
		"py_speed": 0.4 + rng.randf() * 0.4,
		"py_target": 1200 + rng.randi_range(0, 1500),
		"bj_time": 80.0 + rng.randf() * 40.0,
		"bj_bombs": 8 + rng.randi_range(0, 8),
		"ga_time": 80.0 + rng.randf() * 40.0,
		"ga_hp": 100.0 + rng.randf() * 50.0,
		"pk_balls": 6 + rng.randi_range(0, 6),
		"pk_target": 250 + rng.randi_range(0, 400),
		"pk_time": 80.0 + rng.randf() * 40.0,
		"rm_time": 90.0 + rng.randf() * 40.0,
		"rm_buildings": 6 + rng.randi_range(0, 6),
		"mj_time": 100.0 + rng.randf() * 60.0,
		"lm_count": 8 + rng.randi_range(0, 6),
		"lm_quota": 3 + rng.randi_range(0, 3),
		"lm_time": 90.0 + rng.randf() * 40.0,
		"pz_time": 100.0 + rng.randf() * 50.0,
		"cm_steps": 6 + rng.randi_range(0, 5),
		"cm_time": 50.0 + rng.randf() * 30.0,
		"vf_time": 45.0 + rng.randf() * 30.0,
		"tn_time": 50.0 + rng.randf() * 30.0,
		"cp_time": 80.0 + rng.randf() * 40.0,
		"tk_time": 80.0 + rng.randf() * 40.0,
		"gx_time": 80.0 + rng.randf() * 40.0,
		"tu_wave": 10 + rng.randi_range(0, 8),
		"tu_time": 100.0 + rng.randf() * 40.0,
		"dk_time": 100.0 + rng.randf() * 50.0,
		"fl_target": 12 + rng.randi_range(0, 8),
		"jp_target": 150 + rng.randi_range(0, 200),
		"jp_credits": 8 + rng.randi_range(0, 6),
		"hl_time": 80.0 + rng.randf() * 40.0,
		"fg_target": 3 + rng.randi_range(0, 4),
		"fg_time": 50.0 + rng.randf() * 30.0,
		"jg_target": 15 + rng.randi_range(0, 15),
		"jg_time": 80.0 + rng.randf() * 40.0,
		"ko_target": 3 + rng.randi_range(0, 1),
		"ko_time": 80.0 + rng.randf() * 40.0,
		"sr_target": 8 + rng.randi_range(0, 10),
		"sr_time": 80.0 + rng.randf() * 40.0,
		"bb_time": 90.0 + rng.randf() * 40.0,
		"ch_target": 6 + rng.randi_range(0, 6),
		"ch_time": 50.0 + rng.randf() * 30.0,
		"fn_target": 10 + rng.randi_range(0, 12),
		"fn_time": 50.0 + rng.randf() * 30.0,
		"db_time": 100.0 + rng.randf() * 50.0,
		"td_waves": 4 + rng.randi_range(0, 4),
		"dc_time": 100.0 + rng.randf() * 50.0,
		"tr_target": 8 + rng.randi_range(0, 8),
		"tr_time": 80.0 + rng.randf() * 40.0,
		"sd_depth": 10 + rng.randi_range(0, 5),
		"sd_time": 100.0 + rng.randf() * 50.0,
		"zg_strokes": 12 + rng.randi_range(0, 4),
		"pg_time": 80.0 + rng.randf() * 40.0,
		"ast_target": 10 + rng.randi_range(0, 10),
		"ast_time": 90.0 + rng.randf() * 40.0,
		"th_target": 4 + rng.randi_range(0, 5),
		"th_time": 100.0 + rng.randf() * 50.0,
		"pk_dist": 2500.0 + rng.randf() * 2000.0,
		"sk_dist": 3000.0 + rng.randf() * 3000.0,
		"gd_target": 400 + rng.randi_range(0, 400),
		"gd_days": 25 + rng.randi_range(0, 15),
		"dr_target": 10 + rng.randi_range(0, 8),
		"dr_time": 130.0 + rng.randf() * 50.0,
		"kt_target": 100.0 + rng.randf() * 80.0,
		"kt_time": 100.0 + rng.randf() * 50.0,
		"ge_dist": 2500.0 + rng.randf() * 2000.0,
		"fs_target": 4 + rng.randi_range(0, 4),
		"fs_time": 100.0 + rng.randf() * 50.0,
		"dv_target": 4 + rng.randi_range(0, 4),
		"dv_time": 100.0 + rng.randf() * 50.0,
		"sn_target": 8 + rng.randi_range(0, 10),
		"ag_target": 140.0 + rng.randf() * 90.0,
		"ag_time": 100.0 + rng.randf() * 50.0,
		"wt_target": 1500 + rng.randi_range(0, 1500),
		"wt_time": 150.0 + rng.randf() * 60.0,
		"joust_target": 6 + rng.randi_range(0, 4),
		"joust_time": 120.0 + rng.randf() * 60.0,
		"def_landers": 6 + rng.randi_range(0, 5),
		"def_time": 150.0 + rng.randf() * 60.0,
		"scr_dist": 5500.0 + rng.randf() * 3500.0,
		"snb_target": 6 + rng.randi_range(0, 5),
		"snb_time": 120.0 + rng.randf() * 60.0,
		"mrd_target": 15 + rng.randi_range(0, 15),
		"mrd_time": 120.0 + rng.randf() * 60.0,
	}
	data.params["rules"] = Variants.pick(style_id, level_seed)
	var anecdotes := LoreDB.get_lore(style_id)
	for i in 3:
		rng.randi()  # anciens tirages du nom du dieu, gardés pour que les étages ne changent pas
	data.god_name = LoreDB.god(style_id)
	data.challenge = LoreDB.random_challenge(rng, data.god_name.get_slice(",", 0))
	data.anecdote = anecdotes[rng.randi_range(0, anecdotes.size() - 1)]
	if data.params.rules.is_empty():
		data.anecdote += "\n" + LoreDB.random_variant(rng)
	data.intro_text = "Étage %d\n%s\n%s\n%s" % [floor, data.god_name, data.challenge, data.anecdote]
	return data

static func _make_palette(rng: RandomNumberGenerator, theme: String) -> Dictionary:
	var ghost_colors: Array = []
	for i in 4:
		ghost_colors.append(Color.from_hsv(rng.randf(), 1.0, 1.0).to_html())
	var bg := Color.from_hsv(rng.randf(), 0.9, 0.05)
	match theme:
		"space":
			bg = Color.from_hsv(0.6 + rng.randf() * 0.15, 0.8, 0.06)
		"wood":
			bg = Color.from_hsv(0.07, 0.55, 0.1)
		"fight":
			bg = Color.from_hsv(0.95 + rng.randf() * 0.05, 0.7, 0.07)
		"day":
			bg = Color.from_hsv(0.55 + rng.randf() * 0.08, 0.6, 0.85)
		"war":
			bg = Color.from_hsv(0.25 + rng.randf() * 0.06, 0.5, 0.08)
		"candy":
			bg = Color.from_hsv(0.8 + rng.randf() * 0.1, 0.7, 0.08)
		"casino":
			bg = Color.from_hsv(0.75 + rng.randf() * 0.08, 0.8, 0.06)
		"stage":
			bg = Color.from_hsv(0.82 + rng.randf() * 0.08, 0.7, 0.07)
		"city":
			bg = Color.from_hsv(0.58 + rng.randf() * 0.06, 0.5, 0.07)
		"park":
			bg = Color.from_hsv(0.45 + rng.randf() * 0.1, 0.45, 0.75)
		"gem":
			bg = Color.from_hsv(0.7 + rng.randf() * 0.15, 0.75, 0.08)
		"road":
			bg = Color.from_hsv(0.08 + rng.randf() * 0.05, 0.4, 0.08)
		"temple":
			bg = Color.from_hsv(0.09 + rng.randf() * 0.04, 0.6, 0.1)
		"dirt":
			bg = Color.from_hsv(0.07 + rng.randf() * 0.03, 0.7, 0.07)
		"brick":
			bg = Color.from_hsv(0.02 + rng.randf() * 0.03, 0.6, 0.08)
		"mud":
			bg = Color.from_hsv(0.35 + rng.randf() * 0.08, 0.5, 0.7)
	return {
		"background": bg.to_html(),
		"wall": Color.from_hsv(rng.randf(), 1.0, 1.0).to_html(),
		"pellet": Color.from_hsv(rng.randf(), 0.4, 1.0).to_html(),
		"player": Color.from_hsv(0.13 + rng.randf() * 0.06, 1.0, 1.0).to_html(),
		"ghosts": ghost_colors,
		"frightened": "2244ff",
	}
