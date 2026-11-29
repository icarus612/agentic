package quantize_test

import (
	"errors"
	"image"
	"image/color"
	"math"
	"strings"
	"testing"

	"pixelart/internal/palette"
	"pixelart/internal/quantize"
	"pixelart/internal/sprite"
)

func fill(w, h int, f func(x, y int) color.NRGBA) *image.NRGBA {
	img := image.NewNRGBA(image.Rect(0, 0, w, h))
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			img.SetNRGBA(x, y, f(x, y))
		}
	}
	return img
}

func col(c palette.Color) color.NRGBA { return color.NRGBA{c.R, c.G, c.B, 255} }

func gradientImg(w, h int) *image.NRGBA {
	return fill(w, h, func(x, y int) color.NRGBA {
		return color.NRGBA{uint8(x * 255 / w), uint8(y * 255 / h), 128, 255}
	})
}

func noiseImg(w, h int, seed uint32) *image.NRGBA {
	s := seed
	next := func() uint8 {
		s = s*1664525 + 1013904223
		return uint8(s >> 24)
	}
	return fill(w, h, func(x, y int) color.NRGBA { return color.NRGBA{next(), next(), next(), 255} })
}

func multiHueImg(w, h int) *image.NRGBA {
	return fill(w, h, func(x, y int) color.NRGBA {
		l := 0.45 + 0.3*float64(y)/float64(h)
		return col(palette.GamutMap(palette.OKLCH{L: l, C: 0.1, H: float64(x) * 360 / float64(w)}))
	})
}

func halfTransparentImg(w, h int) *image.NRGBA {
	m := multiHueImg(w, h)
	for y := 0; y < h; y++ {
		for x := 0; x < w/2; x++ {
			m.SetNRGBA(x, y, color.NRGBA{})
		}
	}
	return m
}

func hueDiff(a, b float64) float64 {
	d := math.Abs(a - b)
	return math.Min(d, 360-d)
}

var blockHues = [3]float64{30, 150, 260}
var bandLs = [5]float64{0.40, 0.48, 0.56, 0.64, 0.72}

func threeBlocks(t *testing.T, size int) *image.NRGBA {
	t.Helper()
	c1, c2 := size*11/32, size*22/32
	return fill(size, size, func(x, y int) color.NRGBA {
		b := 0
		if x >= c2 {
			b = 2
		} else if x >= c1 {
			b = 1
		}
		lch := palette.OKLCH{L: bandLs[y*5/size], C: 0.08, H: blockHues[b]}
		if !palette.InGamut(lch) {
			t.Fatalf("fixture colour out of gamut: %+v", lch)
		}
		return col(palette.GamutMap(lch))
	})
}

func opts(size int, mode string, colors int) quantize.Options {
	o := quantize.DefaultOptions(size)
	o.Mode = mode
	o.Colors = colors
	return o
}

func mustQuantize(t *testing.T, imgs []image.Image, o quantize.Options) *quantize.Result {
	t.Helper()
	res, err := quantize.Quantize(imgs, o)
	if err != nil {
		t.Fatalf("Quantize: %v", err)
	}
	if v := sprite.Validate(res.Sprite); !v.OK() {
		t.Fatalf("result invalid: %v", v.Problems)
	}
	return res
}

func baseCount(t *testing.T, s *sprite.Sprite) int {
	t.Helper()
	return sprite.Validate(s).BaseCount
}

func one(img image.Image) []image.Image { return []image.Image{img} }

func TestDefaultOptions(t *testing.T) {
	o := quantize.DefaultOptions(32)
	if o.Size != 32 || o.AlphaThreshold != quantize.DefaultAlphaThreshold || o.DurationMS != quantize.DefaultDurationMS {
		t.Fatalf("unexpected defaults: %+v", o)
	}
	if o.Resample != quantize.ResampleBox || o.Dither != quantize.DitherNone || o.Mode != "" {
		t.Fatalf("unexpected defaults: %+v", o)
	}
	if quantize.DefaultAlphaThreshold != 128 || quantize.DefaultDurationMS != 100 {
		t.Fatal("constant values changed")
	}
}

