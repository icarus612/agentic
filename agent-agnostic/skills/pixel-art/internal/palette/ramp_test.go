package palette

import "testing"

func availableShades(r Ramp) []Shade {
	var out []Shade
	for i, ok := range r.Available {
		if ok {
			out = append(out, Shade(i))
		}
	}
	return out
}

func TestRampConstants(t *testing.T) {
	if DefaultStep != 0.12 || MinStep != 0.04 || MaxStep != 0.20 {
		t.Errorf("step constants = %v %v %v", DefaultStep, MinStep, MaxStep)
	}
	if DefaultHueShift != 6.0 || MaxHueShift != 20.0 {
		t.Errorf("hue constants = %v %v", DefaultHueShift, MaxHueShift)
	}
}

func TestGenerateRampGrid(t *testing.T) {
	for _, base := range grid64() {
		r, err := GenerateRamp(base, DefaultStep, DefaultHueShift)
		if err != nil {
			t.Fatalf("%s: %v", base.Hex(), err)
		}
		if !r.Available[Base] || r.Shades[Base] != base {
			t.Errorf("%s: base shade = %s (available %v)", base.Hex(), r.Shades[Base].Hex(), r.Available[Base])
		}
		seen := map[Color]Shade{}
		prevL := -1.0
		for i, ok := range r.Available {
			if !ok {
				if r.Shades[i] != (Color{}) {
					t.Errorf("%s: unavailable %s is %s, want zero Color", base.Hex(), Shade(i), r.Shades[i].Hex())
				}
				continue
			}
			c := r.Shades[i]
			if other, dup := seen[c]; dup {
				t.Errorf("%s: %s and %s are both %s", base.Hex(), other, Shade(i), c.Hex())
			}
			seen[c] = Shade(i)
			l := ToOKLab(c).L
			if l <= prevL {
				t.Errorf("%s: L not strictly increasing at %s (%.4f after %.4f)", base.Hex(), Shade(i), l, prevL)
			}
			prevL = l
		}
		l0 := ToOKLab(base).L
		if l0 >= 0.18 && l0 <= 0.88 {
			for i, ok := range r.Available {
				if !ok {
					t.Errorf("%s (L0 %.3f): %s unavailable at default step", base.Hex(), l0, Shade(i))
				}
			}
		}
	}
}

func TestGenerateRampBlackAndWhite(t *testing.T) {
	tests := []struct {
		name string
		base Color
		want []Shade
	}{
		{"black", Color{0, 0, 0}, []Shade{Base, Light, Lighter}},
		{"white", Color{255, 255, 255}, []Shade{Darker, Dark, Base}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			r, err := GenerateRamp(tt.base, DefaultStep, DefaultHueShift)
			if err != nil {
				t.Fatal(err)
			}
			got := availableShades(r)
			if len(got) != len(tt.want) {
				t.Fatalf("available = %v, want %v", got, tt.want)
			}
			for i := range got {
				if got[i] != tt.want[i] {
					t.Fatalf("available = %v, want %v", got, tt.want)
				}
			}
			if r.Shades[Base] != tt.base {
				t.Errorf("base = %s", r.Shades[Base].Hex())
			}
		})
	}
}

func TestGenerateRampLightnessTargets(t *testing.T) {
	base := Color{0xc0, 0x39, 0x2b}
	l0 := ToOKLab(base).L
	for _, step := range []float64{0.06, 0.12} {
		r, err := GenerateRamp(base, step, 0)
		if err != nil {
			t.Fatal(err)
		}
		targets := map[Shade]float64{Darker: l0 - 2*step, Dark: l0 - step, Light: l0 + step, Lighter: l0 + 2*step}
		for s, want := range targets {
			if !r.Available[s] {
				t.Errorf("step %.2f: %s unavailable", step, s)
				continue
			}
			if got := ToOKLab(r.Shades[s]).L; !near(got, want, 0.01) {
				t.Errorf("step %.2f: %s L = %.4f, want %.4f", step, s, got, want)
			}
		}
	}
}

func TestGenerateRampHueDirection(t *testing.T) {
	bases := []Color{{0xc0, 0x39, 0x2b}, {0x2e, 0xa0, 0x4a}, {0xd0, 0x70, 0xa0}}
	for _, base := range bases {
		t.Run(base.Hex(), func(t *testing.T) {
			r, err := GenerateRamp(base, DefaultStep, MaxHueShift)
			if err != nil {
				t.Fatal(err)
			}
			h0 := ToOKLCH(base).H
			for _, s := range []Shade{Darker, Dark} {
				if !r.Available[s] {
					t.Fatalf("%s unavailable", s)
				}
			}
			for _, s := range []Shade{Light, Lighter} {
				if !r.Available[s] {
					t.Fatalf("%s unavailable", s)
				}
			}
			dDark := hueDistance(ToOKLCH(r.Shades[Dark]).H, 265)
			dDarker := hueDistance(ToOKLCH(r.Shades[Darker]).H, 265)
			if base0 := hueDistance(h0, 265); !(dDark < base0 && dDarker < dDark) {
				t.Errorf("toward 265: base %.1f, dark %.1f, darker %.1f", base0, dDark, dDarker)
			}
			dLight := hueDistance(ToOKLCH(r.Shades[Light]).H, 85)
			dLighter := hueDistance(ToOKLCH(r.Shades[Lighter]).H, 85)
			if base0 := hueDistance(h0, 85); !(dLight < base0 && dLighter < dLight) {
				t.Errorf("toward 85: base %.1f, light %.1f, lighter %.1f", base0, dLight, dLighter)
			}
		})
	}
}

