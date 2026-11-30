package graphics

import D3D11 "vendor:directx/d3d11"
import DXGI "vendor:directx/dxgi"

FULL_SCREEN_BLUR_SHADER_SOURCE :: #load("../../resources/shaders/full_screen_blur.hlsl", string)
FULL_SCREEN_BLUR_DOWNSCALE :: 4
FULL_SCREEN_BLUR_SIZE :: [2]u32{
    u32(LOGICAL_SIZE[0]) / FULL_SCREEN_BLUR_DOWNSCALE,
    u32(LOGICAL_SIZE[1]) / FULL_SCREEN_BLUR_DOWNSCALE,
}

drawFullScreenImage::proc(renderer: ^Renderer, image: ^D3D11.IShaderResourceView, image_width, image_height: f32){
    if image == nil || image_width <= 0 || image_height <= 0 {
        return
    }
    ensureFullScreenBlurResources(renderer)

    layout := fullScreenImageLayout(image_width, image_height, LOGICAL_SIZE[0], LOGICAL_SIZE[1])
    output_background_rect := Rect2D{0, 0, LOGICAL_SIZE[0], LOGICAL_SIZE[1], {1, 1, 1, 1}}

    renderer.device_context->OMSetRenderTargets(1, &renderer.full_screen_blur_target, nil)
    target_viewport := D3D11.VIEWPORT{
        Width = f32(FULL_SCREEN_BLUR_SIZE[0]),
        Height = f32(FULL_SCREEN_BLUR_SIZE[1]),
        MinDepth = 0,
        MaxDepth = 1,
    }
    renderer.device_context->RSSetViewports(1, &target_viewport)
    updateViewportBuffer(renderer, FULL_SCREEN_BLUR_SIZE[0], FULL_SCREEN_BLUR_SIZE[1])
    renderer.device_context->PSSetShader(renderer.full_screen_blur_shader, nil, 0)
    queueTexturedRect(&renderer.rectangle_batch, image, layout.background)
    drawRectangleBatch(renderer, &renderer.rectangle_batch)

    dx11_bindRenderTarget(renderer)
    setViewport(renderer, renderer.viewport_width, renderer.viewport_height)
    updateViewportBuffer(renderer, renderer.viewport_width, renderer.viewport_height)
    dx11_bindGraphicsPipeline(renderer)

    queueTexturedRect(&renderer.rectangle_batch, renderer.full_screen_blur_srv, output_background_rect)
    queueTexturedRect(&renderer.rectangle_batch, image, layout.foreground)
    drawRectangleBatch(renderer, &renderer.rectangle_batch)
}

Full_Screen_Image_Layout::struct{
    background, foreground: Rect2D
}

fullScreenImageLayout::proc(image_width, image_height, screen_width, screen_height: f32) -> Full_Screen_Image_Layout{
    if image_width <= 0 || image_height <= 0 || screen_width <= 0 || screen_height <= 0 {
        return {}
    }
    fit_scale := min(screen_width / image_width, screen_height / image_height)
    cover_scale := max(screen_width / image_width, screen_height / image_height)
    foreground_width := image_width * fit_scale
    foreground_height := image_height * fit_scale
    background_width := image_width * cover_scale
    background_height := image_height * cover_scale
    return Full_Screen_Image_Layout{
        background = {
            x = (screen_width - background_width) * 0.5,
            y = (screen_height - background_height) * 0.5,
            width = background_width,
            height = background_height,
            color = {1, 1, 1, 1},
        },
        foreground = {
            x = (screen_width - foreground_width) * 0.5,
            y = (screen_height - foreground_height) * 0.5,
            width = foreground_width,
            height = foreground_height,
            color = {1, 1, 1, 1},
        },
    }
}

ensureFullScreenBlurResources::proc(renderer: ^Renderer){
    if renderer.full_screen_blur_shader == nil {
        blob := compileShader(FULL_SCREEN_BLUR_SHADER_SOURCE, "full_screen_blur.hlsl", "ps_5_0")
        defer blob->Release()
        hr := renderer.device->CreatePixelShader(blob->GetBufferPointer(), blob->GetBufferSize(), nil, &renderer.full_screen_blur_shader)
        assert(hr >= 0, "Failed to create full-screen blur shader")
    }
    if renderer.full_screen_blur_texture != nil {
        return
    }

    texture_desc := D3D11.TEXTURE2D_DESC{
        Width = FULL_SCREEN_BLUR_SIZE[0],
        Height = FULL_SCREEN_BLUR_SIZE[1],
        MipLevels = 1,
        ArraySize = 1,
        Format = DXGI.FORMAT.R8G8B8A8_UNORM,
        SampleDesc = {Count = 1, Quality = 0},
        Usage = .DEFAULT,
        BindFlags = {.RENDER_TARGET, .SHADER_RESOURCE},
    }
    hr := renderer.device->CreateTexture2D(&texture_desc, nil, &renderer.full_screen_blur_texture)
    assert(hr >= 0, "Failed to create full-screen blur texture")

    texture_resource := transmute(^D3D11.IResource)renderer.full_screen_blur_texture
    hr = renderer.device->CreateRenderTargetView(texture_resource, nil, &renderer.full_screen_blur_target)
    assert(hr >= 0, "Failed to create full-screen blur render target")
    hr = renderer.device->CreateShaderResourceView(texture_resource, nil, &renderer.full_screen_blur_srv)
    assert(hr >= 0, "Failed to create full-screen blur shader resource view")
}
