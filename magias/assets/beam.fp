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
    float across = abs(var_uv.y - 0.5) * 2.0;
    float core = smoothstep(0.30, 0.0, across);
    float glow = pow(max(0.0, 1.0 - across), 2.0);
    float flicker = 0.72 + 0.28 * sin(time.x * 55.0 + var_uv.x * 24.0);
    float alpha = (core + glow * 0.55) * tint.a * params.x * flicker;
    out_fragColor = vec4(tint.rgb * alpha, alpha);
}
