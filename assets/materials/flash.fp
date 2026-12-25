#version 140

// Вспышка от удара: r — доля белого, g — доля красного, a — непрозрачность.
in mediump vec2 var_texcoord0;
in mediump vec4 var_color;

out vec4 out_fragColor;

uniform mediump sampler2D texture_sampler;

void main()
{
    mediump vec4 t = texture(texture_sampler, var_texcoord0);
    mediump vec3 c = mix(t.rgb, vec3(1.0, 0.18, 0.12) * t.a, var_color.g * 0.6);
    c = mix(c, vec3(1.0, 0.98, 0.92) * t.a, var_color.r);
    out_fragColor = vec4(c, t.a) * var_color.a;
}
