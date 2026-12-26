#version 460 core

// The backdrop of the iOS loupe, seen through a pill of clear glass: magnified
// text, bent at the edge, with a bright rim.

#include <flutter/runtime_effect.glsl>

precision highp float;

// Set by the engine: the size of the backdrop in physical pixels.
uniform vec2 u_size;
// All in physical pixels, from the top left of the backdrop.
uniform vec2 u_center;
uniform vec2 u_half_size;
uniform vec2 u_focus;
uniform float u_pixel_ratio;
uniform float u_scale;
uniform float u_opacity;
uniform float u_dark;

// Set by the engine.
uniform sampler2D u_backdrop;

out vec4 frag_color;

vec4 pixel(vec2 position) {
  vec2 uv = clamp(position / u_size, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(u_backdrop, uv);
}

// The engine does not blend the pixels of the backdrop, which shows on
// magnified text.
vec4 backdrop(vec2 position) {
  vec2 corner = floor(position - 0.5) + 0.5;
  vec2 f = position - corner;
  vec4 top = mix(pixel(corner), pixel(corner + vec2(1.0, 0.0)), f.x);
  vec4 bottom = mix(pixel(corner + vec2(0.0, 1.0)), pixel(corner + vec2(1.0)), f.x);
  return mix(top, bottom, f.y);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 p = frag - u_center;

  // Distance to the axis of the pill, whose ends are half circles.
  float radius = u_half_size.y;
  vec2 axis = vec2(clamp(p.x, radius - u_half_size.x, u_half_size.x - radius), 0.0);
  vec2 from_axis = p - axis;
  float len = length(from_axis);
  vec2 normal = len > 0.001 ? from_axis / len : vec2(0.0);
  float inside = radius - len;

  // Glass bends light more and more towards its edge.
  float edge = 1.0 - clamp(inside / (10.0 * u_pixel_ratio), 0.0, 1.0);
  float bend = edge * edge * edge * 12.0 * u_pixel_ratio;
  vec2 focus = u_focus + p / u_scale;
  float spread = edge * edge * 0.8 * u_pixel_ratio;
  vec3 color = vec3(
    backdrop(focus + normal * (bend - spread)).r,
    backdrop(focus + normal * bend).g,
    backdrop(focus + normal * (bend + spread)).b
  );

  // A little light in the glass keeps it apart from the page.
  color = mix(color, vec3(1.0), mix(0.10, 0.07, u_dark));

  // Light comes from the top left, and leaves at the bottom right.
  float facing = abs(dot(normal, normalize(vec2(-0.5, -1.0))));
  float rim = 1.0 - smoothstep(0.4, 1.8, inside / u_pixel_ratio);
  float shade = edge * edge * mix(0.10, 0.04, u_dark);
  color *= 1.0 - shade;
  color = mix(color, vec3(1.0), rim * mix(0.25, 0.85, facing) * mix(1.0, 0.55, u_dark));

  frag_color = vec4(mix(backdrop(frag).rgb, color, u_opacity), 1.0);
}
