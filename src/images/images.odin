package images

import win "core:sys/windows"
import image "core:image"
import png "core:image/png"
import "core:unicode/utf16"

Image_Data::struct{
    width:  int,
    height: int,
    pixels: [][4]u8,
}

load_prebuilt_image::proc(image_name: string) -> Image_Data{
    encoded: []u8
    found := false
    for asset in PREBUILT_IMAGES{
        if len(asset.name) != len(image_name) + len(".rgba"){continue}
        if asset.name[:len(image_name)] != image_name{continue}
        if asset.name[len(image_name):] != ".rgba"{continue}

        encoded = asset.data
        found = true
        break
    }
    assert(found, "Prebuilt image was not found in generated/images")

    assert(len(encoded) >= 8, "Prebuilt image data is truncated")
    width := int(read_u32_le(encoded[0:4]))
    height := int(read_u32_le(encoded[4:8]))
    assert(width > 0 && height > 0, "Prebuilt image dimensions are invalid")
    assert(len(encoded) == 8 + width * height * 4, "Prebuilt RGBA byte count is invalid")

    pixels := make([][4]u8, width * height)
    pixel_bytes := ([^]u8)(raw_data(pixels))[:len(pixels) * size_of([4]u8)]
    copy(pixel_bytes, encoded[8:])
    return Image_Data{width, height, pixels}
}

read_u32_le::proc(bytes: []u8) -> u32{
    return u32(bytes[0]) | (u32(bytes[1]) << 8) | (u32(bytes[2]) << 16) | (u32(bytes[3]) << 24)
}

load_image_png::proc(resource_name: string) -> Image_Data{
    encoded := load_rcdata_bytes(resource_name)

    assert(len(encoded) >= 24, "Embedded PNG resource is truncated")
    width := int(read_u32_be(encoded[16:20]))
    height := int(read_u32_be(encoded[20:24]))

    decoded, err := png.load_from_bytes(encoded, {.alpha_add_if_missing})
    assert(err == nil && decoded != nil, "Failed to decode embedded PNG resource")
    defer image.destroy(decoded)

    rgba_pixels, ok := image.to_rgba(decoded)
    assert(ok, "PNG resource did not decode to 8-bit RGBA pixels")
    assert(len(rgba_pixels) == width * height, "Decoded PNG dimensions do not match its header")

    pixels := make([][4]u8, len(rgba_pixels))
    copy(pixels, rgba_pixels)

    return Image_Data{width, height, pixels}
}

load_rcdata_bytes::proc(resource_name: string) -> []u8{
    module := win.HMODULE(win.GetModuleHandleW(nil))
    name_wide := make([]u16, len(resource_name) * 2 + 1)
    defer delete(name_wide)
    name_length := utf16.encode_string(name_wide, resource_name)
    name_wide[name_length] = 0

    resource := win.FindResourceW(module, transmute(win.LPCWSTR)raw_data(name_wide), transmute(win.LPCWSTR)win.RT_RCDATA)
    assert(resource != nil, "Could not find embedded RCDATA resource")

    size := win.SizeofResource(module, resource)
    loaded := win.LoadResource(module, resource)
    assert(loaded != nil, "Could not load embedded RCDATA resource")

    data := win.LockResource(loaded)
    assert(data != nil, "Could not access embedded RCDATA resource")

    return ([^]u8)(data)[:size]
}

read_u32_be::proc(bytes: []u8) -> u32{
    return (u32(bytes[0]) << 24) | (u32(bytes[1]) << 16) | (u32(bytes[2]) << 8)  | u32(bytes[3])
}

destroy_image_data::proc(img: ^Image_Data){
    delete(img.pixels)
    img^ = {}
}

load_image_png_bytes::proc(encoded: []u8) -> (img: Image_Data, ok: bool){
    if len(encoded) < 24 {
        return {}, false
    }

    width := int(read_u32_be(encoded[16:20]))
    height := int(read_u32_be(encoded[20:24]))

    decoded, err := png.load_from_bytes(encoded, {.alpha_add_if_missing})
    if err != nil || decoded == nil {
        return {}, false
    }
    defer image.destroy(decoded)

    rgba_pixels, converted := image.to_rgba(decoded)
    if !converted {
        return {}, false
    }

    pixels := make([][4]u8, len(rgba_pixels))
    copy(pixels, rgba_pixels)

    return Image_Data{width, height, pixels}, true
}
