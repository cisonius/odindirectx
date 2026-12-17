package main

import "core:bytes"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:image"
import "core:image/png"

import compiler "vendor:directx/d3d_compiler"
import d3d "vendor:directx/d3d_common"

ANSI_RESET :: "\x1b[0m"
ANSI_DARK_GREEN :: "\x1b[32m"
ANSI_LIGHT_GREEN :: "\x1b[92m"
ANSI_BLUE :: "\x1b[94m"
ANSI_PURPLE :: "\x1b[35m"
ANSI_RED :: "\x1b[91m"
ANSI_GRAY :: "\x1b[90m"

main::proc(){
    checkForFolder()

    compileShaders()
    processPNGs()
    processIcon()

    fmt.printfln("%sAssets are ready.%s", ANSI_LIGHT_GREEN, ANSI_RESET)
    fmt.printfln("%sRun the game now? (y/n - enter = yes)%s", ANSI_BLUE, ANSI_RESET)

    launchGame()
}

checkForFolder::proc(){
    folders := [6]string{
        "generated/shaders",
        "generated/images",
        "generated/icon",
        "generated/cache/images",
        "generated/cache/shaders",
        "generated/cache/icon",
    }
    for folder in folders{
        if !os.exists(folder){
            if err := os.mkdir_all(folder); err != nil{panic("Could not create generated directory")}
        }
    }

    moveLegacyCaches("generated/images", "generated/cache/images")
    moveLegacyCaches("generated/shaders", "generated/cache/shaders")
    moveLegacyCaches("generated/icon", "generated/cache/icon")
}

moveLegacyCaches::proc(old_folder, cache_folder: string){
    files, err := os.read_directory_by_path(old_folder, -1, context.allocator)
    if err != nil{panic("Could not inspect old cache folder")}
    defer os.file_info_slice_delete(files, context.allocator)

    for file in files{
        if file.type != .Regular || !strings.has_suffix(file.name, ".cache"){continue}

        new_path := strings.concatenate({cache_folder, "/", file.name})
        if os.exists(new_path){
            if err := os.remove(file.fullpath); err != nil{panic("Could not remove duplicate old cache")}
        } else {
            if err := os.rename(file.fullpath, new_path); err != nil{panic("Could not move old cache into generated/cache")}
        }
    }
}

compileShaders::proc(){
    shader_files, err := os.read_directory_by_path("resources/shaders", -1, context.allocator)
        if err != nil{panic("Could not read resources/shaders")}
        defer os.file_info_slice_delete(shader_files, context.allocator)

        for file in shader_files{
            if file.type != .Regular{continue}
            if !strings.has_suffix(file.name, ".hlsl"){continue}

            target := shaderTarget(file.name)

            input_path := strings.concatenate({"resources/shaders/", file.name})
            output_path := strings.concatenate({"generated/shaders/", file.name, ".cso"})
            cache_path := strings.concatenate({"generated/cache/shaders/", file.name, ".cache"})

            compileShaderIfChanged(input_path, output_path, cache_path, "shader.hlsl", target)
        }
}

shaderTarget::proc(filename: string) -> cstring {
    if filename == "vertex.hlsl" || strings.has_suffix(filename, "_vertex.hlsl") {return "vs_5_0"}
    if filename == "pixel.hlsl" || strings.has_suffix(filename, "_pixel.hlsl") {return "ps_5_0"}

    panic("Shader filename must end in _vertex.hlsl or _pixel.hlsl")
}

