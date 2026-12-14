package game

GameState::struct{
    player_team: Team,
    enemy_team: Team,
    action_bar: [dynamic]ActionEntry
}

Character::struct{
    name: string,
    hp: f64,
    atk: f64,
    spd: f32,
    av_to_act: f32,
    id: i16,
    character_id: u16 //corresponds to its spot in the character_icons struct
}

Team::struct{
    members: [dynamic]Character,
}

ActionEntry::struct{
    av_to_act: f32,
    character_id: i16,
    is_enemy: bool
}