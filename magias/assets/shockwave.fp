#version 140

in highp vec4 var_position;
in mediump vec2 var_uv;
in mediump vec3 var_normal;

out vec4 out_fragColor;

uniform fs_uniforms
{
    mediump vec4 tint;
    mediump vec4 params;
};

uniform fragment_inputs
{
    vec4 time;
};

void main()
{
    float r = length(var_uv * 2.0 - 1.0);
    float ring = exp(-pow((r - 0.72) / 0.12, 2.0));
    float inner = smoothstep(0.8, 0.2, r) * 0.12;
    float ripple = 0.85 + 0.15 * sin(r * 24.0 - time.x * 20.0);
    float alpha = (ring + inner) * tint.a * params.x * ripple;
    out_fragColor = vec4(tint.rgb * alpha, alpha);
}