compileShaderIfChanged::proc(input_path: string, output_path: string, cache_path: string, source_name: cstring, target: cstring) {
    source, err := os.read_entire_file(input_path, context.allocator)
    if err != nil{
        panic("Could not read shader source")
    }
    defer delete(source)

    if os.exists(output_path) && os.exists(cache_path){
        cached_source, cache_err :=
            os.read_entire_file(cache_path, context.allocator)

        if cache_err == nil{
            defer delete(cached_source)

            if bytes.equal(source, cached_source){
                fmt.printfln("%sShader unchanged; skipping: %s%s", ANSI_DARK_GREEN, input_path, ANSI_RESET)
                return
            }
        }
    }

    fmt.printfln("%sCompiling: %s%s", ANSI_PURPLE, input_path, ANSI_RESET)

    shader: ^d3d.ID3DBlob
    errors: ^d3d.ID3DBlob

    hr := compiler.Compile(raw_data(source), uint(len(source)), source_name, nil, nil, "main", target, 0, 0, &shader, &errors)

    if errors != nil{
        message := string(([^]u8)(errors->GetBufferPointer())[:int(errors->GetBufferSize())])
        color := ANSI_RED if hr < 0 else ANSI_GRAY
        fmt.printfln("%s%s%s", color, message, ANSI_RESET)
        errors->Release()
    }

    if hr < 0 {panic("HLSL compilation failed")}
    defer shader->Release()

    byte_count := int(shader->GetBufferSize())
    byte_pointer := shader->GetBufferPointer()
    bytecode := ([^]u8)(byte_pointer)[:byte_count]

    if err := os.write_entire_file(output_path, bytecode); err != nil {panic("Could not write compiled shader")}

    if err := os.write_entire_file(cache_path, source); err != nil {panic("Could not write shader cache")}
}

processPNGs::proc(){
    if !os.exists("generated/images"){
        if err := os.mkdir_all("generated/images"); err != nil {panic("Could not create generated/images directory")}
    }

    removeOldImageCaches()

    walker := os.walker_create("resources/images")
    defer os.walker_destroy(&walker)

    for file in os.walker_walk(&walker){
        if file.type != .Regular {continue}

        if !strings.has_suffix(file.name, ".png") {continue}

        // For now, output files use the PNG's base filename.
        // Example: character_icons/hero.png becomes generated/images/hero.png.rgba
        output_path := strings.concatenate({"generated/images/", file.name, ".rgba"})
        cache_path := strings.concatenate({"generated/cache/images/", file.name, ".png.cache"})

        processPNGsIfChanged(file.fullpath, output_path, cache_path)
    }

    if _, err := os.walker_error(&walker); err != nil{panic("Error while scanning resources/images")}
}

removeOldImageCaches::proc(){
    if !os.exists("generated/images"){return}

    files, err := os.read_directory_by_path("generated/images", -1, context.allocator)
    if err != nil{panic("Could not inspect generated/images")}
    defer os.file_info_slice_delete(files, context.allocator)

    for file in files{
        if strings.has_suffix(file.name, ".png.cache"){
            if err := os.remove(file.fullpath); err != nil{panic("Could not remove an old image cache")}
        }
    }
}

processPNGsIfChanged::proc(input_path: string, output_path: string, cache_path: string){
    source, err := os.read_entire_file(input_path, context.allocator)
    if err != nil {panic("Could not read PNG")}
    defer delete(source)

    if os.exists(output_path) && os.exists(cache_path){
        cached_source, cache_err := os.read_entire_file(cache_path, context.allocator)

        if cache_err == nil{
            defer delete(cached_source)

            if bytes.equal(source, cached_source){
                cached_output, output_err := os.read_entire_file(output_path, context.allocator)
                if output_err == nil{
                    defer delete(cached_output)

                    if isValidRGBA(cached_output){
                        fmt.printfln("%sImage unchanged; skipping: %s%s", ANSI_DARK_GREEN, input_path, ANSI_RESET)
                        return
                    }
                }
            }
        }
    }

    fmt.printfln("%sConverting: %s%s", ANSI_PURPLE, input_path, ANSI_RESET)

    decoded, decode_err := png.load_from_bytes(source, {.alpha_add_if_missing})
    if decode_err != nil || decoded == nil {panic("Could not decode PNG")}
    defer image.destroy(decoded)

    rgba_pixels, ok := image.to_rgba(decoded)
    if !ok {panic("Could not convert PNG to RGBA")}

    // Output layout:
    // bytes 0..3: width, little-endian u32
    // bytes 4..7: height, little-endian u32
    // remaining bytes: RGBA pixels
    rgba_byte_count := len(rgba_pixels) * size_of([4]u8)
    rgba_bytes := ([^]u8)(raw_data(rgba_pixels))[:rgba_byte_count]
    output := make([]u8, 8 + len(rgba_bytes))
    defer delete(output)

    writeU32le(output[0:4], u32(decoded.width))
    writeU32le(output[4:8], u32(decoded.height))
    copy(output[8:], rgba_bytes)

    if err := os.write_entire_file(output_path, output); err != nil {panic("Could not write converted image")}

    if err := os.write_entire_file(cache_path, source); err != nil {panic("Could not write image cache")}
}

