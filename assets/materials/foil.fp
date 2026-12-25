#version 140

// Блик и фольга карты. Текстура — маска формы карты (вся картинка: UV 0..1).
// Цвет узла: r, g — наклон карты (0.5 = ровно), b — доля радуги (0 = обычный блик, 1 = фольга), a — сила.
in mediump vec2 var_texcoord0;
in mediump vec4 var_color;

out vec4 out_fragColor;

uniform mediump sampler2D texture_sampler;

void main()
{
    mediump vec2 uv = var_texcoord0;
    mediump float mask = texture(texture_sampler, uv).a;
    mediump vec2 tilt = var_color.rg * 2.0 - 1.0;

    // мягкое пятно света едет за наклоном
    mediump vec2 d = (uv - vec2(0.5 + 0.45 * tilt.x, 0.5 + 0.45 * tilt.y)) * vec2(1.0, 1.35);
    mediump float spot = exp(-dot(d, d) * 7.0);

    // узкая косая полоса
    mediump float line = uv.x * 0.8 + uv.y * 0.55;
    mediump float band = exp(-pow((line - (0.68 + tilt.x * 0.7 + tilt.y * 0.3)) * 7.0, 2.0));

    // радуга: полосы сдвигаются от наклона
    mediump float h = line * 3.0 + tilt.x * 1.2 - tilt.y * 0.8;
    mediump vec3 rainbow = 0.55 + 0.45 * cos(6.2831 * (h + vec3(0.0, 0.33, 0.67)));
    mediump float glint = 0.35 + 0.65 * band;

    mediump vec3 plain = vec3(1.0, 0.97, 0.88) * (spot * 0.55 + band * 0.5);
    mediump vec3 holo = rainbow * glint * 0.6 + plain * 0.7;
    mediump vec3 c = mix(plain, holo, var_color.b) * var_color.a * mask;
    // свет складывается с картой: альфа 0 при умноженном цвете
    out_fragColor = vec4(c, 0.0);
}