func TestUsageErrors(t *testing.T) {
	good := one(threeBlocks(t, 32))
	bw := palette.Palette{Name: "bw", Colors: []palette.Color{{R: 0, G: 0, B: 0}, {R: 255, G: 255, B: 255}}}
	cases := []struct {
		name   string
		images []image.Image
		mut    func(*quantize.Options)
		want   string
	}{
		{"no images", nil, func(o *quantize.Options) {}, ""},
		{"bad size", good, func(o *quantize.Options) { o.Size = 20 }, ""},
		{"bad mode", good, func(o *quantize.Options) { o.Mode = "x" }, ""},
		{"bad dither", good, func(o *quantize.Options) { o.Dither = "x" }, ""},
		{"bad resample", good, func(o *quantize.Options) { o.Resample = "x" }, ""},
		{"alpha negative", good, func(o *quantize.Options) { o.AlphaThreshold = -1 }, ""},
		{"alpha too big", good, func(o *quantize.Options) { o.AlphaThreshold = 256 }, ""},
		{"duration low", good, func(o *quantize.Options) { o.DurationMS = 19 }, ""},
		{"duration high", good, func(o *quantize.Options) { o.DurationMS = 10001 }, ""},
		{"colors one", good, func(o *quantize.Options) { o.Colors = 1 }, "--colors"},
		{"colors above size", good, func(o *quantize.Options) { o.Size = 16; o.Colors = 17 }, "--colors"},
		{"palette with roles", good, func(o *quantize.Options) { o.Mode = quantize.ModeRoles; o.Palette = &bw }, ""},
		{"roles colors 6", good, func(o *quantize.Options) { o.Mode = quantize.ModeRoles; o.Colors = 6 }, "--mode fixed"},
		{"roles colors 3", good, func(o *quantize.Options) { o.Colors = 3 }, "--mode fixed"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			o := quantize.DefaultOptions(32)
			tc.mut(&o)
			_, err := quantize.Quantize(tc.images, o)
			if !errors.Is(err, quantize.ErrUsage) {
				t.Fatalf("want ErrUsage, got %v", err)
			}
			if tc.want != "" && !strings.Contains(err.Error(), tc.want) {
				t.Fatalf("message %q lacks %q", err.Error(), tc.want)
			}
		})
	}
}

func TestBoundaryOptionsAccepted(t *testing.T) {
	img := one(multiHueImg(32, 32))
	cases := []struct {
		name string
		mut  func(*quantize.Options)
	}{
		{"duration 20", func(o *quantize.Options) { o.DurationMS = 20 }},
		{"duration 10000", func(o *quantize.Options) { o.DurationMS = 10000 }},
		{"alpha 0", func(o *quantize.Options) { o.AlphaThreshold = 0 }},
		{"alpha 255", func(o *quantize.Options) { o.AlphaThreshold = 255 }},
		{"roles budget 20", func(o *quantize.Options) { o.Colors = 20 }},
		{"fixed colors 3", func(o *quantize.Options) { o.Mode = quantize.ModeFixed; o.Colors = 3 }},
		{"empty strings", func(o *quantize.Options) { o.Dither = ""; o.Resample = "" }},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			o := quantize.DefaultOptions(32)
			tc.mut(&o)
			mustQuantize(t, img, o)
		})
	}
}

func TestUnquantizable(t *testing.T) {
	redBlue := fill(32, 32, func(x, y int) color.NRGBA {
		if x < 16 {
			return color.NRGBA{255, 0, 0, 255}
		}
		return color.NRGBA{0, 0, 255, 255}
	})
	blackWhite := fill(32, 32, func(x, y int) color.NRGBA {
		if x < 16 {
			return color.NRGBA{0, 0, 0, 255}
		}
		return color.NRGBA{255, 255, 255, 255}
	})
	clear := image.NewNRGBA(image.Rect(0, 0, 32, 32))
	cases := []struct {
		name string
		img  image.Image
		mode string
		want string
	}{
		{"black and white roles", blackWhite, "", "--mode fixed"},
		{"two hues roles", redBlue, quantize.ModeRoles, "--mode fixed"},
		{"fully transparent roles", clear, quantize.ModeRoles, ""},
		{"fully transparent fixed", clear, quantize.ModeFixed, ""},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := quantize.Quantize(one(tc.img), opts(32, tc.mode, 0))
			if !errors.Is(err, quantize.ErrUnquantizable) {
				t.Fatalf("want ErrUnquantizable, got %v", err)
			}
			if errors.Is(err, quantize.ErrUsage) {
				t.Fatal("must not be a usage error")
			}
			if tc.want != "" && !strings.Contains(err.Error(), tc.want) {
				t.Fatalf("message %q lacks %q", err.Error(), tc.want)
			}
		})
	}
}

