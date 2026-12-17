package graphics

import linalg "core:math/linalg"
import strings "core:strings"
import cgltf "vendor:cgltf"
import imgs "../images"

// loadGLBMeshes creates mesh instances for the visible triangle primitives in a GLB.
loadGLBMeshesWithWindowMsgPump::proc(renderer: ^Renderer, path: cstring, pump_messages: proc() = nil) -> (mesh_instances: [dynamic]MeshInstance){
    gltf := parseAndLoadGLTF(path)
    defer cgltf.free(gltf)

    for gltf_mesh in gltf.meshes{
        for &primitive in gltf_mesh.primitives{
            if pump_messages != nil {
                pump_messages()
            }
            if primitive.type != .triangles{
                continue
            }

            // MMD Tools exports physics collision shapes as ordinary meshes
            // with these materials. They are not part of the visible model.
            if isMMDPhysicsMaterial(primitive.material){
                continue
            }

            append(&mesh_instances, buildMeshInstance(renderer, &primitive))
        }
    }

    return mesh_instances
}

parseAndLoadGLTF::proc(path: cstring) -> ^cgltf.data{
    options: cgltf.options

    data, result := cgltf.parse_file(options, path)
    if result != .success{
        panic("Failed to parse GLTF/GLB file")
    }

    result = cgltf.load_buffers(options, data, path)
    if result != .success{
        cgltf.free(data)
        panic("Failed to load GLTF/GLB buffers")
    }

    return data
}

buildMeshInstance::proc(renderer: ^Renderer, primitive: ^cgltf.primitive) -> MeshInstance{
    positions := cgltf.find_accessor(primitive, .position, 0)
    if positions == nil{
        panic("GLTF primitive missing POSITION accessor")
    }

    texcoords := cgltf.find_accessor(primitive, .texcoord, 0)
    normals := cgltf.find_accessor(primitive, .normal, 0)

    texture, color_factor := loadGLTFBaseColorTexture(renderer, primitive.material)

    textured := f32(0)
    if texture.resource != nil{
        textured = 1
    }

    vertices := loadPrimitiveVertices(positions, texcoords, normals, color_factor, textured)
    defer delete(vertices)

    indices := loadPrimitiveIndices(primitive, positions.count)
    defer delete(indices)

    primitive_mesh, mesh_ok := createMesh(renderer, vertices[:], indices[:])
    if !mesh_ok{
        panic("Failed to create GPU mesh from GLTF primitive")
    }

    shade_class := classifyGLTFMaterial(primitive.material)
    auditGLTFPrimitive(&renderer.gltf_audit, primitive.material, texcoords != nil, normals != nil, texture.resource != nil, positions.count, shade_class)

    return MeshInstance{
        mesh = primitive_mesh,
        transform = linalg.MATRIX4F32_IDENTITY,
        texture = texture,
        shade_class = shade_class,
    }
}

loadPrimitiveVertices::proc(positions, texcoords, normals: ^cgltf.accessor, color_factor: [4]f32, textured: f32) -> [dynamic]Vertex{
    vertices := make([dynamic]Vertex, 0, int(positions.count))

    for i := uint(0); i < positions.count; i += 1{
        position: [3]f32
        if !cgltf.accessor_read_float(positions, i, &position[0], 3){
            panic("Failed to read POSITION float accessor")
        }

        texcoord: [2]f32
        if texcoords != nil{
            if !cgltf.accessor_read_float(texcoords, i, &texcoord[0], 2){
                panic("Failed to read TEXCOORD_0 float accessor")
            }
        }

        normal := [3]f32{0, 0, -1}
        if normals != nil{
            if !cgltf.accessor_read_float(normals, i, &normal[0], 3){
                panic("Failed to read NORMAL float accessor")
            }
        }

        append(&vertices, Vertex{
            position = position,
            color = color_factor,
            texcoord = texcoord,
            textured = textured,
            normal = normal,
        })
    }

    return vertices
}

loadPrimitiveIndices::proc(primitive: ^cgltf.primitive, vertex_count: uint) -> [dynamic]u32{
    if primitive.indices != nil{
        indices := make([dynamic]u32, 0, int(primitive.indices.count))
        for i := uint(0); i < primitive.indices.count; i += 1{
            index := cgltf.accessor_read_index(primitive.indices, i)
            append(&indices, u32(index))
        }
        return indices
    }

    indices := make([dynamic]u32, 0, int(vertex_count))
    for i := uint(0); i < vertex_count; i += 1{
        append(&indices, u32(i))
    }
    return indices
}

isMMDPhysicsMaterial::proc(material: ^cgltf.material) -> bool{
    if material == nil || material.name == nil{
        return false
    }

    return strings.has_prefix(string(material.name), "mmd_tools_rigid_")
}

loadGLTFBaseColorTexture::proc(renderer: ^Renderer, material: ^cgltf.material) -> (texture: Texture, color_factor: [4]f32){
    color_factor = {1, 1, 1, 1}

    if material == nil || !material.has_pbr_metallic_roughness{
        return {}, color_factor
    }

    pbr := material.pbr_metallic_roughness
    color_factor = pbr.base_color_factor

    gltf_texture := pbr.base_color_texture.texture
    if gltf_texture == nil || gltf_texture.image_ == nil{
        return {}, color_factor
    }

    gltf_image := gltf_texture.image_
    if gltf_image.buffer_view == nil{
        panic("GLTF base color image missing buffer_view")
    }

    encoded_ptr := cgltf.buffer_view_data(gltf_image.buffer_view)
    encoded := encoded_ptr[:int(gltf_image.buffer_view.size)]

    decoded_image, decode_ok := imgs.load_image_png_bytes(encoded)
    if !decode_ok{
        panic("Failed to decode embedded PNG base color texture")
    }
    defer imgs.destroy_image_data(&decoded_image)

    texture = createTextureFromRGBA(renderer, decoded_image.pixels, u32(decoded_image.width), u32(decoded_image.height))

    return texture, color_factor
}
