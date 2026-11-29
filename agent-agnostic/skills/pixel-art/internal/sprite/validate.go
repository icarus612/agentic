package sprite

import (
	"fmt"
	"image/color"
	"strings"

	"pixelart/internal/palette"
)

const (
	modeRoles = "roles"
	modeFixed = "fixed"

	minDurationMS = 20
	maxDurationMS = 10000
	maxAux        = 6
	maxNeutrals   = 2
	neutralChroma = 0.06
	smallSize     = 16
)

// Problem is one validation failure. Frame, Row, and Col are 1-based; 0 means not applicable.
type Problem struct {
	Frame, Row, Col int
	Msg             string
}

// String formats the problem with only its applicable position parts.
func (p Problem) String() string {
	var parts []string
	if p.Frame > 0 {
		parts = append(parts, fmt.Sprintf("frame %d", p.Frame))
	}
	if p.Row > 0 {
		parts = append(parts, fmt.Sprintf("row %d", p.Row))
	}
	if p.Col > 0 {
		parts = append(parts, fmt.Sprintf("col %d", p.Col))
	}
	if len(parts) == 0 {
		return p.Msg
	}
	return strings.Join(parts, " ") + ": " + p.Msg
}

// Result is the outcome of validating a sprite.
type Result struct {
	Problems       []Problem
	Warnings       []string
	Limit          int
	LimitSource    string
	BaseCount      int
	RenderedColors int
}

// OK reports whether validation found no problems.
func (r Result) OK() bool { return len(r.Problems) == 0 }

// Entry is one opaque palette color with the key that selects it.
type Entry struct {
	Key   byte
	Color palette.Color
	Role  string
	Shade string
}

// Resolved is the resolved palette in palette order, excluding transparent.
type Resolved struct {
	Entries []Entry
}

// Colors returns the opaque palette colors in entry order.
func (r Resolved) Colors() []color.NRGBA {
	out := make([]color.NRGBA, len(r.Entries))
	for i, e := range r.Entries {
		out[i] = e.Color.NRGBA()
	}
	return out
}

// Validate checks a sprite against every rule and reports all problems in one pass.
func Validate(s *Sprite) Result {
	res, _ := analyze(s)
	return res
}

// Resolve returns the sprite's palette, or an error wrapping the first problem if it does not validate.
func Resolve(s *Sprite) (Resolved, error) {
	res, entries := analyze(s)
	if !res.OK() {
		return Resolved{}, fmt.Errorf("sprite does not validate: %s", res.Problems[0])
	}
	return Resolved{Entries: entries}, nil
}

type analysis struct {
	res     Result
	entries []Entry
}

func (a *analysis) problem(msg string) {
	a.res.Problems = append(a.res.Problems, Problem{Msg: msg})
}

func (a *analysis) warn(msg string) {
	a.res.Warnings = append(a.res.Warnings, msg)
}

func validSize(size int) bool { return size == 16 || size == 32 || size == 64 }

func validKey(key string) bool {
	if len(key) != 1 {
		return false
	}
	c := key[0]
	return c >= 0x21 && c <= 0x7E && c != '.' && c != '"' && c != '\\'
}

func parseHex(s string) (palette.Color, bool) {
	if !strings.HasPrefix(s, "#") {
		return palette.Color{}, false
	}
	c, err := palette.ParseColor(s)
	return c, err == nil
}

func analyze(s *Sprite) (Result, []Entry) {
	a := &analysis{}
	if s == nil {
		a.problem("sprite is empty")
		return a.res, nil
	}
	if !validSize(s.Size) {
		a.problem(fmt.Sprintf("size %d is not one of 16, 32, 64", s.Size))
	}
	a.checkLimit(s)
	switch s.Mode {
	case modeRoles:
		if s.Colors != nil {
			a.problem("mode roles does not take a colors list; use mode fixed")
		}
		a.checkRoles(s)
	case modeFixed:
		if s.Roles != nil {
			a.problem("mode fixed does not take roles; use mode roles")
		}
		a.checkFixed(s)
	case "":
		a.problem("mode is required: roles or fixed")
	default:
		a.problem(fmt.Sprintf("mode %q is not one of roles, fixed", s.Mode))
	}
	keys := a.checkPalette()
	used := a.checkFrames(s, keys)
	a.warnUnused(used)
	return a.res, a.entries
}

