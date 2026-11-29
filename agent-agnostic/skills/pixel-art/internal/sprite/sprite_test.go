package sprite

import (
	"bytes"
	"fmt"
	"image/color"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	"pixelart/internal/palette"
)

const keyAlphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#$%&'()*+,-/:;<=>?@[]^_`{|}~"

type keyGen struct{ i int }

func (g *keyGen) next() string {
	s := string(keyAlphabet[g.i])
	g.i++
	return s
}

func def(g *keyGen, base string, shades ...string) *RampDef {
	rd := &RampDef{Base: base}
	for _, sh := range shades {
		k := g.next()
		switch sh {
		case "darker":
			rd.Keys.Darker = k
		case "dark":
			rd.Keys.Dark = k
		case "base":
			rd.Keys.Base = k
		case "light":
			rd.Keys.Light = k
		case "lighter":
			rd.Keys.Lighter = k
		}
	}
	return rd
}

func keysOf(k Keys) []string {
	return []string{k.Darker, k.Dark, k.Base, k.Light, k.Lighter}
}

func rampList(r *Roles) []*RampDef {
	if r == nil {
		return nil
	}
	out := []*RampDef{r.Primary, r.PrimaryAccent, r.Secondary, r.SecondaryAccent, r.Tertiary, r.TertiaryAccent}
	for i := range r.Neutrals {
		out = append(out, &r.Neutrals[i])
	}
	for i := range r.Aux {
		out = append(out, &r.Aux[i])
	}
	return out
}

func allKeys(s *Sprite) []byte {
	var out []byte
	if s.Mode == "fixed" {
		for _, c := range s.Colors {
			if c.Key != "" {
				out = append(out, c.Key[0])
			}
		}
		return out
	}
	for _, rd := range rampList(s.Roles) {
		if rd == nil {
			continue
		}
		for _, k := range keysOf(rd.Keys) {
			if k != "" {
				out = append(out, k[0])
			}
		}
	}
	return out
}

func makeFrames(size, n int, keys []byte) []Frame {
	cycle := append(append([]byte{}, keys...), '.')
	frames := make([]Frame, n)
	for f := range frames {
		rows := make([]string, size)
		for r := range rows {
			row := make([]byte, size)
			for c := range row {
				row[c] = cycle[(r*size+c+f)%len(cycle)]
			}
			rows[r] = string(row)
		}
		frames[f] = Frame{DurationMS: 100, Rows: rows}
	}
	return frames
}

func refill(s *Sprite) {
	n := len(s.Frames)
	if n == 0 {
		n = 1
	}
	s.Frames = makeFrames(s.Size, n, allKeys(s))
}

func dots(s *Sprite) {
	n := len(s.Frames)
	if n == 0 {
		n = 1
	}
	s.Frames = makeFrames(s.Size, n, nil)
}

func setChar(s *Sprite, frame, row, col int, ch byte) {
	b := []byte(s.Frames[frame-1].Rows[row-1])
	b[col-1] = ch
	s.Frames[frame-1].Rows[row-1] = string(b)
}

func fixedSprite(size, n, frames int) *Sprite {
	g := &keyGen{}
	s := &Sprite{Name: "fx", Size: size, Mode: "fixed"}
	for i := 0; i < n; i++ {
		s.Colors = append(s.Colors, FixedColor{
			Key:   g.next(),
			Color: fmt.Sprintf("#%02x%02x%02x", i*3+10, 200-i*3, i*2+5),
		})
	}
	s.Frames = makeFrames(size, frames, allKeys(s))
	return s
}

func roleSprite(size, neutrals, aux int) *Sprite {
	g := &keyGen{}
	r := &Roles{
		Primary:         def(g, "#5a6988", "darker", "dark", "base", "light", "lighter"),
		PrimaryAccent:   def(g, "#e4a672", "darker", "dark", "base"),
		Secondary:       def(g, "#b13e53", "darker", "dark", "base", "light", "lighter"),
		SecondaryAccent: def(g, "#38b764", "darker", "dark", "base"),
		Tertiary:        def(g, "#8b5a2b", "darker", "dark", "base", "light", "lighter"),
		TertiaryAccent:  def(g, "#73eff7", "darker", "dark", "base"),
	}
	for _, b := range []string{"#555555", "#bbbbbb"}[:neutrals] {
		r.Neutrals = append(r.Neutrals, *def(g, b, "dark", "base", "light"))
	}
	for _, b := range []string{"#ffcc00", "#800080", "#008080", "#ff69b4", "#6b8e23", "#4b0082"}[:aux] {
		r.Aux = append(r.Aux, *def(g, b, "base"))
	}
	s := &Sprite{Name: "ro", Size: size, Mode: "roles", Roles: r}
	refill(s)
	return s
}

