class_name TerrainFactory
extends RefCounted


static var _macro_noise_cache: Dictionary = {}
static var _detail_noise_cache: FastNoiseLite
static var _micro_noise_cache: FastNoiseLite
static var _landform_noise_cache: FastNoiseLite

# Battlefield flattening. Combat arenas are levelled around their own centre so
# soldiers stand on the mesh they were deployed on instead of sinking into the
# rim of the surrounding hills.
static var _arena_center := Vector2.ZERO
static var _arena_radius := 0.0

# Deterministic hill meshes are expensive to rebuild on every scene load; the
# battlefield height field only changes with biome / quality / size / arena.
static var _hills_cache: Dictionary = {}

# Battle features (hills / marshes) deform the same height field that
# TerrainRules classifies, so the drawn shape and the combat rules agree. The
# signature joins the mesh cache key so two battles never share a height field.
static var _battle_features: Array = []
static var _battle_features_sig := ""

# The pond sits on a levelled terrace: a basin dug straight into the rising
# bowl leaked on the uphill side and hid on the downhill side, which is why the
# original puddle was a 0.4 m sliver.
static var _pond_terrace_level := NAN
static var _pond_raw_sample := false
static var _grass_clump_cache: ArrayMesh

# Pond basin profile. The terrace is levelled so the shoreline is a real circle
# instead of the hillside contour: a flat basin floor, a short rim, and a water
# line a fixed drop below the terrace. Deriving the water line from the slope
# (an average of rim samples) let it follow the hillside, so the pond leaked
# downhill past the terrace rim while the uphill shore stayed dry.
const POND_BASIN_DEPTH := 0.36
const POND_BASIN_FLOOR := 2.6
const POND_BASIN_RIM := 3.9
const POND_TERRACE_FULL := 5.0
const POND_TERRACE_FADE := 11.0
const POND_WATER_DROP := 0.20

# Visual ground sampling cache.
#
# Every living actor asks for the ground height under its feet to stand on the
# height field instead of hovering over it. height_at() runs four FastNoiseLite
# lookups (the kingdom path adds several more) plus a long analytic expression,
# and a dense battle lands those queries on the same few square metres over and
# over.
#
# Stand-ins only need a *continuous* surface, so the exact field is evaluated
# once per VISUAL_CELL node and reconstructed in between by bilinear
# interpolation: the error is second order in the cell size and stays under a
# boot height even at the analytic creases of the field. The nodes live in flat
# packed arrays over the playable rectangle, indexed with integer arithmetic:
# no per-query allocation, no hashing, and an out-of-region query falls back to
# the exact field instead of growing a structure. Gameplay code keeps calling
# height_at() directly, so navigation, placement and tests still see it exactly.
const VISUAL_CELL := 0.3
# Grid origin and width in cells: 296 x 296 nodes covers -43.8 .. +44.7 m.
const VISUAL_MIN_CELL := -146
const VISUAL_WIDTH := 296

# Two flat arrays: heights and a sampled flag per node. Packed arrays keep the
# hot path to integer arithmetic and eight element reads; in GDScript a helper
# call costs more than the interpolation it would wrap, so the sampling is
# inlined and only the cold-cell path calls out.
static var _visual_heights := PackedFloat32Array()
static var _visual_valid := PackedByteArray()
static var _visual_filled := 0
static var _visual_biome := ""
static var _visual_epoch := 0
static var _sample_stats_enabled := false
static var _height_samples := 0
static var _visual_queries := 0


# Features are plain dictionaries: {"kind": "hill"|"marsh", "center": Vector2,
# "radius": float, "height"/"depth": float}. Kept string-based so this file
# never depends on the combat layer.
static func set_battle_features(features: Array) -> void:
	if not _same_features(features, _battle_features):
		# A new layout means a new height field: stale cached meshes would draw
		# hills where the combat rules no longer place them.
		_hills_cache.clear()
		invalidate_visual_cache()
	_battle_features = features
	_battle_features_sig = _features_signature(features)


static func clear_battle_features() -> void:
	if not _battle_features.is_empty():
		_hills_cache.clear()
		invalidate_visual_cache()
	_battle_features.clear()
	_battle_features_sig = ""


static func _features_signature(features: Array) -> String:
	var parts := PackedStringArray()
	for f in features:
		var c: Vector2 = f.get("center", Vector2.ZERO)
		parts.append("%s:%.2f:%.2f:%.2f:%s" % [
			str(f.get("kind", "")), c.x, c.y,
			float(f.get("radius", 0.0)), str(f.get("height", f.get("depth", ""))),
		])
	return ";".join(parts)


static func _same_features(a: Array, b: Array) -> bool:
	return _features_signature(a) == _features_signature(b)


static func battle_feature_height(px: float, pz: float) -> float:
	var delta := 0.0
	for f in _battle_features:
		var c: Vector2 = f["center"]
		var r := maxf(0.5, float(f["radius"]))
		var d := Vector2(px - c.x, pz - c.y).length() / r
		if d >= 1.45:
			continue
		var fall := exp(-d * d * 2.2)
		match str(f.get("kind", "")):
			"hill":
				delta += fall * float(f.get("height", 1.15))
			"marsh":
				delta -= fall * float(f.get("depth", 0.42))
	return delta


static func set_arena_flatten(center: Vector2, radius: float) -> void:
	# A new arena levelling changes the field under every actor in it.
	if center != _arena_center or not is_equal_approx(maxf(0.0, radius), _arena_radius):
		invalidate_visual_cache()
	_arena_center = center
	_arena_radius = maxf(0.0, radius)


