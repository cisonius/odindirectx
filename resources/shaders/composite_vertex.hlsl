struct VS_OUTPUT{
    float4 position : SV_POSITION;
    float2 texcoord : TEXCOORD;
};

VS_OUTPUT main(uint vertex_id : SV_VertexID){
    VS_OUTPUT output;
    float2 position = vertex_id == 0 ? float2(-1, 1) :
                      vertex_id == 1 ? float2(3, 1) : float2(-1, -3);
    float2 texcoord = float2((position.x + 1.0) * 0.5, (1.0 - position.y) * 0.5);
    output.position = float4(position, 0.0, 1.0);
    output.texcoord = texcoord;
    return output;
}