func nrgba(t *testing.T, hex string) color.NRGBA {
	t.Helper()
	c, err := palette.ParseColor(hex)
	if err != nil {
		t.Fatalf("ParseColor(%q): %v", hex, err)
	}
	return color.NRGBA{R: c.R, G: c.G, B: c.B, A: 255}
}

func TestConstantsAndLimits(t *testing.T) {
	if RoleModeCap != 14 || MinRoleBases != 7 {
		t.Fatalf("RoleModeCap=%d MinRoleBases=%d", RoleModeCap, MinRoleBases)
	}
	if MinAccentContrast != palette.MinAccentContrast {
		t.Fatalf("MinAccentContrast = %v", MinAccentContrast)
	}
	for size, want := range map[int]int{16: 8, 32: 12, 64: 20} {
		if got := DefaultMaxColors(size); got != want {
			t.Errorf("DefaultMaxColors(%d) = %d, want %d", size, got, want)
		}
		if got := MaxColorsCeiling(size); got != size {
			t.Errorf("MaxColorsCeiling(%d) = %d, want %d", size, got, size)
		}
	}
}

func TestProblemString(t *testing.T) {
	tests := []struct {
		p    Problem
		want string
	}{
		{Problem{Frame: 1, Row: 2, Col: 3, Msg: "bad"}, "frame 1 row 2 col 3: bad"},
		{Problem{Frame: 2, Row: 5, Msg: "bad"}, "frame 2 row 5: bad"},
		{Problem{Frame: 2, Msg: "bad"}, "frame 2: bad"},
		{Problem{Msg: "bad"}, "bad"},
	}
	for _, tt := range tests {
		if got := tt.p.String(); got != tt.want {
			t.Errorf("String() = %q, want %q", got, tt.want)
		}
	}
}

func TestResultOK(t *testing.T) {
	if !(Result{}).OK() {
		t.Error("empty Result should be OK")
	}
	if (Result{Problems: []Problem{{Msg: "x"}}}).OK() {
		t.Error("Result with problems should not be OK")
	}
	if !(Result{Warnings: []string{"w"}}).OK() {
		t.Error("warnings must not affect OK")
	}
}

func TestParse(t *testing.T) {
	good, err := Marshal(fixedSprite(16, 3, 1))
	if err != nil {
		t.Fatal(err)
	}
	tests := []struct {
		name    string
		data    []byte
		wantErr bool
	}{
		{"valid", good, false},
		{"unknown field", []byte(`{"name":"x","size":16,"mode":"fixed","bogus":1,"frames":[]}`), true},
		{"unknown nested field", []byte(`{"name":"x","size":16,"mode":"fixed","frames":[{"duration_ms":100,"rows":[],"extra":1}]}`), true},
		{"trailing object", append(append([]byte{}, good...), []byte(`{}`)...), true},
		{"trailing garbage", append(append([]byte{}, good...), []byte(`x`)...), true},
		{"malformed", []byte(`{"name":`), true},
		{"empty", nil, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			s, err := Parse(tt.data)
			if tt.wantErr {
				if err == nil {
					t.Fatalf("expected error, got %+v", s)
				}
				return
			}
			if err != nil {
				t.Fatal(err)
			}
			if s == nil || s.Size != 16 {
				t.Fatalf("bad parse: %+v", s)
			}
		})
	}
}

func TestMarshalFormat(t *testing.T) {
	step, hue, maxc := 0.1, 8.0, 10
	s := roleSprite(16, 1, 0)
	s.Roles.Primary.Step = &step
	s.Roles.Primary.HueShift = &hue
	s.MaxColors = &maxc

	a, err := Marshal(s)
	if err != nil {
		t.Fatal(err)
	}
	b, err := Marshal(s)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(a, b) {
		t.Error("Marshal not deterministic")
	}
	if !bytes.HasSuffix(a, []byte("}\n")) {
		t.Errorf("missing trailing newline: %q", a[len(a)-5:])
	}
	if !bytes.HasPrefix(a, []byte("{\n  \"")) {
		t.Errorf("expected 2-space indent, got %q", a[:8])
	}
	if bytes.Contains(a, []byte(`"colors"`)) {
		t.Error("empty colors should be omitted")
	}
	if !bytes.Contains(a, []byte(`"max_colors": 10`)) {
		t.Error("max_colors should be present")
	}
	if bytes.Contains(a, []byte(`"darker": ""`)) {
		t.Error("empty shade keys should be omitted")
	}
}

