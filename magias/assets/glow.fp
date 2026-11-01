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
    vec2 p = var_uv * 2.0 - 1.0;
    float r = length(p);
    float core = smoothstep(0.45, 0.0, r);
    float glow = pow(max(0.0, 1.0 - r), 2.0);
    float pulse = 0.82 + 0.18 * sin(time.x * 12.0 + p.x * 3.0 + p.y * 4.0);
    float alpha = (core + glow * 0.65) * tint.a * params.x * pulse;
    vec3 color = tint.rgb * alpha;
    out_fragColor = vec4(color, alpha);
}
