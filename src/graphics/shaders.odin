package graphics

import d3d_compiler "vendor:directx/d3d_compiler"
import d3d_common "vendor:directx/d3d_common"

VERTEX_SHADER_SOURCE :: #load("../../resources/shaders/vertex.hlsl", string)
PIXEL_SHADER_SOURCE  :: #load("../../resources/shaders/pixel.hlsl", string)
MESH_3D_VERTEX_SHADER_SOURCE :: #load("../../resources/shaders/mesh_3d_vertex.hlsl", string)
MESH_3D_PIXEL_SHADER_SOURCE :: #load("../../resources/shaders/mesh_3d_pixel.hlsl", string)
COMPOSITE_VERTEX_SHADER_SOURCE :: #load("../../resources/shaders/composite_vertex.hlsl", string)
COMPOSITE_PIXEL_SHADER_SOURCE :: #load("../../resources/shaders/composite_pixel.hlsl", string)

compileShader::proc(source: string, source_name, entry_point, target: cstring) -> ^d3d_common.ID3D10Blob{
	shader: ^d3d_common.ID3D10Blob
	errors: ^d3d_common.ID3D10Blob

	hr := d3d_compiler.Compile(raw_data(source), uint(len(source)), source_name, nil, nil, entry_point, target, 0, 0, &shader, &errors)
	if errors != nil{
		errors->Release()
	}
	assert(hr >= 0, "Failed to compile DX12 shader")
	return shader
}
