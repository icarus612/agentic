package sprite

import (
	"fmt"
	"strings"
	"testing"
)

type problemCase struct {
	name  string
	build func() *Sprite
	count int
	frame int
	row   int
	col   int
	sub   string
}

func ptrF(v float64) *float64 { return &v }
func ptrI(v int) *int         { return &v }

func hasProblem(ps []Problem, frame, row, col int, sub string) bool {
	for _, p := range ps {
		if (frame < 0 || p.Frame == frame) && (row < 0 || p.Row == row) &&
			(col < 0 || p.Col == col) && strings.Contains(p.Msg, sub) {
			return true
		}
	}
	return false
}

func runProblemCases(t *testing.T, cases []problemCase) {
	t.Helper()
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			res := Validate(tc.build())
			if res.OK() {
				t.Fatal("expected problems, got none")
			}
			if tc.count >= 0 && len(res.Problems) != tc.count {
				t.Fatalf("problems = %d, want %d: %v", len(res.Problems), tc.count, res.Problems)
			}
			if !hasProblem(res.Problems, tc.frame, tc.row, tc.col, tc.sub) {
				t.Fatalf("no problem matching frame=%d row=%d col=%d sub=%q in %v",
					tc.frame, tc.row, tc.col, tc.sub, res.Problems)
			}
		})
	}
}

func TestValidateValid(t *testing.T) {
	tests := []struct {
		name string
		s    *Sprite
	}{
		{"fixed16", fixedSprite(16, 3, 1)},
		{"fixed32", fixedSprite(32, 5, 2)},
		{"fixed64", fixedSprite(64, 5, 1)},
		{"roles16", roleSprite(16, 1, 0)},
		{"roles32", roleSprite(32, 2, 4)},
		{"roles64", roleSprite(64, 2, 6)},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res := Validate(tt.s)
			if !res.OK() {
				t.Fatalf("problems: %v", res.Problems)
			}
		})
	}
}

func TestValidateNoWarningsWhenAllUsed(t *testing.T) {
	for _, s := range []*Sprite{fixedSprite(16, 3, 1), roleSprite(32, 1, 0)} {
		res := Validate(s)
		if !res.OK() || len(res.Warnings) != 0 {
			t.Errorf("%s: problems=%v warnings=%v", s.Mode, res.Problems, res.Warnings)
		}
	}
}

func TestValidateBoundaryDurations(t *testing.T) {
	for _, d := range []int{20, 10000} {
		s := fixedSprite(16, 3, 1)
		s.Frames[0].DurationMS = d
		if res := Validate(s); !res.OK() {
			t.Errorf("duration %d rejected: %v", d, res.Problems)
		}
	}
}

