package sprite_test

import (
	"fmt"
	"path/filepath"
	"strings"
	"testing"

	"pixelart/internal/palette"
	"pixelart/internal/sprite"
)

const keyPool = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&'()*+,-/:;<=>?@[]^_`{|}"

type builder struct {
	next int
	keys []byte
}

func (b *builder) ramp(t *testing.T, hex string) sprite.RampDef {
	t.Helper()
	base, err := palette.ParseColor(hex)
	if err != nil {
		t.Fatal(err)
	}
	r, err := palette.GenerateRamp(base, palette.DefaultStep, palette.DefaultHueShift)
	if err != nil {
		t.Fatal(err)
	}
	var k sprite.Keys
	slots := []*string{&k.Darker, &k.Dark, &k.Base, &k.Light, &k.Lighter}
	for i := range slots {
		if !r.Available[i] {
			continue
		}
		key := keyPool[b.next]
		b.next++
		*slots[i] = string(key)
		b.keys = append(b.keys, key)
	}
	return sprite.RampDef{Base: hex, Keys: k}
}

func (b *builder) rows(size int) []string {
	rows := make([]string, size)
	n := 0
	for y := range rows {
		var sb strings.Builder
		for x := 0; x < size; x++ {
			if (x+y)%7 == 0 {
				sb.WriteByte('.')
				continue
			}
			sb.WriteByte(b.keys[n%len(b.keys)])
			n++
		}
		rows[y] = sb.String()
	}
	return rows
}

func roleSprite(t *testing.T, size, aux int) *sprite.Sprite {
	t.Helper()
	b := &builder{}
	mains := []string{"#5a6988", "#b13e53", "#8b5a2b"}
	r := &sprite.Roles{}
	defs := make([]sprite.RampDef, 0, 3)
	for _, m := range mains {
		defs = append(defs, b.ramp(t, m))
	}
	r.Primary, r.Secondary, r.Tertiary = &defs[0], &defs[1], &defs[2]
	accents := make([]sprite.RampDef, 3)
	for i, m := range mains {
		base, _ := palette.ParseColor(m)
		accents[i] = b.ramp(t, palette.SuggestAccents(base)[0].Color.Hex())
	}
	r.PrimaryAccent, r.SecondaryAccent, r.TertiaryAccent = &accents[0], &accents[1], &accents[2]
	r.Neutrals = []sprite.RampDef{b.ramp(t, "#555555")}
	auxHex := []string{"#2a9d8f", "#e9c46a", "#f4a261", "#264653", "#9b5de5", "#00bbf9"}
	for i := 0; i < aux; i++ {
		r.Aux = append(r.Aux, b.ramp(t, auxHex[i]))
	}
	return &sprite.Sprite{
		Name: "e2e", Size: size, Mode: "roles", Roles: r,
		Frames: []sprite.Frame{
			{DurationMS: 100, Rows: b.rows(size)},
			{DurationMS: 150, Rows: b.rows(size)},
		},
	}
}

func TestE2ERoleSpriteWithGeneratedAccentsAndFullRamps(t *testing.T) {
	s := roleSprite(t, 16, 0)
	path := filepath.Join(t.TempDir(), "nested", "e2e.sprite.json")
	if err := sprite.Save(path, s); err != nil {
		t.Fatal(err)
	}
	loaded, err := sprite.Load(path)
	if err != nil {
		t.Fatal(err)
	}
	res := sprite.Validate(loaded)
	if !res.OK() {
		t.Fatalf("problems: %v", res.Problems)
	}
	if res.BaseCount != 7 || res.Limit != 8 || res.LimitSource != "default" {
		t.Fatalf("base=%d limit=%d src=%q", res.BaseCount, res.Limit, res.LimitSource)
	}
	frames, err := sprite.ToPaletted(loaded)
	if err != nil {
		t.Fatal(err)
	}
	if len(frames) != 2 || res.RenderedColors != len(frames[0].Palette)-1 {
		t.Fatalf("frames=%d rendered=%d palette=%d", len(frames), res.RenderedColors, len(frames[0].Palette))
	}
	if res.RenderedColors <= res.Limit {
		t.Fatalf("shades must be free: rendered %d should exceed base limit %d", res.RenderedColors, res.Limit)
	}
}

func TestE2EAccentsFromSuggestAccentsAlwaysPassR3(t *testing.T) {
	for _, m := range []string{"#5a6988", "#000055", "#550000", "#ffff55", "#aaffff", "#808080"} {
		base, _ := palette.ParseColor(m)
		for i, a := range palette.SuggestAccents(base) {
			if c := palette.Contrast(base, a.Color); c < palette.MinAccentContrast {
				t.Errorf("%s candidate %d contrast %.3f", m, i, c)
			}
		}
	}
}

func TestE2ELimitByRolesAndSize(t *testing.T) {
	tests := []struct {
		size, aux int
		wantOK    bool
	}{
		{16, 0, true},
		{16, 2, false},
		{32, 5, true},
		{32, 6, false},
		{64, 6, true},
	}
	for _, tt := range tests {
		t.Run(fmt.Sprintf("%dpx_aux%d", tt.size, tt.aux), func(t *testing.T) {
			res := sprite.Validate(roleSprite(t, tt.size, tt.aux))
			if res.OK() != tt.wantOK {
				t.Fatalf("ok=%v want %v base=%d limit=%d problems=%v", res.OK(), tt.wantOK, res.BaseCount, res.Limit, res.Problems)
			}
		})
	}
}

func TestE2EAcceptsOnlyAvailableShadesAtExtremes(t *testing.T) {
	s := roleSprite(t, 16, 0)
	s.Roles.Neutrals[0] = sprite.RampDef{Base: "#000000", Keys: sprite.Keys{Dark: "~", Base: "!"}}
	res := sprite.Validate(s)
	if res.OK() {
		t.Fatal("black with a dark key must fail R4")
	}
}