func (a *analysis) checkLimit(s *Sprite) {
	a.res.Limit, a.res.LimitSource = DefaultMaxColors(s.Size), "default"
	if s.MaxColors == nil {
		return
	}
	a.res.Limit, a.res.LimitSource = *s.MaxColors, "file"
	if *s.MaxColors < 2 || (validSize(s.Size) && *s.MaxColors > MaxColorsCeiling(s.Size)) {
		a.problem(fmt.Sprintf("max_colors %d is outside 2..%d", *s.MaxColors, s.Size))
	}
}

func (a *analysis) checkFixed(s *Sprite) {
	a.res.BaseCount = len(s.Colors)
	if len(s.Colors) < 1 || len(s.Colors) > a.res.Limit {
		a.problem(fmt.Sprintf("fixed mode needs 1..%d colors (limit from %s), found %d", a.res.Limit, a.res.LimitSource, len(s.Colors)))
	}
	for i, fc := range s.Colors {
		c, ok := parseHex(fc.Color)
		if !ok {
			a.problem(fmt.Sprintf("colors[%d]: %q is not a #RRGGBB color", i, fc.Color))
		}
		if !validKey(fc.Key) {
			a.problem(fmt.Sprintf("colors[%d]: key %q is not a single printable ASCII character other than . \" \\", i, fc.Key))
			continue
		}
		if !ok {
			a.entries = append(a.entries, Entry{Key: fc.Key[0], Role: "fixed"})
			a.markBad()
			continue
		}
		a.entries = append(a.entries, Entry{Key: fc.Key[0], Color: c, Role: "fixed"})
	}
}

// badColor marks entries whose color failed to parse so palette checks skip them.
const badColor = "bad"

func (a *analysis) markBad() {
	a.entries[len(a.entries)-1].Shade = badColor
}

type slot struct {
	role string
	def  *RampDef
}

func (a *analysis) checkRoles(s *Sprite) {
	if s.Roles == nil {
		a.problem("mode roles requires a roles object")
		return
	}
	r := s.Roles
	var slots []slot
	for _, m := range []struct {
		name string
		def  *RampDef
	}{
		{"primary", r.Primary}, {"primary_accent", r.PrimaryAccent},
		{"secondary", r.Secondary}, {"secondary_accent", r.SecondaryAccent},
		{"tertiary", r.Tertiary}, {"tertiary_accent", r.TertiaryAccent},
	} {
		if m.def == nil {
			a.problem(fmt.Sprintf("roles.%s is required", m.name))
			continue
		}
		slots = append(slots, slot{m.name, m.def})
	}
	if n := len(r.Neutrals); n < 1 || n > maxNeutrals {
		a.problem(fmt.Sprintf("roles.neutrals needs 1..%d ramps, found %d", maxNeutrals, n))
	}
	if len(r.Aux) > maxAux {
		a.problem(fmt.Sprintf("roles.aux holds at most %d ramps, found %d", maxAux, len(r.Aux)))
	}
	for i := range r.Neutrals {
		slots = append(slots, slot{indexedRole("neutrals", i, r.Neutrals[i].Name), &r.Neutrals[i]})
	}
	for i := range r.Aux {
		slots = append(slots, slot{indexedRole("aux", i, r.Aux[i].Name), &r.Aux[i]})
	}
	if len(r.Aux) > 0 && s.Size == smallSize {
		a.warn("aux colors are rarely needed at 16 px")
	}

	a.res.BaseCount = len(slots)
	if a.res.Limit < MinRoleBases {
		a.problem(fmt.Sprintf("limit %d (from %s) is below the role mode minimum of %d base colors; use mode fixed for fewer colors", a.res.Limit, a.res.LimitSource, MinRoleBases))
	}
	if effective := min(a.res.Limit, RoleModeCap); a.res.BaseCount > effective {
		a.problem(fmt.Sprintf("%d base colors exceed the limit of %d (limit %d from %s, role cap %d)", a.res.BaseCount, effective, a.res.Limit, a.res.LimitSource, RoleModeCap))
	}

	bases := map[string]palette.Color{}
	for _, sl := range slots {
		if c, ok := a.checkRamp(sl); ok {
			bases[sl.role] = c
		}
	}
	for _, pair := range [][2]string{{"primary", "primary_accent"}, {"secondary", "secondary_accent"}, {"tertiary", "tertiary_accent"}} {
		main, okMain := bases[pair[0]]
		acc, okAcc := bases[pair[1]]
		if !okMain || !okAcc {
			continue
		}
		if c := palette.Contrast(main, acc); c < MinAccentContrast {
			a.problem(fmt.Sprintf("%s base %s has contrast %.2f with %s base %s, below %.2f; run `pixelart accent %s`", pair[1], acc.Hex(), c, pair[0], main.Hex(), MinAccentContrast, main.Hex()))
		}
	}
	for i := range r.Neutrals {
		if c, ok := bases[indexedRole("neutrals", i, r.Neutrals[i].Name)]; ok && palette.ToOKLCH(c).C > neutralChroma {
			a.warn(fmt.Sprintf("neutrals[%d] base %s: neutral looks colored", i, c.Hex()))
		}
	}
}

