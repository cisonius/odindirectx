package graphics

// GLB IMPORT AUDIT AND MATERIAL CLASSIFICATION
//
// This file owns the readback diagnostics for imported GLB primitives. The
// audit is updated only after the importer has found each primitive's actual
// accessors, read its vertex data, and attempted to load its base-color
// texture. It records raw material names exactly as cgltf exposes them, plus
// primitive counts, vertex-attribute availability, texture success, and the
// shader class assigned to each material. The overlay prints these records so
// material and attribute assumptions can be checked against the asset itself.
//
// cgltf currently exposes some JSON-escaped Unicode names literally (for
// example, "\\u989c" instead of "颜"), so matching accepts both spellings.
// Class 0 uses the general toon ramp, class 1 gives face and exposed skin a
// shared flat fill, class 2 preserves facial-detail colors without lighting,
// and class 3 applies the toon ramp plus a restrained hair sheen. The shader
// receives this class through the per-instance root constants in draw.odin.

import "core:fmt"
import strings "core:strings"
import cgltf "vendor:cgltf"

GLTFImportAudit::struct{
	primitives: u32,
	normal_primitives, texcoord0_primitives, textured_primitives: u32,
	normal_vertices_read, texcoord0_vertices_read: u64,
	face_material_primitives, skin_material_primitives: u32,
	hair_material_primitives, facial_detail_material_primitives: u32,
	other_material_primitives: u32,
	shade_default_primitives, shade_skin_primitives: u32,
	shade_detail_primitives, shade_hair_primitives: u32,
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
	audit := &renderer.gltf_import_audit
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
	if shade_class < 0.5{
		audit.shade_default_primitives += 1
	} else if shade_class < 1.5{
		audit.shade_skin_primitives += 1
	} else if shade_class < 2.5{
		audit.shade_detail_primitives += 1
	} else{
		audit.shade_hair_primitives += 1
	}

	if material == nil || material.name == nil{
		audit.other_material_primitives += 1
		recordGLTFMaterialAudit(renderer, "<unnamed>", has_normals, has_texcoord0, has_base_color_texture, shade_class)
		return
	}

	name := string(material.name)
	recordGLTFMaterialAudit(renderer, name, has_normals, has_texcoord0, has_base_color_texture, shade_class)
	if gltfMaterialNameMatches(name, "颜", "\\u989c"){
		audit.face_material_primitives += 1
	} else if gltfMaterialNameMatches(name, "体", "\\u4f53") || gltfMaterialNameMatches(name, "体+", "\\u4f53+"){
		audit.skin_material_primitives += 1
	} else if gltfMaterialNameMatches(name, "发", "\\u53d1") || gltfMaterialNameMatches(name, "发2", "\\u53d12"){
		audit.hair_material_primitives += 1
	} else if gltfMaterialNameMatches(name, "白目", "\\u767d\\u76ee") ||
		gltfMaterialNameMatches(name, "目", "\\u76ee") ||
		gltfMaterialNameMatches(name, "目光", "\\u76ee\\u5149") ||
		gltfMaterialNameMatches(name, "睫", "\\u776b") ||
		gltfMaterialNameMatches(name, "眉", "\\u7709") ||
		gltfMaterialNameMatches(name, "口", "\\u53e3") ||
		gltfMaterialNameMatches(name, "齿", "\\u9f7f") ||
		gltfMaterialNameMatches(name, "目影", "\\u76ee\\u5f71"){
		audit.facial_detail_material_primitives += 1
	} else{
		audit.other_material_primitives += 1
	}
}

recordGLTFMaterialAudit::proc(renderer: ^Renderer, name: string, has_normals, has_texcoord0, has_texture: bool, shade_class: f32){
	for &entry in renderer.gltf_material_audit{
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
	append(&renderer.gltf_material_audit, GLTFMaterialAuditEntry{
		name = name_copy,
		primitives = 1,
		normal_primitives = u32(has_normals),
		texcoord0_primitives = u32(has_texcoord0),
		textured_primitives = u32(has_texture),
		shade_class = shade_class,
	})
}

queueGLTFImportAudit::proc(renderer: ^Renderer){
	audit := renderer.gltf_import_audit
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
	for i in 0..<len(renderer.gltf_material_audit){
		entry := renderer.gltf_material_audit[i]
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
	for &entry in renderer.gltf_material_audit{
		delete(entry.name)
	}
	delete(renderer.gltf_material_audit)
}
