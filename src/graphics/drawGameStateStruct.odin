package graphics

import "../game"

queueActionBarOverlay::proc(renderer: ^Renderer){
    state, ok := game.viewGlobalState()
    if !ok{
        return
    }

    slot_width: f32 = 96
    slot_height: f32 = 68
    portrait_width: f32 = 78
    portrait_height: f32 = 52
    slot_gap: f32 = 10
    start_x: f32 = 50
    start_y: f32 = 100

    for entry, i in state.action_bar{
        team := entry.is_enemy ? &state.enemy_team : &state.player_team
        for character in team.members{
            if character.id != entry.character_id{
                continue
            }

            icon_index := int(character.character_id)
            if icon_index < 0 || icon_index >= len(renderer.overlays.character_icons){
                break
            }

            icon := renderer.overlays.character_icons[icon_index]
            x := start_x
            y := start_y + f32(i) * (slot_height + slot_gap)
            next_actor := i == 0

            queueRect(renderer, Rect2D{x = x + 3, y = y + 4, width = slot_width, height = slot_height, color = {0.01, 0.025, 0.04, 0.8}})
            queueRect(renderer, Rect2D{x = x, y = y, width = slot_width, height = slot_height, color = {0.025, 0.045, 0.065, 1}})
            queueRect(renderer, Rect2D{x = x + 3, y = y + 3, width = slot_width - 6, height = slot_height - 6, color = {0.015, 0.028, 0.043, 1}})

            neon := entry.is_enemy ? [4]f32{0.95, 0.16, 0.62, 1} : [4]f32{0.12, 0.88, 0.72, 1}
            if next_actor{
                neon = {0.42, 1, 0.22, 1}
            }
            dim_neon := [4]f32{neon[0] * 0.38, neon[1] * 0.38, neon[2] * 0.38, 1}

            queueRect(renderer, Rect2D{x = x + 7, y = y + 2, width = 24, height = 2, color = neon})
            queueRect(renderer, Rect2D{x = x + 35, y = y + 2, width = 7, height = 2, color = dim_neon})
            queueRect(renderer, Rect2D{x = x + 65, y = y + 2, width = 22, height = 2, color = neon})
            queueRect(renderer, Rect2D{x = x + 2, y = y + 7, width = 2, height = 12, color = neon})
            queueRect(renderer, Rect2D{x = x + 2, y = y + 22, width = 2, height = 5, color = dim_neon})
            queueRect(renderer, Rect2D{x = x + 2, y = y + 49, width = 2, height = 12, color = neon})
            queueRect(renderer, Rect2D{x = x + slot_width - 4, y = y + 7, width = 2, height = 12, color = neon})
            queueRect(renderer, Rect2D{x = x + slot_width - 4, y = y + 22, width = 2, height = 5, color = dim_neon})
            queueRect(renderer, Rect2D{x = x + slot_width - 4, y = y + 49, width = 2, height = 12, color = neon})
            queueRect(renderer, Rect2D{x = x + 7, y = y + slot_height - 4, width = 22, height = 2, color = neon})
            queueRect(renderer, Rect2D{x = x + 35, y = y + slot_height - 4, width = 7, height = 2, color = dim_neon})
            queueRect(renderer, Rect2D{x = x + 65, y = y + slot_height - 4, width = 22, height = 2, color = neon})

            queueRect(renderer, Rect2D{x = x + 4, y = y + 4, width = 2, height = 2, color = neon})
            queueRect(renderer, Rect2D{x = x + slot_width - 6, y = y + 4, width = 2, height = 2, color = neon})
            queueRect(renderer, Rect2D{x = x + 4, y = y + slot_height - 6, width = 2, height = 2, color = neon})
            queueRect(renderer, Rect2D{x = x + slot_width - 6, y = y + slot_height - 6, width = 2, height = 2, color = neon})

            source_width := f32(icon.width)
            source_height := f32(icon.height)
            if source_width > 0 && source_height > 0{
                source_aspect := source_width / source_height
                target_aspect := portrait_width / portrait_height
                u0, v0, u1, v1: f32 = 0, 0, 1, 1
                if source_aspect > target_aspect {
                    visible_u := target_aspect / source_aspect
                    u0 = (1 - visible_u) * 0.5
                    u1 = u0 + visible_u
                } else {
                    visible_v := source_aspect / target_aspect
                    v0 = (1 - visible_v) * 0.5
                    v1 = v0 + visible_v
                }
                queueTexturedRectUV(renderer, icon, Rect2D{x = x + (slot_width - portrait_width) * 0.5, y = y + (slot_height - portrait_height) * 0.5, width = portrait_width, height = portrait_height, color = {1, 1, 1, 1}}, u0, v0, u1, v1)
            }

            break
        }
    }
}

queueTexturedRectUV::proc(renderer: ^Renderer, texture: Texture, rect: Rect2D, u0, v0, u1, v1: f32){
	left := rect.x
	top := rect.y
	right := rect.x + rect.width
	bottom := rect.y + rect.height
	white := [4]f32{1, 1, 1, 1}
	vertices := [6]Vertex{
		{{left, top, 0}, white, {u0, v0}, 1, {0, 0, -1}},
		{{right, top, 0}, white, {u1, v0}, 1, {0, 0, -1}},
		{{right, bottom, 0}, white, {u1, v1}, 1, {0, 0, -1}},
		{{left, top, 0}, white, {u0, v0}, 1, {0, 0, -1}},
		{{right, bottom, 0}, white, {u1, v1}, 1, {0, 0, -1}},
		{{left, bottom, 0}, white, {u0, v1}, 1, {0, 0, -1}},
	}
	appendRectangleVertices(&renderer.rectangle_batch, vertices[:], texture.srv_gpu_handle)
}
