package palette

import (
	"math"
	"testing"
)

func gridColors(levels []uint8) []Color {
	var out []Color
	for _, r := range levels {
		for _, g := range levels {
			for _, b := range levels {
				out = append(out, Color{r, g, b})
			}
		}
	}
	return out
}

func grid64() []Color {
	return gridColors([]uint8{0, 85, 170, 255})
}

func grid4096() []Color {
	levels := make([]uint8, 16)
	for i := range levels {
		levels[i] = uint8(i * 17)
	}
	return gridColors(levels)
}

func near(got, want, tol float64) bool {
	return math.Abs(got-want) <= tol
}

func hueDistance(a, b float64) float64 {
	d := math.Mod(math.Abs(a-b), 360)
	if d > 180 {
		d = 360 - d
	}
	return d
}

func TestToOKLCHReferenceColors(t *testing.T) {
	tests := []struct {
		name        string
		color       Color
		l, c, h     float64
		lTol, cTol  float64
		hTol        float64
		checkHueToo bool
	}{
		{"white", Color{255, 255, 255}, 1.0, 0.0, 0, 0.001, 0.001, 0, false},
		{"black", Color{0, 0, 0}, 0.0, 0.0, 0, 0.001, 0.001, 0, false},
		{"red", Color{255, 0, 0}, 0.628, 0.258, 29.2, 0.002, 0.002, 0.5, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			lch := ToOKLCH(tt.color)
			if !near(lch.L, tt.l, tt.lTol) {
				t.Errorf("L = %.4f, want %.4f", lch.L, tt.l)
			}
			if !near(lch.C, tt.c, tt.cTol) {
				t.Errorf("C = %.4f, want %.4f", lch.C, tt.c)
			}
			if tt.checkHueToo && !near(lch.H, tt.h, tt.hTol) {
				t.Errorf("H = %.3f, want %.3f", lch.H, tt.h)
			}
		})
	}
}

func TestToOKLabMatchesLCH(t *testing.T) {
	for _, c := range []Color{{255, 0, 0}, {10, 200, 90}, {128, 128, 128}} {
		lab := ToOKLab(c)
		lch := ToOKLCH(c)
		if !near(lab.L, lch.L, 1e-9) {
			t.Errorf("%s: lab L %.6f != lch L %.6f", c.Hex(), lab.L, lch.L)
		}
		if !near(math.Hypot(lab.A, lab.B), lch.C, 1e-9) {
			t.Errorf("%s: chroma mismatch", c.Hex())
		}
	}
}

func TestRoundTrip16LevelGrid(t *testing.T) {
	for _, c := range grid4096() {
		if got := FromOKLab(ToOKLab(c)); got != c {
			t.Fatalf("round trip %s -> %s", c.Hex(), got.Hex())
		}
	}
}

func TestLabLCHRoundTrip(t *testing.T) {
	tests := []OKLab{
		{0.5, 0.1, 0.05},
		{0.7, -0.08, 0.12},
		{0.3, -0.05, -0.1},
		{0.9, 0.04, -0.02},
		{0.5, 0, 0},
	}
	for _, in := range tests {
		lch := LabToLCH(in)
		if lch.H < 0 || lch.H >= 360 {
			t.Errorf("H %.3f outside [0,360) for %+v", lch.H, in)
		}
		out := LCHToLab(lch)
		if !near(out.L, in.L, 1e-9) || !near(out.A, in.A, 1e-9) || !near(out.B, in.B, 1e-9) {
			t.Errorf("round trip %+v -> %+v", in, out)
		}
	}
}

func TestLabToLCHHueQuadrants(t *testing.T) {
	tests := []struct {
		lab OKLab
		hue float64
	}{
		{OKLab{0.5, 0.1, 0}, 0},
		{OKLab{0.5, 0, 0.1}, 90},
		{OKLab{0.5, -0.1, 0}, 180},
		{OKLab{0.5, 0, -0.1}, 270},
	}
	for _, tt := range tests {
		got := LabToLCH(tt.lab)
		if hueDistance(got.H, tt.hue) > 1e-6 {
			t.Errorf("%+v: H = %.4f, want %.1f", tt.lab, got.H, tt.hue)
		}
		if !near(got.C, 0.1, 1e-9) {
			t.Errorf("%+v: C = %.4f", tt.lab, got.C)
		}
	}
}

func TestFromOKLabClampsWithoutGamutMapping(t *testing.T) {
	if got := FromOKLab(OKLab{L: 2, A: 0, B: 0}); got != (Color{255, 255, 255}) {
		t.Errorf("L=2 -> %s, want #ffffff", got.Hex())
	}
	if got := FromOKLab(OKLab{L: -1, A: 0, B: 0}); got != (Color{0, 0, 0}) {
		t.Errorf("L=-1 -> %s, want #000000", got.Hex())
	}
}

func TestInGamut(t *testing.T) {
	tests := []struct {
		name string
		lch  OKLCH
		want bool
	}{
		{"gray", OKLCH{0.5, 0, 0}, true},
		{"red", ToOKLCH(Color{255, 0, 0}), true},
		{"mid chroma", OKLCH{0.6, 0.1, 140}, true},
		{"huge chroma", OKLCH{0.6, 0.5, 140}, false},
		{"light blue huge chroma", OKLCH{0.95, 0.3, 265}, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := InGamut(tt.lch); got != tt.want {
				t.Errorf("InGamut(%+v) = %v, want %v", tt.lch, got, tt.want)
			}
		})
	}
}

