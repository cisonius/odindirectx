package graphics

import win "core:sys/windows"
import "core:unicode/utf16"
import "core:strings"
import D3D11 "vendor:directx/d3d11"
import DXGI "vendor:directx/dxgi"

foreign import gdi32_font_cleanup "system:Gdi32.lib"
foreign gdi32_font_cleanup {
    RemoveFontMemResourceEx::proc "system" (handle: win.HANDLE) -> win.BOOL ---
}

Simple_Text_Bitmap::struct {
    width, height: i32,
    pixels: [][4]u8,
}

loadSimpleTextFont::proc() -> win.HANDLE {
    module := win.HMODULE(win.GetModuleHandleW(nil))
    resource_name: [5]u16
    name_len := utf16.encode_string(resource_name[:], "FONT")
    resource_name[name_len] = 0
    resource := win.FindResourceW(module, transmute(win.LPCWSTR)&resource_name[0], transmute(win.LPCWSTR)win.RT_RCDATA)
    assert(resource != nil, "FONT RCDATA resource not found; rebuild app.res")

    byte_count := win.SizeofResource(module, resource)
    loaded := win.LoadResource(module, resource)
    assert(loaded != nil && byte_count > 0, "Could not load FONT resource")
    font_bytes := win.LockResource(loaded)
    assert(font_bytes != nil, "Could not access FONT resource bytes")

    fonts_added: win.DWORD
    handle := win.AddFontMemResourceEx(font_bytes, byte_count, nil, &fonts_added)
    assert(handle != nil && fonts_added > 0, "Could not register embedded font")
    return handle
}

drawSimpleText::proc(renderer: ^Renderer, text: string, size: f32, x, y: f32) {
    pixel_size := i32(size)
    if len(text) == 0 || pixel_size <= 0 {
        return
    }

    entry := getOrCreateSimpleText(renderer, text, pixel_size)
    queueTexturedRect(&renderer.rectangle_batch, entry.texture, Rect2D{
        x = x,
        y = y,
        width = f32(entry.width),
        height = f32(entry.height),
    })
}

getOrCreateSimpleText::proc(renderer: ^Renderer, text: string, size: i32) -> Simple_Text_Cache_Entry {
    for &entry in renderer.simple_text_cache {
        if entry.text == text && entry.size == size {
            entry.last_used_frame = renderer.frame_index
            return entry
        }
    }

    if len(renderer.simple_text_cache) >= MAX_CACHED_SIMPLE_TEXTS {
        evictUnusedSimpleText(renderer)
    }

    bitmap := rasterizeSimpleText(text, size)
    defer delete(bitmap.pixels)
    texture := createSimpleTextTexture(renderer, bitmap)

    if len(renderer.simple_text_cache) >= MAX_CACHED_SIMPLE_TEXTS {
        append(&renderer.simple_text_transient_textures, texture)
        return Simple_Text_Cache_Entry{
            size = size,
            width = bitmap.width,
            height = bitmap.height,
            texture = texture,
            last_used_frame = renderer.frame_index,
        }
    }

    text_copy, err := strings.clone(text)
    assert(err == nil, "Could not store text cache key")

    append(&renderer.simple_text_cache, Simple_Text_Cache_Entry{
        text = text_copy,
        size = size,
        width = bitmap.width,
        height = bitmap.height,
        texture = texture,
        last_used_frame = renderer.frame_index,
    })
    return renderer.simple_text_cache[len(renderer.simple_text_cache)-1]
}

evictUnusedSimpleText::proc(renderer: ^Renderer) {
    i := 0
    for i < len(renderer.simple_text_cache) {
        entry := &renderer.simple_text_cache[i]
        if entry.last_used_frame == renderer.frame_index {
            i += 1
            continue
        }

        entry.texture->Release()
        delete(entry.text)
        last := len(renderer.simple_text_cache) - 1
        if i != last {
            renderer.simple_text_cache[i] = renderer.simple_text_cache[last]
        }
        pop(&renderer.simple_text_cache)
    }
}