func TestBlackWhiteFixed(t *testing.T) {
	img := fill(32, 32, func(x, y int) color.NRGBA {
		if (x/4+y/4)%2 == 0 {
			return color.NRGBA{0, 0, 0, 255}
		}
		return color.NRGBA{255, 255, 255, 255}
	})
	res := mustQuantize(t, one(img), opts(32, quantize.ModeFixed, 0))
	if res.Sprite.Mode != "fixed" || res.Sprite.Roles != nil {
		t.Fatalf("mode %q roles %v", res.Sprite.Mode, res.Sprite.Roles)
	}
	if len(res.Sprite.Colors) != 2 {
		t.Fatalf("want 2 colours, got %+v", res.Sprite.Colors)
	}
	got := []string{res.Sprite.Colors[0].Color, res.Sprite.Colors[1].Color}
	if got[0] != "#000000" || got[1] != "#ffffff" {
		t.Fatalf("got %v", got)
	}
}

func TestSpriteMetadata(t *testing.T) {
	o := opts(32, "", 0)
	o.Name = "hero"
	o.DurationMS = 250
	res := mustQuantize(t, []image.Image{threeBlocks(t, 32), threeBlocks(t, 32)}, o)
	s := res.Sprite
	if s.Name != "hero" || s.Size != 32 || s.Mode != "roles" || s.MaxColors != nil {
		t.Fatalf("metadata: %+v", s)
	}
	if len(s.Frames) != 2 {
		t.Fatalf("frames: %d", len(s.Frames))
	}
	for _, f := range s.Frames {
		if f.DurationMS != 250 || len(f.Rows) != 32 || len(f.Rows[0]) != 32 {
			t.Fatalf("frame: %d rows %d", f.DurationMS, len(f.Rows))
		}
	}
	o.Colors = 10
	o.DurationMS = 0
	s = mustQuantize(t, one(threeBlocks(t, 32)), o).Sprite
	if s.MaxColors == nil || *s.MaxColors != 10 {
		t.Fatalf("MaxColors: %v", s.MaxColors)
	}
	if s.Frames[0].DurationMS != quantize.DefaultDurationMS {
		t.Fatalf("duration %d", s.Frames[0].DurationMS)
	}
}

func TestModeInference(t *testing.T) {
	bw := palette.Palette{Name: "bw", Colors: []palette.Color{{R: 0, G: 0, B: 0}, {R: 255, G: 255, B: 255}}}
	o := quantize.DefaultOptions(32)
	o.Palette = &bw
	if s := mustQuantize(t, one(multiHueImg(32, 32)), o).Sprite; s.Mode != "fixed" {
		t.Fatalf("palette without mode: %q", s.Mode)
	}
	if s := mustQuantize(t, one(multiHueImg(32, 32)), quantize.DefaultOptions(32)).Sprite; s.Mode != "roles" {
		t.Fatalf("no palette: %q", s.Mode)
	}
}

func TestBudgetEnforced(t *testing.T) {
	kinds := []struct {
		name string
		gen  func(size int) []image.Image
	}{
		{"gradient", func(n int) []image.Image { return one(gradientImg(n, n)) }},
		{"noise", func(n int) []image.Image { return one(noiseImg(n, n, 7)) }},
		{"multihue", func(n int) []image.Image { return one(multiHueImg(n, n)) }},
		{"half transparent", func(n int) []image.Image { return one(halfTransparentImg(n, n)) }},
		{"non square wide", func(n int) []image.Image { return one(multiHueImg(n*3/2, n)) }},
		{"non square tall", func(n int) []image.Image { return one(multiHueImg(n, n*3/2)) }},
		{"multi frame", func(n int) []image.Image {
			return []image.Image{multiHueImg(n, n), gradientImg(n, n), noiseImg(n, n, 3)}
		}},
	}
	for _, k := range kinds {
		for _, size := range []int{16, 32, 64} {
			for _, mode := range []string{quantize.ModeRoles, quantize.ModeFixed} {
				for _, colors := range []int{0, 7, 9} {
					name := k.name + "/" + mode
					t.Run(name, func(t *testing.T) {
						budget := colors
						if budget == 0 {
							budget = sprite.DefaultMaxColors(size)
						}
						res := mustQuantize(t, k.gen(size), opts(size, mode, colors))
						if bc := baseCount(t, res.Sprite); bc > budget {
							t.Fatalf("size %d colors %d: base count %d exceeds budget %d", size, colors, bc, budget)
						}
					})
				}
			}
		}
	}
}