func TestGamutMapInGamutIsIdentity(t *testing.T) {
	for _, c := range grid64() {
		if got := GamutMap(ToOKLCH(c)); got != c {
			t.Errorf("GamutMap(ToOKLCH(%s)) = %s", c.Hex(), got.Hex())
		}
	}
}

func TestGamutMapReducesChromaKeepingLightnessAndHue(t *testing.T) {
	in := OKLCH{L: 0.6, C: 0.5, H: 140}
	got := GamutMap(in)
	out := ToOKLCH(got)
	if !near(out.L, in.L, 0.01) {
		t.Errorf("L = %.4f, want about %.2f", out.L, in.L)
	}
	if hueDistance(out.H, in.H) > 3 {
		t.Errorf("H = %.2f, want about %.1f", out.H, in.H)
	}
	if out.C >= in.C {
		t.Errorf("C = %.3f, want reduced below %.2f", out.C, in.C)
	}
	if out.C < 0.05 {
		t.Errorf("C = %.3f, want a still-chromatic result", out.C)
	}
}

func TestDistance(t *testing.T) {
	a := OKLab{0.2, 0.1, -0.1}
	b := OKLab{0.5, -0.2, 0.3}
	want := math.Sqrt(0.3*0.3 + 0.3*0.3 + 0.4*0.4)
	if got := Distance(a, b); !near(got, want, 1e-12) {
		t.Errorf("Distance = %v, want %v", got, want)
	}
	if got := Distance(a, a); got != 0 {
		t.Errorf("Distance(a,a) = %v", got)
	}
	if !near(Distance(a, b), Distance(b, a), 1e-15) {
		t.Error("Distance not symmetric")
	}
}

func TestNearest(t *testing.T) {
	colors := []Color{{0, 0, 0}, {255, 0, 0}, {0, 255, 0}, {0, 0, 255}, {255, 255, 255}}
	tests := []struct {
		name   string
		colors []Color
		target Color
		want   int
	}{
		{"exact first", colors, Color{0, 0, 0}, 0},
		{"exact middle", colors, Color{0, 255, 0}, 2},
		{"exact last", colors, Color{255, 255, 255}, 4},
		{"near red", colors, Color{240, 20, 10}, 1},
		{"near white", colors, Color{250, 250, 245}, 4},
		{"empty", nil, Color{1, 2, 3}, -1},
		{"empty slice", []Color{}, Color{1, 2, 3}, -1},
		{"single", []Color{{9, 9, 9}}, Color{200, 0, 0}, 0},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := Nearest(tt.colors, tt.target); got != tt.want {
				t.Errorf("Nearest = %d, want %d", got, tt.want)
			}
		})
	}
}

func TestNearestTiesPickLowestIndex(t *testing.T) {
	dup := Color{100, 150, 200}
	tests := []struct {
		name   string
		colors []Color
		target Color
		want   int
	}{
		{"duplicates at end", []Color{{0, 0, 0}, dup, {255, 255, 255}, dup}, Color{101, 150, 200}, 1},
		{"duplicates at start", []Color{dup, dup, dup}, Color{0, 0, 0}, 0},
		{"exact duplicate", []Color{{5, 5, 5}, dup, dup}, dup, 1},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := Nearest(tt.colors, tt.target); got != tt.want {
				t.Errorf("Nearest = %d, want %d", got, tt.want)
			}
		})
	}
}

func TestNearestLab(t *testing.T) {
	labs := []OKLab{{0.1, 0, 0}, {0.5, 0.1, 0.1}, {0.5, 0.1, 0.1}, {0.9, 0, 0}}
	tests := []struct {
		name   string
		labs   []OKLab
		target OKLab
		want   int
	}{
		{"closest", labs, OKLab{0.85, 0, 0}, 3},
		{"tie lowest", labs, OKLab{0.5, 0.1, 0.1}, 1},
		{"empty", nil, OKLab{}, -1},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := NearestLab(tt.labs, tt.target); got != tt.want {
				t.Errorf("NearestLab = %d, want %d", got, tt.want)
			}
		})
	}
}

func TestNearestAgreesWithNearestLab(t *testing.T) {
	colors := grid64()
	labs := make([]OKLab, len(colors))
	for i, c := range colors {
		labs[i] = ToOKLab(c)
	}
	for _, target := range []Color{{12, 99, 200}, {240, 240, 10}, {128, 128, 128}} {
		if a, b := Nearest(colors, target), NearestLab(labs, ToOKLab(target)); a != b {
			t.Errorf("%s: Nearest %d != NearestLab %d", target.Hex(), a, b)
		}
	}
}

func TestShadeStringAndParse(t *testing.T) {
	names := []string{"darker", "dark", "base", "light", "lighter"}
	shades := []Shade{Darker, Dark, Base, Light, Lighter}
	for i, s := range shades {
		if int(s) != i {
			t.Errorf("%s has index %d, want %d", names[i], int(s), i)
		}
		if got := s.String(); got != names[i] {
			t.Errorf("String = %q, want %q", got, names[i])
		}
		parsed, ok := ParseShade(names[i])
		if !ok || parsed != s {
			t.Errorf("ParseShade(%q) = %v, %v", names[i], parsed, ok)
		}
	}
	for _, bad := range []string{"", "Dark", "mid", "lightest"} {
		if _, ok := ParseShade(bad); ok {
			t.Errorf("ParseShade(%q) ok, want false", bad)
		}
	}
}
