package graphics

import win "core:sys/windows"
import D3D11 "vendor:directx/d3d11"
import DXGI "vendor:directx/dxgi"
import asset "../assets"
import "core:unicode/utf16"

CLEAR_COLOR :: [4]f32{0.05, 0.08, 0.12, 1.0}
LOGICAL_SIZE :: [2]f32{1920, 1080}
MAX_CACHED_SIMPLE_TEXTS :: 100

Vertex::struct{
    position: [3]f32,
    color:    [4]f32,
    texcoord: [2]f32,
    textured: f32,
}

Mesh::struct{
    vertex_buffer: ^D3D11.IBuffer,
    index_buffer:  ^D3D11.IBuffer,
    vertex_count:  u32,
    index_count:   u32,
    topology:      D3D11.PRIMITIVE_TOPOLOGY,
}

Rectangle_Batch::struct{
    first_vertex: u32,
    vertex_count: u32,
    texture: ^D3D11.IShaderResourceView,
}

Simple_Text_Cache_Entry::struct{
    text: string,
    size: i32,
    width, height: i32,
    texture: ^D3D11.IShaderResourceView,
    last_used_frame: u64,
}

Renderer::struct{
    device:  ^D3D11.IDevice,
    device_context: ^D3D11.IDeviceContext,
    swapchain: ^DXGI.ISwapChain,
    render_target: ^D3D11.IRenderTargetView,
    vertex_shader: ^D3D11.IVertexShader,
    pixel_shader: ^D3D11.IPixelShader,
    input_layout: ^D3D11.IInputLayout,
    image_sampler: ^D3D11.ISamplerState,
    alpha_blend: ^D3D11.IBlendState,
    viewport_buffer: ^D3D11.IBuffer,

    rectangle_vertices: [dynamic]Vertex,
    rectangle_batches: [dynamic]Rectangle_Batch,
    rectangle_vertex_buffer: ^D3D11.IBuffer,
    rectangle_vertex_capacity: u32,
    simple_text_font_handle: win.HANDLE,
    simple_text_cache: [dynamic]Simple_Text_Cache_Entry,
    simple_text_transient_textures: [dynamic]^D3D11.IShaderResourceView,
    frame_index: u64,
}

Viewport_Constants :: struct{
    viewport_size: [2]f32,
    logical_size:  [2]f32,
}

init::proc(hwnd: win.HWND, width, height: u32) -> Renderer{
    renderer: Renderer

    createDeviceAndSwapChain(&renderer, hwnd, width, height)
    createViewportBuffer(&renderer, width, height)
    createRenderTarget(&renderer)
    createShaders(&renderer)
    createAlphaBlend(&renderer)
    renderer.simple_text_font_handle = loadSimpleTextFont()
    bindRenderTarget(&renderer)
    setViewport(&renderer, width, height)

    return renderer
}

createAlphaBlend::proc(renderer: ^Renderer) {
    desc := D3D11.BLEND_DESC{
        RenderTarget = [8]D3D11.RENDER_TARGET_BLEND_DESC{
            {BlendEnable = win.TRUE, SrcBlend = .SRC_ALPHA, DestBlend = .INV_SRC_ALPHA, BlendOp = .ADD,
             SrcBlendAlpha = .ONE, DestBlendAlpha = .INV_SRC_ALPHA, BlendOpAlpha = .ADD,
             RenderTargetWriteMask = 0x0F},
            {}, {}, {}, {}, {}, {}, {},
        },
    }
    hr := renderer.device->CreateBlendState(&desc, &renderer.alpha_blend)
    assert(hr >= 0, "Failed to create alpha blend state")
}

createDeviceAndSwapChain::proc(renderer: ^Renderer, hwnd: win.HWND, width, height: u32){
    feature_levels := [1]D3D11.FEATURE_LEVEL{._11_0}

    swapchain_desc := DXGI.SWAP_CHAIN_DESC{
        BufferDesc ={
            Width = width,
            Height = height,
            RefreshRate ={Numerator = 60, Denominator = 1},
            Format = .R8G8B8A8_UNORM,
            ScanlineOrdering = .UNSPECIFIED,
            Scaling = .UNSPECIFIED,
        },
        SampleDesc ={
            Count = 1,
            Quality = 0,
        },
        BufferUsage ={.RENDER_TARGET_OUTPUT},
        BufferCount = 2,
        OutputWindow = hwnd,
        Windowed = win.TRUE,
        SwapEffect = .DISCARD,
    }

    hr := D3D11.CreateDeviceAndSwapChain(nil, .HARDWARE, nil,{}, &feature_levels[0], 1, D3D11.SDK_VERSION, &swapchain_desc, &renderer.swapchain, &renderer.device, nil, &renderer.device_context)
    assert(hr >= 0, "Failed to create D3D11 device and swap chain")
}

