package render

import (
	"bytes"
	"image"
	"image/color"
	"image/gif"
	"image/png"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	"pixelart/internal/sprite"
)

func fixtureRows(frame int) []string {
	rows := make([]string, 16)
	for y := range rows {
		var b strings.Builder
		for x := 0; x < 16; x++ {
			switch {
			case (x+y+frame)%5 == 0:
				b.WriteByte('r')
			case (x*y+frame)%7 == 0:
				b.WriteByte('b')
			default:
				b.WriteByte('.')
			}
		}
		rows[y] = b.String()
	}
	return rows
}

func fixtureSprite() *sprite.Sprite {
	return &sprite.Sprite{
		Name: "hero",
		Size: 16,
		Mode: "fixed",
		Colors: []sprite.FixedColor{
			{Key: "r", Color: "#CC2222"},
			{Key: "b", Color: "#2244CC"},
		},
		Frames: []sprite.Frame{
			{DurationMS: 100, Rows: fixtureRows(0)},
			{DurationMS: 155, Rows: fixtureRows(1)},
			{DurationMS: 44, Rows: fixtureRows(2)},
		},
	}
}

func mustFrames(t *testing.T, s *sprite.Sprite) []*image.Paletted {
	t.Helper()
	frames, err := Frames(s)
	if err != nil {
		t.Fatalf("Frames: %v", err)
	}
	return frames
}

func samePixels(t *testing.T, got, want *image.Paletted) {
	t.Helper()
	if got.Bounds().Dx() != want.Bounds().Dx() || got.Bounds().Dy() != want.Bounds().Dy() {
		t.Fatalf("size %v, want %v", got.Bounds(), want.Bounds())
	}
	for y := 0; y < want.Bounds().Dy(); y++ {
		for x := 0; x < want.Bounds().Dx(); x++ {
			if g, w := got.ColorIndexAt(x, y), want.ColorIndexAt(x, y); g != w {
				t.Fatalf("index at (%d,%d) = %d, want %d", x, y, g, w)
			}
		}
	}
}

func TestFramesMatchToPaletted(t *testing.T) {
	s := fixtureSprite()
	want, err := sprite.ToPaletted(s)
	if err != nil {
		t.Fatal(err)
	}
	got := mustFrames(t, s)
	if len(got) != len(s.Frames) {
		t.Fatalf("got %d frames, want %d", len(got), len(s.Frames))
	}
	for i := range got {
		if got[i].Bounds().Dx() != s.Size || got[i].Bounds().Dy() != s.Size {
			t.Fatalf("frame %d bounds %v", i, got[i].Bounds())
		}
		if !reflect.DeepEqual(got[i].Palette, want[i].Palette) {
			t.Fatalf("frame %d palette differs from ToPaletted", i)
		}
		samePixels(t, got[i], want[i])
	}
}

func TestUpscaleBlocks(t *testing.T) {
	frames := mustFrames(t, fixtureSprite())
	src := frames[0]
	for _, n := range []int{1, 2, 3, 8} {
		got, err := Upscale(src, n)
		if err != nil {
			t.Fatalf("n=%d: %v", n, err)
		}
		if got.Bounds().Dx() != 16*n || got.Bounds().Dy() != 16*n {
			t.Fatalf("n=%d: bounds %v", n, got.Bounds())
		}
		if !reflect.DeepEqual(got.Palette, src.Palette) {
			t.Fatalf("n=%d: palette changed", n)
		}
		for y := 0; y < 16*n; y++ {
			for x := 0; x < 16*n; x++ {
				if g, w := got.ColorIndexAt(x, y), src.ColorIndexAt(x/n, y/n); g != w {
					t.Fatalf("n=%d (%d,%d): index %d, want %d", n, x, y, g, w)
				}
			}
		}
	}
}

func TestUpscaleOneIsIndependentCopy(t *testing.T) {
	src := mustFrames(t, fixtureSprite())[0]
	got, err := Upscale(src, 1)
	if err != nil {
		t.Fatal(err)
	}
	samePixels(t, got, src)
	orig := src.ColorIndexAt(0, 0)
	got.SetColorIndex(0, 0, orig+1)
	if src.ColorIndexAt(0, 0) != orig {
		t.Fatal("Upscale(n=1) shares pixel storage with the source")
	}
}

func TestUpscaleRejectsBadFactor(t *testing.T) {
	src := mustFrames(t, fixtureSprite())[0]
	for _, n := range []int{0, -1, -10} {
		if _, err := Upscale(src, n); err == nil {
			t.Errorf("n=%d: expected error", n)
		}
	}
}

func TestSheetLayout(t *testing.T) {
	frames := mustFrames(t, fixtureSprite())
	sheet, err := Sheet(frames)
	if err != nil {
		t.Fatal(err)
	}
	if sheet.Bounds().Dx() != 16*len(frames) || sheet.Bounds().Dy() != 16 {
		t.Fatalf("sheet bounds %v", sheet.Bounds())
	}
	if !reflect.DeepEqual(sheet.Palette, frames[0].Palette) {
		t.Fatal("sheet palette differs from frames[0]")
	}
	for i, f := range frames {
		for y := 0; y < 16; y++ {
			for x := 0; x < 16; x++ {
				if g, w := sheet.ColorIndexAt(i*16+x, y), f.ColorIndexAt(x, y); g != w {
					t.Fatalf("frame %d (%d,%d): index %d, want %d", i, x, y, g, w)
				}
			}
		}
	}
}

