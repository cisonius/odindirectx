package graphics

import "../game"

queueActionBarOverlay :: proc(renderer: ^Renderer){
    state, ok := game.viewGlobalState()
    if !ok{
        return
    }

    for entry, i in state.action_bar{
        team := entry.is_enemy ? &state.enemy_team : &state.player_team
        for character in team.members{
            if character.id != entry.character_id{
                continue
            }

            icon_index := int(character.character_id)
            if icon_index < 0 || icon_index >= len(renderer.character_icons){
                break
            }

            icon := renderer.character_icons[icon_index]
            icon_width := f32(icon.width) * 0.5
            icon_height := f32(icon.height) * 0.5
            queueTexturedRect(renderer, icon, Rect2D{x = 1300 + f32(i) * (icon_width + 12), y = 100, width = icon_width, height = icon_height, color = {1, 1, 1, 1}})
            break
        }
    }
}