func TestRoleBudgetCappedAtFourteen(t *testing.T) {
	res := mustQuantize(t, one(noiseImg(64, 64, 11)), opts(64, quantize.ModeRoles, 40))
	if bc := baseCount(t, res.Sprite); bc > 14 {
		t.Fatalf("base count %d > 14", bc)
	}
}

func TestSatisfiabilityMinimumBudgets(t *testing.T) {
	for _, size := range []int{16, 32, 64} {
		for _, budget := range []int{7, 8} {
			res := mustQuantize(t, one(threeBlocks(t, size)), opts(size, quantize.ModeRoles, budget))
			if bc := baseCount(t, res.Sprite); bc > budget {
				t.Fatalf("size %d budget %d: base count %d", size, budget, bc)
			}
		}
	}
}

func TestRoleStructure(t *testing.T) {
	imgs := map[string]image.Image{
		"multihue": multiHueImg(32, 32), "noise": noiseImg(32, 32, 5), "blocks": threeBlocks(t, 32),
	}
	for name, img := range imgs {
		for _, budget := range []int{7, 8, 12, 14} {
			t.Run(name, func(t *testing.T) {
				res := mustQuantize(t, one(img), opts(32, quantize.ModeRoles, budget))
				r := res.Sprite.Roles
				if r == nil {
					t.Fatal("no roles")
				}
				slots := []*sprite.RampDef{r.Primary, r.PrimaryAccent, r.Secondary, r.SecondaryAccent, r.Tertiary, r.TertiaryAccent}
				for i, sl := range slots {
					if sl == nil {
						t.Fatalf("slot %d missing", i)
					}
				}
				if len(r.Neutrals) < 1 || len(r.Neutrals) > 2 {
					t.Fatalf("neutrals: %d", len(r.Neutrals))
				}
				if len(r.Aux) > 6 {
					t.Fatalf("aux: %d", len(r.Aux))
				}
				if budget < 8 && len(r.Neutrals) != 1 {
					t.Fatalf("budget %d allows only one neutral, got %d", budget, len(r.Neutrals))
				}
				pairs := [][2]*sprite.RampDef{{r.Primary, r.PrimaryAccent}, {r.Secondary, r.SecondaryAccent}, {r.Tertiary, r.TertiaryAccent}}
				for _, p := range pairs {
					m, err1 := palette.ParseColor(p[0].Base)
					a, err2 := palette.ParseColor(p[1].Base)
					if err1 != nil || err2 != nil {
						t.Fatalf("bad base hex: %v %v", err1, err2)
					}
					if c := palette.Contrast(m, a); c < palette.MinAccentContrast {
						t.Fatalf("accent contrast %.3f", c)
					}
				}
			})
		}
	}
}

func rampKeys(k sprite.Keys) []string {
	var out []string
	for _, s := range []string{k.Darker, k.Dark, k.Base, k.Light, k.Lighter} {
		if s != "" {
			out = append(out, s)
		}
	}
	return out
}

