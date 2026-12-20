extends SceneTree
## RelicGrid oyun botu (ölçüm aracı, oyunun parçası değil). Gerçek GridBoard + PieceTray ile oynar.
## Kullanım: Godot --headless --path . --script res://tools/bot_sim.gd -- mode=campaign stage=40 bot=greedy games=20
## Argümanlar: mode=normal|special|daily|campaign bot=random|casual|greedy|smart|mid games=N stage=K
## maxmoves=M seed0=S fair=0|1 realseed=0|1 ab=anahtar:kol,...
## Macera/Günlük: hedefler (puan, satır, mücevher) GameScene.goals_met() ile aynı kuralla sayılır.
var A := {}
var _f := 0
var rng := RandomNumberGenerator.new()
var tray
var board

func _process(_d: float) -> bool:
	_f += 1
	if _f == 3:
		for a in OS.get_cmdline_user_args():
			var kv: PackedStringArray = str(a).split("=")
			if kv.size() == 2:
				A[kv[0]] = kv[1]
		run()
		quit()
	return false

# ---------------- board model helpers (use tray's sim functions) ----------------
var BS = null
func copyb(b: Dictionary) -> Dictionary:
	if BS == null: BS = load("res://scripts/BoardSim.gd")
	return BS.clone_state(b)

func anchors(b: Dictionary, p: Dictionary) -> Array:
	var out: Array = []
	var R: int = b["R"]; var C: int = b["C"]
	var w: int = int(p["width"]); var h: int = int(p["height"])
	for y in range(R - h + 1):
		for x in range(C - w + 1):
			if tray._sim_fits(b, p["cells"], x, y):
				out.append(Vector2i(x, y))
	return out

func occ_count(b: Dictionary) -> int:
	var n := 0
	var occ: PackedByteArray = b["occ"]; var act: PackedByteArray = b["act"]
	for i in range(occ.size()):
		if act[i] == 1 and occ[i] == 1:
			n += 1
	return n

func fits_rect(b: Dictionary, w: int, h: int) -> bool:
	var R: int = b["R"]; var C: int = b["C"]
	var occ: PackedByteArray = b["occ"]; var act: PackedByteArray = b["act"]
	for y in range(R - h + 1):
		for x in range(C - w + 1):
			var ok := true
			for dy in range(h):
				for dx in range(w):
					var i: int = (y + dy) * C + x + dx
					if act[i] == 0 or occ[i] == 1:
						ok = false; break
				if not ok: break
			if ok: return true
	return false

func evalb(b: Dictionary) -> float:
	var R: int = b["R"]; var C: int = b["C"]
	var occ: PackedByteArray = b["occ"]; var act: PackedByteArray = b["act"]
	var empties := 0; var holes := 0; var trans := 0
	for y in range(R):
		var prev := 1
		for x in range(C):
			var i: int = y * C + x
			var blk: int = 1 if (act[i] == 0 or occ[i] == 1) else 0
			if blk != prev: trans += 1
			prev = blk
			if blk == 0:
				empties += 1
				var nb := 0
				if x == 0 or act[i-1] == 0 or occ[i-1] == 1: nb += 1
				if x == C-1 or act[i+1] == 0 or occ[i+1] == 1: nb += 1
				if y == 0 or act[i-C] == 0 or occ[i-C] == 1: nb += 1
				if y == R-1 or act[i+C] == 0 or occ[i+C] == 1: nb += 1
				if nb == 4: holes += 1
		if prev == 0: trans += 1
	for x in range(C):
		var prev2 := 1
		for y in range(R):
			var i2: int = y * C + x
			var blk2: int = 1 if (act[i2] == 0 or occ[i2] == 1) else 0
			if blk2 != prev2: trans += 1
			prev2 = blk2
		if prev2 == 0: trans += 1
	var v: float = float(empties) * 1.0 - float(trans) * 0.7 - float(holes) * 4.0
	if fits_rect(b, 3, 3): v += 8.0
	if fits_rect(b, 5, 1): v += 3.0
	if fits_rect(b, 1, 5): v += 3.0
	return v

const LINE_VAL := [0.0, 14.0, 34.0, 60.0, 90.0, 120.0, 150.0]

