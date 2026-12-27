// SPDX-License-Identifier: Apache-2.0
// Eteru VFX #506 HD (512px/tile, 3072x3072) · Godot 4.x (3D Multi-Layer + Soft Depth + HDR)
shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;
uniform float age_seconds = 0.0;
uniform float duration_seconds = 2.08000000;
uniform bool looping = false;
uniform bool interpolate_frames = true;
uniform bool billboard_y = true;
uniform bool uv_flip_x = false;
uniform float emission_boost : hint_range(1.0, 3.0) = 1.68;
uniform float opacity_scale : hint_range(0.0, 1.5) = 1.0;
uniform float soft_fade_distance : hint_range(0.05, 3.0) = 0.85;

const int FRAME_COUNT = 36;
const int COLUMNS = 6;

void vertex() {
    if (billboard_y) {
        vec3 scale_xyz = vec3(
            length(MODEL_MATRIX[0].xyz),
            length(MODEL_MATRIX[1].xyz),
            length(MODEL_MATRIX[2].xyz)
        );
        vec3 cam_forward = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.0, INV_VIEW_MATRIX[2].z));
        vec3 up_axis = vec3(0.0, 1.0, 0.0);
        vec3 right_axis = normalize(cross(up_axis, cam_forward));
        mat4 bb_model = mat4(
            vec4(right_axis * scale_xyz.x, 0.0),
            vec4(up_axis * scale_xyz.y, 0.0),
            vec4(cam_forward * scale_xyz.z, 0.0),
            MODEL_MATRIX[3]
        );
        MODELVIEW_MATRIX = VIEW_MATRIX * bb_model;
    }
}

vec4 sample_tile(int index, vec2 coords) {
    vec2 cell = vec2(float(index % COLUMNS), float(index / COLUMNS));
    vec2 local = clamp(coords, vec2(0.0), vec2(1.0));
    if (uv_flip_x) {
        local.x = 1.0 - local.x;
    }
    vec2 px = cell * 512.0 + vec2(2.5) + local * 507.0;
    return textureLod(atlas, px / vec2(3072.0, 3072.0), 0.0);
}

void fragment() {
    float elapsed = max(age_seconds, 0.0) / max(0.000001, duration_seconds);
    int last = FRAME_COUNT - 1;
    float cursor = looping ? fract(elapsed) * float(FRAME_COUNT) : min(elapsed, 1.0) * float(last);
    int i = min(int(floor(cursor)), last);
    vec4 result = sample_tile(i, UV);
    if (interpolate_frames) {
        int j = looping ? (i + 1) % FRAME_COUNT : min(i + 1, last);
        vec4 next = sample_tile(j, UV);
        float w = fract(cursor);
        float opacity = mix(result.a, next.a, w);
        vec3 energy = mix(result.rgb * result.a, next.rgb * next.a, w);
        result = vec4(energy / max(0.000001, opacity), opacity);
    }

    float luma = dot(result.rgb, vec3(0.2126, 0.7152, 0.0722));
    float hdr_mask = smoothstep(0.24, 0.80, luma);
    vec3 boosted = result.rgb * mix(1.0, emission_boost, hdr_mask);

    // 柔化边缘防方框轮廓
    float edge_x = smoothstep(0.0, 0.08, UV.x) * smoothstep(1.0, 0.92, UV.x);
    float edge_y = smoothstep(0.0, 0.06, UV.y) * smoothstep(1.0, 0.86, UV.y);
    float edge_fade = edge_x * edge_y;

    // 3D 交叉面片视角柔边（仅非 billboard_y 时生效，防止侧面看到薄纸片）
    float angle_fade = 1.0;
    if (!billboard_y) {
        float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
        angle_fade = smoothstep(0.16, 0.68, ndv);
    }

    // 软粒子深度羽化消除地面硬切线
    float raw_depth = texture(depth_texture, SCREEN_UV).r;
    vec4 scene_ndc = vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
    vec4 scene_view = INV_PROJECTION_MATRIX * scene_ndc;
    scene_view.xyz /= max(scene_view.w, 0.00001);
    float depth_diff = VERTEX.z - scene_view.z;
    float depth_fade = smoothstep(0.0, 1.0, clamp(depth_diff / max(soft_fade_distance, 0.05), 0.0, 1.0));

    ALBEDO = boosted;
    ALPHA = clamp(result.a * opacity_scale * edge_fade * angle_fade * depth_fade, 0.0, 1.0);
}