func TestThreeBlockFixture(t *testing.T) {
	res := mustQuantize(t, one(threeBlocks(t, 32)), opts(32, "", 0))
	r := res.Sprite.Roles
	if res.Sprite.Mode != "roles" {
		t.Fatalf("mode %q", res.Sprite.Mode)
	}
	if len(r.Aux) != 0 {
		t.Fatalf("exactly 3 chromatic groups expected, aux %d", len(r.Aux))
	}
	mains := []*sprite.RampDef{r.Primary, r.Secondary, r.Tertiary}
	accents := []*sprite.RampDef{r.PrimaryAccent, r.SecondaryAccent, r.TertiaryAccent}
	for i, m := range mains {
		c, err := palette.ParseColor(m.Base)
		if err != nil {
			t.Fatal(err)
		}
		if d := hueDiff(palette.ToOKLCH(c).H, blockHues[i]); d > 10 {
			t.Errorf("main %d base hue off by %.1f degrees", i, d)
		}
		if n := len(rampKeys(m.Keys)); n < 4 {
			t.Errorf("main %d declares %d shades", i, n)
		}
		a := accents[i]
		if ks := rampKeys(a.Keys); len(ks) != 1 || a.Keys.Base == "" {
			t.Errorf("accent %d must declare only base, got %v", i, ks)
		}
		ac, err := palette.ParseColor(a.Base)
		if err != nil {
			t.Fatal(err)
		}
		if got := palette.Contrast(c, ac); got < 0.20 {
			t.Errorf("accent %d contrast %.3f", i, got)
		}
	}
	if len(r.Neutrals) != 1 {
		t.Fatalf("neutrals: %d", len(r.Neutrals))
	}
	if ks := rampKeys(r.Neutrals[0].Keys); len(ks) != 1 || r.Neutrals[0].Keys.Base == "" {
		t.Fatalf("generated neutral must declare only base, got %v", ks)
	}
	if len(res.Warnings) < 4 {
		t.Fatalf("want a warning per generated accent and neutral, got %v", res.Warnings)
	}
	if bc := baseCount(t, res.Sprite); bc != 7 {
		t.Fatalf("base count %d, want 7", bc)
	}
}

func TestBlackOutlineNeutral(t *testing.T) {
	base := threeBlocks(t, 32)
	img := fill(32, 32, func(x, y int) color.NRGBA {
		if x == 0 || y == 0 || x == 31 || y == 31 {
			return color.NRGBA{0, 0, 0, 255}
		}
		return base.NRGBAAt(x, y)
	})
	res := mustQuantize(t, one(img), opts(32, "", 0))
	found := false
	for _, n := range res.Sprite.Roles.Neutrals {
		c, err := palette.ParseColor(n.Base)
		if err != nil {
			t.Fatal(err)
		}
		if c != (palette.Color{}) {
			continue
		}
		found = true
		if n.Keys.Dark != "" || n.Keys.Darker != "" {
			t.Fatalf("black neutral declares dark shades: %+v", n.Keys)
		}
	}
	if !found {
		t.Fatalf("no black neutral in %+v", res.Sprite.Roles.Neutrals)
	}
}