## Beam search over remaining tray pieces. Returns {slot, anchor} for the first move.
func smart_move() -> Dictionary:
	var b0: Dictionary = tray._board_snapshot()
	var states: Array = [{"b": b0, "v": 0.0, "first": {}, "rem": [], "placed": 0, "lines": 0}]
	for i in range(3):
		if not (tray.slots[i] as Dictionary).is_empty():
			states[0]["rem"].append(i)
	var depth: int = (states[0]["rem"] as Array).size()
	if A.get("bot","") == "mid": depth = mini(depth, 1)
	var BEAM := 6
	for d in range(depth):
		var children: Array = []
		for st in states:
			var seen := {}
			for si in st["rem"]:
				var p: Dictionary = tray.slots[si]
				if seen.has(p["id"]): continue
				seen[p["id"]] = true
				for an in anchors(st["b"], p):
					var nb := copyb(st["b"])
					var l: int = tray._sim_apply(nb, p["cells"], an.x, an.y, p.get("specs", {}))
					var rem2: Array = (st["rem"] as Array).duplicate(); rem2.erase(si)
					var acc: float = float(st["v"]) + float(LINE_VAL[mini(l, 6)])
					var ch := {"b": nb, "v": acc, "first": (st["first"] if d > 0 else {"slot": si, "anchor": an}), "rem": rem2, "placed": int(st["placed"]) + 1, "lines": int(st["lines"]) + l}
					ch["score"] = acc + evalb(nb) + (10.0 if int(ch["lines"]) > 0 else 0.0)
					children.append(ch)
		if children.is_empty():
			break
		children.sort_custom(func(a, c): return float(a["score"]) > float(c["score"]))
		states = children.slice(0, BEAM)
	# prefer states that placed most pieces
	var best: Dictionary = {}
	for st in states:
		if (st["first"] as Dictionary).is_empty(): continue
		if best.is_empty() or int(st["placed"]) > int(best["placed"]) or (int(st["placed"]) == int(best["placed"]) and float(st["score"]) > float(best["score"])):
			best = st
	return {} if best.is_empty() else best["first"]

func greedy_move() -> Dictionary:
	for i in range(3):
		var p: Dictionary = tray.slots[i]
		if p.is_empty(): continue
		var best := {}; var bl := -1
		for r in range(board.rows):
			for c in range(board.cols):
				var a := Vector2i(c, r)
				if board.can_place_piece(p, a):
					var sim: Dictionary = board._simulate_completed_lines(p, a)
					var l: int = (sim["rows"] as Array).size() + (sim["cols"] as Array).size()
					if l > bl:
						bl = l; best = {"slot": i, "anchor": a}
		if not best.is_empty(): return best
	return {}

# Açık bir temizleme varsa onu seçer, yoksa rastgele yerleştirir.
# İleri arama yapmaz ve sonraki parçaların sığıp sığmayacağını bilmez.
func casual_move() -> Dictionary:
	var clears: Array = []
	var choices: Array = []
	var snapshot: Dictionary = tray._board_snapshot()
	for i in 3:
		var piece: Dictionary = tray.slots[i]
		if piece.is_empty():
			continue
		for a in anchors(snapshot, piece):
			var move := {"slot": i, "anchor": a}
			choices.append(move)
			var result: Dictionary = board._simulate_completed_lines(piece, a)
			if not result.rows.is_empty() or not result.cols.is_empty():
				clears.append(move)
	var pool := choices if clears.is_empty() else clears
	return {} if pool.is_empty() else pool[rng.randi_range(0, pool.size() - 1)]


func random_move() -> Dictionary:
	var opts: Array = []
	for i in range(3):
		var p: Dictionary = tray.slots[i]
		if p.is_empty(): continue
		for r in range(board.rows):
			for c in range(board.cols):
				var a := Vector2i(c, r)
				if board.can_place_piece(p, a):
					opts.append({"slot": i, "anchor": a})
	if opts.is_empty(): return {}
	return opts[rng.randi_range(0, opts.size() - 1)]

# exhaustive: can all remaining pieces be placed in some order?
var _nodes := 0
func solvable(b: Dictionary, pieces: Array) -> int:
	_nodes = 0
	var r := _solve(b, pieces)
	if _nodes > 60000: return -1
	return 1 if r else 0

