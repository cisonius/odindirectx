package main

import win "core:sys/windows"
import gx "graphics"
import linalg "core:math/linalg"
import game "game"

TITLE :: "Odin DirectX Engine"
WIDTH :: 1920
HEIGHT :: 1080
DARK_TITLE_BAR :: 1

main::proc(){
    instance := win.HINSTANCE(win.GetModuleHandleW(nil))

    icon := win.HICON(win.LoadImageW(instance, win.L("APP_ICON"), win.IMAGE_ICON, 64, 64, 0))
    assert(icon != nil, "Failed to load embedded window icon")

    hwnd, window_width, window_height := createWindow(TITLE, WIDTH, HEIGHT, DARK_TITLE_BAR, icon)

    renderer := gx.init(hwnd, u32(window_width), u32(window_height))
    defer gx.destroy(&renderer)

    game.init()
    defer game.shutdown()

    state := AppState{
        hwnd = hwnd,
        renderer = &renderer,
        buttons = []gx.Button{{rect = gx.ADVANCE_BUTTON_RECT, callback = advanceActionButton}},
        button_input = {pressed_button = -1},
        loading = true,
    }
    loadingScreen(hwnd, &state, &renderer)

    // acheron_meshes := gx.loadGLBMeshesWithWindowMsgPump(&renderer, "resources/models/acheron.glb", pumpWindowMessages)

    // for &instance in acheron_meshes {
    //     instance.transform = linalg.matrix4_translate(linalg.Vector3f32{0, -1, 0})
    // }

    // baltimore := gx.makeImage(&renderer, "BALTIMORE_PNG")
    // baltimore.transform = linalg.matrix4_translate(linalg.Vector3f32{-2, 0, 0})

    // baltimore_mesh_group := [1]gx.MeshInstance{baltimore}
    // baltimore_overlay_width := f32(240)
    // baltimore_overlay_height := baltimore_overlay_width * f32(baltimore.texture.height) / f32(baltimore.texture.width)
    // append(&renderer.image_overlays, gx.ImageOverlay{
    //     image = &baltimore_mesh_group[0],
    //     rect = {x = 40, y = 80, width = baltimore_overlay_width, height = baltimore_overlay_height},
    // })

    // scene_objects := make([dynamic]gx.MeshObject)
    //append(&scene_objects, gx.MeshObject{name = "Acheron", meshes = acheron_meshes[:]})
    // append(&scene_objects, gx.MeshObject{name = "Baltimore image", meshes = baltimore_mesh_group[:]})
    // state.objects = scene_objects[:]

    // defer{
    //     for &object in scene_objects{
    //         for &instance in object.meshes{
    //             gx.destroyMesh(&instance.mesh)
    //             gx.releaseTexture(&renderer, &instance.texture)
    //         }
    //     }
    //     delete(scene_objects)
    //     //delete(acheron_meshes)
    // }

    state.loading = false
    runMessageLoop(&state)
}

advanceActionButton :: proc(game_state: ^game.GameState){
	game.advanceToNextAction()
}

loadingScreen::proc(hwnd: win.HWND, state: ^AppState, renderer: ^gx.Renderer){
    win.SetWindowLongPtrW(hwnd, win.GWLP_USERDATA, win.LONG_PTR(uintptr(state)))
    win.ShowWindow(hwnd, win.SW_SHOWDEFAULT)
    win.UpdateWindow(hwnd)
    toggleFullscreen(hwnd, state)

    gx.queueSimpleText(renderer, "Loading...", 40, 40, 32)
    gx.beginFrame(renderer)
    gx.flushRectangleBatch(renderer)
    gx.endFrame(renderer)
}
