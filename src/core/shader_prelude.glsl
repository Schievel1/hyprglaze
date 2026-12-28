uniform int iTransparentBackground;
float bgAlpha() { return iTransparentBackground == 1 ? 0.0 : 1.0; }

// Final color for shaders that normally draw over the theme background.
// `effect` is the premultiplied color delta over the background (already
// scaled by the effect coverage) used in transparent mode, `opaque` is the
// complete opaque frame, and `alpha` is the effect coverage in transparent
// mode. Transparent output is premultiplied because the wlr-layer-shell
// surface is composited with premultiplied alpha.
vec4 hyprglazeColor(vec3 effect, vec3 opaque, float alpha) {
    float bga = bgAlpha();
    return vec4(mix(effect, opaque, bga), mix(alpha, 1.0, bga));
}