func _solve(b: Dictionary, pieces: Array) -> bool:
	if pieces.is_empty(): return true
	if _nodes > 60000: return true
	var seen := {}
	for k in range(pieces.size()):
		var p: Dictionary = pieces[k]
		if seen.has(p["id"]): continue
		seen[p["id"]] = true
		var rest: Array = pieces.duplicate(); rest.remove_at(k)
		for an in anchors(b, p):
			_nodes += 1
			var nb := copyb(b)
			tray._sim_apply(nb, p["cells"], an.x, an.y, p.get("specs", {}))
			if _solve(nb, rest): return true
	return false

# ---------------------------------------------------------------------------
func _ratio(a: int, b: int) -> float:
	return clampf(float(a) / float(maxi(1, b)), 0.0, 1.0)


func make_cfg(mode: String, g: int) -> Dictionary:
	var LG = load("res://scripts/LevelGenerator.gd")
	match mode:
		"normal": return LG.generate_normal_endless_level()
		"special": return LG.generate_special_endless_level()
		"daily": return LG.generate_daily_level({"year": 2026, "month": 1 + (g / 28) % 12, "day": 1 + g % 28})
		"campaign": return LG.generate_campaign_level(int(A.get("stage", "1")))
	return {}

func pct(arr: Array, q: float) -> float:
	if arr.is_empty(): return 0.0
	var s: Array = arr.duplicate(); s.sort()
	return float(s[clampi(int(q * (s.size() - 1)), 0, s.size() - 1)])

func avg(arr: Array) -> float:
	if arr.is_empty(): return 0.0
	var t := 0.0
	for v in arr: t += float(v)
	return t / arr.size()

var deals := 0; var deals_unsolv := 0; var deals_unknown := 0; var deals_notall_fit_now := 0
var bk_rounds := [0,0,0,0,0,0]; var bk_occ := [0.0,0,0,0,0,0]; var bk_unsolv := [0,0,0,0,0,0]
var BK := [0, 1000, 3000, 6000, 12000, 25000, 1 << 40]
var deal_solv := 1; var deal_bucket := 0; var check_fair := true
var MB := [0, 100, 200, 400, 800, 1200, 2000, 1 << 40]
var mb_rounds := [0,0,0,0,0,0,0]; var mb_death := [0,0,0,0,0,0,0]; var mb_occ := [0.0,0,0,0,0,0,0]; var mb_bucket := 0
var avoidable := 0
func small_trio_solvable(b: Dictionary) -> bool:
	var PL = load("res://scripts/PieceLibrary.gd")
	var m: Dictionary = PL.get_shape_by_id("mono_1")
	var dh: Dictionary = PL.get_shape_by_id("duo_h")
	var dv: Dictionary = PL.get_shape_by_id("duo_v")
	for t in [[m, m, dh], [m, m, dv]]:
		var ps: Array = []
		for x in t: ps.append({"id": x["id"], "cells": x["cells"], "width": x["width"], "height": x["height"]})
		if solvable(b, ps) == 1: return true
	return false
var clear_plans := 0
var ac_offers := 0
var ac_searches := 0; var ac_max_us := 0; var ac_sum_us := 0
var ac_lowocc := 0
func do_deal(score: int, mv: int = 0) -> void:
	deals += 1
	if tray.last_plan_solvable and tray.last_plan_lines > 0:
		clear_plans += 1
	if tray.last_all_clear_offer: ac_offers += 1
	if tray.last_all_clear_search_usec > 0: ac_searches += 1; ac_max_us = maxi(ac_max_us, tray.last_all_clear_search_usec); ac_sum_us += tray.last_all_clear_search_usec
	var mi := 0
	while mi < 6 and mv >= MB[mi + 1]: mi += 1
	mb_bucket = mi; mb_rounds[mi] += 1
	var b: Dictionary = tray._board_snapshot()
	var occ_r: float = float(occ_count(b)) / 64.0
	if occ_r > 0.0 and occ_r < 0.25: ac_lowocc += 1
	var bi := 0
	while bi < 5 and score >= BK[bi + 1]: bi += 1
	deal_bucket = bi
	bk_rounds[bi] += 1; bk_occ[bi] += occ_r; mb_occ[mb_bucket] += occ_r
	var ps: Array = tray.get_active_pieces()
	var nf := false
	for p in ps:
		if anchors(b, p).is_empty(): nf = true
	if nf: deals_notall_fit_now += 1
	if check_fair:
		deal_solv = solvable(b, ps)
		if deal_solv == 0:
			deals_unsolv += 1; bk_unsolv[bi] += 1
			if small_trio_solvable(b): avoidable += 1
		elif deal_solv == -1: deals_unknown += 1