rasterizeSimpleText::proc(text: string, size: i32) -> Simple_Text_Bitmap {
    wide := make([]u16, len(text) + 1)
    defer delete(wide)
    wide_len := utf16.encode_string(wide, text)
    assert(wide_len > 0, "Text did not produce UTF-16 characters")

    dc := win.CreateCompatibleDC(nil)
    assert(dc != nil, "Could not create GDI device context")
    defer win.DeleteDC(dc)

    font := win.CreateFontW(
        -size, 0, 0, 0, 400,
        0, 0, 0, win.DEFAULT_CHARSET, win.OUT_DEFAULT_PRECIS,
        win.CLIP_DEFAULT_PRECIS, win.ANTIALIASED_QUALITY, 0,
        win.L("Azeret Mono"),
    )
    assert(font != nil, "Could not create Azeret Mono font")
    defer win.DeleteObject(win.HGDIOBJ(font))
    previous_font := win.SelectObject(dc, win.HGDIOBJ(font))
    assert(previous_font != nil, "Could not select text font")
    defer win.SelectObject(dc, previous_font)

    text_size: win.SIZE
    ok := win.GetTextExtentPoint32W(dc, transmute(win.LPCWSTR)raw_data(wide), i32(wide_len), &text_size)
    assert(ok != win.FALSE, "Could not measure text")

    metrics: win.TEXTMETRICW
    ok = win.GetTextMetricsW(dc, &metrics)
    assert(ok != win.FALSE, "Could not read font metrics")

    width := max(i32(2), text_size.cx + 4)
    text_height := max(text_size.cy, metrics.tmAscent + metrics.tmDescent + metrics.tmExternalLeading)
    height := max(i32(2), text_height + 4)
    bitmap_info := win.BITMAPINFO{
        bmiHeader = {
            biSize = u32(size_of(win.BITMAPINFOHEADER)),
            biWidth = width,
            biHeight = -height,
            biPlanes = 1,
            biBitCount = 32,
            biCompression = win.BI_RGB,
            biSizeImage = u32(width * height * 4),
        },
    }
    dib_bits: win.PVOID
    dib := win.CreateDIBSection(dc, &bitmap_info, win.DIB_RGB_COLORS, &dib_bits, nil, 0)
    assert(dib != nil && dib_bits != nil, "Could not create text DIB")
    defer win.DeleteObject(win.HGDIOBJ(dib))
    previous_dib := win.SelectObject(dc, win.HGDIOBJ(dib))
    assert(previous_dib != nil, "Could not select text DIB")
    defer win.SelectObject(dc, previous_dib)

    dib_pixels := ([^]u8)(dib_bits)[:width * height * 4]
    for i in 0..<len(dib_pixels) {
        dib_pixels[i] = 0
    }
    win.SetBkMode(dc, .OPAQUE)
    win.SetBkColor(dc, win.RGB(0, 0, 0))
    win.SetTextColor(dc, win.RGB(255, 255, 255))
    ok = win.TextOutW(dc, 2, 2, transmute(win.LPCWSTR)raw_data(wide), i32(wide_len))
    assert(ok != win.FALSE, "Could not rasterize text")

    rgba := make([][4]u8, width * height)
    for i in 0..<len(rgba) {
        coverage := dib_pixels[i * 4 + 2]
        rgba[i] = [4]u8{255, 255, 255, coverage}
    }
    return Simple_Text_Bitmap{width, height, rgba}
}

createSimpleTextTexture::proc(renderer: ^Renderer, bitmap: Simple_Text_Bitmap) -> ^D3D11.IShaderResourceView {
    desc := D3D11.TEXTURE2D_DESC{
        Width = u32(bitmap.width),
        Height = u32(bitmap.height),
        MipLevels = 1,
        ArraySize = 1,
        Format = DXGI.FORMAT.R8G8B8A8_UNORM,
        SampleDesc = {Count = 1, Quality = 0},
        Usage = .DEFAULT,
        BindFlags = {.SHADER_RESOURCE},
    }
    initial_data := D3D11.SUBRESOURCE_DATA{
        pSysMem = raw_data(bitmap.pixels),
        SysMemPitch = u32(bitmap.width * 4),
    }
    texture: ^D3D11.ITexture2D
    hr := renderer.device->CreateTexture2D(&desc, &initial_data, &texture)
    assert(hr >= 0, "Could not create text texture")

    srv: ^D3D11.IShaderResourceView
    resource := transmute(^D3D11.IResource)texture
    hr = renderer.device->CreateShaderResourceView(resource, nil, &srv)
    texture->Release()
    assert(hr >= 0, "Could not create text shader resource view")
    return srv
}
