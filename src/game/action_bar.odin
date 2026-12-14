package game

import "core:slice"

sortActionBar::proc(bar: ^[dynamic]ActionEntry){
    slice.sort_by(bar^[:], proc(a, b: ActionEntry) -> bool {
        if a.av_to_act == b.av_to_act {
            return !a.is_enemy && b.is_enemy
        }
        return a.av_to_act < b.av_to_act
    })
}

setupActionBar::proc(bar: ^[dynamic]ActionEntry){
    sortActionBar(bar)
}

advanceToNextAction::proc(){
    bar := &global_state.action_bar
    if len(bar^) == 0 do return

    acting     := bar^[0]
    elapsed_av := acting.av_to_act

    updateTeamAV(&global_state.player_team, false, acting, elapsed_av)
    updateTeamAV(&global_state.enemy_team,  true,  acting, elapsed_av)

    for &entry in bar^ {
        if entry.character_id == acting.character_id && entry.is_enemy == acting.is_enemy {
            entry.av_to_act = BASE_ACTION_VALUE / get_character_spd(entry.character_id, entry.is_enemy)
        } else {
            entry.av_to_act = max(0, entry.av_to_act - elapsed_av)
        }
    }

    sortActionBar(bar)
}

updateTeamAV::proc(team: ^Team, is_enemy_team: bool, acting: ActionEntry, elapsed_av: f32) {
    for &c in team.members {
        if c.hp <= 0 do continue
        is_actor := acting.is_enemy == is_enemy_team && c.id == acting.character_id
        if is_actor {
            c.av_to_act = BASE_ACTION_VALUE / c.spd
        } else {
            c.av_to_act = max(0, c.av_to_act - elapsed_av)
        }
    }
}

get_character_spd::proc(id: i16, is_enemy: bool) -> f32{
    team := is_enemy ? &global_state.enemy_team : &global_state.player_team
    for c in team.members {
        if c.id == id do return c.spd
    }
    return STANDARD_SPD
}
