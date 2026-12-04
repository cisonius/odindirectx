package graphics

import linalg "core:math/linalg"
import strings "core:strings"
import cgltf "vendor:cgltf"
import imgs "../images"

loadGLBMeshes::proc(renderer: ^Renderer, path: cstring) -> (instances: [dynamic]MeshInstance, ok: bool){
    options: cgltf.options

    gltf, result := cgltf.parse_file(options, path)
    if result != .success{
        return {}, false
    }
    defer cgltf.free(gltf)

    result = cgltf.load_buffers(options, gltf, path)
    if result != .success{
        return {}, false
    }

    for gltf_mesh in gltf.meshes {
        for &primitive in gltf_mesh.primitives {
            if primitive.type != .triangles {
                continue
            }

            // MMD Tools exports physics collision shapes as ordinary meshes
            // with these materials. They are not part of the visible model.
            if isMMDPhysicsMaterial(primitive.material) {
                continue
            }

            positions := cgltf.find_accessor(&primitive, .position, 0)
            if positions == nil {
                return {}, false
            }

            texcoords := cgltf.find_accessor(&primitive, .texcoord, 0)

            texture, color_factor, texture_ok :=
                loadGLTFBaseColorTexture(renderer, primitive.material)
            if !texture_ok {
                return {}, false
            }

            textured := f32(0)
            if texture.resource != nil {
                textured = 1
            }

            vertices := make([dynamic]Vertex)
            defer delete(vertices)

            indices := make([dynamic]u32)
            defer delete(indices)

            for i := uint(0); i < positions.count; i += 1 {
                position: [3]f32
                position_ok := cgltf.accessor_read_float(
                    positions,
                    i,
                    &position[0],
                    3,
                )
                if position_ok == false {
                    return {}, false
                }

                texcoord: [2]f32
                if texcoords != nil {
                    texcoord_ok := cgltf.accessor_read_float(
                        texcoords,
                        i,
                        &texcoord[0],
                        2,
                    )
                    if texcoord_ok == false {
                        return {}, false
                    }
                }

                append(&vertices, Vertex{
                    position = position,
                    color = color_factor,
                    texcoord = texcoord,
                    textured = textured,
                })
            }

            if primitive.indices != nil {
                for i := uint(0); i < primitive.indices.count; i += 1 {
                    index := cgltf.accessor_read_index(primitive.indices, i)
                    append(&indices, u32(index))
                }
            } else {
                for i := uint(0); i < positions.count; i += 1 {
                    append(&indices, u32(i))
                }
            }

            primitive_mesh, mesh_ok := createMesh(
                renderer,
                vertices[:],
                indices[:],
            )
            if !mesh_ok {
                releaseTexture(renderer, &texture)
                return {}, false
            }

            append(&instances, MeshInstance{
                mesh = primitive_mesh,
                transform = linalg.MATRIX4F32_IDENTITY,
                texture = texture,
            })
        }
    }

    return instances, len(instances) > 0
}

isMMDPhysicsMaterial :: proc(material: ^cgltf.material) -> bool {
    if material == nil || material.name == nil {
        return false
    }

    return strings.has_prefix(string(material.name), "mmd_tools_rigid_")
}

loadGLTFBaseColorTexture :: proc(renderer: ^Renderer, material: ^cgltf.material) -> (texture: Texture, color_factor: [4]f32, ok: bool){
    color_factor = {1, 1, 1, 1}

    if material == nil || material.has_pbr_metallic_roughness == false{
        return {}, color_factor, true
    }

    pbr := material.pbr_metallic_roughness
    color_factor = pbr.base_color_factor

    gltf_texture := pbr.base_color_texture.texture
    if gltf_texture == nil || gltf_texture.image_ == nil{
        return {}, color_factor, true
    }

    gltf_image := gltf_texture.image_
    if gltf_image.buffer_view == nil{
        return {}, color_factor, false
    }

    encoded_ptr := cgltf.buffer_view_data(gltf_image.buffer_view)
    encoded := encoded_ptr[:int(gltf_image.buffer_view.size)]

    decoded_image, decode_ok := imgs.load_image_png_bytes(encoded)
    if !decode_ok{
        return {}, color_factor, false
    }
    defer imgs.destroy_image_data(&decoded_image)

    texture = createTextureFromRGBA(renderer, decoded_image.pixels, u32(decoded_image.width), u32(decoded_image.height))

    return texture, color_factor, true
}
