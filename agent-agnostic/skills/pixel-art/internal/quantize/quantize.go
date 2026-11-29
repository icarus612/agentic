// Package quantize turns images into validated sprite sources.
package quantize

import (
	"errors"
	"fmt"
	"image"
	"sort"

	"pixelart/internal/palette"
	"pixelart/internal/sprite"
)

// Quantization modes, dither modes and resample modes.
const (
	ModeRoles       = "roles"
	ModeFixed       = "fixed"
	DitherNone      = "none"
	DitherFS        = "fs"
	ResampleBox     = "box"
	ResampleNearest = "nearest"
)

const (
	// DefaultAlphaThreshold is the alpha below which a cell is transparent.
	DefaultAlphaThreshold = 128
	// DefaultDurationMS is the default frame duration.
	DefaultDurationMS = 100

	minDurationMS = 20
	maxDurationMS = 10000
)

var (
	// ErrUsage marks invalid options (CLI exit 2).
	ErrUsage = errors.New("usage error")
	// ErrUnquantizable marks input that cannot be quantized (CLI exit 1).
	ErrUnquantizable = errors.New("cannot quantize")
)

// Options configures Quantize.
type Options struct {
	Size           int
	Mode           string
	Colors         int
	Palette        *palette.Palette
	Dither         string
	Resample       string
	AlphaThreshold int
	DurationMS     int
	Name           string
}

// DefaultOptions returns the default options for a canvas size.
func DefaultOptions(size int) Options {
	return Options{
		Size:           size,
		AlphaThreshold: DefaultAlphaThreshold,
		DurationMS:     DefaultDurationMS,
		Resample:       ResampleBox,
		Dither:         DitherNone,
	}
}

// Result is a quantized sprite with its validator warnings and quantizer notes.
type Result struct {
	Sprite   *sprite.Sprite
	Warnings []string
}

type frameData struct {
	labs   []palette.OKLab
	cols   []palette.Color
	opaque []bool
}

type entry struct {
	col palette.Color
	lab palette.OKLab
	lch palette.OKLCH
	n   int
}

type settings struct {
	size       int
	mode       string
	budget     int
	pal        *palette.Palette
	dither     bool
	durationMS int
}

func usageError(msg string) error {
	return fmt.Errorf("%w: %s", ErrUsage, msg)
}

func unquantizableError(msg string) error {
	return fmt.Errorf("%w: %s", ErrUnquantizable, msg)
}

func resolve(images []image.Image, opt Options) (settings, error) {
	var s settings
	if len(images) == 0 {
		return s, usageError("no images given")
	}
	for i, img := range images {
		if img == nil {
			return s, usageError(fmt.Sprintf("image %d is nil", i+1))
		}
	}
	if opt.Size != 16 && opt.Size != 32 && opt.Size != 64 {
		return s, usageError(fmt.Sprintf("size %d is not one of 16, 32, 64", opt.Size))
	}
	switch opt.Dither {
	case "", DitherNone:
	case DitherFS:
		s.dither = true
	default:
		return s, usageError(fmt.Sprintf("unknown dither %q (use none or fs)", opt.Dither))
	}
	switch opt.Resample {
	case "", ResampleBox, ResampleNearest:
	default:
		return s, usageError(fmt.Sprintf("unknown resample %q (use box or nearest)", opt.Resample))
	}
	if opt.AlphaThreshold < 0 || opt.AlphaThreshold > 255 {
		return s, usageError(fmt.Sprintf("alpha threshold %d is outside 0..255", opt.AlphaThreshold))
	}
	s.durationMS = opt.DurationMS
	if s.durationMS == 0 {
		s.durationMS = DefaultDurationMS
	}
	if s.durationMS < minDurationMS || s.durationMS > maxDurationMS {
		return s, usageError(fmt.Sprintf("duration %d ms is outside %d..%d", s.durationMS, minDurationMS, maxDurationMS))
	}
	if opt.Colors != 0 && (opt.Colors < 2 || opt.Colors > opt.Size) {
		return s, usageError(fmt.Sprintf("--colors %d is outside 2..%d", opt.Colors, opt.Size))
	}
	s.mode = opt.Mode
	switch s.mode {
	case "":
		s.mode = ModeRoles
		if opt.Palette != nil {
			s.mode = ModeFixed
		}
	case ModeRoles:
		if opt.Palette != nil {
			return s, usageError("a palette needs --mode fixed, not roles")
		}
	case ModeFixed:
	default:
		return s, usageError(fmt.Sprintf("unknown mode %q (use roles or fixed)", opt.Mode))
	}
	if opt.Palette != nil && len(opt.Palette.Colors) == 0 {
		return s, usageError(fmt.Sprintf("palette %q has no colors", opt.Palette.Name))
	}
	s.size = opt.Size
	s.pal = opt.Palette
	s.budget = opt.Colors
	if s.budget == 0 {
		s.budget = sprite.DefaultMaxColors(opt.Size)
	}
	if s.mode == ModeRoles && opt.Colors != 0 && opt.Colors < sprite.MinRoleBases {
		return s, usageError(fmt.Sprintf("--colors %d is below the role mode minimum of %d; use --mode fixed for fewer colors", opt.Colors, sprite.MinRoleBases))
	}
	return s, nil
}