func TestSaveLoadRoundTrip(t *testing.T) {
	step, hue, maxc := 0.1, 8.0, 10
	roles := roleSprite(32, 2, 2)
	roles.Roles.Secondary.Step = &step
	roles.Roles.Tertiary.HueShift = &hue
	roles.Roles.Neutrals[0].Name = "outline"
	roles.MaxColors = &maxc
	fixed := fixedSprite(16, 4, 2)

	for _, s := range []*Sprite{roles, fixed} {
		t.Run(s.Mode, func(t *testing.T) {
			path := filepath.Join(t.TempDir(), "nested", "deeper", "x.sprite.json")
			if err := Save(path, s); err != nil {
				t.Fatal(err)
			}
			got, err := Load(path)
			if err != nil {
				t.Fatal(err)
			}
			if !reflect.DeepEqual(got, s) {
				t.Errorf("round trip mismatch:\n got %+v\nwant %+v", got, s)
			}
			first, err := os.ReadFile(path)
			if err != nil {
				t.Fatal(err)
			}
			if err := Save(path, got); err != nil {
				t.Fatal(err)
			}
			second, err := os.ReadFile(path)
			if err != nil {
				t.Fatal(err)
			}
			if !bytes.Equal(first, second) {
				t.Error("Save output not deterministic")
			}
			want, err := Marshal(s)
			if err != nil {
				t.Fatal(err)
			}
			if !bytes.Equal(first, want) {
				t.Error("Save bytes differ from Marshal")
			}
		})
	}
}

func TestLoadErrors(t *testing.T) {
	dir := t.TempDir()
	if _, err := Load(filepath.Join(dir, "missing.sprite.json")); err == nil {
		t.Error("expected error for missing file")
	}
	bad := filepath.Join(dir, "bad.sprite.json")
	if err := os.WriteFile(bad, []byte(`{"unknown":1}`), 0o644); err != nil {
		t.Fatal(err)
	}
	if _, err := Load(bad); err == nil {
		t.Error("expected error for unknown field")
	}
}

func TestResolveFixed(t *testing.T) {
	s := fixedSprite(16, 4, 1)
	res, err := Resolve(s)
	if err != nil {
		t.Fatal(err)
	}
	if len(res.Entries) != 4 {
		t.Fatalf("entries = %d", len(res.Entries))
	}
	colors := res.Colors()
	for i, e := range res.Entries {
		if e.Key != s.Colors[i].Key[0] {
			t.Errorf("entry %d key = %q, want %q", i, e.Key, s.Colors[i].Key)
		}
		want := nrgba(t, s.Colors[i].Color)
		if colors[i] != want {
			t.Errorf("Colors()[%d] = %v, want %v", i, colors[i], want)
		}
		if e.Role != "fixed" {
			t.Errorf("entry %d role = %q", i, e.Role)
		}
		if e.Shade != "" {
			t.Errorf("entry %d shade = %q, want empty", i, e.Shade)
		}
	}
}

func TestResolveRolesOrder(t *testing.T) {
	s := roleSprite(32, 2, 2)
	res, err := Resolve(s)
	if err != nil {
		t.Fatal(err)
	}
	keys := allKeys(s)
	if len(res.Entries) != len(keys) {
		t.Fatalf("entries = %d, want %d", len(res.Entries), len(keys))
	}
	for i, e := range res.Entries {
		if e.Key != keys[i] {
			t.Errorf("entry %d key = %q, want %q", i, e.Key, keys[i])
		}
	}
	wantShades := []string{"darker", "dark", "base", "light", "lighter"}
	for i, want := range wantShades {
		e := res.Entries[i]
		if e.Role != "primary" || e.Shade != want {
			t.Errorf("entry %d = role %q shade %q, want primary/%s", i, e.Role, e.Shade, want)
		}
	}
	if res.Entries[5].Role != "primary_accent" {
		t.Errorf("entry 5 role = %q", res.Entries[5].Role)
	}
	first := res.Entries[0].Color
	if first == res.Entries[2].Color {
		t.Error("primary darker should differ from primary base")
	}
	base := nrgba(t, s.Roles.Primary.Base)
	got := res.Entries[2].Color
	if got.R != base.R || got.G != base.G || got.B != base.B {
		t.Errorf("primary base shade = %s, want %s", got.Hex(), s.Roles.Primary.Base)
	}
	var neutrals, aux int
	for _, e := range res.Entries {
		if strings.HasPrefix(e.Role, "neutrals[") {
			neutrals++
		}
		if strings.HasPrefix(e.Role, "aux[") {
			aux++
		}
	}
	if neutrals != 6 || aux != 2 {
		t.Errorf("neutral entries = %d, aux entries = %d", neutrals, aux)
	}
}

