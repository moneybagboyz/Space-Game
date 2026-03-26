// VOID DOCTRINE — CRT / scanlines post-process shader.
//
// Apply as a CanvasItem shader on a full-screen ColorRect
// that sits in a CanvasLayer above the game scene.
// The ColorRect material should be set to:
//   BlendMode = Mix   (default)
//   LightMode = Unshaded
//
// Exposed uniforms can be tweaked per-panel via ShaderMaterial.set_shader_parameter().

shader_type canvas_item;

// ── Uniforms ──────────────────────────────────────────────────────────────────

/// Strength of the dark scanline bands (0 = off, 1 = fully black lines).
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.35;

/// How many scanline pairs per 100 pixels of screen height.
uniform float scanline_density : hint_range(1.0, 8.0) = 3.0;

/// Vignette intensity — how dark the screen edges become (0 = off).
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.40;

/// Chromatic aberration offset in UV units (~0.002 is subtle).
uniform float chroma_shift : hint_range(0.0, 0.012) = 0.003;

/// Overall brightness multiplier (keep near 1.0).
uniform float brightness : hint_range(0.5, 1.5) = 1.0;

/// Flicker intensity per frame (0 = no flicker).
uniform float flicker_strength : hint_range(0.0, 0.05) = 0.012;

/// Set to TIME from GDScript each frame to animate flicker/noise.
uniform float time_val = 0.0;


// ── Helpers ───────────────────────────────────────────────────────────────────

float rand(vec2 co) {
	return fract(sin(dot(co, vec2(12.9898, 78.233))) * 43758.5453);
}


// ── Fragment ──────────────────────────────────────────────────────────────────

void fragment() {
	vec2 uv = UV;

	// Chromatic aberration: shift R left, B right along X.
	float shift = chroma_shift;
	float r = texture(TEXTURE, uv + vec2( shift, 0.0)).r;
	float g = texture(TEXTURE, uv              ).g;
	float b = texture(TEXTURE, uv - vec2( shift, 0.0)).b;
	float a = texture(TEXTURE, uv).a;
	vec3 col = vec3(r, g, b);

	// Scanlines: sine-based dark bands.
	float screen_height = 1.0 / TEXTURE_PIXEL_SIZE.y;
	float line = sin(uv.y * screen_height * scanline_density * 3.14159);
	float scan = 1.0 - scanline_strength * (0.5 - 0.5 * line);
	col *= scan;

	// Vignette: darken screen edges.
	vec2 vig_uv  = uv * 2.0 - 1.0;          // remap to [-1, 1]
	float vig    = 1.0 - dot(vig_uv, vig_uv) * 0.5 * vignette_strength;
	col         *= clamp(vig, 0.0, 1.0);

	// Per-frame flicker noise.
	float flicker = 1.0 - flicker_strength * rand(vec2(uv.y, time_val));
	col *= flicker;

	// Brightness.
	col *= brightness;

	COLOR = vec4(col, a);
}