func run() -> void:
	var t0 := Time.get_ticks_msec()
	var mode: String = A.get("mode", "normal")
	var bot: String = A.get("bot", "greedy")
	var games: int = int(A.get("games", "20"))
	var maxmoves: int = int(A.get("maxmoves", "1200"))
	var seed0: int = int(A.get("seed0", "1000"))
	var use_real_seed: bool = A.get("realseed", "0") == "1"
	check_fair = A.get("fair", "1") == "1"
	var am = root.get_node("AnalyticsManager")
	for kv in str(A.get("ab", "")).split(",", false):
		var pr: PackedStringArray = kv.split(":")
		am.ab_assignments[pr[0]] = pr[1]
	print("AB ", am.ab_assignments)
	rng.seed = seed0 * 31 + 7
	var G_moves: Array = []; var G_score: Array = []; var G_lines: Array = []; var G_bclear: Array = []
	var G_fever: Array = []; var G_maxstreak: Array = []; var G_capped := 0
	var successive := 0
	var deal_times := []
	var rounds := 0; var dry := 0; var clears_per_round: Array = []
	var chain_lens: Array = []  # final length of each combo chain (streak when broken / game end)
	var pauses := 0; var rescues := 0; var lost_after_pause := 0
	var deaths := 0; var deaths_unfair := 0; var deaths_botfault := 0
	var gaps_excite: Array = []; var gaps_clear: Array = []
	var multi := 0; var total_clears_ev := 0
	# difficulty by score bucket
	var bk_dry := [0,0,0,0,0,0]; var bk_death := [0,0,0,0,0,0]
	var wins := 0; var win_moves: Array = []; var stars_hist := [0,0,0,0]; var fail_reason := {}
	var cfg0: Dictionary = {}
	var G_goalratio: Array = []
	for g in range(games):
		board = load("res://scripts/GridBoard.gd").new()
		tray = load("res://scripts/PieceTray.gd").new()
		root.add_child(board); root.add_child(tray)
		board.size = Vector2(640, 640)
		var cfg: Dictionary = make_cfg(mode, g)
		cfg0 = cfg
		board.setup_from_level(cfg)
		board._rng.seed = seed0 + g * 101
		var pseed: int = int(cfg.get("piece_seed", 1)) if use_real_seed else seed0 + g * 7919
		tray.sync_all_clear_search = true
		tray.setup_tray(board, pseed, int(cfg.get("max_shape_tier", 2)), mode == "special")
		var target: int = int(cfg.get("target_score", 0)); var tobs: int = int(cfg.get("target_obstacles", 0))
		var tlines: int = int(cfg.get("target_lines", 0)); var tgems: int = int(cfg.get("target_gems", 0))
		var goal_mode: bool = target > 0 or tlines > 0 or tgems > 0
		var mlimit: int = int(cfg.get("move_limit", 0))
		var gems := 0
		var score := 0; var broken := 0; var moves := 0; var lines := 0; var bclear := 0; var fevers := 0; var maxst := 0
		var round_lines := 0; var round_clear := false
		var last_ex := 0; var last_cl := 0
		var won := false
		var prev_streak := 0
		do_deal(score, 0)
		while moves < maxmoves:
			var mv: Dictionary
			if bot == "random": mv = random_move()
			elif bot == "hint":
				mv = tray._clear_hint()
				if mv.is_empty(): mv = casual_move()
			elif bot == "casual": mv = casual_move()
			elif bot == "smart" or bot == "mid": mv = smart_move()
			else: mv = greedy_move()
			if mv.is_empty():
				deaths += 1
				bk_death[deal_bucket] += 1; mb_death[mb_bucket] += 1
				if deal_solv == 0: deaths_unfair += 1
				else: deaths_botfault += 1
				break
			var piece: Dictionary = tray.slots[mv["slot"]]
			var s: Dictionary = board.place_piece(piece, mv["anchor"])
			tray.slots[mv["slot"]] = {}
			moves += 1
			var lc: int = int(s.get("lines_cleared", 0))
			var st: int = int(s.get("streak_count", 0))
			if bool(s.get("combo_rescued", false)): rescues += 1
			if bool(s.get("combo_lost", false)): lost_after_pause += 1; chain_lens.append(prev_streak)
			prev_streak = st if st > 0 else prev_streak
			score += int(s.get("score_gained", 0))
			broken += int(s.get("obstacles_broken", 0))
			gems += int(s.get("gems_collected", 0))
			lines += lc; round_lines += lc
			maxst = maxi(maxst, st)
			var excite := false
			if bool(s.get("fever_activated", false)): fevers += 1; excite = true
			if lc > 0:
				if last_cl > 0 and moves == last_cl + 1: successive += 1
				round_clear = true
				total_clears_ev += 1
				gaps_clear.append(moves - last_cl); last_cl = moves
				if lc >= 2: multi += 1; excite = true
				if bool(s.get("all_clear", false)):
					bclear += 1; excite = true
					score += 1500 + 400 * maxi(0, st - 1)
					if board.fever_moves_left == 0: fevers += 1
					board.fever_charge = 1.0
					board.fever_moves_left = maxi(board.fever_moves_left, 5)

			if excite:
				gaps_excite.append(moves - last_ex); last_ex = moves
			tray.current_score_hint = score
			if goal_mode and score >= target and broken >= tobs and lines >= tlines and gems >= tgems:
				won = true
				break
			if goal_mode and mlimit > 0 and moves >= mlimit:
				break
			if tray.is_tray_empty():
				rounds += 1
				bk_rounds[deal_bucket] += 0
				clears_per_round.append(round_lines)
				if not round_clear:
					dry += 1; bk_dry[deal_bucket] += 1
				var was_streak: int = board.streak_count
				board.end_round()
				if board.combo_paused: pauses += 1
				elif was_streak > 0 and board.streak_count == 0: chain_lens.append(was_streak)
				round_clear = false; round_lines = 0
				tray.current_moves_hint = moves
				tray.current_score_hint = score
				var started := Time.get_ticks_usec()
				tray.refill_tray()
				deal_times.append(Time.get_ticks_usec() - started)
				do_deal(score, moves)
		if moves >= maxmoves: G_capped += 1
		if board.streak_count > 0: chain_lens.append(board.streak_count)
		if goal_mode:
			if won:
				wins += 1; win_moves.append(moves)
				var th: Array = cfg.get("star_thresholds", [target, target, target])
				var stv := 1
				var smv: Array = cfg.get("star_moves", [])
				if smv.size() >= 2:
					stv = 3 if moves <= int(smv[0]) else (2 if moves <= int(smv[1]) else 1)
				else:
					if score >= int(th[1]): stv = 2
					if score >= int(th[2]): stv = 3
				stars_hist[stv] += 1
			else:
				var why: Array = []
				if score < target: why.append("score")
				if lines < tlines: why.append("lines")
				if gems < tgems: why.append("gems")
				if broken < tobs: why.append("obstacles")
				if mlimit > 0 and moves >= mlimit: why.append("MOVES")
				var wk: String = "+".join(why)
				fail_reason[wk] = int(fail_reason.get(wk, 0)) + 1
				G_goalratio.append(_ratio(score, target) if target > 0 else 1.0)
		G_moves.append(moves); G_score.append(score); G_lines.append(lines); G_bclear.append(bclear); G_fever.append(fevers); G_maxstreak.append(maxst)
		board.queue_free(); tray.queue_free()
	var out := "RESULT mode=%s bot=%s planner=%s games=%d stage=%s\n" % [mode, bot, A.get("planner", "spawner"), games, A.get("stage", "-")]
	out += " moves avg=%.2f p10=%.0f p50=%.0f p90=%.0f capped=%d early(<30)=%d\n" % [avg(G_moves), pct(G_moves, .1), pct(G_moves, .5), pct(G_moves, .9), G_capped, G_moves.filter(func(m): return m < 30).size()]
	out += " score avg=%.0f p10=%.0f p50=%.0f p90=%.0f | lines avg=%.1f | lines/move=%.3f\n" % [avg(G_score), pct(G_score, .1), pct(G_score, .5), pct(G_score, .9), avg(G_lines), avg(G_lines) / maxf(1, avg(G_moves))]
	out += " allclear_offers=%d searches=%d avg_ms=%.1f max_ms=%.1f lowocc_deals=%d deals=%d\n" % [ac_offers, ac_searches, ac_sum_us / 1000.0 / maxf(1, ac_searches), ac_max_us / 1000.0, ac_lowocc, deals]
	out += " boardclears/game=%.2f (games with >=1: %d) fever/game=%.2f fever_per_100mv=%.2f maxstreak avg=%.1f max=%d\n" % [avg(G_bclear), G_bclear.filter(func(v): return v > 0).size(), avg(G_fever), 100.0 * avg(G_fever) / maxf(1, avg(G_moves)), avg(G_maxstreak), int(pct(G_maxstreak, 1.0))]
	out += " consecutive=%d/%d (%.2f%% of clear-moves)\n" % [successive, total_clears_ev, 100.0 * successive / maxi(1, total_clears_ev)]
	if not deal_times.is_empty():
		out += " deal_us p50=%d p95=%d max=%d\n" % [pct(deal_times, 0.5), pct(deal_times, 0.95), deal_times.max()]
	out += " rounds=%d dry=%.1f%% clears/round avg=%.2f multi-line moves=%.1f%% of clear-moves\n" % [rounds, 100.0 * dry / maxi(1, rounds), avg(clears_per_round), 100.0 * multi / maxi(1, total_clears_ev)]
	out += " 1-2 lines/round=%.1f%%\n" % (100.0 * clears_per_round.filter(func(n): return n in [1, 2]).size() / maxi(1, rounds))
	out += " clearing plans=%d/%d\n" % [clear_plans, deals]
	var ch_hist := {}
	for c in chain_lens:
		var k: String = str(c) if c < 5 else ("5-9" if c < 10 else ("10-19" if c < 20 else "20+"))
		ch_hist[k] = int(ch_hist.get(k, 0)) + 1
	out += " chains n=%d avg=%.1f p50=%.0f p90=%.0f max=%d hist=%s | pauses=%d rescues=%d lost_after_pause=%d\n" % [chain_lens.size(), avg(chain_lens), pct(chain_lens, .5), pct(chain_lens, .9), int(pct(chain_lens, 1.0)), str(ch_hist), pauses, rescues, lost_after_pause]
	out += " gap(moves) between clears avg=%.2f p90=%.0f | between exciting events avg=%.1f p50=%.0f p90=%.0f max=%.0f\n" % [avg(gaps_clear), pct(gaps_clear, .9), avg(gaps_excite), pct(gaps_excite, .5), pct(gaps_excite, .9), pct(gaps_excite, 1.0)]
	out += " FAIR deals=%d unsolvable=%d (%.2f%%) unknown=%d not-all-fit-now=%d | deaths=%d unfair_deal=%d bot_fault=%d\n" % [deals, deals_unsolv, 100.0 * deals_unsolv / maxi(1, deals), deals_unknown, deals_notall_fit_now, deaths, deaths_unfair, deaths_botfault]
	var bks := ""
	for i in range(6):
		if bk_rounds[i] > 0:
			bks += " [%s+: rounds=%d dry=%.0f%% occ=%.0f%% deaths=%d hazard/round=%.3f unsolv=%d]" % [str(BK[i]), bk_rounds[i], 100.0 * bk_dry[i] / bk_rounds[i], 100.0 * bk_occ[i] / bk_rounds[i], bk_death[i], float(bk_death[i]) / bk_rounds[i], bk_unsolv[i]]
	out += " BUCKETS" + bks + "\n"
	var mbs := ""
	for i in range(7):
		if mb_rounds[i] > 0:
			mbs += " [mv%d+: rounds=%d occ=%.0f%% deaths=%d hazard/round=%.4f]" % [MB[i], mb_rounds[i], 100.0 * mb_occ[i] / mb_rounds[i], mb_death[i], float(mb_death[i]) / mb_rounds[i]]
	out += " MOVEBUCKETS" + mbs + "\n"
	out += " avoidable_unsolvable=%d\n" % avoidable
	if mode == "campaign" or mode == "daily":
		out += " GOAL kind=%s score=%d lines=%d gems=%d tier=%d star_moves=%s | wins=%d/%d win_moves avg=%.2f p50=%.0f stars=%s fails=%s\n" % [str(cfg0.get("goal_kind", "")), int(cfg0.get("target_score", 0)), int(cfg0.get("target_lines", 0)), int(cfg0.get("target_gems", 0)), int(cfg0.get("max_shape_tier", 0)), str(cfg0.get("star_moves", [])), wins, games, avg(win_moves), pct(win_moves, .5), str(stars_hist), str(fail_reason)]
	out += " time=%.1fs" % ((Time.get_ticks_msec() - t0) / 1000.0)
	print(out)
