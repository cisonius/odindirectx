package graphics

// GLB IMPORT AUDIT AND MATERIAL CLASSIFICATION
//
// This file owns the diagnostics for GLB data that the importer actually
// reads. For every imported primitive it records whether NORMAL and UV0
// accessors were present, whether a base-color texture loaded, and how many
// vertex entries were read from the NORMAL and UV0 accessors. It also groups
// primitive and attribute counts by the raw material name cgltf provides and
// shows the shader class assigned to each material. The overlay presents these
// totals and per-material records to help verify importer behavior against the
// asset. The shader-class assignment is made by this program from material
// names; it is not a shader class stored in the GLB.
//
// cgltf currently exposes some JSON-escaped Unicode names literally (for
// example, "\\u989c" instead of "颜"), so material matching accepts both the
// decoded and escaped spelling. The name rules assign class 0 to the general
// toon ramp, class 1 to face and exposed skin for a shared flat fill, class 2
// to facial details to preserve their base colors without lighting, and class
// 3 to hair for the toon ramp. draw.odin sends this program-assigned class to
// the shader as a per-instance root constant. These classifications are
// intentionally not included in the GLB readback totals as separate category
// counters; the per-material listing already shows the assigned class.

import "core:fmt"
import strings "core:strings"
import cgltf "vendor:cgltf"

GLTFImportAudit::struct{
	primitives: u32,
	normal_primitives, texcoord0_primitives, textured_primitives: u32,
	normal_vertices_read, texcoord0_vertices_read: u64,
}

GLTFMaterialAuditEntry::struct{
	name: string,
	primitives, normal_primitives, texcoord0_primitives, textured_primitives: u32,
	shade_class: f32,
}

classifyGLTFMaterial::proc(material: ^cgltf.material) -> f32{
	if material == nil || material.name == nil{
		return 0
	}

	name := string(material.name)
	if gltfMaterialNameMatches(name, "颜", "\\u989c") ||
		gltfMaterialNameMatches(name, "体", "\\u4f53") ||
		gltfMaterialNameMatches(name, "体+", "\\u4f53+"){
		return 1
	}
	if gltfMaterialNameMatches(name, "白目", "\\u767d\\u76ee") ||
		gltfMaterialNameMatches(name, "目", "\\u76ee") ||
		gltfMaterialNameMatches(name, "目光", "\\u76ee\\u5149") ||
		gltfMaterialNameMatches(name, "睫", "\\u776b") ||
		gltfMaterialNameMatches(name, "眉", "\\u7709") ||
		gltfMaterialNameMatches(name, "口", "\\u53e3") ||
		gltfMaterialNameMatches(name, "齿", "\\u9f7f") ||
		gltfMaterialNameMatches(name, "目影", "\\u76ee\\u5f71"){
		return 2
	}
	if gltfMaterialNameMatches(name, "发", "\\u53d1") || gltfMaterialNameMatches(name, "发2", "\\u53d12"){
		return 3
	}
	return 0
}

gltfMaterialNameMatches::proc(name, decoded_name, json_escaped_name: string) -> bool{
	return name == decoded_name || name == json_escaped_name
}

auditGLTFPrimitive::proc(renderer: ^Renderer, material: ^cgltf.material, has_texcoord0, has_normals, has_base_color_texture: bool, vertex_count: uint, shade_class: f32){
	audit := &renderer.gltf_audit.gltf_import
	audit.primitives += 1
	if has_normals{
		audit.normal_primitives += 1
		audit.normal_vertices_read += u64(vertex_count)
	}
	if has_texcoord0{
		audit.texcoord0_primitives += 1
		audit.texcoord0_vertices_read += u64(vertex_count)
	}
	if has_base_color_texture{
		audit.textured_primitives += 1
	}
	if material == nil || material.name == nil{
		recordGLTFMaterialAudit(renderer, "<unnamed>", has_normals, has_texcoord0, has_base_color_texture, shade_class)
		return
	}

	name := string(material.name)
	recordGLTFMaterialAudit(renderer, name, has_normals, has_texcoord0, has_base_color_texture, shade_class)
}

recordGLTFMaterialAudit::proc(renderer: ^Renderer, name: string, has_normals, has_texcoord0, has_texture: bool, shade_class: f32){
	for &entry in renderer.gltf_audit.materials{
		if entry.name == name{
			entry.primitives += 1
			if has_normals { entry.normal_primitives += 1 }
			if has_texcoord0 { entry.texcoord0_primitives += 1 }
			if has_texture { entry.textured_primitives += 1 }
			return
		}
	}

	name_copy, err := strings.clone(name)
	assert(err == nil, "Could not store GLTF material audit name")
	append(&renderer.gltf_audit.materials, GLTFMaterialAuditEntry{
		name = name_copy,
		primitives = 1,
		normal_primitives = u32(has_normals),
		texcoord0_primitives = u32(has_texcoord0),
		textured_primitives = u32(has_texture),
		shade_class = shade_class,
	})
}

queueGLTFImportAudit::proc(renderer: ^Renderer){
	audit := renderer.gltf_audit.gltf_import
	import_summary := fmt.aprintf(
		"GLB read: %d primitives | NORMAL %d (%d vertices) | UV0 %d (%d vertices) | textures %d",
		audit.primitives,
		audit.normal_primitives,
		audit.normal_vertices_read,
		audit.texcoord0_primitives,
		audit.texcoord0_vertices_read,
		audit.textured_primitives,
	)
	defer delete(import_summary)
	queueSimpleText(renderer, import_summary, 20, 20, 122)

	queueSimpleText(renderer, "GLB material readback: name | parts | shader class | NORMAL / UV0 / texture", 18, 20, 150)
	for i in 0..<len(renderer.gltf_audit.materials){
		entry := renderer.gltf_audit.materials[i]
		material_line := fmt.aprintf(
			"%s | %d | %d | %d / %d / %d",
			entry.name,
			entry.primitives,
			i32(entry.shade_class),
			entry.normal_primitives,
			entry.texcoord0_primitives,
			entry.textured_primitives,
		)
		defer delete(material_line)
		queueSimpleText(renderer, material_line, 16, 20, 176 + f32(i) * 19)
	}
}

destroyGLTFImportAudit::proc(renderer: ^Renderer){
	for &entry in renderer.gltf_audit.materials{
		delete(entry.name)
	}
	delete(renderer.gltf_audit.materials)
}
