class_name MapDef
extends RefCounted
## Haritaların tarifi (veri). Arena bu tabloyu okuyup kurar; yeni harita için buraya satır eklemek yeter.
## Yalnızca mavi yarı yazılır, kırmızı yarı 180 derece döndürülmüş kopyasıdır.
##
## buildings: [x, z, en, derinlik, kat, doku, renk, yıkıklık (mavi yarı), yıkıklık (kırmızı yarı)]
## props:     [tür, x, z, açı]      trees: tür -> [x, z] listesi

const ALL: Array[Dictionary] = [
	{
		"name": "YIKIK KASABA", "info": "Binalar arasında yakın çatışma", "thumb": "harita0",
		"mood": "day", "sun": Vector3(-40, 38, 0), "mini": Color(0.34, 0.42, 0.24),
		"grass": 1.0, "grass_bias": 0.0, "cover": Color(0, 0, 0, 0), "road": Color(0.92, 0.9, 0.88), "snow": false, "far": "city",
		"wild": {"pine": 170, "tree": 90},
		"buildings": [
			[-19, 18, 18, 12, 3, "plaster", Color(0.86, 0.80, 0.68), 0.55, 0.55], [19, 19, 15, 13, 4, "concrete", Color(0.76, 0.75, 0.72), 0.4, 0.0],
			[-45, 17, 15, 14, 2, "brick", Color(0.95, 0.9, 0.86), 0.0, 0.0], [44, 16, 16, 12, 3, "plaster", Color(0.8, 0.74, 0.66), 0.7, 0.7],
			[-24, 38, 13, 9, 2, "concrete", Color(0.76, 0.75, 0.72), 0.0, 0.0], [42, 38, 14, 10, 2, "brick", Color(0.95, 0.88, 0.82), 0.5, 0.5],
		],
		"props": [
			["barrier", -3.0, 9.5, 0.12], ["barrier", 3.4, 24.0, -0.08], ["barrier", -3.2, 40.0, 0.0], ["barrier", 3.2, 52.0, 0.0], ["barrier", -3.4, 53.0, 0.05],
			["sandbags", 10.0, 9.0, 0.0], ["sandbags", -8.0, 27.5, 0.0], ["sandbags", 9.5, 30.0, 0.0], ["sandbags", -31.0, 9.0, 0.0], ["sandbags", 31.5, 10.0, 0.0],
			["sandbags", -9.0, 48.0, 0.0], ["sandbags", 12.0, 47.0, 0.0], ["sandbags", 28.0, 30.0, 0.0], ["sandbags", -42.0, 32.0, 0.0],
			["truck", 9.5, 38.5, 0.0], ["truck", 44.0, 56.0, 0.0], ["truck", -53.0, 43.0, 0.0], ["humvee", -8.6, 36.0, 0.06], ["humvee", 14.5, 53.0, PI / 2], ["tank", 27.0, 45.0, 0.0],
			["crates", -14.0, 29.0, 0.0], ["crates", 30.0, 22.0, PI / 2], ["crates", -32.0, 24.0, 0.0], ["crates", -12.0, 58.0, 0.0], ["crates", 11.0, 66.0, PI / 2],
			["tower", 51.0, 47.0, 0.0], ["tower", -52.0, 55.0, 0.0], ["pole", 7.6, 14.0, 0.0], ["pole", 7.6, 36.0, 0.0], ["pole", 7.6, 58.0, 0.0],
		],
		"trees": {
			"tree": [[-34, 30], [34, 33], [-14, 46], [20, 34], [-52, 33], [53, 27], [15, 60], [-15, 66]],
			"pine": [[-55, 28], [-36, 47], [54, 66], [-55, 70], [13, 73], [-13, 74], [55, 32]],
		},
		"fires": [[-18, 3.0, 20, 1.6], [20, 3.0, -17, 1.6], [47, 0.5, 4.5, 1.2], [-49, 0.5, -4.5, 1.2], [-46, 3, -17, 1.4]],
	},
	{
		"name": "ÇÖL KARAKOLU", "info": "Açık alan, kayalar, uzun menzil", "thumb": "harita1",
		"mood": "desert", "sun": Vector3(-46, -28, 0), "mini": Color(0.70, 0.55, 0.34),
		"grass": 0.05, "grass_bias": -2.0, "cover": Color(0.86, 0.62, 0.36, 0.62), "road": Color(1.25, 1.05, 0.82), "snow": false, "far": "mesa",
		"wild": {"palm": 55, "boulder": 70},
		"buildings": [
			[-24, 21, 12, 10, 1, "plaster", Color(0.96, 0.78, 0.55), 0.0, 0.3], [25, 26, 12, 12, 2, "plaster", Color(0.93, 0.74, 0.52), 0.0, 0.0],
			[-47, 36, 12, 11, 2, "plaster", Color(0.9, 0.72, 0.52), 0.4, 0.4], [47, 14, 10, 12, 1, "brick", Color(1.0, 0.82, 0.62), 0.0, 0.0],
		],
		"props": [
			["boulder", -10.5, 11.0, 0.3], ["boulder", 12.0, 15.0, 1.2], ["boulder", -12.0, 33.0, 2.0], ["boulder", 11.0, 36.0, 0.8], ["boulder", 35.0, 8.5, 0.2],
			["boulder", -36.0, 10.5, 1.7], ["boulder", -30.0, 43.0, 0.6], ["boulder", 36.0, 43.0, 2.4], ["boulder", -51.0, 20.0, 0.9], ["boulder", 51.0, 33.0, 1.1], ["boulder", 0.0, 32.0, 0.4],
			["sandbags", -4.0, 14.0, 0.0], ["sandbags", 4.5, 22.0, 0.0], ["sandbags", -18.0, 9.5, 0.0], ["sandbags", 22.0, 10.0, 0.0], ["sandbags", -7.0, 45.0, 0.0], ["sandbags", 9.0, 48.0, 0.0],
			["sandbags", 40.0, 24.0, 0.0], ["sandbags", -38.0, 27.0, 0.0], ["barrier", -3.2, 52.0, 0.0], ["barrier", 3.2, 60.0, 0.0],
			["tank", -4.0, 24.5, 1.1], ["tank", 23.0, 44.0, 0.2], ["humvee", 13.0, 27.0, 0.5], ["truck", -18.0, 47.0, PI / 2], ["truck", 45.0, 57.0, 0.0], ["humvee", -52.0, 52.0, 0.0],
			["crates", -15.0, 23.0, 0.0], ["crates", 17.0, 19.0, 0.0], ["crates", -12.0, 58.0, 0.0], ["crates", 11.0, 66.0, PI / 2], ["tower", 51.0, 47.0, 0.0], ["tower", -39.0, 48.0, 0.0],
		],
		"trees": {"palm": [[-33, 19], [34, 20], [-17, 38], [17, 40], [-54, 29], [54, 24], [15, 60], [-15, 66], [30, 50], [-8, 64]]},
		"fires": [[47, 2.5, -14, 1.2], [-20, 0.4, 4.0, 1.0], [20, 0.4, -4.0, 1.0]],
	},
	{
		"name": "KAR LİMANI", "info": "Konteyner labirenti ve tipi", "thumb": "harita2",
		"mood": "snow", "sun": Vector3(-32, 150, 0), "mini": Color(0.72, 0.78, 0.84),
		"grass": 0.0, "grass_bias": -2.0, "cover": Color(0.90, 0.94, 1.0, 0.86), "road": Color(1.5, 1.55, 1.62), "snow": true, "far": "city",
		"wild": {"snowpine": 240},
		"buildings": [
			[-28, 22, 18, 12, 2, "brick", Color(0.82, 0.8, 0.84), 0.0, 0.0], [31, 30, 18, 12, 2, "concrete", Color(0.72, 0.77, 0.84), 0.0, 0.35],
			[-48, 40, 11, 12, 3, "concrete", Color(0.7, 0.74, 0.8), 0.45, 0.0],
		],
		"props": [
			["cont_red", -10.0, 12.0, 0.0], ["cont_blue", -13.2, 13.0, 0.0], ["cont_stack", 11.0, 13.0, 0.0], ["cont_green", 16.5, 9.5, PI / 2], ["cont_blue", 25.0, 14.0, 0.0],
			["cont_stack", 33.0, 12.0, PI / 2], ["cont_red", 44.0, 14.0, 0.0], ["cont_green", 48.0, 20.0, PI / 2], ["cont_stack", -45.0, 12.0, 0.0], ["cont_blue", -39.0, 9.5, PI / 2],
			["cont_green", -9.5, 26.0, PI / 2], ["cont_red", 11.0, 26.0, 0.0], ["cont_blue", 14.0, 27.0, 0.0], ["cont_stack", -11.5, 38.0, 0.0], ["cont_red", 11.0, 40.0, PI / 2], ["cont_green", 48.0, 38.0, 0.0],
			["cont_blue", -27.0, 36.0, PI / 2], ["cont_red", -34.0, 44.0, 0.0], ["cont_stack", 29.0, 45.0, PI / 2],
			["barrier", -3.0, 10.0, 0.1], ["barrier", 3.2, 20.0, 0.0], ["barrier", -3.0, 33.0, 0.0], ["barrier", 3.2, 47.0, 0.0], ["sandbags", -2.5, 56.0, 0.0],
			["crates", 5.8, 33.0, 0.0], ["crates", -19.0, 32.0, 0.0], ["crates", 21.0, 21.0, PI / 2], ["crates", -12.0, 58.0, 0.0], ["crates", 11.0, 66.0, PI / 2],
			["truck", 44.0, 56.0, 0.0], ["truck", -53.0, 53.0, 0.0], ["humvee", 14.5, 53.0, PI / 2], ["tower", 51.0, 47.0, 0.0], ["pole", 7.6, 20.0, 0.0], ["pole", 7.6, 58.0, 0.0],
		],
		"trees": {"snowpine": [[-55, 28], [-20, 46], [54, 66], [-55, 70], [13, 73], [-13, 74], [55, 28], [-15, 66], [19, 36]]},
		"fires": [[-28, 6.5, 22, 1.2], [15, 0.5, -20, 1.0]],
	},
]