func indexedRole(group string, i int, name string) string {
	if name == "" {
		return fmt.Sprintf("%s[%d]", group, i)
	}
	return fmt.Sprintf("%s[%d]/%s", group, i, name)
}

var shadeOrder = [5]palette.Shade{palette.Darker, palette.Dark, palette.Base, palette.Light, palette.Lighter}

func shadeKey(k Keys, sh palette.Shade) string {
	switch sh {
	case palette.Darker:
		return k.Darker
	case palette.Dark:
		return k.Dark
	case palette.Base:
		return k.Base
	case palette.Light:
		return k.Light
	default:
		return k.Lighter
	}
}

// checkRamp validates one ramp and appends its declared shades; it returns the base color when it parsed.
func (a *analysis) checkRamp(sl slot) (palette.Color, bool) {
	d := sl.def
	base, baseOK := parseHex(d.Base)
	if !baseOK {
		a.problem(fmt.Sprintf("%s: base %q is not a #RRGGBB color", sl.role, d.Base))
	}
	step, hue := palette.DefaultStep, palette.DefaultHueShift
	paramsOK := true
	if d.Step != nil {
		step = *d.Step
		if step < palette.MinStep || step > palette.MaxStep {
			a.problem(fmt.Sprintf("%s: step %g is outside %g..%g", sl.role, step, palette.MinStep, palette.MaxStep))
			paramsOK = false
		}
	}
	if d.HueShift != nil {
		hue = *d.HueShift
		if hue < 0 || hue > palette.MaxHueShift {
			a.problem(fmt.Sprintf("%s: hue_shift %g is outside 0..%g", sl.role, hue, palette.MaxHueShift))
			paramsOK = false
		}
	}

	var ramp palette.Ramp
	rampOK := baseOK && paramsOK
	if rampOK {
		var err error
		if ramp, err = palette.GenerateRamp(base, step, hue); err != nil {
			a.problem(fmt.Sprintf("%s: %v", sl.role, err))
			rampOK = false
		}
	}

	for _, sh := range shadeOrder {
		key := shadeKey(d.Keys, sh)
		if key == "" {
			continue
		}
		if !validKey(key) {
			a.problem(fmt.Sprintf("%s: key %q for shade %s is not a single printable ASCII character other than . \" \\", sl.role, key, sh))
			continue
		}
		e := Entry{Key: key[0], Role: sl.role, Shade: sh.String()}
		if !rampOK {
			e.Shade = badColor
			a.entries = append(a.entries, e)
			continue
		}
		if !ramp.Available[sh] {
			a.problem(fmt.Sprintf("%s: shade %s (key %q) is not available for base %s, which ran out of headroom on the %s side", sl.role, sh, key, base.Hex(), side(sh)))
			e.Shade = badColor
			a.entries = append(a.entries, e)
			continue
		}
		e.Color = ramp.Shades[sh]
		a.entries = append(a.entries, e)
	}
	return base, baseOK
}