static func clear_arena_flatten() -> void:
	if _arena_radius > 0.0:
		invalidate_visual_cache()
	_arena_radius = 0.0
	_hills_cache.clear()


static func arena_flatten_radius() -> float:
	return _arena_radius


# World-space ground normal from the same height field the terrain mesh uses.
static func ground_normal(px: float, pz: float, biome: String, eps := 0.6) -> Vector3:
	var hx := height_at(px + eps, pz, biome) - height_at(px - eps, pz, biome)
	var hz := height_at(px, pz + eps, biome) - height_at(px, pz - eps, biome)
	return Vector3(-hx, 2.0 * eps, -hz).normalized()


# Rise over run of the local slope (0 = level ground).
static func slope_at(px: float, pz: float, biome: String) -> float:
	var n := ground_normal(px, pz, biome)
	return sqrt(n.x * n.x + n.z * n.z) / maxf(n.y, 0.001)


# Bumped whenever the field changes shape (battle features, arena levelling).
# Actors compare it against the epoch of their last sample and resample at once,
# which is what keeps spawns and mid-fight deformations from burying a unit.
static func visual_epoch() -> int:
	return _visual_epoch


static func invalidate_visual_cache() -> void:
	if not _visual_valid.is_empty():
		_visual_valid.fill(0)
	_visual_filled = 0
	_visual_biome = ""
	_visual_epoch += 1


# Counting hook for the performance harness: disabled by default so the gameplay
# path pays one boolean test per sampling.
static func set_sampling_stats(enabled: bool) -> void:
	_sample_stats_enabled = enabled
	if enabled:
		_height_samples = 0
		_visual_queries = 0


static func sampling_stats() -> Dictionary:
	return {
		"height_samples": _height_samples,
		"visual_queries": _visual_queries,
		"cached_nodes": _visual_filled,
	}


static func _visual_store(slot: int, ix: int, iz: int, biome: String) -> void:
	_visual_heights[slot] = height_at(float(ix) * VISUAL_CELL, float(iz) * VISUAL_CELL, biome)
	_visual_valid[slot] = 1
	_visual_filled += 1
	if _sample_stats_enabled:
		_height_samples += 1


static func _visual_fill_cell(ix: int, iz: int, biome: String, base: int) -> void:
	# Cold path only: fill whichever of the four corners is still unset.
	if _visual_valid[base] == 0:
		_visual_store(base, ix, iz, biome)
	if _visual_valid[base + 1] == 0:
		_visual_store(base + 1, ix + 1, iz, biome)
	if _visual_valid[base + VISUAL_WIDTH] == 0:
		_visual_store(base + VISUAL_WIDTH, ix, iz + 1, biome)
	if _visual_valid[base + VISUAL_WIDTH + 1] == 0:
		_visual_store(base + VISUAL_WIDTH + 1, ix + 1, iz + 1, biome)


# Bilinear reconstruction of the height field, for visuals only.
static func visual_height_at(px: float, pz: float, biome: String) -> float:
	if _visual_heights.is_empty():
		_visual_heights.resize(VISUAL_WIDTH * VISUAL_WIDTH)
		_visual_valid.resize(VISUAL_WIDTH * VISUAL_WIDTH)
	if biome != _visual_biome:
		if _visual_biome != "":
			_visual_valid.fill(0)
			_visual_filled = 0
		_visual_biome = biome
	if _sample_stats_enabled:
		_visual_queries += 1
	var fx := px / VISUAL_CELL
	var fz := pz / VISUAL_CELL
	var ix := floori(fx)
	var iz := floori(fz)
	var gx := ix - VISUAL_MIN_CELL
	var gz := iz - VISUAL_MIN_CELL
	if gx < 0 or gz < 0 or gx > VISUAL_WIDTH - 2 or gz > VISUAL_WIDTH - 2:
		# Outside the playable rectangle: answer exactly and cache nothing.
		return height_at(px, pz, biome)
	var base := gz * VISUAL_WIDTH + gx
	var ready := _visual_valid[base] & _visual_valid[base + 1]
	ready &= _visual_valid[base + VISUAL_WIDTH] & _visual_valid[base + VISUAL_WIDTH + 1]
	if ready == 0:
		_visual_fill_cell(ix, iz, biome, base)
	var h00 := _visual_heights[base]
	var h10 := _visual_heights[base + 1]
	var h01 := _visual_heights[base + VISUAL_WIDTH]
	var h11 := _visual_heights[base + VISUAL_WIDTH + 1]
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


# Ground normal from the same reconstructed surface, so an actor leans with the
# slope it is standing on rather than with a neighbouring cell's gradient. A
# slightly wider sampling radius than ground_normal() averages over two cells,
# which removes the derivative steps of a piecewise-linear surface.
static func visual_ground_normal(px: float, pz: float, biome: String, eps := 0.9) -> Vector3:
	# Forward differences from one shared centre sample: three cached lookups
	# instead of four. The lean is a cosmetic tilt clamped to 16 degrees, so the
	# half-cell bias of an asymmetric stencil cannot be seen, and the cost of the
	# slope now matters as much as the height itself.
	var centre := visual_height_at(px, pz, biome)
	var hx := visual_height_at(px + eps, pz, biome) - centre
	var hz := visual_height_at(px, pz + eps, biome) - centre
	return Vector3(-hx, eps, -hz).normalized()


