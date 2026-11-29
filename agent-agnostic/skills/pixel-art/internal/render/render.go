// Package render turns validated sprites into PNG, sheet and GIF output.
package render

import (
	"bytes"
	"errors"
	"fmt"
	"image"
	"image/gif"
	"image/png"
	"os"
	"path/filepath"

	"pixelart/internal/sprite"
)

// Frames returns one size x size paletted image per sprite frame (sprite.ToPaletted).
func Frames(s *sprite.Sprite) ([]*image.Paletted, error) {
	return sprite.ToPaletted(s)
}

// Upscale returns img enlarged by an integer factor n >= 1: each source index is copied into an
// n x n block, same Palette. n == 1 returns an equal copy. n < 1 returns an error.
func Upscale(img *image.Paletted, n int) (*image.Paletted, error) {
	if n < 1 {
		return nil, fmt.Errorf("upscale factor %d must be >= 1", n)
	}
	b := img.Bounds()
	out := image.NewPaletted(image.Rect(0, 0, b.Dx()*n, b.Dy()*n), img.Palette)
	for y := 0; y < b.Dy(); y++ {
		for x := 0; x < b.Dx(); x++ {
			idx := img.ColorIndexAt(b.Min.X+x, b.Min.Y+y)
			for dy := 0; dy < n; dy++ {
				for dx := 0; dx < n; dx++ {
					out.SetColorIndex(x*n+dx, y*n+dy, idx)
				}
			}
		}
	}
	return out, nil
}

// Sheet places frames side by side: width = len(frames)*frameWidth, height = frameHeight,
// frame i at x = i*frameWidth, shared Palette (that of frames[0]). Empty input returns an error.
func Sheet(frames []*image.Paletted) (*image.Paletted, error) {
	if len(frames) == 0 {
		return nil, errors.New("sheet needs at least one frame")
	}
	fb := frames[0].Bounds()
	w, h := fb.Dx(), fb.Dy()
	out := image.NewPaletted(image.Rect(0, 0, w*len(frames), h), frames[0].Palette)
	for i, f := range frames {
		fb := f.Bounds()
		for y := 0; y < h; y++ {
			for x := 0; x < w; x++ {
				out.SetColorIndex(i*w+x, y, f.ColorIndexAt(fb.Min.X+x, fb.Min.Y+y))
			}
		}
	}
	return out, nil
}

// EncodePNG encodes a paletted image as a PNG keeping the indexed palette; deterministic.
func EncodePNG(img *image.Paletted) ([]byte, error) {
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		return nil, fmt.Errorf("encode png: %w", err)
	}
	return buf.Bytes(), nil
}

// EncodeGIF encodes an animated GIF of the frames upscaled by n, with delays in rounded
// centiseconds and a shared palette whose index 0 is transparent.
func EncodeGIF(s *sprite.Sprite, frames []*image.Paletted, n int) ([]byte, error) {
	if len(frames) == 0 {
		return nil, errors.New("gif needs at least one frame")
	}
	if len(frames) != len(s.Frames) {
		return nil, fmt.Errorf("gif has %d frames but sprite defines %d", len(frames), len(s.Frames))
	}
	anim := &gif.GIF{
		Image:    make([]*image.Paletted, 0, len(frames)),
		Delay:    make([]int, 0, len(frames)),
		Disposal: make([]byte, 0, len(frames)),
		Config: image.Config{
			ColorModel: frames[0].Palette,
		},
		BackgroundIndex: 0,
	}
	for i, f := range frames {
		up, err := Upscale(f, n)
		if err != nil {
			return nil, err
		}
		anim.Image = append(anim.Image, up)
		anim.Delay = append(anim.Delay, (s.Frames[i].DurationMS+5)/10)
		anim.Disposal = append(anim.Disposal, gif.DisposalBackground)
	}
	anim.Config.Width = anim.Image[0].Bounds().Dx()
	anim.Config.Height = anim.Image[0].Bounds().Dy()
	var buf bytes.Buffer
	if err := gif.EncodeAll(&buf, anim); err != nil {
		return nil, fmt.Errorf("encode gif: %w", err)
	}
	return buf.Bytes(), nil
}

// WriteAll writes <name>_frame_NN.png, <name>_sheet.png, <name>.gif and <name>_preview.png into
// dir and returns the paths in that order. The GIF and preview are upscaled by scale.
func WriteAll(s *sprite.Sprite, dir string, scale int) ([]string, error) {
	frames, err := Frames(s)
	if err != nil {
		return nil, err
	}
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return nil, fmt.Errorf("create output dir: %w", err)
	}
	var paths []string
	write := func(name string, data []byte) error {
		path := filepath.Join(dir, name)
		if err := os.WriteFile(path, data, 0o644); err != nil {
			return fmt.Errorf("write %s: %w", path, err)
		}
		paths = append(paths, path)
		return nil
	}
	writePNG := func(name string, img *image.Paletted) error {
		data, err := EncodePNG(img)
		if err != nil {
			return err
		}
		return write(name, data)
	}

	for i, f := range frames {
		if err := writePNG(fmt.Sprintf("%s_frame_%02d.png", s.Name, i), f); err != nil {
			return nil, err
		}
	}
	sheet, err := Sheet(frames)
	if err != nil {
		return nil, err
	}
	if err := writePNG(s.Name+"_sheet.png", sheet); err != nil {
		return nil, err
	}
	gifData, err := EncodeGIF(s, frames, scale)
	if err != nil {
		return nil, err
	}
	if err := write(s.Name+".gif", gifData); err != nil {
		return nil, err
	}
	preview, err := Upscale(frames[0], scale)
	if err != nil {
		return nil, err
	}
	if err := writePNG(s.Name+"_preview.png", preview); err != nil {
		return nil, err
	}
	return paths, nil
}
