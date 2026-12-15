package game

global_state: GameState

STANDARD_TEAM_SIZE :: 4

viewGlobalState::proc() -> (^GameState, bool){
    return &global_state, true
}

init::proc() {
    demo_player_team := make([dynamic]Character, 0, STANDARD_TEAM_SIZE)
    append(&demo_player_team, VAMPIRE_HEALER)
    append(&demo_player_team, VAMPIRE_HEALER)
    append(&demo_player_team, VAMPIRE_HEALER)
    append(&demo_player_team, VAMPIRE_HEALER)
    demo_enemy_team := make([dynamic]Character, 0, STANDARD_TEAM_SIZE)
    append(&demo_enemy_team, VAMPIRE_HEALER)
    append(&demo_enemy_team, VAMPIRE_HEALER)
    append(&demo_enemy_team, VAMPIRE_HEALER)
    append(&demo_enemy_team, VAMPIRE_HEALER)

    global_state.player_team.members = demo_player_team
    global_state.enemy_team.members = demo_enemy_team

    total := len(global_state.player_team.members) + len(global_state.enemy_team.members)
    global_state.action_bar = make([dynamic]ActionEntry, 0, total)

    next_id: i16 = 1
    registerTeam(&global_state.player_team, false, &next_id, &global_state.action_bar)
    registerTeam(&global_state.enemy_team, true, &next_id, &global_state.action_bar)

    setupActionBar(&global_state.action_bar)
}

registerTeam::proc(team: ^Team, is_enemy: bool, next_id: ^i16, bar: ^[dynamic]ActionEntry){
    for &c in team.members{
        if c.hp <= 0 do continue
        if c.id == UNINITIALIZED{
            c.id = next_id^
            next_id^ += 1
        }
        if c.av_to_act == UNINITIALIZED{
            c.av_to_act = BASE_ACTION_VALUE / c.spd
        }

        append(bar, ActionEntry{character_id = c.id, is_enemy = is_enemy, av_to_act = c.av_to_act})
    }
}

shutdown::proc(){
    delete(global_state.player_team.members)
    global_state.player_team.members = nil

    delete(global_state.enemy_team.members)
    global_state.enemy_team.members = nil

    delete(global_state.action_bar)
    global_state.action_bar = nil
}