static func _landform_noise() -> FastNoiseLite:
	if _landform_noise_cache != null:
		return _landform_noise_cache
	var landform := FastNoiseLite.new()
	landform.seed = 6193
	landform.noise_type = FastNoiseLite.TYPE_SIMPLEX
	landform.frequency = 0.042
	landform.fractal_type = FastNoiseLite.FRACTAL_FBM
	landform.fractal_octaves = 3
	landform.fractal_lacunarity = 2.1
	landform.fractal_gain = 0.46
	_landform_noise_cache = landform
	return landform


static func _macro_noise(biome: String) -> FastNoiseLite:
	if _macro_noise_cache.has(biome):
		return _macro_noise_cache[biome]
	var macro_noise := FastNoiseLite.new()
	macro_noise.seed = 7319 if biome == "kingdom" else 1847
	macro_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	macro_noise.frequency = 0.018
	macro_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	macro_noise.fractal_octaves = 4
	macro_noise.fractal_lacunarity = 2.05
	macro_noise.fractal_gain = 0.48
	_macro_noise_cache[biome] = macro_noise
	return macro_noise


static func _detail_noise() -> FastNoiseLite:
	if _detail_noise_cache != null:
		return _detail_noise_cache
	var detail_noise := FastNoiseLite.new()
	detail_noise.seed = 2917
	detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	detail_noise.frequency = 0.095
	detail_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	detail_noise.fractal_octaves = 3
	detail_noise.fractal_gain = 0.42
	_detail_noise_cache = detail_noise
	return detail_noise


static func _micro_noise() -> FastNoiseLite:
	if _micro_noise_cache != null:
		return _micro_noise_cache
	var micro_noise := FastNoiseLite.new()
	micro_noise.seed = 8841
	micro_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	micro_noise.frequency = 0.24
	micro_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	micro_noise.fractal_octaves = 2
	micro_noise.fractal_gain = 0.38
	_micro_noise_cache = micro_noise
	return micro_noise


static func kingdom_river_x(pz: float) -> float:
	return 27.0 + sin(pz * 0.075) * 3.8 + sin(pz * 0.19 + 0.7) * 0.75


# The river surface is a level water ribbon, not a sheet glued to the carved
# channel bed (which made the stream read as a dry ditch). The level follows a
# smoothed longitudinal profile of the whole channel so it never pits against
# an individual bank sample.
static func river_water_y(pz: float) -> float:
	var y := 0.0
	for k in [-2, -1, 0, 1, 2]:
		var zz := pz + float(k) * 2.2
		y += height_at(kingdom_river_x(zz), zz, "kingdom")
	# Smoothing alone submerged the surface beneath local channel crests and
	# visibly broke the river into disconnected pools. Keep clearance above the
	# actual bed; navigation and bridge placement consume this same water line.
	return maxf(y / 5.0 + 0.62, height_at(kingdom_river_x(pz), pz, "kingdom") + 0.62)


# Shallow parallel cart ruts are part of the same height field queried by
# scenery placement; they fade out before the keep and the far horizon.
static func _kingdom_wheel_ruts(px: float, pz: float) -> float:
	var extent := smoothstep(8.0, 12.0, pz) * (1.0 - smoothstep(27.0, 32.0, pz))
	var left := exp(-pow((px + 0.9) / 0.48, 2.0))
	var right := exp(-pow((px - 0.9) / 0.48, 2.0))
	return -0.035 * extent * (left + right)