func TestGenerateRampHueNeverPastTarget(t *testing.T) {
	base := Color{0x3a, 0x4a, 0xd0}
	h0 := ToOKLCH(base).H
	if hueDistance(h0, 265) > 20 {
		t.Skipf("base hue %.1f not near 265", h0)
	}
	r, err := GenerateRamp(base, DefaultStep, MaxHueShift)
	if err != nil {
		t.Fatal(err)
	}
	for _, s := range []Shade{Dark, Darker} {
		if r.Available[s] && hueDistance(ToOKLCH(r.Shades[s]).H, 265) > hueDistance(h0, 265)+2 {
			t.Errorf("%s hue %.1f moved away from 265", s, ToOKLCH(r.Shades[s]).H)
		}
	}
}

func TestGenerateRampGrayHasNoHueShift(t *testing.T) {
	for _, base := range []Color{{128, 128, 128}, {100, 101, 100}, {170, 170, 170}} {
		r, err := GenerateRamp(base, DefaultStep, MaxHueShift)
		if err != nil {
			t.Fatal(err)
		}
		for i, ok := range r.Available {
			if !ok {
				continue
			}
			if c := ToOKLCH(r.Shades[i]).C; c >= 0.02 {
				t.Errorf("%s: %s chroma %.3f, want a near-gray shade", base.Hex(), Shade(i), c)
			}
		}
	}
}

func TestGenerateRampZeroHueShiftKeepsHue(t *testing.T) {
	for _, base := range []Color{{0xc0, 0x39, 0x2b}, {0x2e, 0xa0, 0x4a}, {0x40, 0x60, 0xd0}} {
		r, err := GenerateRamp(base, DefaultStep, 0)
		if err != nil {
			t.Fatal(err)
		}
		h0 := ToOKLCH(base).H
		for i, ok := range r.Available {
			if !ok || Shade(i) == Base {
				continue
			}
			if d := hueDistance(ToOKLCH(r.Shades[i]).H, h0); d > 4 {
				t.Errorf("%s: %s hue %.1f vs base %.1f (off %.1f)", base.Hex(), Shade(i), ToOKLCH(r.Shades[i]).H, h0, d)
			}
		}
	}
}

func TestGenerateRampRejectsOutOfRange(t *testing.T) {
	tests := []struct {
		name      string
		step, hue float64
		wantErr   bool
	}{
		{"step below min", 0.039, 6, true},
		{"step above max", 0.201, 6, true},
		{"step zero", 0, 6, true},
		{"step negative", -0.1, 6, true},
		{"hue negative", 0.12, -0.5, true},
		{"hue above max", 0.12, 20.5, true},
		{"min step ok", 0.04, 6, false},
		{"max step ok", 0.20, 6, false},
		{"hue zero ok", 0.12, 0, false},
		{"hue max ok", 0.12, 20, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, err := GenerateRamp(Color{0x80, 0x40, 0x40}, tt.step, tt.hue)
			if (err != nil) != tt.wantErr {
				t.Errorf("err = %v, wantErr %v", err, tt.wantErr)
			}
		})
	}
}

func TestGenerateRampDeterministic(t *testing.T) {
	for _, base := range grid64() {
		a, errA := GenerateRamp(base, 0.1, 9)
		b, errB := GenerateRamp(base, 0.1, 9)
		if errA != nil || errB != nil {
			t.Fatalf("%s: %v %v", base.Hex(), errA, errB)
		}
		if a != b {
			t.Fatalf("%s: ramps differ between calls", base.Hex())
		}
	}
}

func TestGenerateRampStepRangeStaysDistinctAndOrdered(t *testing.T) {
	base := Color{0x5a, 0x69, 0x88}
	for _, step := range []float64{0.04, 0.08, 0.12, 0.16, 0.20} {
		r, err := GenerateRamp(base, step, DefaultHueShift)
		if err != nil {
			t.Fatal(err)
		}
		seen := map[Color]bool{}
		prevL := -1.0
		for i, ok := range r.Available {
			if !ok {
				continue
			}
			if seen[r.Shades[i]] {
				t.Errorf("step %.2f: duplicate %s", step, r.Shades[i].Hex())
			}
			seen[r.Shades[i]] = true
			l := ToOKLab(r.Shades[i]).L
			if l <= prevL {
				t.Errorf("step %.2f: L not increasing at %s", step, Shade(i))
			}
			prevL = l
		}
	}
}