func TestSheetSingleFrame(t *testing.T) {
	frames := mustFrames(t, fixtureSprite())[:1]
	sheet, err := Sheet(frames)
	if err != nil {
		t.Fatal(err)
	}
	samePixels(t, sheet, frames[0])
}

func TestSheetEmptyIsError(t *testing.T) {
	if _, err := Sheet(nil); err == nil {
		t.Error("nil: expected error")
	}
	if _, err := Sheet([]*image.Paletted{}); err == nil {
		t.Error("empty: expected error")
	}
}

func TestEncodePNGRoundTrip(t *testing.T) {
	frames := mustFrames(t, fixtureSprite())
	for i, f := range frames {
		data, err := EncodePNG(f)
		if err != nil {
			t.Fatal(err)
		}
		decoded, err := png.Decode(bytes.NewReader(data))
		if err != nil {
			t.Fatal(err)
		}
		p, ok := decoded.(*image.Paletted)
		if !ok {
			t.Fatalf("frame %d decoded as %T, want *image.Paletted", i, decoded)
		}
		if len(p.Palette) != len(f.Palette) || len(p.Palette) != 3 {
			t.Fatalf("frame %d palette len %d, want 3", i, len(p.Palette))
		}
		if _, _, _, a := p.Palette[0].RGBA(); a != 0 {
			t.Fatalf("frame %d: palette index 0 not transparent", i)
		}
		samePixels(t, p, f)
		again, err := EncodePNG(f)
		if err != nil {
			t.Fatal(err)
		}
		if !bytes.Equal(data, again) {
			t.Fatalf("frame %d: EncodePNG not deterministic", i)
		}
	}
}

func TestEncodeGIF(t *testing.T) {
	s := fixtureSprite()
	frames := mustFrames(t, s)
	const n = 4
	data, err := EncodeGIF(s, frames, n)
	if err != nil {
		t.Fatal(err)
	}
	g, err := gif.DecodeAll(bytes.NewReader(data))
	if err != nil {
		t.Fatal(err)
	}
	if len(g.Image) != len(frames) {
		t.Fatalf("%d images, want %d", len(g.Image), len(frames))
	}
	if g.LoopCount != 0 {
		t.Errorf("LoopCount = %d, want 0", g.LoopCount)
	}
	wantDelay := []int{10, 16, 4}
	for i, img := range g.Image {
		if g.Delay[i] != wantDelay[i] {
			t.Errorf("Delay[%d] = %d, want %d", i, g.Delay[i], wantDelay[i])
		}
		if g.Disposal[i] != gif.DisposalBackground {
			t.Errorf("Disposal[%d] = %d, want DisposalBackground", i, g.Disposal[i])
		}
		checkPaddedPalette(t, img.Palette, frames[0].Palette)
		for _, px := range img.Pix {
			if int(px) >= len(frames[0].Palette) {
				t.Fatalf("frame %d: pixel index %d >= %d", i, px, len(frames[0].Palette))
			}
		}
		if img.Bounds().Dx() != 16*n || img.Bounds().Dy() != 16*n {
			t.Fatalf("frame %d bounds %v", i, img.Bounds())
		}
		for y := 0; y < 16*n; y++ {
			for x := 0; x < 16*n; x++ {
				if got, want := img.ColorIndexAt(x, y), frames[i].ColorIndexAt(x/n, y/n); got != want {
					t.Fatalf("frame %d (%d,%d): index %d, want %d", i, x, y, got, want)
				}
			}
		}
	}
	if g.BackgroundIndex != 0 {
		t.Errorf("BackgroundIndex = %d, want 0", g.BackgroundIndex)
	}
	pal, ok := g.Config.ColorModel.(color.Palette)
	if !ok {
		t.Fatalf("Config.ColorModel = %T, want color.Palette", g.Config.ColorModel)
	}
	checkPaddedPalette(t, pal, frames[0].Palette)
}

func checkPaddedPalette(t *testing.T, got, want color.Palette) {
	t.Helper()
	limit := 1
	for limit < len(want) {
		limit <<= 1
	}
	if len(got) < len(want) || len(got) > limit {
		t.Fatalf("palette len %d, want in [%d, %d]", len(got), len(want), limit)
	}
	for i, c := range want {
		if _, _, _, a := c.RGBA(); a == 0 {
			continue
		}
		gr, gg, gb, ga := got[i].RGBA()
		wr, wg, wb, wa := c.RGBA()
		if gr != wr || gg != wg || gb != wb || ga != wa {
			t.Errorf("palette[%d] = %v, want %v", i, got[i], c)
		}
	}
}

