package graphics
import asset "../assets"

draw::proc(renderer: ^Renderer, meshes: []Mesh, buttons: []Button, assets: ^asset.Manager){
    renderer.frame_index += 1
    clearFrame(renderer)
    bindGraphicsPipeline(renderer)

    for mesh in meshes{
        drawMesh(renderer, mesh)
    }

    rect := Rect2D{100, 100, 100, 100, {250, 250 , 0, 1}}
    queueRect(&renderer.rectangle_batch, rect)

    baltimore_srv := asset.getSrv(assets, "BALTIMORE_PNG")
    image_width, image_height := asset.getDimensions(assets, "BALTIMORE_PNG")
    display_width: f32 = 300
    display_height := display_width * f32(image_height) / f32(image_width)
    baltimore_rect := Rect2D{x = 850, y = 100, width = display_width, height = display_height}
    queueTexturedRect(&renderer.rectangle_batch, baltimore_srv, baltimore_rect)
    
    drawSimpleText(renderer, "Hi", 32, 100, 260)

    drawRectangleBatch(renderer, &renderer.rectangle_batch)
    for texture in renderer.simple_text_transient_textures{
        texture->Release()
    }
    clear(&renderer.simple_text_transient_textures)
    evictUnusedSimpleText(renderer)

    drawButtons(renderer, buttons, &renderer.button_batch)

    overlay(renderer)

    presentFrame(renderer)
}