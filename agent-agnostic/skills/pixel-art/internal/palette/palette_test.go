package palette

import (
	"errors"
	"image/color"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"
)

func TestParseColorAccepts(t *testing.T) {
	tests := []struct {
		name  string
		input string
		want  Color
	}{
		{"hash lower", "#a1b2c3", Color{0xa1, 0xb2, 0xc3}},
		{"hash mixed case", "#a1B2c3", Color{0xa1, 0xb2, 0xc3}},
		{"no hash", "a1b2c3", Color{0xa1, 0xb2, 0xc3}},
		{"no hash upper", "A1B2C3", Color{0xa1, 0xb2, 0xc3}},
		{"black", "#000000", Color{0, 0, 0}},
		{"white", "ffffff", Color{255, 255, 255}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, err := ParseColor(tt.input)
			if err != nil {
				t.Fatalf("ParseColor(%q) error: %v", tt.input, err)
			}
			if got != tt.want {
				t.Fatalf("ParseColor(%q) = %v, want %v", tt.input, got, tt.want)
			}
		})
	}
}

func TestParseColorRejects(t *testing.T) {
	tests := []struct {
		name  string
		input string
	}{
		{"short form", "#abc"},
		{"non hex digits", "#gggggg"},
		{"empty", ""},
		{"only hash", "#"},
		{"too long", "#a1b2c3d4"},
		{"five digits", "a1b2c"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			_, err := ParseColor(tt.input)
			if err == nil {
				t.Fatalf("ParseColor(%q) expected error", tt.input)
			}
			if errors.Unwrap(err) == nil {
				t.Fatalf("ParseColor(%q) error %q is not wrapped", tt.input, err)
			}
		})
	}
}

func TestHex(t *testing.T) {
	tests := []struct {
		color Color
		want  string
	}{
		{Color{0, 0, 0}, "#000000"},
		{Color{255, 255, 255}, "#ffffff"},
		{Color{0xa1, 0xb2, 0xc3}, "#a1b2c3"},
		{Color{0x0f, 0x38, 0x0f}, "#0f380f"},
		{Color{0xAB, 0xCD, 0xEF}, "#abcdef"},
	}
	for _, tt := range tests {
		if got := tt.color.Hex(); got != tt.want {
			t.Errorf("%v.Hex() = %q, want %q", tt.color, got, tt.want)
		}
	}
}

func TestHexParseRoundTrip(t *testing.T) {
	for _, c := range []Color{{0, 0, 0}, {1, 2, 3}, {255, 128, 7}, {0xde, 0xad, 0xbe}} {
		got, err := ParseColor(c.Hex())
		if err != nil {
			t.Fatalf("ParseColor(%q) error: %v", c.Hex(), err)
		}
		if got != c {
			t.Errorf("round trip of %v = %v", c, got)
		}
	}
}

func TestNRGBA(t *testing.T) {
	tests := []struct {
		color Color
		want  color.NRGBA
	}{
		{Color{0, 0, 0}, color.NRGBA{0, 0, 0, 255}},
		{Color{1, 2, 3}, color.NRGBA{1, 2, 3, 255}},
		{Color{255, 255, 255}, color.NRGBA{255, 255, 255, 255}},
	}
	for _, tt := range tests {
		if got := tt.color.NRGBA(); got != tt.want {
			t.Errorf("%v.NRGBA() = %v, want %v", tt.color, got, tt.want)
		}
	}
}

func TestLoad(t *testing.T) {
	tests := []struct {
		name string
		data string
		want []Color
	}{
		{
			name: "plain",
			data: "#000000\n#ffffff\n",
			want: []Color{{0, 0, 0}, {255, 255, 255}},
		},
		{
			name: "no trailing newline",
			data: "#000000\nffffff",
			want: []Color{{0, 0, 0}, {255, 255, 255}},
		},
		{
			name: "comments and blanks",
			data: "; header\n\n#102030\n; middle\n\n\n405060\n;last\n",
			want: []Color{{0x10, 0x20, 0x30}, {0x40, 0x50, 0x60}},
		},
		{
			name: "order preserved",
			data: "#ff0000\n#00ff00\n#0000ff\n",
			want: []Color{{255, 0, 0}, {0, 255, 0}, {0, 0, 255}},
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, err := Load("custom", []byte(tt.data))
			if err != nil {
				t.Fatalf("Load error: %v", err)
			}
			if got.Name != "custom" {
				t.Errorf("Name = %q, want custom", got.Name)
			}
			if !slices.Equal(got.Colors, tt.want) {
				t.Errorf("Colors = %v, want %v", got.Colors, tt.want)
			}
		})
	}
}

func TestLoadErrors(t *testing.T) {
	tests := []struct {
		name string
		data string
	}{
		{"duplicate exact", "#112233\n#445566\n#112233\n"},
		{"duplicate across case and hash", "#ABCDEF\n#445566\nabcdef\n"},
		{"duplicate adjacent", "#112233\n#112233\n"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if _, err := Load("dup", []byte(tt.data)); err == nil {
				t.Fatal("expected duplicate error")
			}
		})
	}
}