func TestEncodeGIFDelayRounding(t *testing.T) {
	cases := []struct{ ms, want int }{{100, 10}, {104, 10}, {105, 11}, {155, 16}, {149, 15}}
	for _, c := range cases {
		s := fixtureSprite()
		s.Frames = s.Frames[:1]
		s.Frames[0].DurationMS = c.ms
		data, err := EncodeGIF(s, mustFrames(t, s), 1)
		if err != nil {
			t.Fatal(err)
		}
		g, err := gif.DecodeAll(bytes.NewReader(data))
		if err != nil {
			t.Fatal(err)
		}
		if g.Delay[0] != c.want {
			t.Errorf("duration %dms: delay %d, want %d", c.ms, g.Delay[0], c.want)
		}
	}
}

func TestEncodeGIFDeterministic(t *testing.T) {
	s := fixtureSprite()
	frames := mustFrames(t, s)
	a, err := EncodeGIF(s, frames, 3)
	if err != nil {
		t.Fatal(err)
	}
	b, err := EncodeGIF(s, frames, 3)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(a, b) {
		t.Fatal("EncodeGIF not deterministic")
	}
}

func TestWriteAllNamesAndOrder(t *testing.T) {
	s := fixtureSprite()
	dir := filepath.Join(t.TempDir(), "nested", "out")
	const scale = 4
	paths, err := WriteAll(s, dir, scale)
	if err != nil {
		t.Fatal(err)
	}
	wantNames := []string{
		"hero_frame_00.png", "hero_frame_01.png", "hero_frame_02.png",
		"hero_sheet.png", "hero.gif", "hero_preview.png",
	}
	if len(paths) != len(wantNames) {
		t.Fatalf("got %d paths %v, want %d", len(paths), paths, len(wantNames))
	}
	for i, p := range paths {
		if filepath.Dir(p) != dir || filepath.Base(p) != wantNames[i] {
			t.Errorf("paths[%d] = %s, want %s in %s", i, p, wantNames[i], dir)
		}
		if _, err := os.Stat(p); err != nil {
			t.Errorf("paths[%d] not written: %v", i, err)
		}
	}

	frames := mustFrames(t, s)
	for i := range frames {
		img := decodePNG(t, paths[i])
		if len(img.Palette) != 3 {
			t.Errorf("frame %d palette len %d, want 3", i, len(img.Palette))
		}
		samePixels(t, img, frames[i])
	}
	sheet := decodePNG(t, paths[3])
	if sheet.Bounds().Dx() != 16*3 || sheet.Bounds().Dy() != 16 {
		t.Errorf("sheet bounds %v", sheet.Bounds())
	}
	wantSheet, err := Sheet(frames)
	if err != nil {
		t.Fatal(err)
	}
	samePixels(t, sheet, wantSheet)

	raw, err := os.ReadFile(paths[4])
	if err != nil {
		t.Fatal(err)
	}
	g, err := gif.DecodeAll(bytes.NewReader(raw))
	if err != nil {
		t.Fatal(err)
	}
	if len(g.Image) != 3 || g.Image[0].Bounds().Dx() != 16*scale {
		t.Errorf("gif frames %d, width %d", len(g.Image), g.Image[0].Bounds().Dx())
	}

	preview := decodePNG(t, paths[5])
	wantPreview, err := Upscale(frames[0], scale)
	if err != nil {
		t.Fatal(err)
	}
	samePixels(t, preview, wantPreview)
}

func TestWriteAllSingleFrameName(t *testing.T) {
	s := fixtureSprite()
	s.Frames = s.Frames[:1]
	paths, err := WriteAll(s, t.TempDir(), 2)
	if err != nil {
		t.Fatal(err)
	}
	if len(paths) != 4 || filepath.Base(paths[0]) != "hero_frame_00.png" {
		t.Fatalf("paths = %v", paths)
	}
}

func TestWriteAllByteIdentical(t *testing.T) {
	s := fixtureSprite()
	first, err := WriteAll(s, t.TempDir(), 5)
	if err != nil {
		t.Fatal(err)
	}
	second, err := WriteAll(s, t.TempDir(), 5)
	if err != nil {
		t.Fatal(err)
	}
	if len(first) != len(second) {
		t.Fatalf("path counts differ: %d vs %d", len(first), len(second))
	}
	for i := range first {
		a, err := os.ReadFile(first[i])
		if err != nil {
			t.Fatal(err)
		}
		b, err := os.ReadFile(second[i])
		if err != nil {
			t.Fatal(err)
		}
		if filepath.Base(first[i]) != filepath.Base(second[i]) || !bytes.Equal(a, b) {
			t.Errorf("%s differs between renders", filepath.Base(first[i]))
		}
	}
}

func decodePNG(t *testing.T, path string) *image.Paletted {
	t.Helper()
	f, err := os.Open(path)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	img, err := png.Decode(f)
	if err != nil {
		t.Fatalf("%s: %v", path, err)
	}
	p, ok := img.(*image.Paletted)
	if !ok {
		t.Fatalf("%s decoded as %T, want *image.Paletted", path, img)
	}
	return p
}