func TestResolveInvalid(t *testing.T) {
	s := fixedSprite(16, 3, 1)
	s.Size = 17
	if _, err := Resolve(s); err == nil {
		t.Error("Resolve should fail on invalid sprite")
	}
	if _, err := ToPaletted(s); err == nil {
		t.Error("ToPaletted should fail on invalid sprite")
	}
}

func TestToPalettedFixed(t *testing.T) {
	s := fixedSprite(16, 3, 3)
	imgs, err := ToPaletted(s)
	if err != nil {
		t.Fatal(err)
	}
	if len(imgs) != 3 {
		t.Fatalf("images = %d", len(imgs))
	}
	index := map[byte]uint8{}
	for i, c := range s.Colors {
		index[c.Key[0]] = uint8(i + 1)
	}
	for f, img := range imgs {
		if b := img.Bounds(); b.Dx() != 16 || b.Dy() != 16 {
			t.Fatalf("frame %d bounds = %v", f, b)
		}
		if len(img.Palette) != 4 {
			t.Fatalf("frame %d palette len = %d", f, len(img.Palette))
		}
		if img.Palette[0] != (color.NRGBA{}) {
			t.Errorf("palette[0] = %v, want transparent", img.Palette[0])
		}
		for i, c := range s.Colors {
			if img.Palette[i+1] != nrgba(t, c.Color) {
				t.Errorf("palette[%d] = %v", i+1, img.Palette[i+1])
			}
		}
		for y := 0; y < 16; y++ {
			for x := 0; x < 16; x++ {
				ch := s.Frames[f].Rows[y][x]
				want := uint8(0)
				if ch != '.' {
					want = index[ch]
				}
				if got := img.ColorIndexAt(x, y); got != want {
					t.Fatalf("frame %d (%d,%d) char %q index = %d, want %d", f, x, y, ch, got, want)
				}
			}
		}
	}
}

func TestToPalettedRoles(t *testing.T) {
	s := roleSprite(16, 1, 0)
	imgs, err := ToPaletted(s)
	if err != nil {
		t.Fatal(err)
	}
	res, err := Resolve(s)
	if err != nil {
		t.Fatal(err)
	}
	img := imgs[0]
	if len(img.Palette) != len(res.Entries)+1 {
		t.Fatalf("palette len = %d, entries = %d", len(img.Palette), len(res.Entries))
	}
	if img.Palette[0] != (color.NRGBA{}) {
		t.Errorf("palette[0] = %v", img.Palette[0])
	}
	cols := res.Colors()
	index := map[byte]uint8{}
	for i, e := range res.Entries {
		index[e.Key] = uint8(i + 1)
		if img.Palette[i+1] != cols[i] {
			t.Errorf("palette[%d] = %v, want %v", i+1, img.Palette[i+1], cols[i])
		}
	}
	for y := 0; y < 16; y++ {
		for x := 0; x < 16; x++ {
			ch := s.Frames[0].Rows[y][x]
			want := uint8(0)
			if ch != '.' {
				want = index[ch]
			}
			if got := img.ColorIndexAt(x, y); got != want {
				t.Fatalf("(%d,%d) char %q index = %d, want %d", x, y, ch, got, want)
			}
		}
	}
}

func TestRenderedColorsMatchesPalette(t *testing.T) {
	tests := []struct {
		name string
		s    *Sprite
		want int
	}{
		{"roles16", roleSprite(16, 1, 0), 5 + 3 + 5 + 3 + 5 + 3 + 3},
		{"roles32", roleSprite(32, 2, 3), 5 + 3 + 5 + 3 + 5 + 3 + 6 + 3},
		{"fixed", fixedSprite(32, 9, 2), 9},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res := Validate(tt.s)
			if !res.OK() {
				t.Fatalf("expected valid, got %v", res.Problems)
			}
			if res.RenderedColors != tt.want {
				t.Errorf("RenderedColors = %d, want %d", res.RenderedColors, tt.want)
			}
			imgs, err := ToPaletted(tt.s)
			if err != nil {
				t.Fatal(err)
			}
			if got := len(imgs[0].Palette) - 1; got != res.RenderedColors {
				t.Errorf("len(palette)-1 = %d, RenderedColors = %d", got, res.RenderedColors)
			}
		})
	}
}
