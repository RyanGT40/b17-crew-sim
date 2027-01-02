shader_type spatial;

// Sea with islands, and the airfield painted on the flat ground.
#include "res://shaders/coast.gdshaderinc"
#include "res://shaders/airfield.gdshaderinc"
#include "res://shaders/storm.gdshaderinc"
#include "res://shaders/banks.gdshaderinc"
global uniform vec4 sea_wind;              // the wind at the surface ahead of the front, and behind it: m/s east, south
uniform sampler2D waves : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam : filter_linear_mipmap, repeat_enable;   // values spread evenly from 0 to 1
uniform vec2 origin_offset = vec2(0.0);    // the floating origin, wrapped to the island pattern's 24 km
uniform vec2 fine_offset = vec2(0.0);      // and to 240 m, which every small pattern below divides into
uniform vec4 wave_offset = vec4(0.0);      // and in each wind's frame, down wind and across: wrapped to 2 km
uniform vec2 field_centre = vec2(1.0e6);   // from the floating origin. There is only one, so this doesn't wrap
uniform vec2 dye_at = vec2(1.0e7);         // and where a ditched crew has put dye in the water

const float WAVE_SLOPE = 0.0193;           // mean square slope, along either axis, of the two wave layers below
const vec3 FOAM = vec3(0.80, 0.82, 0.82);

// Cox and Munk (1954), a clean sea: the mean square slope of the water in a wind of u m/s.
float slope_variance(float u) {
	return 0.003 + 5.12e-3 * u;
}

const float CAP_LIFE = 10.0;   // seconds from a wave breaking to the last of its foam

// Monahan and O'Muircheartaigh (1980): the fraction of the sea covered by whitecaps.
float whitecap_cover(float u) {
	return 3.84e-6 * pow(u, 3.41);
}

// The waves and whitecaps one wind raises, in its own frame so that the crests lie across it.
// Adds its share (weight) of the slope of the water, as a normal map's x and y east and south,
// and of the foam. Every pattern here divides into the 2 km that wave_offset wraps to.
void wind_sea(vec2 ground, vec2 offset, vec2 wind, float t, vec2 dx, vec2 dy, float weight, float resolved, inout vec2 slope, inout float cap) {
	float u = length(wind);
	vec2 a = u > 0.3 ? wind / u : vec2(1.0, 0.0);
	vec2 c = vec2(-a.y, a.x);
	vec2 q = vec2(dot(ground, a), dot(ground, c)) + offset;   // metres down wind and across it
	vec2 qx = vec2(dot(dx, a), dot(dx, c));
	vec2 qy = vec2(dot(dy, a), dot(dy, c));
	// In a breeze the crests are twice as long as the waves are far apart. In a flat calm
	// there is no wind to line them up.
	float across = u < 2.0 ? 1.0 : 0.5;
	float run = t * (1.0 + 0.3 * u);
	vec2 k1 = vec2(1.0, across) / 200.0;
	vec2 k2 = vec2(1.0, across) / 100.0;
	// Far off, where a pixel can show none of the slope (resolved is 0), it is all roughness, and
	// the waves aren't read.
	if (resolved > 0.0) {
		vec3 n1 = textureGrad(waves, (q - vec2(run, 0.0)) * k1, qx * k1, qy * k1).rgb * 2.0 - 1.0;
		vec3 n2 = textureGrad(waves, (q - vec2(1.5 * run, 0.0)) * k2 + 0.37, qx * k2, qy * k2).rgb * 2.0 - 1.0;
		vec2 s = (n1.xy + 0.6 * n2.xy) * vec2(1.0, across);
		s *= sqrt(resolved * slope_variance(u) / (WAVE_SLOPE * (1.0 + across * across)));
		slope += weight * (a * s.x + c * s.y);
	}
	// Whitecaps in two sizes, in groups, broader across the wind than along it. In a gale the foam
	// is blown out in streaks. Each leaves a fainter patch of foam down wind of it. Below 3 m/s
	// they cover less than a twentieth of one per cent.
	// The waves run on from under the foam: a cap spreads where its wave broke, fades there, and the
	// next breaks somewhere else. The drift meter is lined up on it, so it mustn't slide over the water.
	if (u < 3.0) {
		return;
	}
	float streak = u < 12.0 ? 1.0 : (u < 16.0 ? 2.0 : 4.0);
	vec2 kf = vec2(1.0 / streak, 0.7) / 100.0;
	vec2 f = q * kf;
	float lod = log2(max(length(qx * kf), length(qy * kf)) * 512.0);
	// Once a whitecap is smaller than a pixel, the foam only makes the sea paler, and further off
	// the foam isn't read at all.
	float far = smoothstep(3.0, 5.0, lod);
	float caps = 0.0;
	if (far < 1.0) {
		// The large caps are read four times finer than the pixel, so that they keep their edges.
		// Finer reads stride across the texture and miss the cache. The small ones need more, or
		// in a light wind too few are left.
		float patchy = textureLod(detail, q / 1000.0 + 0.23, 2.0).r;
		float cover = whitecap_cover(u) * (0.35 + 1.3 * patchy);   // averages 1
		// Each patch of sea is at its own point in a cap's life, the big ones half a life from the
		// small. It spreads in the first 15% and shrinks over the rest, and its size averages 1.
		vec2 age = t / CAP_LIFE + 2.0 * patchy + vec2(0.0, 0.5);
		vec2 born = floor(age);
		age -= born;
		vec2 grown = 2.0 * min(age / 0.15, (1.0 - age) / 0.85);
		vec2 f1 = f + fract(born.x * vec2(0.618034, 0.754878));
		vec2 f2 = f * 2.5 + 0.41 + fract(born.y * vec2(0.569840, 0.381966));
		float big = textureLod(foam, f1, max(lod - 2.0, 0.0)).r;
		float small = textureLod(foam, f2, max(lod - 2.7, 0.0)).r;
		float trail = textureLod(foam, f1 + vec2(0.012, 0.0), max(lod - 2.0, 0.0)).r;
		// Foam where an evenly spread value is above 1 - x covers x of the sea. Two sizes, each with
		// half as much, overlap a little: together they cover what was asked.
		vec2 half_each = (1.0 - sqrt(max(1.0 - cover, 0.0))) * grown;
		vec2 edge = 1.0 - 2.0 * half_each - 1.0e-4;
		caps = max(smoothstep(edge.x, 1.0, big), smoothstep(edge.y, 1.0, small));
		caps = max(caps, 0.3 * smoothstep(1.0 - 3.0 * cover * grown.x - 1.0e-4, 1.0 - cover * grown.x, trail));
	}
	cap += weight * mix(caps, 1.2 * whitecap_cover(u), far);
}

