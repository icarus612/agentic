package audit

import (
	"image"
	"image/color"
	"reflect"
	"testing"
)

func nrgba(w, h int) *image.NRGBA {
	return image.NewNRGBA(image.Rect(0, 0, w, h))
}

func TestCountColors(t *testing.T) {
	red := color.NRGBA{255, 0, 0, 255}
	green := color.NRGBA{0, 255, 0, 255}
	blue := color.NRGBA{0, 0, 255, 255}

	paletted := func() image.Image {
		pal := make(color.Palette, 40)
		for i := range pal {
			pal[i] = color.NRGBA{uint8(i * 6), uint8(i * 3), uint8(255 - i), 255}
		}
		img := image.NewPaletted(image.Rect(0, 0, 3, 2), pal)
		for i, idx := range []uint8{5, 17, 33, 5, 17, 33} {
			img.SetColorIndex(i%3, i/3, idx)
		}
		return img
	}

	nonZeroOrigin := image.NewNRGBA(image.Rect(10, 20, 12, 22))
	nonZeroOrigin.SetNRGBA(10, 20, red)
	nonZeroOrigin.SetNRGBA(11, 21, green)

	sameRGBAlpha := nrgba(2, 1)
	sameRGBAlpha.SetNRGBA(0, 0, color.NRGBA{10, 20, 30, 255})
	sameRGBAlpha.SetNRGBA(1, 0, color.NRGBA{10, 20, 30, 128})

	threeColors := nrgba(3, 1)
	threeColors.SetNRGBA(0, 0, red)
	threeColors.SetNRGBA(1, 0, green)
	threeColors.SetNRGBA(2, 0, blue)

	atThreshold := nrgba(2, 1)
	atThreshold.SetNRGBA(0, 0, color.NRGBA{1, 2, 3, 128})
	atThreshold.SetNRGBA(1, 0, color.NRGBA{4, 5, 6, 127})

	transparent := nrgba(4, 4)

	tests := []struct {
		name      string
		img       image.Image
		threshold uint8
		want      int
	}{
		{"paletted with unused entries", paletted(), 1, 3},
		{"nrgba three colors", threeColors, 1, 3},
		{"alpha equal threshold is opaque, below ignored", atThreshold, 128, 1},
		{"fully transparent", transparent, 1, 0},
		{"empty image", image.NewNRGBA(image.Rect(0, 0, 0, 0)), 1, 0},
		{"non-zero origin bounds", nonZeroOrigin, 1, 2},
		{"same rgb different alpha counts once", sameRGBAlpha, 1, 1},
		{"same rgb different alpha, higher threshold drops one", sameRGBAlpha, 200, 1},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			if got := CountColors(tc.img, tc.threshold); got != tc.want {
				t.Fatalf("CountColors = %d, want %d", got, tc.want)
			}
		})
	}
}

func TestOutsidePalette(t *testing.T) {
	red := color.NRGBA{255, 0, 0, 255}
	green := color.NRGBA{0, 255, 0, 255}
	blue := color.NRGBA{0, 0, 255, 255}
	allowed := []color.NRGBA{red, green}

	mixed := nrgba(3, 2)
	mixed.SetNRGBA(0, 0, red)
	mixed.SetNRGBA(1, 0, blue)
	mixed.SetNRGBA(2, 0, green)
	mixed.SetNRGBA(0, 1, blue)
	mixed.SetNRGBA(1, 1, red)
	mixed.SetNRGBA(2, 1, color.NRGBA{9, 9, 9, 255})

	allMembers := nrgba(2, 1)
	allMembers.SetNRGBA(0, 0, red)
	allMembers.SetNRGBA(1, 0, green)

	transparentOutside := nrgba(2, 1)
	transparentOutside.SetNRGBA(0, 0, color.NRGBA{7, 7, 7, 0})
	transparentOutside.SetNRGBA(1, 0, color.NRGBA{8, 8, 8, 0})

	offset := image.NewNRGBA(image.Rect(5, 7, 7, 9))
	offset.SetNRGBA(5, 7, red)
	offset.SetNRGBA(6, 7, blue)
	offset.SetNRGBA(5, 8, blue)
	offset.SetNRGBA(6, 8, green)

	alphaDiffMember := nrgba(1, 1)
	alphaDiffMember.SetNRGBA(0, 0, color.NRGBA{255, 0, 0, 128})

	threshold := nrgba(2, 1)
	threshold.SetNRGBA(0, 0, color.NRGBA{1, 2, 3, 128})
	threshold.SetNRGBA(1, 0, color.NRGBA{4, 5, 6, 127})

	tests := []struct {
		name      string
		img       image.Image
		allowed   []color.NRGBA
		threshold uint8
		want      []image.Point
	}{
		{"non-members in row-major order", mixed, allowed, 1,
			[]image.Point{{1, 0}, {0, 1}, {2, 1}}},
		{"all members yields empty", allMembers, allowed, 1, nil},
		{"transparent never reported", transparentOutside, allowed, 1, nil},
		{"non-zero origin returns absolute coords", offset, allowed, 1,
			[]image.Point{{6, 7}, {5, 8}}},
		{"rgb-only compare ignores alpha", alphaDiffMember, allowed, 1, nil},
		{"alpha equal threshold reported, below ignored", threshold, allowed, 128,
			[]image.Point{{0, 0}}},
		{"empty allowed reports every opaque pixel", allMembers, nil, 1,
			[]image.Point{{0, 0}, {1, 0}}},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := OutsidePalette(tc.img, tc.allowed, tc.threshold)
			if len(got) != len(tc.want) {
				t.Fatalf("got %v, want %v", got, tc.want)
			}
			if len(tc.want) > 0 && !reflect.DeepEqual(got, tc.want) {
				t.Fatalf("got %v, want %v", got, tc.want)
			}
		})
	}
}

func TestOutsidePalettePaletted(t *testing.T) {
	pal := color.Palette{
		color.NRGBA{255, 0, 0, 255},
		color.NRGBA{0, 255, 0, 255},
		color.NRGBA{0, 0, 255, 255},
	}
	img := image.NewPaletted(image.Rect(0, 0, 2, 1), pal)
	img.SetColorIndex(0, 0, 0)
	img.SetColorIndex(1, 0, 2)
	got := OutsidePalette(img, []color.NRGBA{{255, 0, 0, 255}}, 1)
	want := []image.Point{{1, 0}}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("got %v, want %v", got, want)
	}
}
