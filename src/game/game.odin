package game

MAX_TEAM_SIZE :: 4

GameState::struct{
    player: Team,
    enemy: Enemies
}

Character::struct{
    name: string,
    hp: f64,
    atk: f64,
    def: f64,
    spd: f32,
    av_to_act: f32,
    id: i8
}

Team::struct{
    members: [MAX_TEAM_SIZE]Character
}

Enemies::struct{
    members: [MAX_TEAM_SIZE]Character
}

ActionBar::struct{
    player_team: Team,
    enemy_team: Enemies
}

global_state: GameState

advance_to_next_action::proc(){
    lowest_character: ^Character
    for &character in global_state.player.members{
        if character.id == -1 do continue //-1 = empty

        if lowest_character == nil || character.av_to_act < lowest_character.av_to_act{
            lowest_character = &character
        } 
    }
    for &enemy in global_state.enemy.members{
        if enemy.id == -1 do continue //-1 = empty

        if lowest_character == nil || enemy.av_to_act < lowest_character.av_to_act{
            lowest_character = &enemy
        } 
    }

}