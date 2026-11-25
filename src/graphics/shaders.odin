package graphics

import "core:fmt"
import D3D11 "vendor:directx/d3d11"
import d3d_compiler "vendor:directx/d3d_compiler"
import d3d_common "vendor:directx/d3d_common"

VERTEX_SHADER_SOURCE :: #load("../../resources/shaders/vertex.hlsl", string)
PIXEL_SHADER_SOURCE  :: #load("../../resources/shaders/pixel.hlsl", string)

compileShader::proc(source: string, source_name, target: cstring) -> ^d3d_common.ID3D10Blob {
    shader: ^d3d_common.ID3D10Blob
    errors: ^d3d_common.ID3D10Blob

    hr := d3d_compiler.Compile(
        raw_data(source), uint(len(source)), source_name,
        nil, nil, "main", target, 0, 0,
        &shader, &errors,
    )
    if hr < 0 {
        if errors != nil {
            errors->Release()
        }
    }
    assert(hr >= 0, "Failed to compile shader")

    if errors != nil {
        errors->Release()
    }

    return shader
}

createShaders::proc(renderer: ^Renderer) {
    vertex_blob := compileShader(VERTEX_SHADER_SOURCE, "vertex.hlsl", "vs_5_0")
    defer vertex_blob->Release()
    pixel_blob := compileShader(PIXEL_SHADER_SOURCE, "pixel.hlsl", "ps_5_0")
    defer pixel_blob->Release()

    createVertexShader(renderer, vertex_blob)
    createPixelShader(renderer, pixel_blob)
    createInputLayout(renderer, vertex_blob)
    createImageSampler(renderer)
}

createImageSampler::proc(renderer: ^Renderer) {
    desc := D3D11.SAMPLER_DESC{
        Filter         = .MIN_MAG_MIP_LINEAR,
        AddressU       = .CLAMP,
        AddressV       = .CLAMP,
        AddressW       = .CLAMP,
        MaxAnisotropy  = 1,
        ComparisonFunc = .NEVER,
        MinLOD         = 0,
        MaxLOD         = 3.402823e+38,
    }
    hr := renderer.device->CreateSamplerState(&desc, &renderer.image_sampler)
    assert(hr >= 0, "Failed to create image sampler")
}

createVertexShader::proc(renderer: ^Renderer, shader_blob: ^d3d_common.ID3D10Blob) {
    hr := renderer.device->CreateVertexShader(shader_blob->GetBufferPointer(), shader_blob->GetBufferSize(), nil, &renderer.vertex_shader)
    assert(hr >= 0, "Failed to create vertex shader")
}

createPixelShader::proc(renderer: ^Renderer, shader_blob: ^d3d_common.ID3D10Blob) {
    hr := renderer.device->CreatePixelShader(shader_blob->GetBufferPointer(), shader_blob->GetBufferSize(), nil, &renderer.pixel_shader)
    assert(hr >= 0, "Failed to create pixel shader")
}

createInputLayout::proc(renderer: ^Renderer, vertex_blob: ^d3d_common.ID3D10Blob) {
    elements := [4]D3D11.INPUT_ELEMENT_DESC{
        {
            SemanticName = "POSITION",
            Format = .R32G32B32_FLOAT,
            InputSlot = 0,
            AlignedByteOffset = 0,
            InputSlotClass = .VERTEX_DATA,
            InstanceDataStepRate = 0,
        },
        {
            SemanticName = "COLOR",
            Format = .R32G32B32A32_FLOAT,
            InputSlot = 0,
            AlignedByteOffset = 12,
            InputSlotClass = .VERTEX_DATA,
            InstanceDataStepRate = 0,
        },
        {
            SemanticName = "TEXCOORD",
            Format = .R32G32_FLOAT,
            InputSlot = 0,
            AlignedByteOffset = 28,
            InputSlotClass = .VERTEX_DATA,
            InstanceDataStepRate = 0,
        },
        {
            SemanticName = "TEXTURED",
            Format = .R32_FLOAT,
            InputSlot = 0,
            AlignedByteOffset = 36,
            InputSlotClass = .VERTEX_DATA,
            InstanceDataStepRate = 0,
        },
    }

    hr := renderer.device->CreateInputLayout(
        &elements[0], u32(len(elements)),
        vertex_blob->GetBufferPointer(), vertex_blob->GetBufferSize(),
        &renderer.input_layout,
    )
    assert(hr >= 0, "Failed to create input layout")
}
