"""The stars of the night flight: writes models/stars.json, which scripts/night.gd draws and
scripts/almanac.gd measures from.

    python tools/stars.py [the catalogue, if you have it]

Positions, brightness and colour are from the Yale Bright Star Catalogue, 5th edition (Hoffleit and
Warren, 1991). It gives them for the year 2000. By then the earth's axis had swung round by more than
half a degree since 1944, which would put a navigator 40 miles out, so they are turned back here. Needs
only Python. Import the project again afterwards."""
import gzip
import json
import math
import pathlib
import sys
import urllib.request

CATALOGUE = "http://tdc-www.harvard.edu/catalogs/ybsc5.gz"
YEAR = 1944.3
FAINTEST = 5.5      # about what shows beside a moon as bright as that night's
OUT = pathlib.Path(__file__).resolve().parent.parent / "models" / "stars.json"


def rows(text):
    """Right ascension and declination in degrees, their motion in degrees a year, magnitude and colour."""
    for line in text.split("\n"):
        try:
            ra = 15 * (int(line[75:77]) + int(line[77:79]) / 60 + float(line[79:83]) / 3600)
            dec = int(line[84:86]) + int(line[86:88]) / 60 + int(line[88:90]) / 3600
            bright = float(line[102:107])
        except ValueError:      # a nova or a cluster, which the catalogue has kept a number for
            continue
        number = lambda a, b: float(line[a:b]) if line[a:b].strip() else 0.0
        dec = -dec if line[83] == "-" else dec
        move = number(148, 154) / 3600 / max(math.cos(math.radians(dec)), 1e-6), number(154, 160) / 3600
        yield ra, dec, move, bright, number(109, 114)


def turned(ra, dec, year):
    """From the pole and equinox of 2000 to those of another year (Lieske, 1977)."""
    t = (year - 2000) / 100
    zeta = math.radians((2306.2181 * t + 0.30188 * t * t) / 3600)
    z = math.radians((2306.2181 * t + 1.09468 * t * t) / 3600)
    theta = math.radians((2004.3109 * t - 0.42665 * t * t) / 3600)
    a, d = math.radians(ra) + zeta, math.radians(dec)
    x = math.cos(theta) * math.cos(d) * math.cos(a) - math.sin(theta) * math.sin(d)
    y = math.cos(d) * math.sin(a)
    up = math.sin(theta) * math.cos(d) * math.cos(a) + math.cos(theta) * math.sin(d)
    return math.degrees(math.atan2(y, x) + z) % 360, math.degrees(math.asin(max(-1, min(1, up))))


def main():
    raw = pathlib.Path(sys.argv[1]).read_bytes() if len(sys.argv) > 1 else urllib.request.urlopen(CATALOGUE, timeout=60).read()
    text = (gzip.decompress(raw) if raw[:2] == b"\x1f\x8b" else raw).decode("latin-1")
    stars = []
    for ra, dec, move, bright, colour in rows(text):
        if bright <= FAINTEST:
            ra, dec = turned(ra + move[0] * (YEAR - 2000), dec + move[1] * (YEAR - 2000), YEAR)
            stars.append([round(ra, 4), round(dec, 4), bright, colour])
    stars.sort(key=lambda s: s[2])
    head = {"about": "Right ascension and declination in degrees for the year given, magnitude, and colour (B-V). Built by tools/stars.py",
            "source": "Yale Bright Star Catalogue, 5th edition (Hoffleit and Warren, 1991)", "year": YEAR}
    lines = ",\n".join(json.dumps(s, separators=(",", ":")) for s in stars)
    OUT.write_text(json.dumps(head)[:-1] + ', "stars": [\n' + lines + "\n]}\n", encoding="utf-8", newline="\n")
    print(f"{len(stars)} stars, {OUT.stat().st_size // 1024} KB, in {OUT}")


if __name__ == "__main__":
    main()
