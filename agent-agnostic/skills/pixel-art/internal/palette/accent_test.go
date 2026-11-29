package palette

import (
	"math"
	"testing"
)

func TestContrast(t *testing.T) {
	black, white := Color{0, 0, 0}, Color{255, 255, 255}
	if got := Contrast(black, white); !near(got, 1.0, 0.002) {
		t.Errorf("black vs white = %.4f, want 1.0", got)
	}
	if !near(Contrast(black, white), Contrast(white, black), 1e-12) {
		t.Error("Contrast not symmetric")
	}
	for _, c := range grid64() {
		if got := Contrast(c, c); got != 0 {
			t.Errorf("Contrast(%s, itself) = %v", c.Hex(), got)
		}
	}
	a, b := Color{200, 30, 30}, Color{30, 30, 200}
	if got, want := Contrast(a, b), Distance(ToOKLab(a), ToOKLab(b)); !near(got, want, 1e-12) {
		t.Errorf("Contrast = %v, want OKLab distance %v", got, want)
	}
}

func TestMinAccentContrastValue(t *testing.T) {
	if MinAccentContrast != 0.20 {
		t.Errorf("MinAccentContrast = %v", MinAccentContrast)
	}
}

func checkAccents(t *testing.T, main Color) []Accent {
	t.Helper()
	got := SuggestAccents(main)
	if len(got) != 3 {
		t.Fatalf("%s: %d accents, want 3", main.Hex(), len(got))
	}
	seen := map[Color]bool{}
	for i, a := range got {
		if seen[a.Color] {
			t.Errorf("%s: duplicate accent %s", main.Hex(), a.Color.Hex())
		}
		seen[a.Color] = true
		c := Contrast(main, a.Color)
		if c < MinAccentContrast {
			t.Errorf("%s: accent %d (%s) contrast %.4f < %.2f", main.Hex(), i, a.Color.Hex(), c, MinAccentContrast)
		}
		if !near(a.Contrast, c, 1e-9) {
			t.Errorf("%s: accent %d Contrast field %.6f != computed %.6f", main.Hex(), i, a.Contrast, c)
		}
		if a.Color.Hex() == "" || math.IsNaN(a.Contrast) {
			t.Errorf("%s: accent %d malformed", main.Hex(), i)
		}
	}
	return got
}

func TestSuggestAccentsGrid(t *testing.T) {
	for _, main := range grid64() {
		checkAccents(t, main)
	}
}

func TestSuggestAccentsNamedBases(t *testing.T) {
	for _, s := range []string{"#5a6988", "#000055", "#550000", "#ffff55", "#aaffff", "#000000", "#ffffff", "#808080"} {
		main, err := ParseColor(s)
		if err != nil {
			t.Fatal(err)
		}
		t.Run(s, func(t *testing.T) {
			checkAccents(t, main)
		})
	}
}

func TestSuggestAccentsDeterministic(t *testing.T) {
	for _, main := range grid64() {
		a := SuggestAccents(main)
		b := SuggestAccents(main)
		for i := range a {
			if a[i] != b[i] {
				t.Fatalf("%s: accent %d differs between calls", main.Hex(), i)
			}
		}
	}
}

func accentSeeds(main Color) []Color {
	lch := ToOKLCH(main)
	l := 1.10 - lch.L
	if l < 0.10 {
		l = 0.10
	}
	if l > 0.96 {
		l = 0.96
	}
	hues := []float64{lch.H + 180, lch.H + 150, lch.H - 150}
	seeds := make([]Color, len(hues))
	for i, h := range hues {
		h = math.Mod(math.Mod(h, 360)+360, 360)
		seeds[i] = GamutMap(OKLCH{L: l, C: lch.C, H: h})
	}
	return seeds
}

func TestSuggestAccentsFallbackRanForSlateBlue(t *testing.T) {
	main := Color{0x5a, 0x69, 0x88}
	seeds := accentSeeds(main)
	for _, s := range seeds {
		if c := Contrast(main, s); c >= MinAccentContrast {
			t.Fatalf("precondition: seed %s contrast %.3f already passes", s.Hex(), c)
		}
	}
	for i, a := range checkAccents(t, main) {
		for _, s := range seeds {
			if a.Color == s {
				t.Errorf("accent %d is unchanged seed %s; fallback should have run", i, s.Hex())
			}
		}
	}
}

func TestSuggestAccentsPassingSeedUnchanged(t *testing.T) {
	main := Color{255, 0, 0}
	seeds := accentSeeds(main)
	if c := Contrast(main, seeds[0]); c < MinAccentContrast {
		t.Fatalf("precondition: red complement contrast %.3f", c)
	}
	got := checkAccents(t, main)
	if got[0].Color != seeds[0] {
		t.Errorf("complement = %s, want unchanged seed %s", got[0].Color.Hex(), seeds[0].Hex())
	}
}