// Quantize converts each image to one frame of a validated sprite sharing one palette.
func Quantize(images []image.Image, opt Options) (*Result, error) {
	s, err := resolve(images, opt)
	if err != nil {
		return nil, err
	}
	frames := make([]frameData, len(images))
	for i, img := range images {
		frames[i] = prepare(img, s.size, opt.Resample, opt.AlphaThreshold)
	}
	entries := pool(frames)
	if len(entries) == 0 {
		return nil, unquantizableError(fmt.Sprintf("the image has no opaque pixels at alpha threshold %d", opt.AlphaThreshold))
	}

	out := &sprite.Sprite{Name: opt.Name, Size: s.size, Mode: s.mode}
	if opt.Colors != 0 {
		colors := opt.Colors
		out.MaxColors = &colors
	}
	var notes []string
	if s.mode == ModeRoles {
		built, err := quantizeRoles(entries, frames, s)
		if err != nil {
			return nil, err
		}
		out.Roles, out.Frames, notes = built.roles, built.frames, built.notes
	} else {
		built, err := quantizeFixed(entries, frames, s)
		if err != nil {
			return nil, err
		}
		out.Colors, out.Frames = built.colors, built.frames
	}

	res := sprite.Validate(out)
	if !res.OK() {
		return nil, fmt.Errorf("quantized sprite is invalid: %s", res.Problems[0])
	}
	return &Result{Sprite: out, Warnings: append(append([]string(nil), res.Warnings...), notes...)}, nil
}

func prepare(img image.Image, size int, resample string, threshold int) frameData {
	cells := resampleCells(img, size, resample)
	f := frameData{
		labs:   make([]palette.OKLab, len(cells)),
		cols:   make([]palette.Color, len(cells)),
		opaque: make([]bool, len(cells)),
	}
	for i, c := range cells {
		if int(c.alpha) < threshold {
			continue
		}
		f.opaque[i] = true
		f.cols[i] = c.col
		f.labs[i] = palette.ToOKLab(c.col)
	}
	return f
}

func pool(frames []frameData) []entry {
	counts := map[palette.Color]int{}
	for _, f := range frames {
		for i, ok := range f.opaque {
			if ok {
				counts[f.cols[i]]++
			}
		}
	}
	entries := make([]entry, 0, len(counts))
	for col, n := range counts {
		entries = append(entries, entry{col: col, lab: palette.ToOKLab(col), lch: palette.ToOKLCH(col), n: n})
	}
	sort.Slice(entries, func(i, j int) bool { return colorLess(entries[i].col, entries[j].col) })
	return entries
}

func colorLess(a, b palette.Color) bool {
	if a.R != b.R {
		return a.R < b.R
	}
	if a.G != b.G {
		return a.G < b.G
	}
	return a.B < b.B
}

// keyAlphabet lists palette keys in assignment order: 0-9, A-Z, a-z, then remaining punctuation.
func keyAlphabet() []byte {
	var keys []byte
	for c := byte('0'); c <= '9'; c++ {
		keys = append(keys, c)
	}
	for c := byte('A'); c <= 'Z'; c++ {
		keys = append(keys, c)
	}
	for c := byte('a'); c <= 'z'; c++ {
		keys = append(keys, c)
	}
	for c := byte(0x21); c <= 0x7E; c++ {
		switch {
		case c >= '0' && c <= '9', c >= 'A' && c <= 'Z', c >= 'a' && c <= 'z':
		case c == '.', c == '"', c == '\\':
		default:
			keys = append(keys, c)
		}
	}
	return keys
}

func keySequence(n int) ([]byte, error) {
	alphabet := keyAlphabet()
	if n > len(alphabet) {
		return nil, unquantizableError(fmt.Sprintf("%d palette keys exceed the %d available", n, len(alphabet)))
	}
	return alphabet[:n], nil
}

// buildFrames renders cell assignments (-1 transparent) into sprite frames using keyOf per candidate index.
func buildFrames(assign [][]int, keyOf []byte, size, durationMS int) []sprite.Frame {
	frames := make([]sprite.Frame, len(assign))
	for fi, cells := range assign {
		rows := make([]string, size)
		for y := range rows {
			row := make([]byte, size)
			for x := range row {
				row[x] = '.'
				if k := cells[y*size+x]; k >= 0 {
					row[x] = keyOf[k]
				}
			}
			rows[y] = string(row)
		}
		frames[fi] = sprite.Frame{DurationMS: durationMS, Rows: rows}
	}
	return frames
}

func usedSet(assign [][]int, n int) []bool {
	used := make([]bool, n)
	for _, cells := range assign {
		for _, k := range cells {
			if k >= 0 {
				used[k] = true
			}
		}
	}
	return used
}