func TestMask(t *testing.T) {
	oddOpaque := fill(32, 32, func(x, y int) color.NRGBA {
		a := uint8(0)
		if x%2 == 1 && y%2 == 1 {
			a = 255
		}
		return color.NRGBA{200, 10, 10, a}
	})
	oddClear := fill(32, 32, func(x, y int) color.NRGBA {
		a := uint8(255)
		if x%2 == 1 && y%2 == 1 {
			a = 0
		}
		return color.NRGBA{200, 10, 10, a}
	})
	cropped := fill(48, 32, func(x, y int) color.NRGBA {
		a := uint8(0)
		if x < 8 || x >= 40 {
			a = 255
		}
		return color.NRGBA{10, 200, 10, a}
	})
	centre := fill(48, 32, func(x, y int) color.NRGBA {
		a := uint8(0)
		if x >= 8 && x < 40 {
			a = 255
		}
		return color.NRGBA{10, 200, 10, a}
	})
	sub := fill(64, 64, func(x, y int) color.NRGBA {
		a := uint8(0)
		if x >= 16 && x < 48 && y >= 16 && y < 48 {
			a = 255
		}
		return color.NRGBA{10, 10, 200, a}
	}).SubImage(image.Rect(16, 16, 48, 48))
	edge := func(a uint8) image.Image {
		return fill(16, 16, func(x, y int) color.NRGBA { return color.NRGBA{1, 2, 3, a} })
	}
	cases := []struct {
		name      string
		img       image.Image
		size      int
		resample  string
		threshold int
		want      func(x, y int) bool
	}{
		{"box sparse opaque", oddOpaque, 16, quantize.ResampleBox, 128, func(x, y int) bool { return false }},
		{"nearest sparse opaque", oddOpaque, 16, quantize.ResampleNearest, 128, func(x, y int) bool { return true }},
		{"box sparse clear", oddClear, 16, quantize.ResampleBox, 128, func(x, y int) bool { return true }},
		{"nearest sparse clear", oddClear, 16, quantize.ResampleNearest, 128, func(x, y int) bool { return false }},
		{"crop drops sides", cropped, 32, quantize.ResampleBox, 128, func(x, y int) bool { return false }},
		{"crop keeps centre", centre, 32, quantize.ResampleNearest, 128, func(x, y int) bool { return true }},
		{"sub image with offset", sub, 32, quantize.ResampleBox, 128, func(x, y int) bool { return true }},
		{"threshold equal opaque", edge(128), 16, quantize.ResampleBox, 128, func(x, y int) bool { return true }},
		{"threshold below transparent", edge(127), 16, quantize.ResampleBox, 128, func(x, y int) bool { return false }},
		{"threshold zero", edge(0), 16, quantize.ResampleBox, 0, func(x, y int) bool { return true }},
		{"threshold 255 keeps full", edge(255), 16, quantize.ResampleNearest, 255, func(x, y int) bool { return true }},
		{"threshold 255 drops 254", edge(254), 16, quantize.ResampleNearest, 255, func(x, y int) bool { return false }},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			m := quantize.Mask(tc.img, tc.size, tc.resample, tc.threshold)
			if len(m) != tc.size*tc.size {
				t.Fatalf("len %d", len(m))
			}
			for y := 0; y < tc.size; y++ {
				for x := 0; x < tc.size; x++ {
					if m[y*tc.size+x] != tc.want(x, y) {
						t.Fatalf("cell (%d,%d) = %v", x, y, m[y*tc.size+x])
					}
				}
			}
		})
	}
}

func TestMaskBoxHalfSplit(t *testing.T) {
	img := fill(32, 32, func(x, y int) color.NRGBA {
		a := uint8(255)
		if x >= 16 {
			a = 0
		}
		return color.NRGBA{9, 9, 9, a}
	})
	m := quantize.Mask(img, 16, quantize.ResampleBox, 128)
	for y := 0; y < 16; y++ {
		for x := 0; x < 16; x++ {
			if m[y*16+x] != (x < 8) {
				t.Fatalf("cell (%d,%d) = %v", x, y, m[y*16+x])
			}
		}
	}
}