static func height_at(px: float, pz: float, biome: String, _size: Vector2 = Vector2(64, 56)) -> float:
	var macro_noise := _macro_noise(biome)
	var detail_noise := _detail_noise()
	var macro := macro_noise.get_noise_2d(px, pz)
	var detail := detail_noise.get_noise_2d(px, pz)
	var micro := _micro_noise().get_noise_2d(px, pz)
	var landform := _landform_noise().get_noise_2d(px, pz)
	var ridge_field := 1.0 - absf(macro_noise.get_noise_2d(px * 1.35 + 83.0, pz * 1.35 - 41.0))
	var dist := Vector2(px, pz).length()
	var h := 0.0
	if biome == "kingdom":
		# Walkable bowl around the keep, then a rising rim and far ridges.
		var bowl := clampf((dist - 15.0) / 7.0, 0.0, 1.0)
		var far := clampf((dist - 22.0) / 16.0, 0.0, 1.0)
		h = detail * 0.05 * (1.0 - clampf(1.0 - dist / 15.5, 0.0, 1.0) * 0.85)
		# Fine erosion ripples are strongest on outer slopes and fade around the keep.
		h += micro * (0.035 + 0.105 * bowl)
		h += detail * 0.045 * far
		h += 1.45 * bowl + 3.2 * far
		h += macro * 0.55 * bowl + maxf(0.0, macro) * 2.8 * far
		# Secondary folded landforms break the smooth circular ramp into broad
		# shoulders, shallow gullies and distinct ridgelines. Their influence
		# fades completely around the keep so construction remains level.
		h += landform * (0.42 * bowl + 0.72 * far)
		h += maxf(0.0, landform) * 0.78 * far
		# Broad, overlapping folded ridges make the outer kingdom feel like a
		# natural landscape rather than a uniform circular ramp. The relief is
		# fully faded out around the keep and tapers before the terrain boundary.
		var relief_band := smoothstep(14.0, 22.0, dist) * (1.0 - smoothstep(43.0, 55.0, dist))
		var folded_ridges := sin(px * 0.19 + pz * 0.11 + landform * 2.1) * 1.08
		folded_ridges += sin(pz * 0.16 - px * 0.13 + macro * 1.7) * 0.66
		folded_ridges += landform * 0.58
		# Erosion channels cut through the shoulders, preventing the stronger
		# ridges from reading as smooth parallel waves or a circular wall.
		var erosion_noise := _detail_noise().get_noise_2d(px * 0.52 + 29.0, pz * 0.52 - 17.0)
		var shallow_gully := pow(1.0 - absf(erosion_noise), 4.0)
		h += relief_band * (folded_ridges * 1.38 - shallow_gully * 0.66)
		# The outer settlement fringe gets rolling foothills and shallow drainage
		# lines, while the protected building core (inside radius 17) stays level.
		var foothill_band := smoothstep(17.0, 23.0, dist) * (1.0 - smoothstep(34.0, 42.0, dist))
		var rolling_knolls := sin(px * 0.27 + pz * 0.17 + landform * 1.4) * 0.62
		rolling_knolls += sin(pz * 0.23 - px * 0.18 + macro * 1.2) * 0.44
		rolling_knolls += landform * 0.36
		var drainage_noise := detail_noise.get_noise_2d(px * 0.42 - 53.0, pz * 0.42 + 31.0)
		var shallow_drainage := pow(1.0 - absf(drainage_noise), 3.5)
		h += foothill_band * (rolling_knolls - shallow_drainage * 0.34) * 0.92
		var secondary_ridge := 1.0 - absf(macro_noise.get_noise_2d(px * 0.78 - 37.0, pz * 0.78 + 59.0))
		h += pow(secondary_ridge, 2.0) * (0.34 * bowl + 0.92 * far)
		h += pow(ridge_field, 2.15) * (1.0 * bowl + 2.05 * far)
		# South approach stays a valley so the gate road does not climb a wall.
		var gate := clampf(1.0 - absf(px) / 3.4, 0.0, 1.0) * clampf((pz - 7.0) / 20.0, 0.0, 1.0)
		h *= (1.0 - gate * 0.78)
		h += _kingdom_wheel_ruts(px, pz)
		# Outer ridges keep extra undulation; the keep bowl stays walkable.
		h += macro_noise.get_noise_2d(px * 0.62 + 11.0, pz * 0.62 - 7.0) * 0.42 * far * far
		# The western meadow is the physical land opened by the four districts.
		# Feather its outer shoulder into the hills; ownership changes permission,
		# never the terrain under an existing building or a saved grove.
		var shelf_edge := maxf(absf(px + 3.0) - 21.0, absf(pz) - 17.0)
		h *= smoothstep(-2.0, 3.0, shelf_edge)
		# Asymmetric western shoulders and a saddle outside the district shelf.
		# Actors still sample this same continuous height field.
		var outer_west := smoothstep(24.0, 32.0, -px)
		h += outer_west * (1.15 * exp(-pow((pz + 18.0) / 6.5, 2.0))
			- 0.62 * exp(-pow((pz - 5.0) / 5.0, 2.0))
			+ 0.72 * exp(-pow((pz - 24.0) / 8.0, 2.0)))
		# A meandering eastern stream cuts a shallow valley through the outer slopes.
		# The broad shoulders rise gently, while the narrow channel sits below grade.
		var river_distance := absf(px - kingdom_river_x(pz))
		var river_channel := exp(-pow(river_distance / 2.15, 2.0))
		var river_bank := exp(-pow((river_distance - 3.15) / 1.25, 2.0))
		h += river_bank * 0.22
		h -= river_channel * 1.05
		# Earthworks ring under the curtain so masonry sits in the hillside, not on a slab.
		# Peak is well outside the keep plaza so height_at(0,0) stays a level bowl.
		h += exp(-pow((dist - 7.15) / 2.55, 2.0)) * 0.16
		# The pond terrace comes last so nothing re-introduces a slope into the
		# basin; the water line is derived from the finished rim height.
		return _kingdom_pond(h, px, pz)
	h = macro * 2.15 + detail * 0.24 + micro * 0.095 + pow(ridge_field, 3.0) * 0.34
	if _arena_radius > 0.0:
		var ad := Vector2(px - _arena_center.x, pz - _arena_center.y).length()
		h *= smoothstep(_arena_radius, _arena_radius * 1.6, ad)
	elif dist < 9.0:
		h *= dist / 9.0
	# Battle-only features are added after levelling so a tactical hill still
	# rises inside a flattened arena.
	if not _battle_features.is_empty():
		h += battle_feature_height(px, pz)
	return h


static func _kingdom_pond(h: float, px: float, pz: float) -> float:
	if _pond_raw_sample:
		return h
	var pond := Vector2(px - 12.8, pz + 8.6).length()
	if pond >= POND_TERRACE_FADE:
		return h
	# Blend the surrounding slope into a level terrace, then scoop a shallow dish
	# out of it. Because the terrace is level, the water line meets the shore at
	# every angle instead of only on the downhill side.
	var level := _pond_terrace()
	var terrace := smoothstep(POND_TERRACE_FADE, POND_TERRACE_FULL, pond)
	h = lerpf(h, level, terrace * 0.98)
	# A flat basin floor with a short rim: the shore closes on the rim at every
	# angle, so no water can run down the hillside outside the terrace.
	var basin := 1.0 - smoothstep(POND_BASIN_FLOOR, POND_BASIN_RIM, pond)
	h -= basin * POND_BASIN_DEPTH
	return h


static func _pond_terrace() -> float:
	if is_nan(_pond_terrace_level):
		# Sample the undisturbed bowl once; the re-entrant call skips the carve.
		_pond_raw_sample = true
		_pond_terrace_level = height_at(12.8, -8.6, "kingdom")
		_pond_raw_sample = false
	return _pond_terrace_level


