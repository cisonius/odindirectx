package graphics 

import win "core:sys/windows"
import DXGI "vendor:directx/dxgi"
import D3D12 "vendor:directx/d3d12"
import imgs "../images"

loadPng::proc(renderer: ^Renderer, resource_name: string, generate_mipmaps: bool = false) -> Texture{
    image := imgs.load_prebuilt_image(resource_name)
    defer imgs.destroy_image_data(&image)

    return createTextureFromRGBA(renderer, image.pixels, u32(image.width), u32(image.height), generate_mipmaps)
}

createTextureFromRGBA::proc(renderer: ^Renderer, pixels: [][4]u8, width, height: u32, generate_mipmaps: bool = false) -> Texture{
    assert(width > 0 && height > 0, "DX12 texture dimensions must be positive")
    assert(len(pixels) == int(width) * int(height), "DX12 texture pixel count does not match dimensions")

    mip_levels := make([dynamic]TextureMipLevel)
    append(&mip_levels, TextureMipLevel{pixels = pixels, width = width, height = height})
    defer{
        for level in mip_levels[1:]{
            delete(level.pixels)
        }
        delete(mip_levels)
    }
    if generate_mipmaps{
        for mip_levels[len(mip_levels)-1].width > 1 || mip_levels[len(mip_levels)-1].height > 1{
            previous := mip_levels[len(mip_levels)-1]
            next_width := max(1, previous.width / 2)
            next_height := max(1, previous.height / 2)
            next_pixels := make([][4]u8, int(next_width * next_height))
            for y in 0..<next_height{
                for x in 0..<next_width{
                    sums := [4]u32{}
                    samples: u32 = 0
                    for oy in 0..<2 {
                        for ox in 0..<2{
                            source_x := x * 2 + u32(ox)
                            source_y := y * 2 + u32(oy)
                            if source_x >= previous.width || source_y >= previous.height do continue
                            color := previous.pixels[int(source_y * previous.width + source_x)]
                            for channel in 0..<4 { sums[channel] += u32(color[channel]) }
                            samples += 1
                        }
                    }
                    color: [4]u8
                    for channel in 0..<4 { color[channel] = u8(sums[channel] / samples) }
                    next_pixels[int(y * next_width + x)] = color
                }
            }
            append(&mip_levels, TextureMipLevel{pixels = next_pixels, width = next_width, height = next_height})
        }
    }

    texture_desc := D3D12.RESOURCE_DESC{
        Dimension        = .TEXTURE2D,
        Alignment        = 0,
        Width            = u64(width),
        Height           = height,
        DepthOrArraySize = 1,
        MipLevels        = u16(len(mip_levels)),
        Format           = .R8G8B8A8_UNORM,
        SampleDesc       = {Count = 1, Quality = 0},
        Layout           = .UNKNOWN,
        Flags            = {},
    }

    default_heap := D3D12.HEAP_PROPERTIES{
        Type             = .DEFAULT,
        CreationNodeMask = 1,
        VisibleNodeMask  = 1,
    }

    texture: ^D3D12.IResource
    hr := renderer.device->CreateCommittedResource(&default_heap, {}, &texture_desc, {.COPY_DEST}, nil, D3D12.IResource_UUID, transmute(^rawptr)(&texture))
    assert(hr >= 0, "Failed to create DX12 texture")

    layouts := make([]D3D12.PLACED_SUBRESOURCE_FOOTPRINT, len(mip_levels))
    defer delete(layouts)
    row_counts := make([]u32, len(mip_levels))
    defer delete(row_counts)
    row_sizes := make([]u64, len(mip_levels))
    defer delete(row_sizes)
    upload_size: u64
    renderer.device->GetCopyableFootprints(&texture_desc, 0, u32(len(mip_levels)), 0, &layouts[0], &row_counts[0], &row_sizes[0], &upload_size)

    upload_heap := D3D12.HEAP_PROPERTIES{
        Type             = .UPLOAD,
        CreationNodeMask = 1,
        VisibleNodeMask  = 1,
    }
    upload_desc := D3D12.RESOURCE_DESC{
        Dimension        = .BUFFER,
        Alignment        = 0,
        Width            = upload_size,
        Height           = 1,
        DepthOrArraySize = 1,
        MipLevels        = 1,
        Format           = .UNKNOWN,
        SampleDesc       = {Count = 1, Quality = 0},
        Layout           = .ROW_MAJOR,
        Flags            = {},
    }

    upload_buffer: ^D3D12.IResource
    hr = renderer.device->CreateCommittedResource(&upload_heap, {}, &upload_desc, D3D12.RESOURCE_STATE_GENERIC_READ, nil, D3D12.IResource_UUID, transmute(^rawptr)(&upload_buffer))
    assert(hr >= 0, "Failed to create DX12 texture upload buffer")

    read_range := D3D12.RANGE{Begin = 0, End = 0}
    mapped: rawptr
    hr = upload_buffer->Map(0, &read_range, &mapped)
    assert(hr >= 0, "Failed to map DX12 texture upload buffer")

    upload_bytes := ([^]u8)(mapped)[:int(upload_size)]
    for mip_index in 0..<len(mip_levels){
        level := mip_levels[mip_index]
        source_bytes := ([^]u8)(raw_data(level.pixels))[:len(level.pixels) * 4]
        row_bytes := int(row_sizes[mip_index])
        for row in 0..<int(row_counts[mip_index]){
            source_offset := row * int(level.width) * 4
            upload_offset := int(layouts[mip_index].Offset) + row * int(layouts[mip_index].Footprint.RowPitch)
            copy(upload_bytes[upload_offset:upload_offset + row_bytes], source_bytes[source_offset:source_offset + row_bytes])
        }
    }
    upload_buffer->Unmap(0, nil)

    wait_for_gpu(renderer)

    allocator := renderer.frame.contexts[renderer.frame.current].command_allocator
    hr = allocator->Reset()
    assert(hr >= 0, "Failed to reset DX12 command allocator for texture upload")
    hr = renderer.frame.command_list->Reset(allocator, nil)
    assert(hr >= 0, "Failed to reset DX12 command list for texture upload")

    for mip_index in 0..<len(mip_levels){
        destination := D3D12.TEXTURE_COPY_LOCATION{pResource = texture, Type = .SUBRESOURCE_INDEX, SubresourceIndex = u32(mip_index)}
        source := D3D12.TEXTURE_COPY_LOCATION{pResource = upload_buffer, Type = .PLACED_FOOTPRINT, PlacedFootprint = layouts[mip_index]}
        renderer.frame.command_list->CopyTextureRegion(&destination, 0, 0, 0, &source, nil)
    }

    to_shader_resource := D3D12.RESOURCE_BARRIER{
        Type = .TRANSITION,
        Flags = {},
        Transition = {
            pResource = texture,
            Subresource = D3D12.RESOURCE_BARRIER_ALL_SUBRESOURCES,
            StateBefore = {.COPY_DEST},
            StateAfter = {.PIXEL_SHADER_RESOURCE},
        },
    }
    renderer.frame.command_list->ResourceBarrier(1, &to_shader_resource)

    hr = renderer.frame.command_list->Close()
    assert(hr >= 0, "Failed to close DX12 texture upload command list")

    command_lists := [1]^D3D12.ICommandList{
        transmute(^D3D12.ICommandList)renderer.frame.command_list,
    }
    renderer.command_queue->ExecuteCommandLists(1, &command_lists[0])
    wait_for_gpu(renderer)
    upload_buffer->Release()

    cpu_srv: D3D12.CPU_DESCRIPTOR_HANDLE
    gpu_srv: D3D12.GPU_DESCRIPTOR_HANDLE
    allocateSRV(&renderer.srv_allocator, &cpu_srv, &gpu_srv)
	srv_heap_gpu_base: D3D12.GPU_DESCRIPTOR_HANDLE
	renderer.srv_allocator.heap->GetGPUDescriptorHandleForHeapStart(&srv_heap_gpu_base)
	descriptor_index := u32((gpu_srv.ptr - srv_heap_gpu_base.ptr) / u64(renderer.srv_allocator.descriptor_size))

    srv_desc := D3D12.SHADER_RESOURCE_VIEW_DESC{
        Format                  = .R8G8B8A8_UNORM,
        ViewDimension           = .TEXTURE2D,
        Shader4ComponentMapping = D3D12.ENCODE_SHADER_4_COMPONENT_MAPPING(0, 1, 2, 3),
        Texture2D = {
            MostDetailedMip = 0,
            MipLevels = u32(len(mip_levels)),
            PlaneSlice = 0,
            ResourceMinLODClamp = 0,
        },
    }
    renderer.device->CreateShaderResourceView(texture, &srv_desc, cpu_srv)

    return Texture{
        resource = texture,
        srv_gpu_handle = gpu_srv,
        srv_descriptor_index = descriptor_index,
        width = width,
        height = height,
        mip_levels = u16(len(mip_levels)),
    }
}