void fragment() {
	// Where does this pixel's line of sight meet the ground? Asked of the camera, not interpolated
	// from the corners of the sheet: over tens of kilometres that is wrong by half a metre, by a
	// different amount whenever the sheet follows the bomber, and the runway shook.
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * (v.xyz / v.w));
	vec2 from_eye = ray.xz * (CAMERA_POSITION_WORLD.y / max(-ray.y, 1.0e-5));
	float away = length(vec3(from_eye, CAMERA_POSITION_WORLD.y));
	vec2 ground = CAMERA_POSITION_WORLD.xz + from_eye;
	vec2 dx = dFdx(from_eye);
	vec2 dy = dFdy(from_eye);
	LIGHT_VERTEX = (VIEW_MATRIX * vec4(ground.x, 0.0, ground.y, 1.0)).xyz;

	vec2 p = ground + origin_offset;
	vec2 s = ground + fine_offset;
	float h = island_height(p) - sunk(ground);
	float lvl = ISLAND_LEVEL;
	float deep_in = storm_depth(from_eye);     // the front, over this spot and not over the eye
	// A pond inside an island has no room for the wind to raise waves. The islands' texture is
	// 1024 texels over 24 km, so mip 4.4 is the height averaged over about 500 m: high all round
	// a pond, low out at sea.
	float open_water = 1.0;
	if (h > lvl - 0.06 && away < 9000.0) {
		open_water = 1.0 - smoothstep(lvl - 0.02, lvl + 0.01, textureLod(islands, p / 24000.0, 4.4).r);
	}
	float wet = smoothstep(0.45, 0.9, deep_in);
	vec2 wind = mix(sea_wind.xy, sea_wind.zw, deep_in);

	// A temperate sea: green over the sand near the shore, not tropical turquoise.
	vec3 deep = vec3(0.02, 0.13, 0.27);
	vec3 mid = vec3(0.03, 0.18, 0.27);
	vec3 shallow = vec3(0.045, 0.20, 0.19);
	vec3 col = mix(deep, mid, smoothstep(lvl - 0.25, lvl - 0.08, h));
	col = mix(col, shallow, smoothstep(lvl - 0.07, lvl, h));
	// Not every shore is a beach. In places rock comes down to the water.
	float beach = smoothstep(0.36, 0.56, texture(detail, p / 1700.0 + 0.61).r);
	// Weed grows on rock: beds off the rocky stretches, few off the beaches. Large beds with
	// ragged edges, some thicker than others.
	if (h > lvl - 0.09 && h < lvl - 0.003) {
		float weed = 0.7 * texture(detail, p / 1100.0 + 0.17).r + 0.3 * texture(detail, p / 240.0 + 0.53).r;
		float bed = smoothstep(0.50 + 0.12 * beach, 0.58 + 0.12 * beach, weed);
		bed *= smoothstep(lvl - 0.09, lvl - 0.05, h) * (1.0 - smoothstep(lvl - 0.012, lvl - 0.003, h));
		float thick = 0.6 + 0.3 * texture(detail, p / 400.0 + 0.71).r;
		col = mix(col, vec3(0.02, 0.06, 0.045), thick * bed);   // weed is nearly black from the air
	}

	// The waterline is exactly where the chart and the wheels have it, a pixel wide at any height.
	float land = smoothstep(lvl - fwidth(h), lvl + fwidth(h), h);
	float up = h - lvl;                        // height above the waterline, in the chart's units
	float g = texture(detail, p / 300.0).r;
	vec3 sand = vec3(0.52, 0.46, 0.34);        // dry sand reflects about 40% of daylight
	vec3 rock = vec3(0.40, 0.38, 0.27) * (0.85 + 0.3 * texture(detail, p / 90.0).r);   // with weed on it
	vec3 grass = mix(vec3(0.20, 0.36, 0.13), vec3(0.11, 0.25, 0.08), g);
	float top = mix(0.0015, 0.008, beach);     // where the shore gives way to grass
	vec3 lc = mix(mix(rock, sand, beach), grass, smoothstep(top, top + 0.012, up));
	lc = mix(lc, vec3(0.10, 0.20, 0.07), smoothstep(0.07, 0.14, up) * 0.7);
	// Dark and shiny where the waves wash up, and in runnels and pools low on the beach.
	float damp = 1.0 - smoothstep(0.0015, 0.005, up);
	if (up > 0.0 && up < top + 0.012 && beach > 0.0) {
		float runnel = smoothstep(0.58, 0.70, texture(detail, p / 140.0 + 0.43).r) * (1.0 - smoothstep(0.003, 0.006, up));
		damp = max(damp, runnel * beach);
		// Tufts of marram grass on the upper beach.
		float marram = smoothstep(0.55, 0.75, texture(detail, p / 60.0 + 0.29).r) * smoothstep(0.004, 0.007, up) * beach;
		lc = mix(lc, vec3(0.24, 0.30, 0.15), 0.6 * marram * (1.0 - smoothstep(top, top + 0.012, up)));
	}
	lc *= 1.0 - 0.55 * damp;
	// Close up the land needs something finer than the noise drawn from cruise height.
	float near = 1.0 - smoothstep(250.0, 1800.0, away);
	float blades = textureGrad(detail, s / 16.0, dx / 16.0, dy / 16.0).r * 0.6 + textureGrad(detail, s / 4.0, dx / 4.0, dy / 4.0).r * 0.4;
	lc *= mix(1.0, 0.62 + 0.76 * blades, near);

	// Waves and whitecaps. The slopes a pixel can show are drawn as waves, the rest is roughness,
	// so together they spread the sun's glitter as Cox and Munk measured.
	float lod = log2(max(length(dx), length(dy)) * 512.0 / 200.0);
	float resolved = 0.4 * (1.0 - smoothstep(2.0, 4.5, lod));
	vec2 slope = vec2(0.0);
	float cap = 0.0;
	if (deep_in < 1.0) {
		wind_sea(ground, wave_offset.xy, sea_wind.xy * open_water, TIME, dx, dy, 1.0 - deep_in, resolved, slope, cap);
	}
	if (deep_in > 0.0) {
		wind_sea(ground, wave_offset.zw, sea_wind.zw * open_water, TIME, dx, dy, deep_in, resolved, slope, cap);
	}
	if (deep_in > 0.0) {
		// Under the front the light is grey.
		col = mix(col, vec3(dot(col, vec3(0.3, 0.5, 0.2))) * vec3(0.92, 1.03, 1.0), 0.55 * deep_in);
	}

	// Surf: waves break where the wind drives them onto a shore. A wash of foam at the edge,
	// and lines of breakers rolling in from further out.
	float surf = 0.0;
	float below = -up;
	float u = length(wind);
	if (below > -0.002 && below < 0.035 && away < 7000.0 && u > 3.0) {
		vec2 e = vec2(8.0, 0.0);
		vec2 rise = vec2(island_height(p + e.xy) - island_height(p - e.xy), island_height(p + e.yx) - island_height(p - e.yx));
		float onto = smoothstep(0.15, 0.7, dot(rise, wind) / max(length(rise) * u, 1e-6)) * smoothstep(3.0, 10.0, u);
		float ragged = textureGrad(detail, s / 40.0, dx / 40.0, dy / 40.0).r;
		float roll = fract(below / 0.012 + TIME * 0.1 + 0.3 * ragged);
		float lines = smoothstep(0.35, 0.6, roll) * (1.0 - smoothstep(0.93, 1.0, roll)) * smoothstep(0.2, 0.4, ragged);
		float wash = (1.0 - smoothstep(0.004, 0.009, below)) * smoothstep(0.15, 0.35, ragged);
		surf = onto * max(lines * (1.0 - smoothstep(0.025, 0.035, below)), wash) * (1.0 - land) * open_water;
	}
	col = mix(col, FOAM, max(cap, surf));

	vec2 dye = ground - dye_at;
	if (dot(dye, dye) < 9.0e4) {
		// A slick two hundred metres long, drawn out down wind of the dinghy.
		vec2 drift = mix(sea_wind.xy, sea_wind.zw, storm_depth(dye_at - CAMERA_POSITION_WORLD.xz));
		vec2 along = length(drift) > 0.3 ? normalize(drift) : vec2(0.866, -0.5);
		dye = vec2(dot(dye, along), dot(dye, vec2(-along.y, along.x)));
		float torn = texture(detail, s / 120.0).r - 0.5;
		float slick = 1.0 - smoothstep(0.45, 1.0, length(vec2((dye.x - 75.0) / 125.0, dye.y / (38.0 + 0.10 * dye.x))) + 0.9 * torn);
		col = mix(col, vec3(0.26, 0.74, 0.07), 0.9 * slick);
	}

	vec2 q = field_local(ground - field_centre);
	vec2 w = max(abs(field_local(dx)) + abs(field_local(dy)), vec2(0.01));
	float mown = field_box(q, vec2(0.0), vec2(1120.0, 400.0));
	vec2 drain = vec2(0.0);
	// Only the mown ground pays for what follows: everything in it is exactly nothing further out.
	if (mown < 30.0) {
		// Mown in stripes, and patchy, as wartime photographs of airfields show it.
		float clump = textureGrad(detail, s / 170.0, dx / 170.0, dy / 170.0).r;
		vec3 lawn = vec3(0.23, 0.36, 0.13) * (0.94 + 0.06 * marks(q.y + 6.0, 24.0, 12.0, w.y)) * (0.78 + 0.44 * clump) * mix(1.0, 0.7 + 0.6 * blades, near);
		lc = mix(lawn, lc, smoothstep(-15.0, 15.0, mown));
		// Worn ground along the taxiway, the apron and the hangars' aprons, and tracks worn across the
		// grass by vehicles going to and fro: the turf is gone and the sandy soil shows (field.gd).
		float edge = field_worn_edge(q);
		float track = field_tracks(q, w);
		if (edge < 12.0 || track > 0.0) {
			float soil = textureGrad(detail, s / 9.0, dx / 9.0, dy / 9.0).r;
			float reach = mix(4.0, 12.0, smoothstep(0.3, 0.75, textureGrad(detail, s / 45.0 + 0.37, dx / 45.0, dy / 45.0).r));
			float worn = (1.0 - smoothstep(0.5 * reach, reach, edge)) * (0.55 + 0.45 * soil);
			lc = mix(lc, mix(vec3(0.43, 0.38, 0.26), vec3(0.31, 0.32, 0.18), soil), worn);
			lc = mix(lc, vec3(0.35, 0.31, 0.21) * (0.9 + 0.2 * soil), 0.85 * track);
		}
		// The drain along each edge of the runway: porous tarmac, and the gratings of its catch pits.
		drain = field_drain(q, w);
		if (drain.x > 0.0) {
			vec3 tar = vec3(0.085, 0.084, 0.078) * (0.85 + 0.3 * textureGrad(detail, s / 3.0, dx / 3.0, dy / 3.0).r) * (1.0 - 0.3 * wet);
			lc = mix(mix(lc, tar, drain.x), vec3(0.028, 0.028, 0.027), drain.y);
		}
	}
	// White boards along both edges, painted where field.gd stands real ones up close by.
	lc = mix(lc, vec3(0.80, 0.79, 0.74), marks(q.x + RUNWAY_HALF, RUNWAY_HALF / 18.0, 1.6, w.x) * band(abs(q.y) - 26.0, 0.4, w.y) * band(q.x, RUNWAY_HALF + 1.0, w.x));
	float paving = field_paving(q, w);
	if (paving > 0.0) {
		vec3 bay = vec3(0.44, 0.43, 0.40) * (0.86 + 0.28 * textureGrad(detail, s / 60.0, dx / 60.0, dy / 60.0).r);
		bay *= 0.93 + 0.14 * textureGrad(detail, s / 5.0, dx / 5.0, dy / 5.0).r;
		// Poured in bays six metres across, with tar in the joints.
		bay *= 1.0 - 0.45 * max(marks(q.x + 3.0, 6.0, 0.13, w.x), marks(q.y + 3.0, 6.0, 0.13, w.y));
		// Rubber where they touch down.
		float used = exp(-pow((abs(q.x) - 640.0) / 170.0, 2.0)) * exp(-pow(q.y / 7.5, 2.0));
		bay *= 1.0 - 0.45 * used * (0.55 + 0.45 * texture(detail, vec2(q.x / 90.0, q.y / 3.0)).r);
		bay = mix(bay, vec3(0.80, 0.79, 0.74), 0.85 * field_paint(q, w));
		bay *= 1.0 - 0.42 * wet;
		lc = mix(lc, bay, paving);
	}
	float mown_land = 1.0 - smoothstep(-15.0, 15.0, mown);
	damp *= 1.0 - mown_land;
	land = max(land, mown_land);
	lc = mix(lc, vec3(dot(lc, vec3(0.3, 0.55, 0.15))), 0.35 * deep_in) * (1.0 - 0.3 * deep_in);
	ALBEDO = mix(col, lc, land);
	// Rain makes the concrete shine, more so where it stands.
	float sheen = wet * max(paving, drain.x);
	float pool = smoothstep(0.25, 0.85, 0.6 * texture(detail, s / 120.0).r + 0.4 * texture(detail, s / 30.0).r);
	float alpha = 1.24 * sqrt(slope_variance(u) * (1.0 - resolved));   // GGX with the same spread as Cox and Munk's slopes
	float water = mix(sqrt(alpha), 0.9, max(cap, surf));
	float ground_rough = mix(mix(0.95, 0.55, damp), 0.42 - 0.16 * pool, sheen);
	ROUGHNESS = mix(water, ground_rough, land);
	SPECULAR = mix(0.35 * (1.0 - max(cap, surf)), mix(0.2 + 0.15 * damp, 0.3 + 0.08 * pool, sheen), land);   // water reflects 2% head on
	slope *= 1.0 - land;
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(vec3(slope.x, 1.0, slope.y)));

	// Under the cloud there is no sun, and beyond the edge of the rain not much shows at all.
	float shade = smoothstep(-300.0, 1700.0, storm_behind(from_eye)) - smoothstep(-300.0, 1700.0, storm_edge.z);
	float veil = storm_veil(from_eye, away);
	float shadow = 0.0;
	if (away < 24000.0 && deep_in < 0.1) {
		shadow = bank_shade(from_eye) * (1.0 - smoothstep(14500.0, 24000.0, away));
		shadow *= 1.0 - smoothstep(-1500.0, 200.0, storm_behind(from_eye));
	}
	ALBEDO *= (1.0 - 0.6 * max(shade, 0.0)) * (1.0 - veil) * mix(vec3(1.0), vec3(0.46, 0.54, 0.62), shadow);
	SPECULAR *= (1.0 - veil) * (1.0 - 0.72 * shadow);
	EMISSION = storm_light.rgb * veil;
	// The camera clips the ocean at 42 km. Lose its edge in the colour of the sky just above it
	// before then. Not through FOG: writing that turns the engine's own fog off for the sea.
	if (away > 24000.0 && storm_edge.z < -1e8) {
		float scatter = pow(max(0.0, dot(solar.xyz, ray)), 6.0);
		float low = sunset(solar.y);
		vec3 mist = horizon_haze(scatter, low) * (1.0 - 0.24 * low) + 0.18 * scatter * sky_light;
		float far = smoothstep(24000.0, 40000.0, away);
		ALBEDO *= 1.0 - far;
		SPECULAR *= 1.0 - far;
		EMISSION = mix(EMISSION, mist, far);
	}
}