func TestLoadInvalidColorWrapsError(t *testing.T) {
	_, err := Load("bad", []byte("#000000\n#zzzzzz\n"))
	if err == nil {
		t.Fatal("expected error for invalid color line")
	}
	if errors.Unwrap(err) == nil {
		t.Fatalf("error %q is not wrapped", err)
	}
}

func TestLoadFile(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "mine.hex")
	if err := os.WriteFile(path, []byte("; c\n#010203\n#040506\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	got, err := LoadFile(path)
	if err != nil {
		t.Fatalf("LoadFile error: %v", err)
	}
	if got.Name != "mine" {
		t.Errorf("Name = %q, want mine", got.Name)
	}
	want := []Color{{1, 2, 3}, {4, 5, 6}}
	if !slices.Equal(got.Colors, want) {
		t.Errorf("Colors = %v, want %v", got.Colors, want)
	}
}

func TestLoadFileMissingWrapsError(t *testing.T) {
	_, err := LoadFile(filepath.Join(t.TempDir(), "absent.hex"))
	if err == nil {
		t.Fatal("expected error for missing file")
	}
	if !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("error %q does not wrap os.ErrNotExist", err)
	}
}

func TestPresetSizes(t *testing.T) {
	tests := []struct {
		name string
		want int
	}{
		{"pico8", 16},
		{"gb4", 4},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			p, err := Preset(tt.name)
			if err != nil {
				t.Fatalf("Preset(%q) error: %v", tt.name, err)
			}
			if p.Name != tt.name {
				t.Errorf("Name = %q, want %q", p.Name, tt.name)
			}
			if len(p.Colors) != tt.want {
				t.Errorf("len(Colors) = %d, want %d", len(p.Colors), tt.want)
			}
			seen := map[Color]bool{}
			for _, c := range p.Colors {
				if seen[c] {
					t.Errorf("duplicate color %s", c.Hex())
				}
				seen[c] = true
			}
		})
	}
}

func TestPresetGB4Colors(t *testing.T) {
	p, err := Preset("gb4")
	if err != nil {
		t.Fatal(err)
	}
	var got []string
	for _, c := range p.Colors {
		got = append(got, c.Hex())
	}
	want := []string{"#0f380f", "#306230", "#8bac0f", "#9bbc0f"}
	if !slices.Equal(got, want) {
		t.Errorf("gb4 = %v, want %v", got, want)
	}
}

func TestPresetPico8Colors(t *testing.T) {
	p, err := Preset("pico8")
	if err != nil {
		t.Fatal(err)
	}
	if len(p.Colors) != 16 {
		t.Fatalf("len = %d, want 16", len(p.Colors))
	}
	if got := p.Colors[0].Hex(); got != "#000000" {
		t.Errorf("first = %s, want #000000", got)
	}
	if got := p.Colors[15].Hex(); got != "#ffccaa" {
		t.Errorf("last = %s, want #ffccaa", got)
	}
	have := map[string]bool{}
	for _, c := range p.Colors {
		have[c.Hex()] = true
	}
	for _, hex := range []string{"#1d2b53", "#7e2553", "#008751", "#ab5236", "#5f574f", "#c2c3c7", "#fff1e8", "#ff004d", "#ffa300", "#ffec27", "#00e436", "#29adff", "#83769c", "#ff77a8"} {
		if !have[hex] {
			t.Errorf("pico8 missing %s", hex)
		}
	}
}

func TestPresetUnknown(t *testing.T) {
	for _, name := range []string{"nope", "", "PICO8"} {
		t.Run(name, func(t *testing.T) {
			_, err := Preset(name)
			if err == nil {
				t.Fatalf("Preset(%q) expected error", name)
			}
			for _, known := range []string{"gb4", "pico8"} {
				if !strings.Contains(err.Error(), known) {
					t.Errorf("error %q does not name known preset %q", err, known)
				}
			}
		})
	}
}

func TestPresetNames(t *testing.T) {
	got := PresetNames()
	want := []string{"gb4", "pico8"}
	if !slices.Equal(got, want) {
		t.Fatalf("PresetNames() = %v, want %v", got, want)
	}
	for _, name := range got {
		if _, err := Preset(name); err != nil {
			t.Errorf("Preset(%q) error: %v", name, err)
		}
	}
}

func TestGoModExact(t *testing.T) {
	data, err := os.ReadFile(filepath.Join("..", "..", "go.mod"))
	if err != nil {
		t.Fatalf("read go.mod: %v", err)
	}
	const want = "module pixelart\n\ngo 1.22\n"
	if string(data) != want {
		t.Fatalf("go.mod = %q, want %q", data, want)
	}
}
