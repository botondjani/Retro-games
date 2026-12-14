class_name CaveLevels
## A Kincsbarlang pályái (jelmagyarázat: CaveModel). required: a kijárathoz kellő lila gyémántok,
## chests: a ládák tartalma olvasási sorrendben, solution: egy megoldó lépéssor (a tesztek lejátsszák).

const LEVELS := [
	{
		"name": "Bejárat", "required": 6, "chests": ["v"],
		"map": [
			"################",
			"#P..::v::O::..v#",
			"#...:::::::::..#",
			"###.####:####.##",
			"#v..:O:#v#.c..g#",
			"#...:::#:#.....#",
			"#.O..v.#:####.##",
			"#.:::::.:..O:.##",
			"#..v...:::.v:GX#",
			"################",
		],
		"solution": "DRRDDLLDDDDRRRRUUDDRRRUUUUDDDRRRDRURUUURLLLLRRUUURLDDDDDDDR",
	},
	{
		"name": "Kígyóverem", "required": 5, "chests": [],
		"map": [
			"##################",
			"#P.vH.%..S.v.....#",
			"#####.######.#####",
			"#v.:..#..v.@.....#",
			"#.:O:.#.O..._###=#",
			"#.:::.#.#######..#",
			"#v....#v....%r#X.#",
			"##################",
		],
		"solution": "RRRRADDLLLLDDDUUURRRRUURAAAAAARRRRRRDDLLLLLDDDUURRRRURRRRRDDDL",
	},
	{
		"name": "Lángcsarnok", "required": 4, "chests": ["v"],
		"map": [
			"##################",
			"#P.Hf..f..f...v..#",
			"################.#",
			"#.v.O.v....Q..h..#",
			"#.:::v#####.######",
			"#i....c#.r^.######",
			"##I###############",
			"##X###############",
			"##################",
		],
		"solution": "RRRRRWWWRRRWWWWWWWRRRRRRRDDLLLWWLLAWLLLLLLDDLLLLUURLDDRDD",
	},
]
