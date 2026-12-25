extends RefCounted
# Campaign content. Enemy counts are for ONE player; campaign.gd scales them
# (and hit points) by party size. Prefix a kind with "elite_" for a big one.
#   waves   - clear each wave in turn
#   defend  - keep the supply wagon alive for `time` seconds
#   survive - stay alive for `time` seconds (arrow rain every `rain` s)
#   boss    - kill the boss
# `reward` = upgrade points each player gets for clearing the stage.

const ACTS := [
	{"name": "ACT I", "title": "The Wild Wood", "tint": Color(1, 1, 1), "pitch": 1.0},
	{"name": "ACT II", "title": "The Siege", "tint": Color(1.0, 0.78, 0.6), "pitch": 1.0},
	{"name": "ACT III", "title": "The Hollow King", "tint": Color(0.56, 0.6, 0.9), "pitch": 0.92},
]

const STAGES := [
	# ---- ACT I ----
	{"act": 0, "name": "First Blood", "type": "waves", "reward": 1,
		"intro": "Wolves have your scent. Hold the draw longer to shoot farther.",
		"waves": [{"wolf": 2}, {"wolf": 3}, {"wolf": 5}]},
	{"act": 0, "name": "Raiders", "type": "waves", "reward": 1,
		"intro": "Goblin archers stop to draw - that is your moment to move.",
		"waves": [{"archer": 2}, {"archer": 2, "wolf": 2}, {"archer": 3, "wolf": 3}]},
	{"act": 0, "name": "Powder Runners", "type": "waves", "reward": 1,
		"intro": "Bombers blow up when shot. Pop them next to their friends.",
		"waves": [{"bomber": 3}, {"bomber": 3, "archer": 2}, {"bomber": 5, "wolf": 2, "archer": 2}]},
	{"act": 0, "name": "Hold the Wagon", "type": "defend", "reward": 1, "time": 70, "every": 9.0, "cart_hp": 600,
		"intro": "Your supplies are all that stands between you and winter. Protect the wagon!",
		"pool": [{"wolf": 3}, {"bomber": 2, "archer": 1}, {"wolf": 2, "archer": 2}, {"bomber": 3, "wolf": 2}]},
	{"act": 0, "name": "The Alpha", "type": "boss", "boss": "fenrir", "reward": 2,
		"intro": "Step out of the red lane when Fenrir charges - then punish him while he pants."},
	# ---- ACT II ----
	{"act": 1, "name": "Shield Wall", "type": "waves", "reward": 1,
		"intro": "Shields stop arrows from the front. Flank them - or hold a long draw to smash the shield aside.",
		"waves": [{"brute": 1, "archer": 2}, {"brute": 2, "archer": 2}, {"brute": 2, "archer": 3, "wolf": 2}]},
	{"act": 1, "name": "Witch Doctors", "type": "waves", "reward": 1,
		"intro": "Shamans heal the horde and call wolves. Kill them first.",
		"waves": [{"shaman": 1, "wolf": 4}, {"shaman": 1, "brute": 1, "archer": 2}, {"shaman": 2, "brute": 2, "wolf": 3}]},
	{"act": 1, "name": "Arrow Storm", "type": "survive", "reward": 1, "time": 60, "every": 10.0, "rain": 2.4,
		"intro": "Their volleys blot out the sun. Keep moving - never stand in a red circle.",
		"pool": [{"wolf": 3}, {"archer": 3}, {"wolf": 3, "bomber": 2}, {"archer": 2, "brute": 1}]},
	{"act": 1, "name": "The Breach", "type": "waves", "reward": 1,
		"intro": "The wall is down. Here come their champions.",
		"waves": [{"elite_wolf": 1, "wolf": 4, "archer": 2}, {"bomber": 4, "brute": 1, "shaman": 1},
			{"elite_archer": 2, "brute": 2, "wolf": 3}, {"elite_brute": 1, "shaman": 1, "bomber": 3, "archer": 3}]},
	{"act": 1, "name": "The Siege Captain", "type": "boss", "boss": "grakk", "reward": 2,
		"intro": "Grakk drops his shield to throw. Explosions stagger him - even his own men's."},
	# ---- ACT III ----
	{"act": 2, "name": "The Last Stand", "type": "defend", "reward": 2, "time": 85, "every": 8.5, "cart_hp": 600, "rain": 5.0,
		"intro": "Everything they have left, all at once. Guard the wagon through the night.",
		"pool": [{"wolf": 4, "archer": 2}, {"bomber": 3, "brute": 1}, {"elite_wolf": 1, "shaman": 1, "archer": 2},
			{"brute": 2, "bomber": 2}, {"elite_archer": 1, "wolf": 4}]},
	{"act": 2, "name": "The Hollow King", "type": "boss", "boss": "king", "reward": 0,
		"intro": "End it. Spread out, dodge the circles, and bring down the crown."},
]