func side(sh palette.Shade) string {
	if sh == palette.Darker || sh == palette.Dark {
		return "dark"
	}
	return "light"
}

// checkPalette verifies key uniqueness and color distinctness, drops unusable entries, and returns the declared keys.
func (a *analysis) checkPalette() map[byte]bool {
	seenKey := map[byte]Entry{}
	seenColor := map[palette.Color]Entry{}
	keys := map[byte]bool{}
	good := a.entries[:0:0]
	for _, e := range a.entries {
		if prev, dup := seenKey[e.Key]; dup {
			a.problem(fmt.Sprintf("key %q is used by both %s and %s", string(e.Key), describe(prev), describe(e)))
			continue
		}
		seenKey[e.Key] = e
		keys[e.Key] = true
		if e.Shade == badColor {
			continue
		}
		if prev, dup := seenColor[e.Color]; dup {
			a.problem(fmt.Sprintf("keys %q and %q resolve to the same color %s (%s and %s)", string(prev.Key), string(e.Key), e.Color.Hex(), describe(prev), describe(e)))
			continue
		}
		seenColor[e.Color] = e
		good = append(good, e)
	}
	a.res.RenderedColors = len(seenColor)
	a.entries = good
	return keys
}

func describe(e Entry) string {
	if e.Shade == "" || e.Shade == badColor {
		return e.Role
	}
	return e.Role + "/" + e.Shade
}

func (a *analysis) checkFrames(s *Sprite, keys map[byte]bool) map[byte]bool {
	used := map[byte]bool{}
	if len(s.Frames) < 1 {
		a.problem("at least 1 frame is required")
		return used
	}
	sizeOK := validSize(s.Size)
	for fi, f := range s.Frames {
		frame := fi + 1
		if f.DurationMS < minDurationMS || f.DurationMS > maxDurationMS {
			a.res.Problems = append(a.res.Problems, Problem{Frame: frame, Msg: fmt.Sprintf("duration_ms %d is outside %d..%d", f.DurationMS, minDurationMS, maxDurationMS)})
		}
		if sizeOK && len(f.Rows) != s.Size {
			a.res.Problems = append(a.res.Problems, Problem{Frame: frame, Msg: fmt.Sprintf("expected %d rows, found %d", s.Size, len(f.Rows))})
		}
		for ri, row := range f.Rows {
			a.checkRow(frame, ri+1, row, s.Size, sizeOK, keys, used)
		}
	}
	return used
}

func (a *analysis) checkRow(frame, rowNum int, row string, size int, sizeOK bool, keys, used map[byte]bool) {
	runes := []rune(row)
	if sizeOK && len(runes) != size {
		a.res.Problems = append(a.res.Problems, Problem{Frame: frame, Row: rowNum, Msg: fmt.Sprintf("expected %d characters, found %d", size, len(runes))})
	}
	for ci, r := range runes {
		if r == '.' {
			continue
		}
		if r < 0x80 && keys[byte(r)] {
			used[byte(r)] = true
			continue
		}
		a.res.Problems = append(a.res.Problems, Problem{Frame: frame, Row: rowNum, Col: ci + 1, Msg: fmt.Sprintf("character %q is not a declared key", r)})
	}
}

func (a *analysis) warnUnused(used map[byte]bool) {
	for _, e := range a.entries {
		if used[e.Key] {
			continue
		}
		a.warn(fmt.Sprintf("%s (key %q, %s) is not used by any frame", describe(e), string(e.Key), e.Color.Hex()))
	}
}
