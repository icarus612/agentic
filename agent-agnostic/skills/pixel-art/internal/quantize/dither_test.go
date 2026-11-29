package quantize_test

import (
	"image"
	"image/color"
	"strings"
	"testing"

	"pixelart/internal/palette"
	"pixelart/internal/quantize"
	"pixelart/internal/sprite"
)

func assertMaskMatches(t *testing.T, res *quantize.Result, imgs []image.Image, o quantize.Options) {
	t.Helper()
	for i, img := range imgs {
		m := quantize.Mask(img, o.Size, o.Resample, o.AlphaThreshold)
		rows := res.Sprite.Frames[i].Rows
		for y := 0; y < o.Size; y++ {
			for x := 0; x < o.Size; x++ {
				transparent := rows[y][x] == '.'
				if transparent == m[y*o.Size+x] {
					t.Fatalf("frame %d cell (%d,%d): row char %q but mask opaque=%v", i, x, y, rows[y][x], m[y*o.Size+x])
				}
			}
		}
	}
}

func alphaRampImg(w, h int) *image.NRGBA {
	return fill(w, h, func(x, y int) color.NRGBA {
		c := col(palette.GamutMap(palette.OKLCH{L: 0.5 + 0.2*float64(y)/float64(h), C: 0.1, H: float64(x) * 360 / float64(w)}))
		c.A = uint8((x + y) * 255 / (w + h))
		return c
	})
}

func TestMaskEqualsTransparentSet(t *testing.T) {
	bw := palette.Palette{Name: "bw", Colors: []palette.Color{{R: 0, G: 0, B: 0}, {R: 255, G: 255, B: 255}, {R: 255, G: 0, B: 0}}}
	imgs := []image.Image{halfTransparentImg(40, 40), alphaRampImg(32, 32), multiHueImg(32, 32)}
	for _, dither := range []string{quantize.DitherNone, quantize.DitherFS} {
		for _, resample := range []string{quantize.ResampleBox, quantize.ResampleNearest} {
			for _, mode := range []string{quantize.ModeRoles, quantize.ModeFixed, "palette"} {
				t.Run(dither+"/"+resample+"/"+mode, func(t *testing.T) {
					o := opts(16, mode, 0)
					o.Dither = dither
					o.Resample = resample
					o.AlphaThreshold = 100
					if mode == "palette" {
						o.Mode = ""
						o.Palette = &bw
					}
					res := mustQuantize(t, imgs, o)
					assertMaskMatches(t, res, imgs, o)
				})
			}
		}
	}
}

func TestDitherFSPresets(t *testing.T) {
	cases := []struct {
		name   string
		preset string
		size   int
		max    int
	}{
		{"pico8", "pico8", 16, 8},
		{"gb4", "gb4", 16, 4},
		{"gb4 32", "gb4", 32, 4},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			pal, err := palette.Preset(tc.preset)
			if err != nil {
				t.Fatal(err)
			}
			member := map[string]bool{}
			for _, c := range pal.Colors {
				member[c.Hex()] = true
			}
			for _, dither := range []string{quantize.DitherNone, quantize.DitherFS} {
				o := quantize.DefaultOptions(tc.size)
				o.Palette = &pal
				o.Dither = dither
				res := mustQuantize(t, one(halfTransparentImg(tc.size, tc.size)), o)
				if n := len(res.Sprite.Colors); n > tc.max || n == 0 {
					t.Fatalf("%s: %d colours, max %d", dither, n, tc.max)
				}
				for _, c := range res.Sprite.Colors {
					if !member[strings.ToLower(c.Color)] {
						t.Fatalf("%s not a %s member", c.Color, tc.preset)
					}
				}
			}
		})
	}
}

func TestDitherFSMixesTwoColours(t *testing.T) {
	img := fill(32, 32, func(x, y int) color.NRGBA {
		switch {
		case x < 4 && y < 4:
			return color.NRGBA{0, 0, 0, 255}
		case x >= 28 && y >= 28:
			return color.NRGBA{255, 255, 255, 255}
		}
		return color.NRGBA{128, 128, 128, 255}
	})
	bw := palette.Palette{Name: "bw", Colors: []palette.Color{{R: 0, G: 0, B: 0}, {R: 255, G: 255, B: 255}}}
	greyWhite := func(dither string) (white, total int) {
		o := quantize.DefaultOptions(32)
		o.Palette = &bw
		o.Dither = dither
		res := mustQuantize(t, one(img), o)
		whiteKey := ""
		for _, c := range res.Sprite.Colors {
			if strings.EqualFold(c.Color, "#ffffff") {
				whiteKey = c.Key
			}
		}
		rows := res.Sprite.Frames[0].Rows
		for y := 8; y < 24; y++ {
			for x := 8; x < 24; x++ {
				total++
				if whiteKey != "" && rows[y][x] == whiteKey[0] {
					white++
				}
			}
		}
		return white, total
	}
	w, n := greyWhite(quantize.DitherNone)
	if w != 0 && w != n {
		t.Fatalf("no dithering should give one colour in the grey region, got %d/%d white", w, n)
	}
	w, n = greyWhite(quantize.DitherFS)
	if frac := float64(w) / float64(n); frac < 0.3 || frac > 0.8 {
		t.Fatalf("dithered white fraction %.2f", frac)
	}
}

func TestDitherRolesValid(t *testing.T) {
	o := opts(32, "", 0)
	o.Dither = quantize.DitherFS
	imgs := []image.Image{threeBlocks(t, 32), alphaRampImg(32, 32)}
	res := mustQuantize(t, imgs, o)
	if v := sprite.Validate(res.Sprite); v.BaseCount > sprite.DefaultMaxColors(32) {
		t.Fatalf("base count %d", v.BaseCount)
	}
	assertMaskMatches(t, res, imgs, o)
}

func TestDitherFramesIndependent(t *testing.T) {
	o := opts(32, quantize.ModeFixed, 6)
	o.Dither = quantize.DitherFS
	a, b := multiHueImg(32, 32), noiseImg(32, 32, 4)
	both := mustQuantize(t, []image.Image{a, b, a}, o)
	if strings.Join(both.Sprite.Frames[0].Rows, "") != strings.Join(both.Sprite.Frames[2].Rows, "") {
		t.Fatal("identical frames dithered differently")
	}
}