processIcon::proc(){
    input_path := "resources/images/icon.ico"
    output_path := "generated/icon/icon64.bin"
    cache_path := "generated/cache/icon/icon.ico.cache"

    source, err := os.read_entire_file(input_path, context.allocator)
    if err != nil{panic("Could not read icon file")}
    defer delete(source)

    if os.exists(output_path) && os.exists(cache_path){
        cached_source, cache_err := os.read_entire_file(cache_path, context.allocator)
        if cache_err == nil{
            defer delete(cached_source)
            if bytes.equal(source, cached_source){
                cached_icon, icon_err := os.read_entire_file(output_path, context.allocator)
                if icon_err == nil{
                    defer delete(cached_icon)
                    if len(cached_icon) > 0{
                        fmt.printfln("%sIcon unchanged; skipping: %s%s", ANSI_DARK_GREEN, input_path, ANSI_RESET)
                        return
                    }
                }
            }
        }
    }

    assert(len(source) >= 6, "ICO directory is truncated")
    assert(readU16le(source[0:2]) == 0, "Invalid ICO reserved field")
    assert(readU16le(source[2:4]) == 1, "Icon source is not an ICO")

    entry_count := int(readU16le(source[4:6]))
    assert(entry_count > 0 && len(source) >= 6 + entry_count * 16, "ICO entries are missing or truncated")

    selected_entry := -1
    for i in 0..<entry_count{
        entry := 6 + i * 16
        width := int(source[entry])
        height := int(source[entry + 1])
        if width == 0{width = 256}
        if height == 0{height = 256}
        if width == 64 && height == 64{
            selected_entry = entry
            break
        }
    }
    assert(selected_entry >= 0, "ICO has no 64x64 image")

    image_size := readU32le(source[selected_entry + 8:selected_entry + 12])
    image_offset := readU32le(source[selected_entry + 12:selected_entry + 16])
    image_end := u64(image_offset) + u64(image_size)
    assert(image_end <= u64(len(source)), "ICO image data is truncated")

    image_data := source[int(image_offset):int(image_end)]
    if err := os.write_entire_file(output_path, image_data); err != nil{panic("Could not write generated icon data")}
    if err := os.write_entire_file(cache_path, source); err != nil{panic("Could not write icon cache")}
    fmt.printfln("%sPreprocessing icon: %s%s", ANSI_PURPLE, input_path, ANSI_RESET)
}

readU16le::proc(source: []u8) -> u16{
    return u16(source[0]) | (u16(source[1]) << 8)
}

isValidRGBA::proc(data: []u8) -> bool{
    if len(data) < 8{return false}

    width := u64(readU32le(data[0:4]))
    height := u64(readU32le(data[4:8]))
    expected_size := u64(8) + width * height * 4
    return width > 0 && height > 0 && expected_size == u64(len(data))
}

readU32le::proc(source: []u8) -> u32{
    return u32(source[0]) | (u32(source[1]) << 8) | (u32(source[2]) << 16) | (u32(source[3]) << 24)
}

writeU32le::proc(destination: []u8, value: u32){
    destination[0] = u8(value)
    destination[1] = u8(value >> 8)
    destination[2] = u8(value >> 16)
    destination[3] = u8(value >> 24)
}

launchGame::proc(){
    answer: [32]u8
    answer_len, input_err := os.read(os.stdin, answer[:])
    if input_err != nil && input_err != .EOF {panic("Could not read your answer")}

    if answer_len == 0 ||
       answer[0] == '\r' || answer[0] == '\n' ||
       answer[0] == 'y' || answer[0] == 'Y' {
        state, stdout, stderr, run_err := os.process_exec(os.Process_Desc{working_dir = ".", command = {"odin", "run", "src/."}}, context.allocator)
        defer delete(stdout)
        defer delete(stderr)

        if run_err != nil {
            panic("Could not start `odin run src/.`")
        }

        fmt.print(string(stdout))
        fmt.print(string(stderr))

        if state.exit_code != 0{
            fmt.printfln("%sThe game command returned a non-zero exit code.%s", ANSI_RED, ANSI_RESET)
        }
    } else{
        fmt.printfln("%sSkipping game launch.%s", ANSI_GRAY, ANSI_RESET)
    }
}