static func kingdom_pond_water_y() -> float:
	# The water line is a fixed drop under the levelled terrace, so the shoreline
	# sits on the basin rim at every angle. Averaging rim samples followed the
	# hillside instead: the water reached past the rim downhill and fell short of
	# it uphill.
	return _pond_terrace() - POND_WATER_DROP


static func splat_weights_at(px: float, pz: float, biome: String, h: float, slope: float, detail := 0.0) -> Vector3:
	# Returns Color-compatible weights: r=dirt, g=grass, b=rock. Smoothstep only.
	var dirt_w := 0.0
	var grass_w := 1.0
	var rock_w := 0.0
	var grass_cover := 1.0
	var radial := Vector2(px, pz).length()
	if biome == "kingdom":
		rock_w = smoothstep(0.62, 1.20, slope) * smoothstep(1.8, 4.6, maxf(h, 0.0))
		# Keep exposed rock on genuinely high ground; the previous threshold
		# painted the whole outer rim pale and made it read like a chalk wall.
		# Let grass and weathered soil climb farther up the rolling foothills;
		# exposed stone is reserved for genuinely high ridges instead of forming
		# a continuous pale ring around the playable bowl.
		rock_w = maxf(rock_w, smoothstep(4.15, 6.35, h) * 0.30)
		rock_w *= 0.58 + 0.42 * (0.5 + 0.5 * detail)
		# Exposed scree and weathered soil follow the actual slope, with noise-broken edges.
		# This keeps distant hills from reading as a single uninterrupted green carpet.
		var scree := smoothstep(0.38, 0.88, slope) * smoothstep(0.85, 3.2, maxf(h, 0.0))
		scree *= 0.16 + 0.14 * (0.5 + 0.5 * detail)
		rock_w = maxf(rock_w, scree)
		dirt_w = smoothstep(2.8, 5.2, h) * (1.0 - rock_w) * 0.18
		var weathered_soil := smoothstep(0.18, 0.58, slope) * smoothstep(0.65, 2.65, maxf(h, 0.0))
		weathered_soil *= 0.06 + 0.10 * (0.5 + 0.5 * detail)
		dirt_w = maxf(dirt_w, weathered_soil * (1.0 - rock_w))
		# Irregular grass cover leaves subtle earth windows on exposed shoulders,
		# rather than painting every walkable patch the same uninterrupted green.
		grass_cover = clampf(0.88 + detail * 0.12 + detail * 0.08, 0.62, 1.0)
		var pond := Vector2(px - 12.8, pz + 8.6).length()
		if pond < 6.4:
			var wet := clampf(1.0 - pond / 6.4, 0.0, 1.0)
			dirt_w += wet * 0.42
			rock_w *= 1.0 - wet * 0.85
		# Terrain layers blend litter and damp soil without floating brown ovals.
		var woodland := kingdom_woodland_density(px, pz)
		dirt_w = maxf(dirt_w, woodland * (0.24 + detail * 0.10))
		var river_dist := absf(px - kingdom_river_x(pz))
		if river_dist < 5.0:
			var bank := 1.0 - smoothstep(1.8, 4.8, river_dist + detail * 0.8)
			dirt_w = maxf(dirt_w, bank * 0.62)
			rock_w = maxf(rock_w, bank * smoothstep(0.35, 1.1, slope) * 0.28)
		if absf(pz) < 44.0:
			# One wandering road with a longitudinal fade replaces two overlapping
			# bands that ended abruptly on the radial classification boundary.
			var center := sin(pz * 0.14) * 0.30 * smoothstep(6.0, 15.0, absf(pz))
			var road_distance := absf(px - center)
			# Break the road edge with low-frequency wear so the track blends into
			# grass in irregular shoulders instead of reading as a perfect spline.
			var edge_wear := detail * 0.34 + _detail_noise().get_noise_2d(px * 0.62 + 17.0, pz * 0.62 - 9.0) * 0.22
			var road_inner := 0.95 + edge_wear * 0.28
			var road_outer := 1.95 + edge_wear * 0.65
			var road_mask := (1.0 - smoothstep(road_inner, road_outer, road_distance)) * (1.0 - smoothstep(32.0, 43.0, absf(pz)))
			if road_mask > 0.001:
				var packed_earth := 0.86 + 0.10 * (0.5 + 0.5 * detail)
				dirt_w = lerpf(dirt_w, packed_earth, road_mask)
				rock_w *= 1.0 - road_mask * 0.92
			# Two shallow cart-worn strips darken the wheel tracks without painting
			# the whole road as one flat brown band.
			var rut_extent := smoothstep(8.0, 12.0, pz) * (1.0 - smoothstep(27.0, 32.0, pz))
			var wheel_wear := exp(-pow((absf(px) - 0.9) / 0.34, 2.0)) * rut_extent
			dirt_w = maxf(dirt_w, wheel_wear * 0.56)
		if radial < 12.0:
			var plaza := 1.0 - radial / 12.0
			rock_w *= 1.0 - plaza
			dirt_w = lerpf(dirt_w, 0.12, plaza)
		# Packed earth around the curtain (not at the plaza centre).
		var earthwork := exp(-pow((radial - 7.2) / 2.4, 2.0))
		if radial > 4.5:
			dirt_w = maxf(dirt_w, earthwork * 0.38)
			rock_w *= 1.0 - earthwork * 0.35
		grass_w = (1.0 - dirt_w - rock_w) * grass_cover
	else:
		if slope > 0.42:
			dirt_w = smoothstep(0.42, 0.95, slope) * 0.35
		if slope > 0.78:
			rock_w = smoothstep(0.78, 1.35, slope)
		if biome in ["meadow", "forest"]:
			var bend := sin(pz * 0.085) * 2.8 + detail * 1.35
			if absf(px) < 2.4 or (absf(px - bend) < 2.0 and pz > -2.0):
				dirt_w = 0.9
				rock_w = 0.0
		grass_w = 1.0 - dirt_w - rock_w
	dirt_w = maxf(dirt_w, 0.0)
	grass_w = maxf(grass_w, 0.0)
	rock_w = maxf(rock_w, 0.0)
	var sum := dirt_w + grass_w + rock_w
	if sum < 0.001:
		return Vector3(0.0, 1.0, 0.0)
	return Vector3(dirt_w / sum, grass_w / sum, rock_w / sum)