createViewportBuffer::proc(renderer: ^Renderer, width, height: u32){
    constants := Viewport_Constants{
        viewport_size ={f32(width), f32(height)},
        logical_size = LOGICAL_SIZE,
    }

    desc := D3D11.BUFFER_DESC{
        ByteWidth = u32(size_of(Viewport_Constants)),
        Usage     = .DEFAULT,
        BindFlags ={.CONSTANT_BUFFER},
    }
    data := D3D11.SUBRESOURCE_DATA{
        pSysMem = &constants,
    }

    hr := renderer.device->CreateBuffer(&desc, &data, &renderer.viewport_buffer)
    assert(hr >= 0, "Failed to create viewport constant buffer")
}

createRenderTarget::proc(renderer: ^Renderer){
    back_buffer: ^D3D11.ITexture2D

    hr := renderer.swapchain->GetBuffer(0, D3D11.ITexture2D_UUID, (^rawptr)(&back_buffer))
    assert(hr >= 0, "Failed to get swap chain back buffer")
    defer back_buffer->Release()

    hr = renderer.device->CreateRenderTargetView(back_buffer, nil, &renderer.render_target)
    assert(hr >= 0, "Failed to create render target view")
}

bindRenderTarget::proc(renderer: ^Renderer){
    renderer.device_context->OMSetRenderTargets(1, &renderer.render_target, nil)
}

setViewport::proc(renderer: ^Renderer, width, height: u32){
    viewport := D3D11.VIEWPORT{
        TopLeftX = 0,
        TopLeftY = 0,
        Width = f32(width),
        Height = f32(height),
        MinDepth = 0,
        MaxDepth = 1,
    }
    renderer.device_context->RSSetViewports(1, &viewport)
}

clearFrame::proc(renderer: ^Renderer){
    clear_color := CLEAR_COLOR
    renderer.device_context->ClearRenderTargetView(renderer.render_target, &clear_color)
}

bindGraphicsPipeline::proc(renderer: ^Renderer){
    renderer.device_context->OMSetBlendState(renderer.alpha_blend, nil, 0xFFFFFFFF)
    renderer.device_context->VSSetShader(renderer.vertex_shader, nil, 0)
    renderer.device_context->VSSetConstantBuffers(0, 1, &renderer.viewport_buffer)
    renderer.device_context->PSSetShader(renderer.pixel_shader, nil, 0)
    renderer.device_context->PSSetSamplers(0, 1, &renderer.image_sampler)
    renderer.device_context->IASetInputLayout(renderer.input_layout)
}

bindTexture::proc(renderer: ^Renderer, texture: ^D3D11.IShaderResourceView){
    srv := texture
    renderer.device_context->PSSetShaderResources(0, 1, &srv)
}

drawMesh::proc(renderer: ^Renderer, mesh: ^Mesh){
    stride := u32(size_of(Vertex))
    offset: u32 = 0

    renderer.device_context->IASetVertexBuffers(0, 1, &mesh.vertex_buffer, &stride, &offset,)
    renderer.device_context->IASetPrimitiveTopology(mesh.topology)

    if mesh.index_buffer != nil && mesh.index_count > 0{
        renderer.device_context->IASetIndexBuffer(mesh.index_buffer, .R32_UINT, 0)
        renderer.device_context->DrawIndexed(mesh.index_count, 0, 0)
    } else{
        renderer.device_context->Draw(mesh.vertex_count, 0)
    }
}

presentFrame::proc(renderer: ^Renderer){
    hr := renderer.swapchain->Present(1,{})
    assert(hr >= 0, "Failed to present frame")
}

