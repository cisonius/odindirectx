cbuffer Viewport : register(b0){
    float2 viewport_size;
    float2 logical_size;
};

struct VS_INPUT{
    float3 position : POSITION;
    float4 color : COLOR;
    float2 texcoord : TEXCOORD;
    float textured : TEXTURED;
};

struct VS_OUTPUT{
    float4 position : SV_POSITION;
    float4 color : COLOR;
    float2 texcoord : TEXCOORD;
    float textured : TEXTURED;
};

VS_OUTPUT main(VS_INPUT input){
    VS_OUTPUT output;

    float2 scale = viewport_size / logical_size;
    float fit_scale = min(scale.x, scale.y);
    float2 offset = (viewport_size - logical_size * fit_scale) * 0.5;
    float2 scaled_position = input.position.xy * fit_scale + offset;

    float x = 2.0 * scaled_position.x / viewport_size.x - 1.0;
    float y = 1.0 - 2.0 * scaled_position.y / viewport_size.y;

    output.position = float4(x, y, input.position.z, 1.0);
    output.color = input.color;
    output.texcoord = input.texcoord;
    output.textured = input.textured;
    return output;
}
