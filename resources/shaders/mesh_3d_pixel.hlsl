Texture2D base_color_texture : register(t0);
SamplerState base_color_sampler : register(s0);

cbuffer Camera : register(b0){
    float4x4 model_view_projection;
    float4x4 model;
    float shade_class;
    float3 camera_position;
};

struct PS_INPUT{
    float4 position : SV_POSITION;
    float4 color    : COLOR;
    float2 texcoord : TEXCOORD;
    float textured  : TEXTURED;
    float3 normal   : NORMAL;
    float3 world_position : WORLDPOSITION;
    float shade_class : SHADECLASS;
};

bool isToonShaded(){ return shade_class < 0.5; }
bool isFloorGrid(){ return shade_class > 2.5; }

static const float  GRID_CELL_SIZE    = 1.0;   // world units between thin lines
static const float  GRID_MAJOR_EVERY  = 10.0;  // every Nth line is a bright one
static const float  GRID_FADE_START   = 4.0;   // camera distance where lines start dithering out
static const float  GRID_FADE_END     = 14.0;  // distance where they are gone (< FLOOR_GRID_HALF_EXTENT)
static const float3 GRID_MINOR_COLOR  = float3(0.14, 0.40, 0.45);
static const float3 GRID_MAJOR_COLOR  = float3(0.30, 0.78, 0.86);
static const float3 GRID_X_AXIS_COLOR = float3(0.80, 0.22, 0.22);
static const float3 GRID_Z_AXIS_COLOR = float3(0.22, 0.38, 0.90);

static const float BAYER_4X4[16] = {
    0, 8, 2, 10,
    12, 4, 14, 6,
    3, 11, 1, 9,
    15, 7, 13, 5,
};

float bayerThreshold(float4 screen_position){
    int2 pixel = int2(floor(screen_position.xy)) & 3;
    return (BAYER_4X4[pixel.y * 4 + pixel.x] + 0.5) / 16.0;
}

float3 encodeForDisplay(float3 linear_color){
    float3 gamma_color = pow(max(linear_color, 0.0), 1.0 / 2.2);
    return floor(saturate(gamma_color) * 31.0 + 0.5) / 31.0;
}

float3 toonLight(float3 normal, float4 screen_position){
    float3 light_direction = normalize(float3(-0.5, 0.8, -0.6));
    float lambert = saturate(dot(normalize(normal), light_direction));
    if (lambert < 0.7){
        lambert = saturate(lambert + (bayerThreshold(screen_position) - 0.5) * 0.12);
    }
    return lambert < 0.28 ? float3(0.42, 0.48, 0.68) :
           lambert < 0.62 ? float3(0.70, 0.78, 0.92) :
                            float3(1.0, 1.0, 1.0);
}

float gridLineLevel(float2 world_xz, float spacing){
    float2 cell = world_xz / spacing;
    float2 cells_per_pixel = fwidth(cell);
    float2 distance_to_line = abs(frac(cell + 0.5) - 0.5);   // 0 on a line, 0.5 mid-cell
    float2 on_line = step(distance_to_line, cells_per_pixel * 0.5);
    float too_dense = smoothstep(0.2, 0.45, max(cells_per_pixel.x, cells_per_pixel.y));
    return max(on_line.x, on_line.y) * (1.0 - too_dense);
}

float4 shadeFloorGrid(PS_INPUT input){
    float2 xz = input.world_position.xz;

    float3 color = GRID_MINOR_COLOR;
    float level = gridLineLevel(xz, GRID_CELL_SIZE);

    float major_level = gridLineLevel(xz, GRID_CELL_SIZE * GRID_MAJOR_EVERY);
    if (major_level > 0.0){
        color = GRID_MAJOR_COLOR;
        level = major_level;
    }

    float2 on_axis = step(abs(xz), fwidth(xz) * 0.5);
    if (on_axis.y > 0.0){ color = GRID_X_AXIS_COLOR; level = 1.0; }
    if (on_axis.x > 0.0){ color = GRID_Z_AXIS_COLOR; level = 1.0; }

    float camera_distance = distance(input.world_position, camera_position);
    float visibility = level * (1.0 - smoothstep(GRID_FADE_START, GRID_FADE_END, camera_distance));
    return float4(color, visibility);
}

float4 main(PS_INPUT input) : SV_TARGET{
    if (isFloorGrid()){
        float4 grid = shadeFloorGrid(input);
        if (grid.a <= bayerThreshold(input.position)){
            discard;
        }
        return float4(encodeForDisplay(grid.rgb), 1.0);
    }

    float4 texel = float4(1, 1, 1, 1);
    if (input.textured > 0.5){
        texel = base_color_texture.Sample(base_color_sampler, input.texcoord);
    }

    float3 texel_linear = input.textured > 0.5
        ? pow(max(texel.rgb, 0.0), 2.2)
        : texel.rgb;
    float3 lit_color = input.color.rgb * texel_linear;
    if (isToonShaded()){
        lit_color *= toonLight(input.normal, input.position);
    }

    return float4(encodeForDisplay(lit_color), input.color.a * texel.a);
}