static func kingdom_woodland_density(px: float, pz: float) -> float:
	var density := 0.0
	for center in [Vector2(-23, -18), Vector2(-25, 13), Vector2(8, 29), Vector2(-7, 31), Vector2(23, -2), Vector2(-22, -1)]:
		density = maxf(density, 1.0 - smoothstep(2.0, 7.5, Vector2(px, pz).distance_to(center)))
	return density * smoothstep(18.5, 21.0, Vector2(px, pz).length())


static func make_land_path(start: Vector3, finish: Vector3, width: float, quality: String, bend := 0.0) -> MeshInstance3D:
	# A terrain-following ribbon with a feathered verge; unlike a flat rectangle
	# it neither floats over relief nor hides the grass with a hard brown plate.
	var along := Vector2(finish.x - start.x, finish.z - start.z)
	var side := Vector3(-along.y, 0, along.x).normalized() * width * 0.5
	var segments := maxi(2, ceili(along.length()))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segments:
		for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var t: float = (float(i) + corner.y) / float(segments)
			var verge := 1.0 + sin(t * 11.0 + start.x) * 0.10 + sin(t * 23.0 + finish.z) * 0.045
			var p: Vector3 = start.lerp(finish, t) + side * (corner.x * 2.0 - 1.0) * verge
			p += side.normalized() * sin(t * PI) * bend
			p.y = rendered_mesh_height_at(p.x, p.z, Vector2(108.8, 95.2), quality, "kingdom") + 0.035
			st.set_uv(Vector2(corner.x, t))
			st.add_vertex(p)
	st.generate_normals()
	var road := MeshInstance3D.new()
	road.mesh = st.commit()
	road.material_override = ArtMaterials.path_material()
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return road


static func make_route_path(route: Array[Vector3], width: float, quality: String) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := route[0]
	for i in range(1, route.size()):
		var finish := route[i]
		if i + 1 < route.size() and (finish - route[i - 1]).normalized().is_equal_approx((route[i + 1] - finish).normalized()):
			continue
		var piece := make_land_path(start, finish, width, quality)
		surface.append_from(piece.mesh, 0, Transform3D.IDENTITY)
		piece.free()
		start = finish
	var road := MeshInstance3D.new()
	road.mesh = surface.commit()
	road.material_override = ArtMaterials.path_material()
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return road


static func _hills_res(quality: String, biome: String) -> int:
	# Denser terrain sampling removes the broad flat facets visible at gameplay
	# zoom. The kingdom spans the whole playable basin, so it gets a higher
	# sample count than the small battle arenas.
	var res := 18
	if quality == "med":
		res = 34
	elif quality == "high":
		res = 48
	if biome == "kingdom":
		# Shore contours are cut by ground triangles, not water subdivisions.
		# One cached surface: 10k/33k/51k ground triangles per quality preset.
		res = 72 if quality == "low" else (128 if quality == "med" else 160)
	return res


static func _hills_cache_key(size: Vector2, quality: String, biome: String) -> String:
	return "%s|%s|%.2f|%.2f|%.2f|%.2f|%.2f|%s" % [
		biome, quality, size.x, size.y, _arena_center.x, _arena_center.y, _arena_radius,
		_battle_features_sig,
	]


static func make_hills(size: Vector2, quality: String, biome: String, rng: RandomNumberGenerator) -> MeshInstance3D:
	# Deterministic height fields are rebuilt once per (biome, quality, size,
	# arena) combination. Rebuilding them on every scene load was pure startup
	# cost on Android and produced identical vertices each time.
	var key := _hills_cache_key(size, quality, biome)
	var hill_mesh: ArrayMesh = _hills_cache.get(key)
	if hill_mesh == null:
		if _hills_cache.size() >= 16:
			_hills_cache.clear()
		hill_mesh = _build_hills_mesh(size, quality, biome)
		_hills_cache[key] = hill_mesh
	var mi := MeshInstance3D.new()
	mi.name = "hills"
	var hill_material := ArtMaterials.ground_splat(quality, biome)
	# Keep a per-surface material as well as the override: the asset audit in
	# test_scenes requires valid base AND active materials on every surface.
	if hill_mesh.get_surface_count() > 0:
		hill_mesh.surface_set_material(0, hill_material)
	mi.mesh = hill_mesh
	mi.material_override = hill_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if quality == "low" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi


static func _build_hills_mesh(size: Vector2, quality: String, biome: String) -> ArrayMesh:
	var res := _hills_res(quality, biome)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: Array = []
	var pts: Array = []
	var detail_noise := _detail_noise()
	var stride := res + 1
	# Sample the height field once per vertex. The old path re-evaluated the
	# procedural noise four extra times per vertex just to estimate the slope.
	# Neighbor differences preserve the same ~1.8-world-unit slope scale.
	var heights := PackedFloat32Array()
	heights.resize(stride * stride)
	for z in range(res + 1):
		for x in range(res + 1):
			var u := float(x) / float(res)
			var v := float(z) / float(res)
			var px := (u - 0.5) * size.x
			var pz := (v - 0.5) * size.y
			heights[z * stride + x] = height_at(px, pz, biome, size)
	for z in range(res + 1):
		for x in range(res + 1):
			var u := float(x) / float(res)
			var v := float(z) / float(res)
			var px := (u - 0.5) * size.x
			var pz := (v - 0.5) * size.y
			var idx := z * stride + x
			var h := heights[idx]
			pts.append(Vector3(px, h, pz))
			var x0 := maxi(0, x - 1)
			var x1 := mini(res, x + 1)
			var z0 := maxi(0, z - 1)
			var z1 := mini(res, z + 1)
			var dx_span := float(x1 - x0) * size.x / float(res)
			var dz_span := float(z1 - z0) * size.y / float(res)
			var hx := (heights[z * stride + x1] - heights[z * stride + x0]) * (1.8 / maxf(dx_span, 0.001))
			var hz := (heights[z1 * stride + x] - heights[z0 * stride + x]) * (1.8 / maxf(dz_span, 0.001))
			var slope := sqrt(hx * hx + hz * hz)
			var detail := detail_noise.get_noise_2d(px, pz)
			var w := splat_weights_at(px, pz, biome, h, slope, detail)
			# Cheap ambient occlusion baked into vertex alpha: a vertex sitting
			# below its neighbours is in a ravine or at the foot of a ridge.
			var avg := (heights[z * stride + x0] + heights[z * stride + x1] + heights[z0 * stride + x] + heights[z1 * stride + x]) * 0.25
			var ao := clampf(1.0 - maxf(0.0, avg - h) * 1.4, 0.55, 1.0)
			cols.append(Color(w.x, w.y, w.z, ao))
	for z in range(res):
		for x in range(res):
			var i: int = z * stride + x
			_tri(st, pts, cols, i, i + 1, i + stride)
			_tri(st, pts, cols, i + 1, i + stride + 1, i + stride)
	st.index()
	st.generate_normals()
	return st.commit()


static func _tri(st: SurfaceTool, pts: Array, cols: Array, a: int, b: int, c: int) -> void:
	st.set_color(cols[a])
	st.set_uv(Vector2(pts[a].x * 0.20, pts[a].z * 0.20))
	st.add_vertex(pts[a])
	st.set_color(cols[b])
	st.set_uv(Vector2(pts[b].x * 0.20, pts[b].z * 0.20))
	st.add_vertex(pts[b])
	st.set_color(cols[c])
	st.set_uv(Vector2(pts[c].x * 0.20, pts[c].z * 0.20))
	st.add_vertex(pts[c])


static func make_water(size: Vector2, quality: String) -> MeshInstance3D:
	# A single subdivided sheet with a shoreline mask. The old vertical torus
	# "foam ring" floated out of the pond plane, so the foam now lives inside
	# the water shader where it follows the real surface.
	var root_mi := MeshInstance3D.new()
	root_mi.name = "water_surface"
	var p := PlaneMesh.new()
	p.size = size
	# A denser shoreline grid prevents the circular pond mask from reading as a
	# coarse rectangle at the strategic camera distance.
	p.subdivide_width = 12 if quality == "low" else (30 if quality == "med" else 42)
	p.subdivide_depth = 12 if quality == "low" else (28 if quality == "med" else 38)
	var water := ArtMaterials.water_material(0, quality)
	p.material = water
	root_mi.mesh = p
	root_mi.material_override = water
	root_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root_mi


static func _grass_clump_mesh() -> ArrayMesh:
	# Three crossed, gently curved leaf blades. Each blade tapers through
	# three short segments instead of ending as a single sharp triangular spike.
	# 18 triangles per clump remain inexpensive when instanced across the field.
	if _grass_clump_cache != null:
		return _grass_clump_cache
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for blade in 3:
		var angle := PI * float(blade) / 3.0
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var heights := [0.0, 0.115, 0.245, 0.36]
		# Broader leaf faces read as soft grass at phone resolution rather than
		# dozens of isolated needle-like triangles in the strategic overview.
		var widths := [0.135, 0.112, 0.064, 0.010]
		var base := verts.size()
		for section in 4:
			var h: float = heights[section]
			var bend := dir * (0.025 + h * 0.13)
			var center := bend + Vector3(0.0, h, 0.0)
			var half_width: float = widths[section]
			verts.append(center - side * half_width)
			verts.append(center + side * half_width)
			# Each leaf is an upright ribbon: its face normal is perpendicular to the
			# width/height plane, not almost vertical. The unshaded mobile grass
			# material supplies a controlled stylized gradient on both sides.
			var normal := Vector3(-dir.x, 0.0, -dir.z).normalized()
			norms.append(normal)
			norms.append(normal)
		for section in 3:
			var a := base + section * 2
			var b := a + 1
			var c := a + 2
			var d := a + 3
			idx.append(a)
			idx.append(b)
			idx.append(c)
			idx.append(c)
			idx.append(b)
			idx.append(d)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_grass_clump_cache = mesh
	return mesh