func TestValidateCommonRules(t *testing.T) {
	runProblemCases(t, []problemCase{
		{"rule1 size 24", func() *Sprite { return fixedSprite(24, 3, 1) }, 1, -1, -1, -1, ""},
		{"rule1 size 0", func() *Sprite { s := fixedSprite(16, 3, 1); s.Size = 0; s.Frames = nil; return s }, -1, -1, -1, -1, ""},
		{"rule2 bad mode", func() *Sprite {
			s := &Sprite{Name: "m", Size: 16, Mode: "bogus"}
			s.Frames = makeFrames(16, 1, nil)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule2 missing mode", func() *Sprite {
			s := &Sprite{Name: "m", Size: 16}
			s.Frames = makeFrames(16, 1, nil)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule2 colors in roles mode", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Colors = []FixedColor{{Key: "~", Color: "#010203"}}
			return s
		}, 1, -1, -1, -1, ""},
		{"rule3 max_colors above size", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.MaxColors = ptrI(17)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule3 max_colors below 2", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.MaxColors = ptrI(1)
			return s
		}, -1, -1, -1, -1, ""},
		{"rule3 base count over default", func() *Sprite { return fixedSprite(16, 9, 1) }, -1, -1, -1, -1, ""},
		{"rule3 base count over file limit", func() *Sprite {
			s := fixedSprite(32, 6, 1)
			s.MaxColors = ptrI(5)
			return s
		}, -1, -1, -1, -1, ""},
		{"rule4 reserved dot", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Key = "."
			dots(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule4 reserved quote", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Key = `"`
			dots(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule4 reserved backslash", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Key = `\`
			dots(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule4 multi char", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Key = "ab"
			dots(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule4 empty", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Key = ""
			dots(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule4 space", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Key = " "
			dots(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule4 duplicate", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[1].Key = s.Colors[0].Key
			dots(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule4 duplicate across roles", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Secondary.Keys.Base = s.Roles.Primary.Keys.Base
			refill(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"rule5 missing hash", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Color = "5a6988"
			return s
		}, 1, -1, -1, -1, ""},
		{"rule5 short hex", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Color = "#12345"
			return s
		}, 1, -1, -1, -1, ""},
		{"rule5 non hex", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Color = "#gggggg"
			return s
		}, 1, -1, -1, -1, ""},
		{"rule5 step too high", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Primary.Step = ptrF(0.30)
			return s
		}, -1, -1, -1, -1, ""},
		{"rule5 step too low", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Primary.Step = ptrF(0.01)
			return s
		}, -1, -1, -1, -1, ""},
		{"rule5 hue_shift too high", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Primary.HueShift = ptrF(25)
			return s
		}, -1, -1, -1, -1, ""},
		{"rule5 hue_shift negative", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Primary.HueShift = ptrF(-1)
			return s
		}, -1, -1, -1, -1, ""},
		{"rule6 duplicate colors", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[0].Key, s.Colors[1].Key = "x", "y"
			s.Colors[1].Color = s.Colors[0].Color
			dots(s)
			return s
		}, 1, -1, -1, -1, "x"},
		{"rule7 no frames", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Frames = nil
			return s
		}, 1, -1, -1, -1, ""},
		{"rule7 short row", func() *Sprite {
			s := fixedSprite(16, 3, 2)
			s.Frames[1].Rows[3] = s.Frames[1].Rows[3][:15]
			return s
		}, 1, 2, 4, -1, ""},
		{"rule7 long row", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Frames[0].Rows[0] += "."
			return s
		}, 1, 1, 1, -1, ""},
		{"rule7 missing row", func() *Sprite {
			s := fixedSprite(16, 3, 2)
			s.Frames[1].Rows = s.Frames[1].Rows[:15]
			return s
		}, -1, 2, -1, -1, ""},
		{"rule7 extra row", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Frames[0].Rows = append(s.Frames[0].Rows, strings.Repeat(".", 16))
			return s
		}, -1, 1, -1, -1, ""},
		{"rule8 undeclared char", func() *Sprite {
			s := fixedSprite(16, 3, 2)
			setChar(s, 2, 5, 7, 'Z')
			return s
		}, 1, 2, 5, 7, ""},
		{"rule9 duration too short", func() *Sprite {
			s := fixedSprite(16, 3, 2)
			s.Frames[1].DurationMS = 19
			return s
		}, 1, 2, -1, -1, ""},
		{"rule9 duration too long", func() *Sprite {
			s := fixedSprite(16, 3, 2)
			s.Frames[1].DurationMS = 10001
			return s
		}, 1, 2, -1, -1, ""},
		{"rule9 duration zero", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Frames[0].DurationMS = 0
			return s
		}, 1, 1, -1, -1, ""},
	})
}

func TestValidateRoleRules(t *testing.T) {
	nilSlot := func(name string, clear func(r *Roles)) problemCase {
		return problemCase{"R1 nil " + name, func() *Sprite {
			s := roleSprite(16, 1, 0)
			clear(s.Roles)
			refill(s)
			return s
		}, -1, -1, -1, -1, ""}
	}
	runProblemCases(t, []problemCase{
		nilSlot("primary", func(r *Roles) { r.Primary = nil }),
		nilSlot("primary_accent", func(r *Roles) { r.PrimaryAccent = nil }),
		nilSlot("secondary", func(r *Roles) { r.Secondary = nil }),
		nilSlot("secondary_accent", func(r *Roles) { r.SecondaryAccent = nil }),
		nilSlot("tertiary", func(r *Roles) { r.Tertiary = nil }),
		nilSlot("tertiary_accent", func(r *Roles) { r.TertiaryAccent = nil }),
		{"R1 no neutrals", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Neutrals = nil
			refill(s)
			return s
		}, -1, -1, -1, -1, ""},
		{"R1 three neutrals", func() *Sprite {
			s := roleSprite(32, 2, 0)
			g := &keyGen{i: 60}
			s.Roles.Neutrals = append(s.Roles.Neutrals, *def(g, "#888888", "base"))
			refill(s)
			return s
		}, -1, -1, -1, -1, ""},
		{"R1 seven aux", func() *Sprite {
			s := roleSprite(64, 1, 6)
			g := &keyGen{i: 60}
			s.Roles.Aux = append(s.Roles.Aux, *def(g, "#123456", "base"))
			refill(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"R1 limit below minimum", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.MaxColors = ptrI(6)
			return s
		}, -1, -1, -1, -1, "fixed"},
		{"R1 limit below minimum names 7", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.MaxColors = ptrI(6)
			return s
		}, -1, -1, -1, -1, "7"},
		{"R2 over default limit 16px", func() *Sprite { return roleSprite(16, 2, 1) }, -1, -1, -1, -1, ""},
		{"R2 over default limit 32px", func() *Sprite { return roleSprite(32, 2, 5) }, -1, -1, -1, -1, ""},
		{"R2 over file limit", func() *Sprite {
			s := roleSprite(32, 2, 3)
			s.MaxColors = ptrI(10)
			return s
		}, -1, -1, -1, -1, ""},
		{"R3 primary accent too close", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.PrimaryAccent.Base = "#5b6a89"
			return s
		}, -1, -1, -1, -1, "pixelart accent"},
		{"R3 secondary accent too close", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.SecondaryAccent.Base = "#b23f54"
			return s
		}, -1, -1, -1, -1, "pixelart accent"},
		{"R3 tertiary accent too close", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.TertiaryAccent.Base = "#8c5b2c"
			return s
		}, -1, -1, -1, -1, "pixelart accent"},
		{"R3 message prints value", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.PrimaryAccent.Base = "#5b6a89"
			return s
		}, -1, -1, -1, -1, "0.0"},
		{"R4 darker unavailable on black", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Neutrals[0] = RampDef{Base: "#000000", Keys: Keys{Base: "~", Darker: "}"}}
			refill(s)
			return s
		}, 1, -1, -1, -1, "#000000"},
		{"R4 lighter unavailable on white", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Neutrals[0] = RampDef{Base: "#ffffff", Keys: Keys{Base: "~", Lighter: "}"}}
			refill(s)
			return s
		}, 1, -1, -1, -1, "#ffffff"},
	})
}

func TestValidateFixedRules(t *testing.T) {
	runProblemCases(t, []problemCase{
		{"F1 no colors", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors = nil
			dots(s)
			return s
		}, 1, -1, -1, -1, ""},
		{"F1 roles present", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Roles = roleSprite(16, 1, 0).Roles
			return s
		}, -1, -1, -1, -1, ""},
		{"F1 over limit 65 of 64", func() *Sprite {
			s := fixedSprite(64, 65, 1)
			s.MaxColors = ptrI(64)
			return s
		}, -1, -1, -1, -1, ""},
		{"F1 over default limit", func() *Sprite { return fixedSprite(32, 13, 1) }, -1, -1, -1, -1, ""},
	})
}

func TestValidateWarnings(t *testing.T) {
	tests := []struct {
		name  string
		build func() *Sprite
		sub   string
	}{
		{"rule10 unused fixed color", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			dots(s)
			return s
		}, ""},
		{"rule10 unused role shade", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Neutrals[0].Keys.Lighter = "~"
			return s
		}, "~"},
		{"R5 colored neutral", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.Roles.Neutrals[0].Base = "#c04040"
			return s
		}, "neutral"},
		{"R6 aux at 16px", func() *Sprite { return roleSprite(16, 1, 1) }, "aux"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res := Validate(tt.build())
			if !res.OK() {
				t.Fatalf("warning case must have no problems: %v", res.Problems)
			}
			if len(res.Warnings) == 0 {
				t.Fatal("expected a warning")
			}
			if tt.sub == "" {
				return
			}
			for _, w := range res.Warnings {
				if strings.Contains(w, tt.sub) {
					return
				}
			}
			t.Fatalf("no warning containing %q: %v", tt.sub, res.Warnings)
		})
	}
}

func TestValidateNoAuxWarningAtLargerSizes(t *testing.T) {
	res := Validate(roleSprite(32, 1, 1))
	for _, w := range res.Warnings {
		if strings.Contains(w, "rarely needed") {
			t.Errorf("unexpected aux warning at 32px: %s", w)
		}
	}
}

func TestValidateReportsAllProblems(t *testing.T) {
	s := fixedSprite(16, 3, 2)
	s.Colors[0].Key, s.Colors[1].Key = "x", "y"
	s.Colors[1].Color = s.Colors[0].Color
	dots(s)
	s.Frames[0].DurationMS = 5
	setChar(s, 2, 3, 4, 'Z')

	res := Validate(s)
	if len(res.Problems) != 3 {
		t.Fatalf("problems = %d: %v", len(res.Problems), res.Problems)
	}
	if !hasProblem(res.Problems, 1, 0, 0, "") {
		t.Errorf("missing duration problem for frame 1: %v", res.Problems)
	}
	if !hasProblem(res.Problems, 2, 3, 4, "") {
		t.Errorf("missing undeclared char problem: %v", res.Problems)
	}
	if !hasProblem(res.Problems, -1, -1, -1, "x") || !hasProblem(res.Problems, -1, -1, -1, "y") {
		t.Errorf("missing distinct-color problem naming both keys: %v", res.Problems)
	}
}

func TestValidateLimitSource(t *testing.T) {
	tests := []struct {
		name       string
		s          *Sprite
		wantLimit  int
		wantSource string
		wantBase   int
	}{
		{"default 16", fixedSprite(16, 3, 1), 8, "default", 3},
		{"default 32", fixedSprite(32, 3, 1), 12, "default", 3},
		{"default 64", fixedSprite(64, 3, 1), 20, "default", 3},
		{"file", func() *Sprite { s := fixedSprite(16, 3, 1); s.MaxColors = ptrI(5); return s }(), 5, "file", 3},
		{"roles default", roleSprite(16, 1, 0), 8, "default", 7},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res := Validate(tt.s)
			if res.Limit != tt.wantLimit || res.LimitSource != tt.wantSource || res.BaseCount != tt.wantBase {
				t.Errorf("Limit=%d source=%q base=%d, want %d %q %d",
					res.Limit, res.LimitSource, res.BaseCount, tt.wantLimit, tt.wantSource, tt.wantBase)
			}
		})
	}
}

func TestValidateCounting(t *testing.T) {
	tests := []struct {
		name     string
		s        *Sprite
		wantOK   bool
		wantBase int
		wantLim  int
	}{
		{"16px 7 ramps ok", roleSprite(16, 1, 0), true, 7, 8},
		{"16px 8 ramps ok", roleSprite(16, 2, 0), true, 8, 8},
		{"16px 9 ramps fail", roleSprite(16, 2, 1), false, 9, 8},
		{"32px 12 ramps ok", roleSprite(32, 2, 4), true, 12, 12},
		{"32px 13 ramps fail", roleSprite(32, 2, 5), false, 13, 12},
		{"64px 14 ramps ok", roleSprite(64, 2, 6), true, 14, 20},
		{"64px fixed 64 of 64 ok", func() *Sprite {
			s := fixedSprite(64, 64, 1)
			s.MaxColors = ptrI(64)
			return s
		}(), true, 64, 64},
		{"64px fixed 65 of 64 fail", func() *Sprite {
			s := fixedSprite(64, 65, 1)
			s.MaxColors = ptrI(64)
			return s
		}(), false, 65, 64},
		{"16px roles max_colors 6 fail", func() *Sprite {
			s := roleSprite(16, 1, 0)
			s.MaxColors = ptrI(6)
			return s
		}(), false, 7, 6},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			res := Validate(tt.s)
			if res.OK() != tt.wantOK {
				t.Fatalf("OK = %v, want %v: %v", res.OK(), tt.wantOK, res.Problems)
			}
			if res.BaseCount != tt.wantBase {
				t.Errorf("BaseCount = %d, want %d", res.BaseCount, tt.wantBase)
			}
			if res.Limit != tt.wantLim {
				t.Errorf("Limit = %d, want %d", res.Limit, tt.wantLim)
			}
		})
	}
}

func TestValidateMaxColorsProblemsMentionMinimum(t *testing.T) {
	s := roleSprite(16, 1, 0)
	s.MaxColors = ptrI(6)
	res := Validate(s)
	if res.LimitSource != "file" {
		t.Errorf("LimitSource = %q", res.LimitSource)
	}
	if !hasProblem(res.Problems, -1, -1, -1, fmt.Sprint(MinRoleBases)) {
		t.Errorf("no problem naming minimum %d: %v", MinRoleBases, res.Problems)
	}
}

func TestValidateNeverPanics(t *testing.T) {
	roles := func(mut func(r *Roles)) *Sprite {
		s := roleSprite(16, 1, 0)
		mut(s.Roles)
		return s
	}
	tests := []struct {
		name string
		s    *Sprite
	}{
		{"zero sprite", &Sprite{}},
		{"roles nil Roles", &Sprite{Name: "n", Size: 16, Mode: "roles", Frames: makeFrames(16, 1, nil)}},
		{"roles empty Roles", &Sprite{Name: "n", Size: 16, Mode: "roles", Roles: &Roles{}, Frames: makeFrames(16, 1, nil)}},
		{"fixed nil everything", &Sprite{Size: 16, Mode: "fixed"}},
		{"nil frames roles", &Sprite{Size: 32, Mode: "roles", Roles: &Roles{}}},
		{"bad primary hex", roles(func(r *Roles) { r.Primary.Base = "zzz" })},
		{"empty accent hex", roles(func(r *Roles) { r.PrimaryAccent.Base = "" })},
		{"bad neutral hex", roles(func(r *Roles) { r.Neutrals[0].Base = "#12" })},
		{"bad aux hex", roles(func(r *Roles) { r.Aux = []RampDef{{Base: "nothex", Keys: Keys{Base: "~"}}} })},
		{"ramp without keys", roles(func(r *Roles) { r.Secondary.Keys = Keys{} })},
		{"bad hex with step", roles(func(r *Roles) { r.Tertiary.Base = "#xyz"; r.Tertiary.Step = ptrF(0.5) })},
		{"fixed bad hex", func() *Sprite {
			s := fixedSprite(16, 3, 1)
			s.Colors[1].Color = "#nothex"
			return s
		}()},
		{"zero-value ramp in neutrals", roles(func(r *Roles) { r.Neutrals = []RampDef{{}} })},
		{"empty row strings", &Sprite{Size: 16, Mode: "fixed", Frames: []Frame{{DurationMS: 100, Rows: []string{"", ""}}}}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			defer func() {
				if r := recover(); r != nil {
					t.Fatalf("panic: %v", r)
				}
			}()
			res := Validate(tt.s)
			if res.OK() {
				t.Fatal("malformed sprite must not validate")
			}
		})
	}
}
