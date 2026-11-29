// Package palette holds colors, fixed palettes, and color math for pixel art.
package palette

import (
	"errors"
	"fmt"
	"image/color"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

// Color is an opaque 8-bit sRGB color.
type Color struct{ R, G, B uint8 }

// Hex returns the color as lowercase "#rrggbb".
func (c Color) Hex() string {
	return fmt.Sprintf("#%02x%02x%02x", c.R, c.G, c.B)
}

// NRGBA returns the color as a fully opaque color.NRGBA.
func (c Color) NRGBA() color.NRGBA {
	return color.NRGBA{R: c.R, G: c.G, B: c.B, A: 255}
}

// ErrInvalidColor is wrapped by every ParseColor rejection.
var ErrInvalidColor = errors.New("invalid color")

// ParseColor parses "#rrggbb" or "rrggbb" (any hex case). Every failure wraps
// ErrInvalidColor.
func ParseColor(s string) (Color, error) {
	digits := strings.TrimPrefix(s, "#")
	if len(digits) != 6 {
		return Color{}, fmt.Errorf("parse color %q: want 6 hex digits: %w", s, ErrInvalidColor)
	}
	for _, r := range digits {
		if !strings.ContainsRune("0123456789abcdefABCDEF", r) {
			return Color{}, fmt.Errorf("parse color %q: invalid hex digit %q: %w", s, r, ErrInvalidColor)
		}
	}
	v, err := strconv.ParseUint(digits, 16, 32)
	if err != nil {
		return Color{}, fmt.Errorf("parse color %q: %v: %w", s, err, ErrInvalidColor)
	}
	return Color{R: uint8(v >> 16), G: uint8(v >> 8), B: uint8(v)}, nil
}

// Palette is a named, ordered list of distinct colors.
type Palette struct {
	Name   string
	Colors []Color
}

// Load parses .hex text: one color per line, blank lines and lines starting
// with ";" ignored. Duplicate colors are an error.
func Load(name string, data []byte) (Palette, error) {
	pal := Palette{Name: name}
	seen := make(map[Color]int)
	for i, line := range strings.Split(string(data), "\n") {
		line = strings.TrimSpace(line)
		if line == "" || strings.HasPrefix(line, ";") {
			continue
		}
		c, err := ParseColor(line)
		if err != nil {
			return Palette{}, fmt.Errorf("palette %q line %d: %w", name, i+1, err)
		}
		if first, dup := seen[c]; dup {
			return Palette{}, fmt.Errorf("palette %q line %d: duplicate color %s (first on line %d)", name, i+1, c.Hex(), first)
		}
		seen[c] = i + 1
		pal.Colors = append(pal.Colors, c)
	}
	return pal, nil
}

// LoadFile loads a .hex palette file; the palette name is the file base name
// without its extension.
func LoadFile(path string) (Palette, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return Palette{}, fmt.Errorf("load palette file: %w", err)
	}
	base := filepath.Base(path)
	return Load(strings.TrimSuffix(base, filepath.Ext(base)), data)
}