# Return the height of the *rendered triangle mesh*, not the underlying
# continuous procedural field. The terrain mesh samples height_at() on a finite
# grid and triangulates each cell; placing grass on the unsampled field makes
# blades float or sink between vertices on steep/curved ground.
static func rendered_mesh_height_at(px: float, pz: float, size: Vector2, quality: String, biome: String) -> float:
	var res := _hills_res(quality, biome)
	var fx := clampf((px / size.x + 0.5) * float(res), 0.0, float(res))
	var fz := clampf((pz / size.y + 0.5) * float(res), 0.0, float(res))
	var ix := mini(floori(fx), res - 1)
	var iz := mini(floori(fz), res - 1)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var dx := size.x / float(res)
	var dz := size.y / float(res)
	var x0 := (float(ix) / float(res) - 0.5) * size.x
	var z0 := (float(iz) / float(res) - 0.5) * size.y
	var h00 := height_at(x0, z0, biome, size)
	var h10 := height_at(x0 + dx, z0, biome, size)
	var h01 := height_at(x0, z0 + dz, biome, size)
	var h11 := height_at(x0 + dx, z0 + dz, biome, size)
	# Match _tri(): (top-left, top-right, bottom-left), then
	# (top-right, bottom-left, bottom-right).
	if tx + tz <= 1.0:
		return h00 + tx * (h10 - h00) + tz * (h01 - h00)
	return h11 + (1.0 - tz) * (h10 - h11) + (1.0 - tx) * (h01 - h11)


static func scatter_grass(parent: Node3D, half: Vector2, quality: String, rng: RandomNumberGenerator, tint: Color, skip_disks = null, biome := "meadow", terrain_size := Vector2.ZERO) -> void:
	var sample_size := terrain_size if terrain_size.x > 0.0 and terrain_size.y > 0.0 else half * 2.0
	var n := 30
	if quality == "med":
		n = 70
	elif quality == "high":
		n = 110
	if tint.g > 0.5 and tint.r < 0.5:
		# The kingdom uses a fuller grass carpet; MultiMesh keeps this inexpensive
		# and the clump mesh is shared, so cost is instancing only.
		n = 300 if quality == "low" else (760 if quality == "med" else 1180)
	var clump := _grass_clump_mesh()
	var mat := ArtMaterials.grass_clump_material(tint, quality)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	# Per-instance sway phase/amplitude consumed by INSTANCE_CUSTOM in the shader.
	mm.use_custom_data = true
	mm.mesh = clump
	mm.instance_count = n
	var inst := MultiMeshInstance3D.new()
	inst.name = "instanced_grass"
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visibility_range_end = 40.0
	inst.visibility_range_end_margin = 6.0
	var placed := 0
	var guard := 0
	var holes: Array = []
	if skip_disks != null:
		holes = skip_disks
	while placed < n and guard < n * 8:
		guard += 1
		var gx := rng.randf_range(-half.x + 3.0, half.x - 3.0)
		var gz := rng.randf_range(-half.y + 3.0, half.y - 3.0)
		if Vector2(gx, gz).length() < 7.5:
			continue
		var blocked := false
		for disk in holes:
			var hole: Vector3 = disk
			if Vector2(gx, gz).distance_to(Vector2(hole.x, hole.z)) < hole.y:
				blocked = true
				break
		if blocked:
			continue
		if biome == "kingdom" and absf(gx - kingdom_river_x(gz)) < 3.1:
			continue
		if biome == "kingdom":
			# Irregular colonies leave short meadow and open glades between tufts.
			var colony := _landform_noise().get_noise_2d(gx * 2.1, gz * 2.1)
			if colony < -0.12 or kingdom_woodland_density(gx, gz) > 0.82:
				continue
		var ground_height := rendered_mesh_height_at(gx, gz, sample_size, quality, biome)
		if biome == "kingdom":
			# Use the same height field and material weights as the terrain mesh:
			# blades should not sprout through paved approaches or rocky slopes.
			var dx := rendered_mesh_height_at(gx + 0.9, gz, sample_size, quality, biome) - rendered_mesh_height_at(gx - 0.9, gz, sample_size, quality, biome)
			var dz := rendered_mesh_height_at(gx, gz + 0.9, sample_size, quality, biome) - rendered_mesh_height_at(gx, gz - 0.9, sample_size, quality, biome)
			var local_slope := sqrt(dx * dx + dz * dz)
			var cover := splat_weights_at(gx, gz, biome, ground_height, local_slope, _detail_noise().get_noise_2d(gx, gz))
			if cover.y < 0.50:
				continue
			# The continuous field also drives terrain material classification.
			# Require both classifications near a triangulated shoulder or verge.
			var analytic_h := height_at(gx, gz, biome)
			var analytic_dx := height_at(gx + 0.9, gz, biome) - height_at(gx - 0.9, gz, biome)
			var analytic_dz := height_at(gx, gz + 0.9, biome) - height_at(gx, gz - 0.9, biome)
			var analytic_cover := splat_weights_at(gx, gz, biome, analytic_h, sqrt(analytic_dx * analytic_dx + analytic_dz * analytic_dz), _detail_noise().get_noise_2d(gx, gz))
			if analytic_cover.y < 0.50:
				continue
		var xf := Transform3D.IDENTITY
		xf.origin = Vector3(gx, ground_height + 0.02, gz)
		var blade_h := 0.70 + rng.randf() * 0.24
		xf.basis = Basis.from_euler(Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.08, 0.08))).scaled(Vector3(0.78 + rng.randf() * 0.42, blade_h, 0.78 + rng.randf() * 0.42))
		mm.set_instance_transform(placed, xf)
		mm.set_instance_custom_data(placed, Color(rng.randf(), 0.025 + rng.randf() * 0.035, rng.randf(), 0.0))
		placed += 1
	if placed <= 0:
		return
	# Resizing instance_count after filling clears the buffer on Godot; only
	# restrict visibility so accepted transforms remain intact.
	mm.visible_instance_count = placed
	parent.add_child(inst)
