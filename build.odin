package main

import "core:bytes"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:image"
import "core:image/png"

import compiler "vendor:directx/d3d_compiler"
import d3d "vendor:directx/d3d_common"

main::proc(){
    if !os.exists("generated/shaders"){
        if err := os.mkdir_all("generated/shaders"); err != nil{
            panic("Could not create generated directory")
        }
    }

    shader_files, err := os.read_directory_by_path(
        "resources/shaders",
        -1,
        context.allocator,
    )
    if err != nil{
        panic("Could not read resources/shaders")
    }
    defer os.file_info_slice_delete(shader_files, context.allocator)

    for file in shader_files {
        if file.type != .Regular {
            continue
        }

        if !strings.has_suffix(file.name, ".hlsl") {
            continue
        }

        target := shader_target(file.name)

        input_path := strings.concatenate({
            "resources/shaders/",
            file.name,
        })

        output_path := strings.concatenate({
            "generated/shaders/",
            file.name,
            ".cso",
        })

        cache_path := strings.concatenate({
            "generated/shaders/",
            file.name,
            ".cache",
        })

        compile_shader_if_changed(
            input_path,
            output_path,
            cache_path,
            "shader.hlsl",
            target,
        )
    }
    process_pngs()
}

shader_target :: proc(filename: string) -> cstring {
    if filename == "vertex.hlsl" ||
       strings.has_suffix(filename, "_vertex.hlsl") {
        return "vs_5_0"
    }

    if filename == "pixel.hlsl" ||
       strings.has_suffix(filename, "_pixel.hlsl") {
        return "ps_5_0"
    }

    panic("Shader filename must end in _vertex.hlsl or _pixel.hlsl")
}

compile_shader_if_changed :: proc(
    input_path: string,
    output_path: string,
    cache_path: string,
    source_name: cstring,
    target: cstring,
) {
    source, err := os.read_entire_file(input_path, context.allocator)
    if err != nil {
        panic("Could not read shader source")
    }
    defer delete(source)

    if os.exists(output_path) && os.exists(cache_path) {
        cached_source, cache_err :=
            os.read_entire_file(cache_path, context.allocator)

        if cache_err == nil {
            defer delete(cached_source)

            if bytes.equal(source, cached_source) {
                fmt.println("Shader unchanged; skipping:", input_path)
                return
            }
        }
    }

    fmt.println("Compiling:", input_path)

    shader: ^d3d.ID3DBlob
    errors: ^d3d.ID3DBlob

    hr := compiler.Compile(
        raw_data(source),
        uint(len(source)),
        source_name,
        nil,
        nil,
        "main",
        target,
        0,
        0,
        &shader,
        &errors,
    )

    if errors != nil {
        errors->Release()
    }

    if hr < 0 {
        panic("HLSL compilation failed")
    }
    defer shader->Release()

    byte_count := int(shader->GetBufferSize())
    byte_pointer := shader->GetBufferPointer()
    bytecode := ([^]u8)(byte_pointer)[:byte_count]

    if err := os.write_entire_file(output_path, bytecode); err != nil {
        panic("Could not write compiled shader")
    }

    if err := os.write_entire_file(cache_path, source); err != nil {
        panic("Could not write shader cache")
    }
}

process_pngs :: proc() {
    if !os.exists("generated/images") {
        if err := os.mkdir_all("generated/images"); err != nil {
            panic("Could not create generated/images directory")
        }
    }

    walker := os.walker_create("resources/images")
    defer os.walker_destroy(&walker)

    for file in os.walker_walk(&walker) {
        if file.type != .Regular {
            continue
        }

        if !strings.has_suffix(file.name, ".png") {
            continue
        }

        // For now, output files use the PNG's base filename.
        // Example: character_icons/hero.png becomes generated/images/hero.png.rgba
        output_path := strings.concatenate({
            "generated/images/",
            file.name,
            ".rgba",
        })

        cache_path := strings.concatenate({
            "generated/images/",
            file.name,
            ".png.cache",
        })

        process_png_if_changed(file.fullpath, output_path, cache_path)
    }

    if _, err := os.walker_error(&walker); err != nil {
        panic("Error while scanning resources/images")
    }
}

process_png_if_changed :: proc(
    input_path: string,
    output_path: string,
    cache_path: string,
) {
    source, err := os.read_entire_file(input_path, context.allocator)
    if err != nil {
        panic("Could not read PNG")
    }
    defer delete(source)

    if os.exists(output_path) && os.exists(cache_path) {
        cached_source, cache_err :=
            os.read_entire_file(cache_path, context.allocator)

        if cache_err == nil {
            defer delete(cached_source)

            if bytes.equal(source, cached_source) {
                fmt.println("Image unchanged; skipping:", input_path)
                return
            }
        }
    }

    fmt.println("Converting:", input_path)

    decoded, decode_err := png.load_from_bytes(
        source,
        {.alpha_add_if_missing},
    )
    if decode_err != nil || decoded == nil {
        panic("Could not decode PNG")
    }
    defer image.destroy(decoded)

    rgba_pixels, ok := image.to_rgba(decoded)
    if !ok {
        panic("Could not convert PNG to RGBA")
    }

    // Output layout:
    // bytes 0..3: width, little-endian u32
    // bytes 4..7: height, little-endian u32
    // remaining bytes: RGBA pixels
    rgba_bytes := transmute([]u8)rgba_pixels
    output := make([]u8, 8 + len(rgba_bytes))
    defer delete(output)

    write_u32_le(output[0:4], u32(decoded.width))
    write_u32_le(output[4:8], u32(decoded.height))
    copy(output[8:], rgba_bytes)

    if err := os.write_entire_file(output_path, output); err != nil {
        panic("Could not write converted image")
    }

    if err := os.write_entire_file(cache_path, source); err != nil {
        panic("Could not write image cache")
    }
}

write_u32_le :: proc(destination: []u8, value: u32) {
    destination[0] = u8(value)
    destination[1] = u8(value >> 8)
    destination[2] = u8(value >> 16)
    destination[3] = u8(value >> 24)
}