draw::proc(renderer: ^Renderer, meshes: []Mesh, assets: ^asset.Manager){
    renderer.frame_index += 1
    clearFrame(renderer)
    bindGraphicsPipeline(renderer)

    for &mesh in meshes{
        drawMesh(renderer, &mesh)
    }

    rect := Rect2D{100, 100, 100, 100, {250, 250 , 0, 1}}
    queueRect(renderer, rect)

    baltimore_srv := asset.get_srv(assets, "BALTIMORE_PNG")
    image_width, image_height := asset.get_dimensions(assets, "BALTIMORE_PNG")
    display_width: f32 = 300
    display_height := display_width * f32(image_height) / f32(image_width)
    baltimore_rect := Rect2D{x = 850, y = 100, width = display_width, height = display_height}
    queueTexturedRect(renderer, baltimore_srv, baltimore_rect)
    
    drawSimpleText(renderer, "Hi", 32, 100, 260)
    drawFpsTracker(renderer)

    drawRectangleBatch(renderer)
    for texture in renderer.simple_text_transient_textures {
        texture->Release()
    }
    clear(&renderer.simple_text_transient_textures)
    evictUnusedSimpleText(renderer)

    presentFrame(renderer)
}

resizeViewport::proc(renderer: ^Renderer, width, height: u32){
    if width == 0 || height == 0{
        return
    }

    renderer.device_context->OMSetRenderTargets(0, nil, nil)

    if renderer.render_target != nil{
        renderer.render_target->Release()
        renderer.render_target = nil
    }

    hr := renderer.swapchain->ResizeBuffers(0, width, height, .UNKNOWN,{})
    assert(hr >= 0, "Failed to resize swap chain buffers")

    back_buffer: ^D3D11.ITexture2D

    hr = renderer.swapchain->GetBuffer(0, D3D11.ITexture2D_UUID, (^rawptr)(&back_buffer))
    assert(hr >= 0, "Failed to get resized swap chain back buffer")
    defer back_buffer->Release()

    hr = renderer.device->CreateRenderTargetView(back_buffer, nil, &renderer.render_target,)
    assert(hr >= 0, "Failed to create resized render target view")

    bindRenderTarget(renderer)
    setViewport(renderer, width, height)
    updateViewportBuffer(renderer, width, height)
}

updateViewportBuffer::proc(renderer: ^Renderer, width, height: u32){
    constants := Viewport_Constants{
        viewport_size ={f32(width), f32(height)},
        logical_size = LOGICAL_SIZE,
    }

    renderer.device_context->UpdateSubresource(transmute(^D3D11.IResource)renderer.viewport_buffer, 0, nil, &constants, 0, 0)
}


destroy::proc(renderer: ^Renderer){
    if renderer.rectangle_vertex_buffer != nil{
        renderer.rectangle_vertex_buffer->Release()
        renderer.rectangle_vertex_buffer = nil
    }
    delete(renderer.rectangle_vertices)
    delete(renderer.rectangle_batches)
    for &entry in renderer.simple_text_cache {
        if entry.texture != nil {
            entry.texture->Release()
        }
        delete(entry.text)
    }
    delete(renderer.simple_text_cache)
    for texture in renderer.simple_text_transient_textures {
        texture->Release()
    }
    delete(renderer.simple_text_transient_textures)
    if renderer.simple_text_font_handle != nil {
        RemoveFontMemResourceEx(renderer.simple_text_font_handle)
        renderer.simple_text_font_handle = nil
    }

    if renderer.viewport_buffer != nil{
        renderer.viewport_buffer->Release()
    }
    if renderer.render_target != nil{
        renderer.render_target->Release()
    }
    if renderer.input_layout != nil{
        renderer.input_layout->Release()
    }
    if renderer.image_sampler != nil{
        renderer.image_sampler->Release()
    }
    if renderer.alpha_blend != nil{
        renderer.alpha_blend->Release()
    }
    if renderer.vertex_shader != nil{
        renderer.vertex_shader->Release()
    }
    if renderer.pixel_shader != nil{
        renderer.pixel_shader->Release()
    }
    if renderer.swapchain != nil{
        renderer.swapchain->Release()
    }
    if renderer.device_context != nil{
        renderer.device_context->Release()
    }
    if renderer.device != nil{
        renderer.device->Release()
    }
}
