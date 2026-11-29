// Package sprite defines the sprite source file format, its validator, and
// palette resolution.
package sprite

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"image"
	"image/color"
	"io"
	"os"
	"path/filepath"

	"pixelart/internal/palette"
)

const (
	// RoleModeCap is the maximum number of base colors in role mode.
	RoleModeCap = 14
	// MinRoleBases is the minimum number of base colors in role mode.
	MinRoleBases = 7
	// MinAccentContrast is the least contrast an accent needs against its main.
	MinAccentContrast = palette.MinAccentContrast
)

// DefaultMaxColors returns the default base color limit for a canvas size.
func DefaultMaxColors(size int) int { return size/4 + 4 }

// MaxColorsCeiling returns the largest base color limit allowed for a canvas size.
func MaxColorsCeiling(size int) int { return size }

// Keys maps shade names to palette keys; an empty string means the shade is not used.
type Keys struct {
	Darker  string `json:"darker,omitempty"`
	Dark    string `json:"dark,omitempty"`
	Base    string `json:"base,omitempty"`
	Light   string `json:"light,omitempty"`
	Lighter string `json:"lighter,omitempty"`
}

// RampDef declares one ramp: a base color, optional ramp parameters, and shade keys.
type RampDef struct {
	Name     string   `json:"name,omitempty"`
	Base     string   `json:"base"`
	Step     *float64 `json:"step,omitempty"`
	HueShift *float64 `json:"hue_shift,omitempty"`
	Keys     Keys     `json:"keys"`
}

// Roles holds the role slots of a role-mode sprite.
type Roles struct {
	Primary         *RampDef  `json:"primary"`
	PrimaryAccent   *RampDef  `json:"primary_accent"`
	Secondary       *RampDef  `json:"secondary"`
	SecondaryAccent *RampDef  `json:"secondary_accent"`
	Tertiary        *RampDef  `json:"tertiary"`
	TertiaryAccent  *RampDef  `json:"tertiary_accent"`
	Neutrals        []RampDef `json:"neutrals"`
	Aux             []RampDef `json:"aux"`
}

// FixedColor is one exact color of a fixed-mode sprite.
type FixedColor struct {
	Key   string `json:"key"`
	Color string `json:"color"`
}

// Frame is one animation frame: a duration and size rows of palette keys.
type Frame struct {
	DurationMS int      `json:"duration_ms"`
	Rows       []string `json:"rows"`
}

// Sprite is the sprite source file.
type Sprite struct {
	Name      string       `json:"name"`
	Size      int          `json:"size"`
	Mode      string       `json:"mode"`
	MaxColors *int         `json:"max_colors,omitempty"`
	Roles     *Roles       `json:"roles,omitempty"`
	Colors    []FixedColor `json:"colors,omitempty"`
	Frames    []Frame      `json:"frames"`
}

// Parse decodes a sprite source file, rejecting unknown fields and trailing data.
func Parse(data []byte) (*Sprite, error) {
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.DisallowUnknownFields()
	var s Sprite
	if err := dec.Decode(&s); err != nil {
		return nil, fmt.Errorf("parse sprite: %w", err)
	}
	if err := dec.Decode(&struct{}{}); !errors.Is(err, io.EOF) {
		return nil, errors.New("parse sprite: unexpected data after the sprite object")
	}
	return &s, nil
}

// Load reads and parses a sprite source file.
func Load(path string) (*Sprite, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, fmt.Errorf("load sprite: %w", err)
	}
	s, err := Parse(data)
	if err != nil {
		return nil, fmt.Errorf("load %s: %w", path, err)
	}
	return s, nil
}

// Marshal encodes a sprite as deterministic two-space-indented JSON with a trailing newline.
func Marshal(s *Sprite) ([]byte, error) {
	data, err := json.MarshalIndent(s, "", "  ")
	if err != nil {
		return nil, fmt.Errorf("marshal sprite: %w", err)
	}
	return append(data, '\n'), nil
}

// Save writes a sprite source file, creating parent directories.
func Save(path string, s *Sprite) error {
	data, err := Marshal(s)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return fmt.Errorf("save sprite: %w", err)
	}
	if err := os.WriteFile(path, data, 0o644); err != nil {
		return fmt.Errorf("save sprite: %w", err)
	}
	return nil
}

// ToPaletted renders each frame as a size x size paletted image whose index 0 is transparent.
func ToPaletted(s *Sprite) ([]*image.Paletted, error) {
	res, err := Resolve(s)
	if err != nil {
		return nil, err
	}
	pal := color.Palette{color.NRGBA{}}
	index := make(map[byte]uint8, len(res.Entries))
	for i, e := range res.Entries {
		pal = append(pal, e.Color.NRGBA())
		index[e.Key] = uint8(i + 1)
	}
	frames := make([]*image.Paletted, 0, len(s.Frames))
	for _, f := range s.Frames {
		img := image.NewPaletted(image.Rect(0, 0, s.Size, s.Size), pal)
		for y, row := range f.Rows {
			for x := 0; x < len(row); x++ {
				img.SetColorIndex(x, y, index[row[x]])
			}
		}
		frames = append(frames, img)
	}
	return frames, nil
}
