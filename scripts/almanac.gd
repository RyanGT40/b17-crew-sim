extends RefCounted
## The sky over one night, 13 April 1944, as an air almanac and a book of sight reduction tables give
## it to the navigator: where a star stands from any place at any time. night.gd draws the stars from
## the same figures, as they are seen from wherever the aircraft really is, and the difference between
## the two is all that a sight says.
##
## Times are seconds after midnight, Greenwich. Places are metres east and south of departure, as on
## the chart, or latitude and longitude in degrees with north and east positive.
const HOME := Vector2(50, -20)        # the exercise's departure point, in the open Atlantic
const DEGREE := 111120.0              # metres of latitude, sixty nautical miles
const ARIES := 201.0544               # Greenwich hour angle of the First Point of Aries at midnight
const SPIN := 360.98564737 / 86400.0  # degrees a second. The stars gain four minutes a day on the clock
const LOWEST := 10.0                  # nearer the horizon than this, a star is too low to trust

## Right ascension and declination in degrees: the year's positions for the stars the American Air
## Almanac of 1944 listed, under the names it used. Left out are those that don't rise that night.
const STARS := {
	"ALIOTH": Vector2(192.900, 56.264), "ALPHARD": Vector2(141.211, -8.418), "ALPHECCA": Vector2(233.083, 26.900),
	"ALTAIR": Vector2(297.012, 8.717), "ANTARES": Vector2(246.497, -26.309), "ARCTURUS": Vector2(213.281, 19.472),
	"CAPELLA": Vector2(78.132, 45.944), "CAPH": Vector2(1.548, 58.843), "DENEB": Vector2(309.879, 45.075),
	"DENEBOLA": Vector2(176.555, 14.884), "DSCHUBBA": Vector2(239.259, -22.465), "DUBHE": Vector2(165.079, 62.055),
	"ETAMIN": Vector2(268.830, 51.491), "KOCHAB": Vector2(222.727, 74.383), "MARFAK": Vector2(50.071, 49.663),
	"MIZAR": Vector2(200.425, 55.212), "POLARIS": Vector2(26.004, 88.998), "POLLUX": Vector2(115.472, 28.163),
	"RASALAGUE": Vector2(263.086, 12.598), "REGULUS": Vector2(151.351, 12.240), "RUCHBAH": Vector2(20.538, 59.947),
	"SABIK": Vector2(256.794, -15.657), "SPICA": Vector2(200.565, -10.871), "VEGA": Vector2(278.762, 38.727),
}
## The planets hardly move among the stars in a night. They look like stars, and aren't on a star chart.
const PLANETS := {"JUPITER": Vector2(139.817, 16.735), "MARS": Vector2(98.935, 25.101)}
const SUN := Vector2(21.297, 8.951)   # below the horizon all night. It lights the moon
## The moon at 0200, and how far it goes in an hour.
const MOON := Vector2(253.176, -18.729)
const MOON_MOVES := Vector2(0.568, -0.093)


static var _all := []


## Every star that shows, brightest first: right ascension, declination, magnitude and colour (tools/stars.py).
static func catalogue() -> Array:
	if _all.is_empty():
		_all = load("res://models/stars.json").data.stars
	return _all


## Every body the navigator can look up, in the order the log numbers them.
static func names() -> Array:
	return STARS.keys() + PLANETS.keys()


static func celestial(body: String, t := 0.0) -> Vector2:
	if body == "MOON":
		return MOON + MOON_MOVES * (t / 3600.0 - 2.0)
	return STARS[body] if STARS.has(body) else PLANETS[body] if PLANETS.has(body) else SUN


static func place(at: Vector2) -> Vector2:
	return HOME + Vector2(-at.y, at.x / cos(deg_to_rad(HOME.x))) / DEGREE


static func ground(where: Vector2) -> Vector2:
	return Vector2((where.y - HOME.y) * cos(deg_to_rad(HOME.x)), HOME.x - where.x) * DEGREE


## The way to a point in the sky, against the stars: y to the pole, x to the First Point of Aries.
static func way(ra: float, dec: float) -> Vector3:
	var a := deg_to_rad(ra)
	var d := deg_to_rad(dec)
	return Vector3(cos(d) * cos(a), sin(d), -cos(d) * sin(a))


static func toward(body: String, t := 0.0) -> Vector3:
	var c := celestial(body, t)
	return way(c.x, c.y)


## How the whole sky is turned, as seen from a place on the chart: from the stars' own axes to the
## game's, where x is east, y up and z south.
static func frame(at: Vector2, t: float) -> Basis:
	var here := place(at)
	var up := deg_to_rad(here.x)
	var meridian := fposmod(ARIES + SPIN * t + here.y, 360.0)
	return Basis(Vector3(0, cos(up), sin(up)), Vector3(0, sin(up), -cos(up)), Vector3(-1, 0, 0)) * Basis(Vector3.UP, -deg_to_rad(meridian))


## What the tables give for a star seen from a place on the chart: its height above the horizon, and
## its true bearing, in degrees. Worked in double precision, where a vector's parts are only single.
static func sight(body: String, at: Vector2, t: float) -> Vector2:
	var c := celestial(body, t)
	var here := place(at)
	var hour := deg_to_rad(ARIES + SPIN * t + here.y - c.x)
	var lat := deg_to_rad(here.x)
	var dec := deg_to_rad(c.y)
	var up := sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos(hour)
	var north := cos(lat) * sin(dec) - sin(lat) * cos(dec) * cos(hour)
	var east := -cos(dec) * sin(hour)
	return Vector2(rad_to_deg(atan2(up, sqrt(north * north + east * east))), fposmod(rad_to_deg(atan2(east, north)), 360.0))


## The height and true bearing of a way to look, x east, y up and z south.
static func seen(way: Vector3) -> Vector2:
	return Vector2(rad_to_deg(atan2(way.y, Vector2(way.x, way.z).length())), fposmod(rad_to_deg(atan2(way.x, -way.z)), 360.0))


## Degrees and minutes, the way a sextant's counter and the almanac put it.
static func angle(minutes: int) -> String:
	return "%d° %02d'" % [minutes / 60, minutes % 60]
