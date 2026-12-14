package game

STANDARD_HP :: 800.0
HIGH_BASE_HP :: 1000.0
STANDARD_SPD :: 134

UNINITIALIZED :: -1

BASE_ACTION_VALUE :: 10000.0

VAMPIRE_HEALER :: Character{
    name = "Vampire Healer",
    hp = HIGH_BASE_HP,
    atk = 100,
    spd = STANDARD_SPD,
    av_to_act = UNINITIALIZED,
    id = UNINITIALIZED,
    character_id = 0
}

PALADIN_HEALER :: Character{
    name = "Paladin Healer",
    hp = STANDARD_HP,
    atk = 400,
    spd = STANDARD_SPD,
    av_to_act = UNINITIALIZED,
    id = UNINITIALIZED,
    character_id = 1
}