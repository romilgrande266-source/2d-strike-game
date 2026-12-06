extends RefCounted
## Original map layouts for 2D Strike.
## Rect format: [tile_x, tile_y, tile_w, tile_h]. Tile size is 48 px.
## "sym" mirrors the walls/crates/containers/water definitions:
##   "x"  = horizontal mirror, "y" = vertical mirror,
##   "xy" = four-way mirror,   "r" = 180 degree rotation.
## Sites and spawn rectangles are always given in full map coordinates.

const MAPS := [
	{
		"name": "Sandstone",
		"desc": "Open courtyards, a central sniper slit and two wide bomb sites.",
		"w": 56, "h": 38, "sym": "xy",
		"pal": {
			"floor": Color(0.80, 0.70, 0.52), "floor2": Color(0.75, 0.65, 0.47),
			"detail": Color(0.64, 0.54, 0.38), "wall": Color(0.36, 0.28, 0.22),
			"wall_top": Color(0.56, 0.47, 0.37), "crate": Color(0.66, 0.47, 0.21),
			"crate_dark": Color(0.40, 0.27, 0.11), "water": Color(0.2, 0.45, 0.6),
		},
		"walls": [
			[1, 12, 10, 1], [10, 13, 1, 3], [17, 1, 2, 5], [13, 6, 2, 6],
			[20, 14, 8, 4], [15, 17, 2, 2], [21, 10, 3, 1],
		],
		"crates": [
			[23, 3, 2, 2], [27, 6, 2, 2], [20, 11, 2, 2], [3, 5, 3, 2],
			[8, 2, 2, 2], [17, 9, 2, 2],
		],
		"containers": [],
		"water": [],
		"sites": {"A": [22, 2, 12, 8], "B": [22, 28, 12, 8]},
		"t_spawn": [2, 14, 7, 10],
		"ct_spawn": [47, 14, 7, 10],
	},
	{
		"name": "Warehouse",
		"desc": "Tight indoor corridors, a central office and crate stacks.",
		"w": 56, "h": 36, "sym": "x",
		"pal": {
			"floor": Color(0.43, 0.45, 0.48), "floor2": Color(0.39, 0.41, 0.44),
			"detail": Color(0.32, 0.34, 0.37), "wall": Color(0.20, 0.22, 0.26),
			"wall_top": Color(0.34, 0.37, 0.42), "crate": Color(0.64, 0.50, 0.26),
			"crate_dark": Color(0.38, 0.28, 0.12), "water": Color(0.2, 0.45, 0.6),
		},
		"walls": [
			[1, 13, 9, 1], [1, 22, 9, 1], [9, 14, 1, 2], [9, 20, 1, 2],
			[11, 6, 10, 1], [11, 29, 10, 1],
			[24, 13, 4, 1], [24, 22, 4, 1], [24, 14, 1, 3], [24, 19, 1, 3],
			[22, 8, 4, 1], [22, 27, 4, 1],
		],
		"crates": [
			[14, 10, 2, 3], [14, 23, 2, 3], [18, 17, 2, 2], [14, 2, 2, 2],
			[14, 31, 2, 2], [24, 2, 2, 2], [27, 3, 2, 2], [24, 31, 2, 2],
			[27, 30, 2, 2], [27, 17, 2, 2],
		],
		"containers": [],
		"water": [],
		"sites": {"A": [22, 1, 12, 6], "B": [22, 29, 12, 6]},
		"t_spawn": [2, 15, 6, 6],
		"ct_spawn": [48, 15, 6, 6],
	},
	{
		"name": "Harbor",
		"desc": "Shipping containers around a central lake. Long sight lines.",
		"w": 56, "h": 38, "sym": "r",
		"pal": {
			"floor": Color(0.40, 0.48, 0.50), "floor2": Color(0.36, 0.44, 0.46),
			"detail": Color(0.30, 0.37, 0.40), "wall": Color(0.20, 0.24, 0.28),
			"wall_top": Color(0.36, 0.42, 0.47), "crate": Color(0.62, 0.48, 0.24),
			"crate_dark": Color(0.36, 0.26, 0.10), "water": Color(0.13, 0.38, 0.58),
		},
		"walls": [
			[1, 26, 2, 1], [7, 26, 4, 1], [10, 27, 1, 6], [13, 12, 1, 6],
			[14, 2, 1, 4],
		],
		"crates": [
			[6, 5, 2, 2], [10, 7, 2, 2], [18, 8, 2, 2], [24, 6, 3, 2],
			[9, 13, 2, 2], [17, 20, 2, 2],
		],
		"containers": [
			[14, 28, 3, 7], [19, 25, 7, 3], [4, 16, 3, 7],
		],
		"water": [
			[22, 14, 12, 10],
		],
		"sites": {"A": [4, 3, 10, 8], "B": [42, 27, 10, 8]},
		"t_spawn": [2, 28, 7, 8],
		"ct_spawn": [47, 2, 7, 8],
	},
	{
		"name": "Long Canyon",
		"desc": "Sandstone canyon with long stone walls and two wide bomb sites.",
		"w": 64, "h": 28, "sym": "none",
		"pal": {
			"floor": Color(0.80, 0.70, 0.52),
			"floor2": Color(0.75, 0.65, 0.47),
			"detail": Color(0.64, 0.54, 0.38),
			"wall": Color(0.36, 0.28, 0.22),
			"wall_top": Color(0.56, 0.47, 0.37),
			"crate": Color(0.66, 0.47, 0.21),
			"crate_dark": Color(0.40, 0.27, 0.11),
			"water": Color(0.2, 0.45, 0.6),
		},
		"walls": [
			[19, 15, 7, 1], [30, 15, 7, 1], [41, 15, 12, 1], [45, 12, 1, 3], [45, 18, 1, 4],
		],
		"crates": [
			[16, 6, 2, 2], [25, 12, 2, 2], [51, 10, 2, 2], [47, 16, 2, 2], [51, 7, 2, 2], [23, 20, 2, 2], [14, 23, 2, 2], [47, 3, 2, 2], [21, 16, 2, 2],
		],
		"containers": [
			[26, 15, 3, 2], [4, 20, 3, 2],
		],
		"water": [],
		"sites": {"A": [30, 5, 11, 7], "B": [31, 18, 11, 7]},
		"t_spawn": [3, 10, 6, 8],
		"ct_spawn": [55, 10, 6, 8],
	},
	{
		"name": "Long Rail",
		"desc": "Concrete rail yard: long platforms, container lanes and narrow crossings.",
		"w": 68, "h": 30, "sym": "none",
		"pal": {
			"floor": Color(0.55, 0.56, 0.58),
			"floor2": Color(0.50, 0.51, 0.53),
			"detail": Color(0.44, 0.45, 0.47),
			"wall": Color(0.26, 0.27, 0.30),
			"wall_top": Color(0.40, 0.41, 0.44),
			"crate": Color(0.50, 0.42, 0.30),
			"crate_dark": Color(0.32, 0.26, 0.18),
			"water": Color(0.2, 0.4, 0.5),
		},
		"walls": [
			[11, 19, 10, 2], [24, 19, 7, 2], [42, 8, 1, 2], [42, 13, 1, 6],
		],
		"crates": [
			[46, 5, 2, 2], [10, 22, 2, 2], [19, 9, 2, 2], [50, 23, 2, 2], [24, 21, 2, 2], [12, 23, 2, 2], [24, 15, 2, 2], [20, 22, 2, 2], [16, 26, 2, 2], [31, 18, 2, 2], [48, 26, 2, 2], [35, 17, 2, 2],
		],
		"containers": [
			[13, 5, 3, 2], [46, 8, 3, 2],
		],
		"water": [],
		"sites": {"A": [27, 5, 11, 7], "B": [35, 21, 11, 7]},
		"t_spawn": [3, 11, 6, 8],
		"ct_spawn": [59, 11, 6, 8],
	},
	{
		"name": "Long Forest",
		"desc": "Green valley with long hedges and a river of crates to cross.",
		"w": 72, "h": 32, "sym": "none",
		"pal": {
			"floor": Color(0.42, 0.56, 0.36),
			"floor2": Color(0.38, 0.52, 0.33),
			"detail": Color(0.30, 0.44, 0.26),
			"wall": Color(0.24, 0.36, 0.20),
			"wall_top": Color(0.34, 0.48, 0.28),
			"crate": Color(0.52, 0.38, 0.22),
			"crate_dark": Color(0.32, 0.22, 0.12),
			"water": Color(0.2, 0.42, 0.55),
		},
		"walls": [
			[12, 15, 17, 2], [33, 15, 4, 2], [47, 9, 1, 4],
		],
		"crates": [
			[14, 3, 2, 2], [58, 16, 2, 2], [49, 12, 2, 2], [60, 8, 2, 2], [5, 6, 2, 2], [52, 24, 2, 2], [10, 23, 2, 2], [57, 25, 2, 2],
		],
		"containers": [
			[66, 2, 3, 2],
		],
		"water": [],
		"sites": {"A": [27, 3, 11, 7], "B": [34, 21, 11, 7]},
		"t_spawn": [3, 12, 6, 8],
		"ct_spawn": [63, 12, 6, 8],
	},
	{
		"name": "Long Frost",
		"desc": "Snowy ridge: long white walls and narrow ice passes.",
		"w": 76, "h": 28, "sym": "none",
		"pal": {
			"floor": Color(0.82, 0.86, 0.90),
			"floor2": Color(0.78, 0.82, 0.86),
			"detail": Color(0.66, 0.72, 0.78),
			"wall": Color(0.40, 0.46, 0.54),
			"wall_top": Color(0.70, 0.76, 0.82),
			"crate": Color(0.55, 0.45, 0.35),
			"crate_dark": Color(0.35, 0.28, 0.20),
			"water": Color(0.45, 0.65, 0.8),
		},
		"walls": [
			[18, 16, 13, 1], [35, 16, 3, 1], [15, 14, 20, 1], [39, 14, 3, 1], [46, 4, 1, 6], [46, 13, 1, 1], [27, 3, 1, 4], [27, 10, 1, 3], [33, 15, 1, 5],
		],
		"crates": [
			[69, 3, 2, 2], [67, 19, 2, 2], [31, 22, 2, 2], [25, 22, 2, 2], [60, 15, 2, 2], [60, 9, 2, 2],
		],
		"containers": [
			[50, 11, 3, 2],
		],
		"water": [],
		"sites": {"A": [32, 4, 11, 7], "B": [42, 17, 11, 7]},
		"t_spawn": [3, 8, 6, 8],
		"ct_spawn": [67, 8, 6, 8],
	},
	{
		"name": "Long Factory",
		"desc": "Dark industrial floor with long machine walls and catwalk corridors.",
		"w": 64, "h": 30, "sym": "none",
		"pal": {
			"floor": Color(0.30, 0.31, 0.32),
			"floor2": Color(0.27, 0.28, 0.29),
			"detail": Color(0.22, 0.23, 0.24),
			"wall": Color(0.16, 0.17, 0.19),
			"wall_top": Color(0.30, 0.31, 0.34),
			"crate": Color(0.45, 0.36, 0.20),
			"crate_dark": Color(0.26, 0.20, 0.10),
			"water": Color(0.15, 0.30, 0.40),
		},
		"walls": [
			[24, 14, 1, 7],
		],
		"crates": [
			[44, 16, 2, 2], [45, 4, 2, 2], [30, 14, 2, 2], [21, 21, 2, 2], [22, 24, 2, 2], [49, 18, 2, 2], [8, 7, 2, 2],
		],
		"containers": [
			[14, 21, 3, 2],
		],
		"water": [],
		"sites": {"A": [24, 5, 11, 7], "B": [32, 20, 11, 7]},
		"t_spawn": [3, 12, 6, 8],
		"ct_spawn": [55, 12, 6, 8],
	},
	{
		"name": "Long Desert",
		"desc": "Orange dunes with long mud-brick walls and open sniper lanes.",
		"w": 68, "h": 32, "sym": "none",
		"pal": {
			"floor": Color(0.90, 0.72, 0.45),
			"floor2": Color(0.86, 0.68, 0.42),
			"detail": Color(0.75, 0.58, 0.34),
			"wall": Color(0.55, 0.36, 0.22),
			"wall_top": Color(0.70, 0.50, 0.32),
			"crate": Color(0.62, 0.42, 0.20),
			"crate_dark": Color(0.38, 0.24, 0.10),
			"water": Color(0.25, 0.48, 0.62),
		},
		"walls": [
			[24, 11, 1, 3], [24, 17, 1, 1], [25, 16, 1, 4], [25, 23, 1, 4],
		],
		"crates": [
			[51, 20, 2, 2], [49, 15, 2, 2], [63, 26, 2, 2], [50, 2, 2, 2], [21, 24, 2, 2], [14, 23, 2, 2], [16, 13, 2, 2], [19, 14, 2, 2], [50, 13, 2, 2],
		],
		"containers": [
			[44, 13, 3, 2], [33, 16, 3, 2], [44, 8, 3, 2],
		],
		"water": [],
		"sites": {"A": [31, 5, 11, 7], "B": [36, 21, 11, 7]},
		"t_spawn": [3, 11, 6, 8],
		"ct_spawn": [59, 11, 6, 8],
	},
	{
		"name": "Long Night",
		"desc": "Blue-dark city street with long walls and alley shortcuts.",
		"w": 72, "h": 28, "sym": "none",
		"pal": {
			"floor": Color(0.20, 0.23, 0.30),
			"floor2": Color(0.18, 0.21, 0.27),
			"detail": Color(0.14, 0.17, 0.23),
			"wall": Color(0.10, 0.12, 0.18),
			"wall_top": Color(0.22, 0.26, 0.36),
			"crate": Color(0.36, 0.30, 0.22),
			"crate_dark": Color(0.22, 0.18, 0.12),
			"water": Color(0.12, 0.25, 0.40),
		},
		"walls": [
			[28, 11, 1, 3], [28, 17, 1, 3],
		],
		"crates": [
			[21, 9, 2, 2], [11, 5, 2, 2], [57, 3, 2, 2], [54, 10, 2, 2], [11, 11, 2, 2], [50, 7, 2, 2], [59, 6, 2, 2], [23, 24, 2, 2],
		],
		"containers": [
			[28, 14, 3, 2], [25, 16, 3, 2],
		],
		"water": [],
		"sites": {"A": [34, 5, 11, 7], "B": [39, 17, 11, 7]},
		"t_spawn": [3, 11, 6, 8],
		"ct_spawn": [63, 11, 6, 8],
	},
	{
		"name": "Long Quarry",
		"desc": "Rust-colored quarry: long cliff walls, pit crossings and stacked crates.",
		"w": 76, "h": 30, "sym": "none",
		"pal": {
			"floor": Color(0.62, 0.45, 0.32),
			"floor2": Color(0.58, 0.42, 0.29),
			"detail": Color(0.48, 0.34, 0.24),
			"wall": Color(0.34, 0.22, 0.16),
			"wall_top": Color(0.50, 0.34, 0.24),
			"crate": Color(0.56, 0.40, 0.20),
			"crate_dark": Color(0.34, 0.22, 0.10),
			"water": Color(0.18, 0.40, 0.50),
		},
		"walls": [
			[22, 15, 12, 2], [37, 15, 9, 2], [26, 13, 4, 2], [33, 13, 18, 2], [54, 13, 3, 2], [9, 22, 7, 2], [19, 22, 16, 2], [28, 5, 1, 4], [28, 12, 1, 1],
		],
		"crates": [
			[58, 11, 2, 2], [12, 12, 2, 2], [71, 26, 2, 2], [66, 19, 2, 2], [22, 3, 2, 2], [7, 2, 2, 2], [14, 7, 2, 2], [4, 23, 2, 2],
		],
		"containers": [
			[28, 17, 3, 2], [59, 21, 3, 2], [12, 15, 3, 2],
		],
		"water": [],
		"sites": {"A": [31, 4, 11, 7], "B": [39, 20, 11, 7]},
		"t_spawn": [3, 8, 6, 8],
		"ct_spawn": [67, 8, 6, 8],
	},
	{
		"name": "Long Coast",
		"desc": "Harbor road with long piers, container stacks and a sea wall.",
		"w": 64, "h": 32, "sym": "none",
		"pal": {
			"floor": Color(0.70, 0.74, 0.70),
			"floor2": Color(0.66, 0.70, 0.66),
			"detail": Color(0.56, 0.60, 0.56),
			"wall": Color(0.30, 0.42, 0.44),
			"wall_top": Color(0.44, 0.56, 0.58),
			"crate": Color(0.58, 0.42, 0.24),
			"crate_dark": Color(0.34, 0.24, 0.12),
			"water": Color(0.10, 0.50, 0.60),
		},
		"walls": [
			[15, 14, 10, 1], [29, 14, 4, 1], [44, 8, 1, 4], [44, 15, 1, 4],
		],
		"crates": [
			[41, 13, 2, 2], [49, 9, 2, 2], [17, 18, 2, 2], [28, 15, 2, 2], [55, 6, 2, 2], [7, 27, 2, 2], [15, 20, 2, 2], [47, 21, 2, 2], [15, 17, 2, 2],
		],
		"containers": [
			[17, 28, 3, 2], [22, 20, 3, 2],
		],
		"water": [],
		"sites": {"A": [27, 5, 11, 7], "B": [31, 21, 11, 7]},
		"t_spawn": [3, 12, 6, 8],
		"ct_spawn": [55, 12, 6, 8],
	},
	{
		"name": "Long Mountain",
		"desc": "Grey-violet highlands with long ridge walls and a central pass.",
		"w": 68, "h": 28, "sym": "none",
		"pal": {
			"floor": Color(0.55, 0.52, 0.60),
			"floor2": Color(0.50, 0.47, 0.56),
			"detail": Color(0.42, 0.40, 0.48),
			"wall": Color(0.28, 0.25, 0.34),
			"wall_top": Color(0.44, 0.40, 0.52),
			"crate": Color(0.48, 0.38, 0.26),
			"crate_dark": Color(0.30, 0.22, 0.14),
			"water": Color(0.22, 0.38, 0.52),
		},
		"walls": [
			[51, 10, 1, 2], [51, 15, 1, 6], [50, 3, 1, 6],
		],
		"crates": [
			[20, 12, 2, 2], [12, 14, 2, 2], [17, 7, 2, 2], [30, 24, 2, 2], [59, 4, 2, 2], [17, 13, 2, 2], [16, 15, 2, 2], [53, 17, 2, 2], [4, 3, 2, 2],
		],
		"containers": [
			[40, 7, 3, 2],
		],
		"water": [],
		"sites": {"A": [26, 3, 11, 7], "B": [38, 18, 11, 7]},
		"t_spawn": [3, 12, 6, 8],
		"ct_spawn": [59, 12, 6, 8],
	},
	{
		"name": "Training Range",
		"desc": "Practice only: open lanes, crate cover and a target range.",
		"w": 40, "h": 22, "sym": "xy",
		"pal": {
			"floor": Color(0.55, 0.58, 0.5), "floor2": Color(0.5, 0.53, 0.46),
			"detail": Color(0.42, 0.45, 0.38), "wall": Color(0.3, 0.32, 0.34),
			"wall_top": Color(0.45, 0.47, 0.5), "crate": Color(0.6, 0.44, 0.22),
			"crate_dark": Color(0.36, 0.25, 0.12), "water": Color(0.2, 0.45, 0.6),
		},
		"walls": [
			[18, 6, 2, 4], [18, 12, 2, 4],
		],
		"crates": [
			[8, 4, 2, 2], [8, 15, 2, 2], [26, 5, 2, 2], [26, 15, 2, 2],
			[15, 1, 2, 2], [15, 19, 2, 2],
		],
		"containers": [],
		"water": [],
		"sites": {"A": [30, 3, 6, 6], "B": [4, 13, 5, 6]},
		"t_spawn": [30, 8, 7, 6],
		"ct_spawn": [3, 8, 6, 6],
	},
]

## Index of the Training Range map. It is practice-only and not part of the normal map list.
static func training_index() -> int:
	return MAPS.size() - 1

static func count() -> int:
	return MAPS.size() - 1

static func get_map(i: int) -> Dictionary:
	return MAPS[clampi(i, 0, MAPS.size() - 1)]