func alphabet() string {
	var b strings.Builder
	b.WriteString("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
	for c := byte(0x21); c <= 0x7E; c++ {
		switch {
		case c >= '0' && c <= '9', c >= 'A' && c <= 'Z', c >= 'a' && c <= 'z', c == '.', c == '"', c == '\\':
		default:
			b.WriteByte(c)
		}
	}
	return b.String()
}

func TestKeyAlphabetFixed(t *testing.T) {
	res := mustQuantize(t, one(noiseImg(64, 64, 1)), opts(64, quantize.ModeFixed, 40))
	cs := res.Sprite.Colors
	if len(cs) <= 36 {
		t.Fatalf("expected more than 36 colours, got %d", len(cs))
	}
	ab := alphabet()
	for i, c := range cs {
		if c.Key != string(ab[i]) {
			t.Fatalf("colour %d key %q, want %q", i, c.Key, string(ab[i]))
		}
	}
}

func TestKeyAlphabetRoles(t *testing.T) {
	res := mustQuantize(t, one(threeBlocks(t, 32)), opts(32, "", 0))
	r := res.Sprite.Roles
	var order []string
	defs := []*sprite.RampDef{r.Primary, r.PrimaryAccent, r.Secondary, r.SecondaryAccent, r.Tertiary, r.TertiaryAccent}
	for i := range r.Neutrals {
		defs = append(defs, &r.Neutrals[i])
	}
	for i := range r.Aux {
		defs = append(defs, &r.Aux[i])
	}
	for _, d := range defs {
		order = append(order, rampKeys(d.Keys)...)
	}
	ab := alphabet()
	for i, k := range order {
		if k != string(ab[i]) {
			t.Fatalf("key %d is %q, want %q (order %v)", i, k, string(ab[i]), order)
		}
	}
}

func TestSharedPaletteAcrossFrames(t *testing.T) {
	for _, mode := range []string{quantize.ModeRoles, quantize.ModeFixed} {
		t.Run(mode, func(t *testing.T) {
			a, b := multiHueImg(32, 32), gradientImg(32, 32)
			res := mustQuantize(t, []image.Image{a, b, a}, opts(32, mode, 0))
			f := res.Sprite.Frames
			if len(f) != 3 {
				t.Fatalf("frames %d", len(f))
			}
			if strings.Join(f[0].Rows, "") != strings.Join(f[2].Rows, "") {
				t.Fatal("identical inputs produced different frames")
			}
			if bc := baseCount(t, res.Sprite); bc > sprite.DefaultMaxColors(32) {
				t.Fatalf("shared palette exceeds budget: %d", bc)
			}
		})
	}
}

func TestDeterministic(t *testing.T) {
	for _, mode := range []string{quantize.ModeRoles, quantize.ModeFixed} {
		for _, dither := range []string{quantize.DitherNone, quantize.DitherFS} {
			t.Run(mode+"/"+dither, func(t *testing.T) {
				o := opts(32, mode, 0)
				o.Dither = dither
				var first []byte
				for i := 0; i < 5; i++ {
					res := mustQuantize(t, []image.Image{noiseImg(32, 32, 9), multiHueImg(32, 32)}, o)
					data, err := sprite.Marshal(res.Sprite)
					if err != nil {
						t.Fatal(err)
					}
					if first == nil {
						first = data
					} else if string(first) != string(data) {
						t.Fatalf("run %d differs", i)
					}
				}
			})
		}
	}
}

func TestFixedPaletteMapping(t *testing.T) {
	pico, err := palette.Preset("pico8")
	if err != nil {
		t.Fatal(err)
	}
	o := quantize.DefaultOptions(16)
	o.Palette = &pico
	res := mustQuantize(t, one(multiHueImg(16, 16)), o)
	member := map[string]bool{}
	for _, c := range pico.Colors {
		member[c.Hex()] = true
	}
	if res.Sprite.Mode != "fixed" || len(res.Sprite.Colors) > 8 {
		t.Fatalf("mode %q colours %d", res.Sprite.Mode, len(res.Sprite.Colors))
	}
	for _, c := range res.Sprite.Colors {
		if !member[strings.ToLower(c.Color)] {
			t.Fatalf("%s not in pico8", c.Color)
		}
	}
}

func TestFixedPaletteBudgetAndOrder(t *testing.T) {
	pico, err := palette.Preset("pico8")
	if err != nil {
		t.Fatal(err)
	}
	o := opts(32, "", 3)
	o.Palette = &pico
	res := mustQuantize(t, one(multiHueImg(32, 32)), o)
	if n := len(res.Sprite.Colors); n > 3 {
		t.Fatalf("colours %d > 3", n)
	}
	idx := map[string]int{}
	for i, c := range pico.Colors {
		idx[c.Hex()] = i
	}
	prev := -1
	for _, c := range res.Sprite.Colors {
		i, ok := idx[strings.ToLower(c.Color)]
		if !ok || i <= prev {
			t.Fatalf("colours not in palette order: %+v", res.Sprite.Colors)
		}
		prev = i
	}
}

func TestFixedPaletteOnlyUsedColours(t *testing.T) {
	pico, err := palette.Preset("pico8")
	if err != nil {
		t.Fatal(err)
	}
	red := fill(16, 16, func(x, y int) color.NRGBA { return color.NRGBA{255, 0, 77, 255} })
	o := quantize.DefaultOptions(16)
	o.Palette = &pico
	res := mustQuantize(t, one(red), o)
	if len(res.Sprite.Colors) != 1 {
		t.Fatalf("want 1 colour, got %+v", res.Sprite.Colors)
	}
}

func TestFixedNoPaletteBudget(t *testing.T) {
	for _, colors := range []int{2, 5, 16} {
		res := mustQuantize(t, one(noiseImg(32, 32, 2)), opts(32, quantize.ModeFixed, colors))
		if n := len(res.Sprite.Colors); n > colors || n == 0 {
			t.Fatalf("colors %d: got %d", colors, n)
		}
	}
}
