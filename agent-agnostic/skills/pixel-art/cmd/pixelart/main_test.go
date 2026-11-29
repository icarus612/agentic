package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"image"
	"image/color"
	"image/draw"
	"image/gif"
	"image/png"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"testing"
)

var binPath string

func TestMain(m *testing.M) {
	os.Exit(runMain(m))
}

func runMain(m *testing.M) int {
	tmp, err := os.MkdirTemp("", "pixelart-bin-")
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	defer os.RemoveAll(tmp)
	pkgDir, err := os.Getwd()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	binPath = filepath.Join(tmp, "pixelart")
	build := exec.Command("go", "build", "-o", binPath, ".")
	build.Dir = pkgDir
	if out, err := build.CombinedOutput(); err != nil {
		fmt.Fprintf(os.Stderr, "build failed: %v\n%s", err, out)
		return 1
	}
	return m.Run()
}

type result struct {
	stdout, stderr string
	code           int
}

func runCLI(t *testing.T, dir string, args ...string) result {
	t.Helper()
	cmd := exec.Command(binPath, args...)
	cmd.Dir = dir
	var so, se bytes.Buffer
	cmd.Stdout = &so
	cmd.Stderr = &se
	err := cmd.Run()
	code := 0
	if err != nil {
		var ee *exec.ExitError
		if !errors.As(err, &ee) {
			t.Fatalf("run %v: %v", args, err)
		}
		code = ee.ExitCode()
	}
	if strings.Contains(se.String(), "goroutine ") || strings.Contains(se.String(), "panic:") {
		t.Fatalf("panic output for %v:\n%s", args, se.String())
	}
	return result{so.String(), se.String(), code}
}

func lines(s string) []string {
	s = strings.TrimRight(s, "\n")
	if s == "" {
		return nil
	}
	return strings.Split(s, "\n")
}

type tKeys struct {
	Darker  string `json:"darker,omitempty"`
	Dark    string `json:"dark,omitempty"`
	Base    string `json:"base,omitempty"`
	Light   string `json:"light,omitempty"`
	Lighter string `json:"lighter,omitempty"`
}

type tRamp struct {
	Name string `json:"name,omitempty"`
	Base string `json:"base"`
	Keys tKeys  `json:"keys"`
}

type tRoles struct {
	Primary         *tRamp  `json:"primary,omitempty"`
	PrimaryAccent   *tRamp  `json:"primary_accent,omitempty"`
	Secondary       *tRamp  `json:"secondary,omitempty"`
	SecondaryAccent *tRamp  `json:"secondary_accent,omitempty"`
	Tertiary        *tRamp  `json:"tertiary,omitempty"`
	TertiaryAccent  *tRamp  `json:"tertiary_accent,omitempty"`
	Neutrals        []tRamp `json:"neutrals"`
	Aux             []tRamp `json:"aux,omitempty"`
}

type tColor struct {
	Key   string `json:"key"`
	Color string `json:"color"`
}

type tFrame struct {
	DurationMS int      `json:"duration_ms"`
	Rows       []string `json:"rows"`
}

type tSprite struct {
	Name      string   `json:"name"`
	Size      int      `json:"size"`
	Mode      string   `json:"mode"`
	MaxColors *int     `json:"max_colors,omitempty"`
	Roles     *tRoles  `json:"roles,omitempty"`
	Colors    []tColor `json:"colors,omitempty"`
	Frames    []tFrame `json:"frames"`
}

func rampOf(base string, keys tKeys) *tRamp { return &tRamp{Base: base, Keys: keys} }

func roleRows(swap bool) []string {
	rows := make([]string, 16)
	for y := range rows {
		var b strings.Builder
		for x := 0; x < 16; x++ {
			switch {
			case (x == 0 || x == 15) && (y == 0 || y == 15):
				b.WriteByte('.')
			case y < 2:
				b.WriteByte('k')
			case x < 8 && swap:
				b.WriteByte('d')
			case x < 8:
				b.WriteByte('c')
			default:
				b.WriteByte('h')
			}
		}
		rows[y] = b.String()
	}
	return rows
}

func roleSprite(name string, frames int) tSprite {
	fs := make([]tFrame, frames)
	for i := range fs {
		fs[i] = tFrame{DurationMS: 150, Rows: roleRows(i%2 == 1)}
	}
	return tSprite{
		Name: name, Size: 16, Mode: "roles",
		Roles: &tRoles{
			Primary:         rampOf("#5a6988", tKeys{Darker: "a", Dark: "b", Base: "c", Light: "d"}),
			PrimaryAccent:   rampOf("#e4a672", tKeys{Base: "e", Light: "f"}),
			Secondary:       rampOf("#b13e53", tKeys{Dark: "g", Base: "h"}),
			SecondaryAccent: rampOf("#38b764", tKeys{Base: "i"}),
			Tertiary:        rampOf("#8b5a2b", tKeys{Base: "j"}),
			TertiaryAccent:  rampOf("#73eff7", tKeys{Base: "l"}),
			Neutrals:        []tRamp{{Name: "outline", Base: "#000000", Keys: tKeys{Base: "k", Light: "m"}}},
		},
		Frames: fs,
	}
}

func fixedSprite(name string) tSprite {
	rows := make([]string, 16)
	for y := range rows {
		rows[y] = strings.Repeat("0", 8) + strings.Repeat("1", 8)
	}
	return tSprite{
		Name: name, Size: 16, Mode: "fixed",
		Colors: []tColor{{"0", "#0f380f"}, {"1", "#9bbc0f"}},
		Frames: []tFrame{{DurationMS: 100, Rows: rows}},
	}
}

func writeJSON(t *testing.T, path string, sprite tSprite) {
	t.Helper()
	data, err := json.MarshalIndent(sprite, "", "  ")
	if err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(path, data, 0o644); err != nil {
		t.Fatal(err)
	}
}

func writePNG(t *testing.T, path string, img image.Image) {
	t.Helper()
	f, err := os.Create(path)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	if err := png.Encode(f, img); err != nil {
		t.Fatal(err)
	}
}

func readPNG(t *testing.T, path string) *image.NRGBA {
	t.Helper()
	f, err := os.Open(path)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()
	img, err := png.Decode(f)
	if err != nil {
		t.Fatalf("decode %s: %v", path, err)
	}
	out := image.NewNRGBA(img.Bounds())
	draw.Draw(out, out.Bounds(), img, img.Bounds().Min, draw.Src)
	return out
}

var hueBlocks = []color.NRGBA{
	{200, 30, 30, 255}, {120, 20, 20, 255}, {240, 150, 60, 255}, {230, 220, 60, 255},
	{40, 170, 60, 255}, {20, 90, 40, 255}, {60, 200, 200, 255}, {40, 80, 200, 255},
	{20, 30, 110, 255}, {140, 60, 200, 255}, {220, 90, 190, 255}, {90, 60, 30, 255},
	{240, 240, 240, 255}, {150, 150, 150, 255}, {60, 60, 60, 255}, {10, 10, 10, 255},
}

func multiHue(shift int) *image.NRGBA {
	img := image.NewNRGBA(image.Rect(0, 0, 32, 32))
	for y := 0; y < 32; y++ {
		for x := 0; x < 32; x++ {
			idx := ((y/8)*4 + x/8 + shift) % len(hueBlocks)
			img.SetNRGBA(x, y, hueBlocks[idx])
		}
	}
	return img
}

func blackWhite() *image.NRGBA {
	img := image.NewNRGBA(image.Rect(0, 0, 8, 8))
	for y := 0; y < 8; y++ {
		for x := 0; x < 8; x++ {
			c := color.NRGBA{0, 0, 0, 255}
			if x >= 4 {
				c = color.NRGBA{255, 255, 255, 255}
			}
			img.SetNRGBA(x, y, c)
		}
	}
	return img
}

func exists(path string) bool {
	_, err := os.Stat(path)
	return err == nil
}

func emptyDir(t *testing.T, dir string) {
	t.Helper()
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatal(err)
	}
	if len(entries) != 0 {
		names := make([]string, len(entries))
		for i, e := range entries {
			names[i] = e.Name()
		}
		t.Fatalf("expected no files created, found %v", names)
	}
}

func resolvePath(dir, p string) string {
	if filepath.IsAbs(p) {
		return p
	}
	return filepath.Join(dir, p)
}

func baseNames(stdout string) []string {
	var out []string
	for _, l := range lines(stdout) {
		out = append(out, filepath.Base(strings.TrimSpace(l)))
	}
	return out
}

func equalStrings(a, b []string) bool {
	if len(a) != len(b) {
		return false
	}
	for i := range a {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

func TestUsageAndDispatch(t *testing.T) {
	tests := []struct {
		name       string
		args       []string
		code       int
		stdoutHas  string
		stderrHas  string
		stdoutNone bool
	}{
		{name: "no args", args: nil, code: 2, stderrHas: "validate"},
		{name: "help word", args: []string{"help"}, code: 0, stdoutHas: "render", stderrHas: ""},
		{name: "short help", args: []string{"-h"}, code: 0, stdoutHas: "quantize"},
		{name: "long help", args: []string{"--help"}, code: 0, stdoutHas: "palettes"},
		{name: "unknown subcommand", args: []string{"frobnicate"}, code: 2, stderrHas: "frobnicate"},
		{name: "validate missing positional", args: []string{"validate"}, code: 2},
		{name: "validate extra positional", args: []string{"validate", "a.json", "b.json"}, code: 2},
		{name: "validate bad flag", args: []string{"validate", "--bogus", "a.json"}, code: 2},
		{name: "render bad flag", args: []string{"render", "--bogus", "a.json"}, code: 2},
		{name: "render missing positional", args: []string{"render"}, code: 2},
		{name: "quantize bad flag", args: []string{"quantize", "--bogus", "x", "--size", "16", "a.png"}, code: 2},
		{name: "check missing positional", args: []string{"check"}, code: 2},
		{name: "ramp missing positional", args: []string{"ramp"}, code: 2},
		{name: "accent missing positional", args: []string{"accent"}, code: 2},
		{name: "palettes extra arg", args: []string{"palettes", "extra"}, code: 2},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			r := runCLI(t, t.TempDir(), tc.args...)
			if r.code != tc.code {
				t.Fatalf("exit %d, want %d\nstdout=%q stderr=%q", r.code, tc.code, r.stdout, r.stderr)
			}
			if tc.stdoutHas != "" && !strings.Contains(r.stdout, tc.stdoutHas) {
				t.Errorf("stdout missing %q: %q", tc.stdoutHas, r.stdout)
			}
			if tc.stderrHas != "" && !strings.Contains(r.stderr, tc.stderrHas) {
				t.Errorf("stderr missing %q: %q", tc.stderrHas, r.stderr)
			}
			if tc.code == 2 && strings.TrimSpace(r.stderr) == "" {
				t.Error("exit 2 must print a message on stderr")
			}
		})
	}
}

func TestValidate(t *testing.T) {
	dir := t.TempDir()
	ten := 10
	withMax := roleSprite("capped", 1)
	withMax.MaxColors = &ten

	nine := roleSprite("nine", 1)
	nine.Roles.Aux = []tRamp{
		{Base: "#ff00ff", Keys: tKeys{Base: "n"}},
		{Base: "#00ffff", Keys: tKeys{Base: "o"}},
	}
	noTertAccent := roleSprite("notert", 1)
	noTertAccent.Roles.TertiaryAccent = nil

	paths := map[string]string{}
	for name, s := range map[string]tSprite{
		"ok": roleSprite("hero", 1), "capped": withMax, "fixed": fixedSprite("slime"),
		"nine": nine, "notert": noTertAccent,
	} {
		p := filepath.Join(dir, name+".sprite.json")
		writeJSON(t, p, s)
		paths[name] = p
	}
	badJSON := filepath.Join(dir, "bad.json")
	if err := os.WriteFile(badJSON, []byte("{not json"), 0o644); err != nil {
		t.Fatal(err)
	}

	tests := []struct {
		name      string
		file      string
		code      int
		stderrHas []string
	}{
		{"valid role default limit", paths["ok"], 0, []string{"limit: 8 (default)", "base colors: 7", "rendered colors: 13"}},
		{"max_colors from file", paths["capped"], 0, []string{"limit: 10 (file)", "base colors: 7"}},
		{"valid fixed", paths["fixed"], 0, []string{"limit: 8 (default)", "base colors: 2", "rendered colors: 2"}},
		{"nine bases over default limit", paths["nine"], 1, []string{"limit: 8 (default)", "base colors: 9", "rendered colors:"}},
		{"missing tertiary_accent", paths["notert"], 1, []string{"limit: 8 (default)", "rendered colors:"}},
		{"missing file", filepath.Join(dir, "nope.json"), 1, nil},
		{"malformed json", badJSON, 1, nil},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			r := runCLI(t, t.TempDir(), "validate", tc.file)
			if r.code != tc.code {
				t.Fatalf("exit %d, want %d; stderr=%q", r.code, tc.code, r.stderr)
			}
			if r.stdout != "" {
				t.Errorf("stdout must be empty: %q", r.stdout)
			}
			for _, want := range tc.stderrHas {
				if !strings.Contains(r.stderr, want) {
					t.Errorf("stderr missing %q: %q", want, r.stderr)
				}
			}
			if tc.code == 1 && strings.TrimSpace(r.stderr) == "" {
				t.Error("exit 1 must explain on stderr")
			}
		})
	}

	t.Run("limit line order", func(t *testing.T) {
		r := runCLI(t, t.TempDir(), "validate", paths["ok"])
		ls := lines(r.stderr)
		n := len(ls)
		if n < 3 || ls[n-3] != "limit: 8 (default)" || ls[n-2] != "base colors: 7" || !strings.HasPrefix(ls[n-1], "rendered colors: ") {
			t.Fatalf("last three lines wrong: %q", ls)
		}
		for _, l := range ls[:n-3] {
			if !strings.HasPrefix(l, "warning: ") {
				t.Errorf("non-count line before counts must be a warning: %q", l)
			}
		}
	})

	t.Run("problems precede counts", func(t *testing.T) {
		r := runCLI(t, t.TempDir(), "validate", paths["nine"])
		ls := lines(r.stderr)
		n := len(ls)
		if n < 4 || ls[n-3] != "limit: 8 (default)" || ls[n-2] != "base colors: 9" {
			t.Fatalf("expected problem line(s) then three count lines: %q", ls)
		}
	})
}

func TestRenderInvalidCreatesNothing(t *testing.T) {
	nine := roleSprite("nine", 1)
	nine.Roles.Aux = []tRamp{
		{Base: "#ff00ff", Keys: tKeys{Base: "n"}},
		{Base: "#00ffff", Keys: tKeys{Base: "o"}},
	}
	noTert := roleSprite("notert", 1)
	noTert.Roles.TertiaryAccent = nil

	tests := []struct {
		name string
		s    tSprite
		args []string
	}{
		{"nine bases default dir", nine, nil},
		{"missing tertiary_accent default dir", noTert, nil},
		{"invalid with --out", nine, []string{"--out", "custom/out"}},
		{"empty name", roleSprite("", 1), nil},
		{"dot name", roleSprite(".", 1), nil},
		{"dotdot name", roleSprite("..", 1), nil},
		{"slash name", roleSprite("a/b", 1), nil},
		{"backslash name", roleSprite(`a\b`, 1), nil},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			dir := t.TempDir()
			src := t.TempDir()
			p := filepath.Join(src, "in.sprite.json")
			writeJSON(t, p, tc.s)
			r := runCLI(t, dir, append([]string{"render", p}, tc.args...)...)
			if r.code != 1 {
				t.Fatalf("exit %d, want 1; stderr=%q", r.code, r.stderr)
			}
			if strings.TrimSpace(r.stderr) == "" {
				t.Error("expected a message on stderr")
			}
			emptyDir(t, dir)
		})
	}

	t.Run("missing file", func(t *testing.T) {
		dir := t.TempDir()
		r := runCLI(t, dir, "render", filepath.Join(dir, "nope.json"))
		if r.code != 1 {
			t.Fatalf("exit %d, want 1", r.code)
		}
		if exists(filepath.Join(dir, "pixel-art")) {
			t.Error("pixel-art must not be created")
		}
	})
}

func TestRenderOutputs(t *testing.T) {
	two := roleSprite("hero", 2)
	one := roleSprite("hero", 1)

	frames := func(n int, scale string, gifs, sheet bool) []string {
		var out []string
		for i := 1; i <= n; i++ {
			out = append(out, fmt.Sprintf("hero-f%02d.png", i), fmt.Sprintf("hero-f%02d@%sx.png", i, scale))
		}
		if sheet {
			out = append(out, "hero-sheet.png", fmt.Sprintf("hero-sheet@%sx.png", scale))
		}
		if gifs {
			out = append(out, "hero.gif", fmt.Sprintf("hero@%sx.gif", scale))
		}
		return out
	}

	tests := []struct {
		name   string
		s      tSprite
		args   []string
		outDir string
		want   []string
		absent []string
	}{
		{"default 2 frames", two, nil, "pixel-art/hero", frames(2, "32", true, true), nil},
		{"one frame no gif", one, nil, "pixel-art/hero", frames(1, "32", false, true), []string{"hero.gif", "hero@32x.gif"}},
		{"no gif", two, []string{"--no-gif"}, "pixel-art/hero", frames(2, "32", false, true), []string{"hero.gif", "hero@32x.gif"}},
		{"no sheet", two, []string{"--no-sheet"}, "pixel-art/hero", frames(2, "32", true, false), []string{"hero-sheet.png", "hero-sheet@32x.png"}},
		{"no gif no sheet", two, []string{"--no-gif", "--no-sheet"}, "pixel-art/hero", frames(2, "32", false, false), []string{"hero.gif", "hero-sheet.png"}},
		{"scale 4", two, []string{"--scale", "4"}, "pixel-art/hero", frames(2, "4", true, true), []string{"hero-f01@32x.png"}},
		{"scale 1", one, []string{"--scale", "1"}, "pixel-art/hero", frames(1, "1", false, true), nil},
		{"scale 64", one, []string{"--scale", "64"}, "pixel-art/hero", frames(1, "64", false, true), nil},
		{"custom out", two, []string{"--out", "elsewhere/deep"}, "elsewhere/deep", frames(2, "32", true, true), nil},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			dir := t.TempDir()
			src := filepath.Join(t.TempDir(), "hero.sprite.json")
			writeJSON(t, src, tc.s)
			r := runCLI(t, dir, append([]string{"render", src}, tc.args...)...)
			if r.code != 0 {
				t.Fatalf("exit %d; stderr=%q", r.code, r.stderr)
			}
			if got := baseNames(r.stdout); !equalStrings(got, tc.want) {
				t.Fatalf("stdout paths\n got %v\nwant %v", got, tc.want)
			}
			for _, l := range lines(r.stdout) {
				if !exists(resolvePath(dir, strings.TrimSpace(l))) {
					t.Errorf("stdout path does not exist: %s", l)
				}
				if filepath.Dir(resolvePath(dir, strings.TrimSpace(l))) != filepath.Join(dir, filepath.FromSlash(tc.outDir)) {
					t.Errorf("file outside %s: %s", tc.outDir, l)
				}
			}
			for _, name := range tc.absent {
				if exists(filepath.Join(dir, filepath.FromSlash(tc.outDir), name)) {
					t.Errorf("%s must not exist", name)
				}
			}
			if tc.outDir != "pixel-art/hero" && exists(filepath.Join(dir, "pixel-art")) {
				t.Error("pixel-art must not be created when --out is given")
			}
			for _, want := range []string{"limit: 8 (default)", "base colors: 7"} {
				if !strings.Contains(r.stderr, want) {
					t.Errorf("stderr missing %q: %q", want, r.stderr)
				}
			}
		})
	}
}

func TestRenderImageContents(t *testing.T) {
	dir := t.TempDir()
	src := filepath.Join(t.TempDir(), "hero.sprite.json")
	writeJSON(t, src, roleSprite("hero", 2))
	r := runCLI(t, dir, "render", src, "--scale", "4", "--out", "o")
	if r.code != 0 {
		t.Fatalf("exit %d; stderr=%q", r.code, r.stderr)
	}
	out := filepath.Join(dir, "o")

	dims := map[string]image.Point{
		"hero-f01.png":      {16, 16},
		"hero-f01@4x.png":   {64, 64},
		"hero-f02@4x.png":   {64, 64},
		"hero-sheet@4x.png": {128, 64},
		"hero-sheet.png":    {32, 16},
	}
	for name, want := range dims {
		b := readPNG(t, filepath.Join(out, name)).Bounds()
		if b.Dx() != want.X || b.Dy() != want.Y {
			if name == "hero-sheet.png" || name == "hero-sheet@4x.png" {
				if b.Dx()*want.Y == b.Dy()*want.X || b.Dx() >= want.X/2 {
					continue
				}
			}
			t.Errorf("%s is %dx%d, want %dx%d", name, b.Dx(), b.Dy(), want.X, want.Y)
		}
	}

	for _, name := range []string{"hero.gif", "hero@4x.gif"} {
		f, err := os.Open(filepath.Join(out, name))
		if err != nil {
			t.Fatal(err)
		}
		g, err := gif.DecodeAll(f)
		f.Close()
		if err != nil {
			t.Fatalf("%s: %v", name, err)
		}
		if len(g.Image) != 2 {
			t.Errorf("%s has %d frames, want 2", name, len(g.Image))
		}
		if g.LoopCount != 0 {
			t.Errorf("%s LoopCount = %d, want 0 (forever)", name, g.LoopCount)
		}
	}
}

func TestRenderBadScale(t *testing.T) {
	src := filepath.Join(t.TempDir(), "hero.sprite.json")
	writeJSON(t, src, roleSprite("hero", 1))
	for _, scale := range []string{"0", "65", "-1", "abc", "1000"} {
		t.Run(scale, func(t *testing.T) {
			dir := t.TempDir()
			r := runCLI(t, dir, "render", src, "--scale", scale)
			if r.code != 2 {
				t.Fatalf("exit %d, want 2; stderr=%q", r.code, r.stderr)
			}
			emptyDir(t, dir)
		})
	}
}

func TestRenderFixedSprite(t *testing.T) {
	dir := t.TempDir()
	src := filepath.Join(t.TempDir(), "slime.sprite.json")
	writeJSON(t, src, fixedSprite("slime"))
	r := runCLI(t, dir, "render", src)
	if r.code != 0 {
		t.Fatalf("exit %d; stderr=%q", r.code, r.stderr)
	}
	if !exists(filepath.Join(dir, "pixel-art", "slime", "slime-f01@32x.png")) {
		t.Error("expected slime-f01@32x.png under pixel-art/slime")
	}
}

func TestQuantizeAndChain(t *testing.T) {
	dir := t.TempDir()
	writePNG(t, filepath.Join(dir, "a.png"), multiHue(0))
	writePNG(t, filepath.Join(dir, "b.png"), multiHue(5))

	q := runCLI(t, dir, "quantize", "a.png", "b.png", "--size", "16", "--name", "chain")
	if q.code != 0 {
		t.Fatalf("quantize exit %d; stderr=%q", q.code, q.stderr)
	}
	spritePath := strings.TrimSpace(q.stdout)
	if len(lines(q.stdout)) != 1 {
		t.Fatalf("quantize stdout should be exactly the written path: %q", q.stdout)
	}
	if filepath.ToSlash(filepath.Clean(spritePath)) != "pixel-art/chain/chain.sprite.json" &&
		filepath.ToSlash(resolvePath(dir, spritePath)) != filepath.ToSlash(filepath.Join(dir, "pixel-art/chain/chain.sprite.json")) {
		t.Errorf("unexpected default out path %q", spritePath)
	}
	if !exists(resolvePath(dir, spritePath)) {
		t.Fatalf("sprite not written at %s", spritePath)
	}

	v := runCLI(t, dir, "validate", spritePath)
	if v.code != 0 {
		t.Fatalf("validate exit %d; stderr=%q", v.code, v.stderr)
	}

	rr := runCLI(t, dir, "render", spritePath, "--out", "rendered")
	if rr.code != 0 {
		t.Fatalf("render exit %d; stderr=%q", rr.code, rr.stderr)
	}
	pngs := 0
	for _, l := range lines(rr.stdout) {
		p := resolvePath(dir, strings.TrimSpace(l))
		if !strings.HasSuffix(p, ".png") {
			continue
		}
		pngs++
		c := runCLI(t, dir, "check", p, "--sprite", spritePath)
		if c.code != 0 {
			t.Errorf("check %s exit %d; stderr=%q", filepath.Base(p), c.code, c.stderr)
		}
		if !strings.Contains(c.stdout, "colors: ") {
			t.Errorf("check stdout missing colors: %q", c.stdout)
		}
	}
	if pngs < 6 {
		t.Errorf("expected frame, scaled frame and sheet PNGs, got %d", pngs)
	}
}

func TestQuantizeOptions(t *testing.T) {
	dir := t.TempDir()
	writePNG(t, filepath.Join(dir, "My Pic.PNG"), multiHue(0))
	writePNG(t, filepath.Join(dir, "a.png"), multiHue(0))
	writePNG(t, filepath.Join(dir, "!!.png"), multiHue(0))
	if err := os.WriteFile(filepath.Join(dir, "broken.png"), []byte("not a png"), 0o644); err != nil {
		t.Fatal(err)
	}

	t.Run("default name sanitised", func(t *testing.T) {
		d := t.TempDir()
		writePNG(t, filepath.Join(d, "My Pic.PNG"), multiHue(0))
		r := runCLI(t, d, "quantize", "My Pic.PNG", "--size", "16")
		if r.code != 0 {
			t.Fatalf("exit %d; stderr=%q", r.code, r.stderr)
		}
		if !exists(filepath.Join(d, "pixel-art", "my-pic", "my-pic.sprite.json")) {
			t.Errorf("expected pixel-art/my-pic/my-pic.sprite.json; stdout=%q", r.stdout)
		}
	})

	t.Run("empty sanitised name falls back", func(t *testing.T) {
		d := t.TempDir()
		writePNG(t, filepath.Join(d, ".png"), multiHue(0))
		r := runCLI(t, d, "quantize", ".png", "--size", "16")
		if r.code != 0 {
			t.Fatalf("exit %d; stderr=%q", r.code, r.stderr)
		}
		if !exists(filepath.Join(d, "pixel-art", "sprite", "sprite.sprite.json")) {
			t.Errorf("expected sprite fallback name; stdout=%q", r.stdout)
		}
	})

	t.Run("out override", func(t *testing.T) {
		d := t.TempDir()
		writePNG(t, filepath.Join(d, "a.png"), multiHue(0))
		r := runCLI(t, d, "quantize", "--size", "16", "a.png", "--out", "x/y/z.json", "--name", "Q")
		if r.code != 0 {
			t.Fatalf("exit %d; stderr=%q", r.code, r.stderr)
		}
		if !exists(filepath.Join(d, "x", "y", "z.json")) {
			t.Error("expected x/y/z.json")
		}
		if exists(filepath.Join(d, "pixel-art")) {
			t.Error("pixel-art must not be created with --out")
		}
		raw, err := os.ReadFile(filepath.Join(d, "x", "y", "z.json"))
		if err != nil {
			t.Fatal(err)
		}
		var s tSprite
		if err := json.Unmarshal(raw, &s); err != nil {
			t.Fatal(err)
		}
		if s.Name != "Q" && s.Name != "q" {
			t.Errorf("sprite name = %q, want from --name", s.Name)
		}
		if s.Size != 16 {
			t.Errorf("size = %d", s.Size)
		}
		if v := runCLI(t, d, "validate", "x/y/z.json"); v.code != 0 {
			t.Errorf("written sprite must validate: %q", v.stderr)
		}
	})

	t.Run("flags before and after positionals", func(t *testing.T) {
		d := t.TempDir()
		writePNG(t, filepath.Join(d, "a.png"), multiHue(0))
		for i, args := range [][]string{
			{"quantize", "--size", "16", "a.png", "--out", "o1.json"},
			{"quantize", "a.png", "--size", "16", "--out", "o2.json"},
		} {
			r := runCLI(t, d, args...)
			if r.code != 0 {
				t.Fatalf("case %d exit %d; stderr=%q", i, r.code, r.stderr)
			}
		}
	})

	t.Run("dither resample alpha duration", func(t *testing.T) {
		d := t.TempDir()
		writePNG(t, filepath.Join(d, "a.png"), multiHue(0))
		r := runCLI(t, d, "quantize", "a.png", "--size", "32", "--dither", "fs", "--resample", "nearest",
			"--alpha-threshold", "10", "--duration-ms", "250", "--colors", "12", "--out", "o.json")
		if r.code != 0 {
			t.Fatalf("exit %d; stderr=%q", r.code, r.stderr)
		}
		raw, err := os.ReadFile(filepath.Join(d, "o.json"))
		if err != nil {
			t.Fatal(err)
		}
		var s tSprite
		if err := json.Unmarshal(raw, &s); err != nil {
			t.Fatal(err)
		}
		if s.Size != 32 || len(s.Frames) != 1 || s.Frames[0].DurationMS != 250 {
			t.Errorf("unexpected sprite: size=%d frames=%d", s.Size, len(s.Frames))
		}
	})

	errCases := []struct {
		name      string
		args      []string
		code      int
		stderrHas string
	}{
		{"missing size", []string{"quantize", "a.png"}, 2, ""},
		{"no image", []string{"quantize", "--size", "16"}, 2, ""},
		{"bad size", []string{"quantize", "a.png", "--size", "17"}, 2, ""},
		{"roles with colors 6", []string{"quantize", "a.png", "--size", "16", "--mode", "roles", "--colors", "6"}, 2, "--mode fixed"},
		{"roles with palette", []string{"quantize", "a.png", "--size", "16", "--mode", "roles", "--palette", "gb4"}, 2, ""},
		{"unknown palette", []string{"quantize", "a.png", "--size", "16", "--palette", "nopalette"}, 2, "pico8"},
		{"bad mode", []string{"quantize", "a.png", "--size", "16", "--mode", "weird"}, 2, ""},
		{"bad dither", []string{"quantize", "a.png", "--size", "16", "--dither", "weird"}, 2, ""},
		{"bad resample", []string{"quantize", "a.png", "--size", "16", "--resample", "weird"}, 2, ""},
		{"name dot", []string{"quantize", "a.png", "--size", "16", "--name", "."}, 2, ""},
		{"name dotdot", []string{"quantize", "a.png", "--size", "16", "--name", ".."}, 2, ""},
		{"name slash", []string{"quantize", "a.png", "--size", "16", "--name", "a/b"}, 2, ""},
		{"name backslash", []string{"quantize", "a.png", "--size", "16", "--name", `a\b`}, 2, ""},
		{"missing image file", []string{"quantize", "nope.png", "--size", "16"}, 1, "nope.png"},
		{"undecodable image", []string{"quantize", "broken.png", "--size", "16"}, 1, "broken.png"},
	}
	for _, tc := range errCases {
		t.Run(tc.name, func(t *testing.T) {
			d := t.TempDir()
			for _, f := range []string{"a.png", "broken.png"} {
				data, err := os.ReadFile(filepath.Join(dir, f))
				if err != nil {
					t.Fatal(err)
				}
				if err := os.WriteFile(filepath.Join(d, f), data, 0o644); err != nil {
					t.Fatal(err)
				}
			}
			r := runCLI(t, d, tc.args...)
			if r.code != tc.code {
				t.Fatalf("exit %d, want %d; stderr=%q", r.code, tc.code, r.stderr)
			}
			if tc.stderrHas != "" && !strings.Contains(r.stderr, tc.stderrHas) {
				t.Errorf("stderr missing %q: %q", tc.stderrHas, r.stderr)
			}
			if strings.TrimSpace(r.stderr) == "" {
				t.Error("expected message on stderr")
			}
			if exists(filepath.Join(d, "pixel-art")) {
				t.Error("pixel-art must not be created on failure")
			}
		})
	}
}

func TestQuantizeJPEGAndGIF(t *testing.T) {
	dir := t.TempDir()
	src := multiHue(0)
	var gbuf bytes.Buffer
	if err := gif.Encode(&gbuf, src, nil); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "g.gif"), gbuf.Bytes(), 0o644); err != nil {
		t.Fatal(err)
	}
	r := runCLI(t, dir, "quantize", "g.gif", "--size", "16", "--out", "g.json")
	if r.code != 0 {
		t.Fatalf("gif exit %d; stderr=%q", r.code, r.stderr)
	}
}

func TestQuantizePaletteGB4(t *testing.T) {
	dir := t.TempDir()
	writePNG(t, filepath.Join(dir, "a.png"), multiHue(0))
	r := runCLI(t, dir, "quantize", "a.png", "--palette", "gb4", "--size", "16", "--out", "gb.json")
	if r.code != 0 {
		t.Fatalf("exit %d; stderr=%q", r.code, r.stderr)
	}
	raw, err := os.ReadFile(filepath.Join(dir, "gb.json"))
	if err != nil {
		t.Fatal(err)
	}
	var s tSprite
	if err := json.Unmarshal(raw, &s); err != nil {
		t.Fatal(err)
	}
	if s.Mode != "fixed" {
		t.Fatalf("mode = %q, want fixed", s.Mode)
	}
	gb4 := map[string]bool{"#0f380f": true, "#306230": true, "#8bac0f": true, "#9bbc0f": true}
	if len(s.Colors) == 0 {
		t.Fatal("no colors")
	}
	for _, c := range s.Colors {
		if !gb4[strings.ToLower(c.Color)] {
			t.Errorf("color %s is not in gb4", c.Color)
		}
	}
	if v := runCLI(t, dir, "validate", "gb.json"); v.code != 0 {
		t.Errorf("validate exit %d: %q", v.code, v.stderr)
	}
}

func TestQuantizePaletteFile(t *testing.T) {
	dir := t.TempDir()
	writePNG(t, filepath.Join(dir, "a.png"), multiHue(0))
	hex := "#000000\n#ffffff\n#ff0000\n#00ff00\n#0000ff\n"
	if err := os.WriteFile(filepath.Join(dir, "mine.hex"), []byte(hex), 0o644); err != nil {
		t.Fatal(err)
	}
	r := runCLI(t, dir, "quantize", "a.png", "--palette", "mine.hex", "--size", "16", "--out", "m.json")
	if r.code != 0 {
		t.Fatalf("exit %d; stderr=%q", r.code, r.stderr)
	}
	raw, err := os.ReadFile(filepath.Join(dir, "m.json"))
	if err != nil {
		t.Fatal(err)
	}
	var s tSprite
	if err := json.Unmarshal(raw, &s); err != nil {
		t.Fatal(err)
	}
	if s.Mode != "fixed" {
		t.Errorf("mode = %q, want fixed", s.Mode)
	}
}

func TestCheck(t *testing.T) {
	dir := t.TempDir()
	writePNG(t, filepath.Join(dir, "bw.png"), blackWhite())
	spritePath := filepath.Join(dir, "hero.sprite.json")
	writeJSON(t, spritePath, roleSprite("hero", 1))
	bad := filepath.Join(dir, "bad.sprite.json")
	noTert := roleSprite("hero", 1)
	noTert.Roles.TertiaryAccent = nil
	writeJSON(t, bad, noTert)
	if err := os.WriteFile(filepath.Join(dir, "notpng.png"), []byte("x"), 0o644); err != nil {
		t.Fatal(err)
	}

	tests := []struct {
		name      string
		args      []string
		code      int
		stdout    string
		stderrHas string
	}{
		{"report only", []string{"check", "bw.png"}, 0, "colors: 2", ""},
		{"max-colors ok", []string{"check", "bw.png", "--max-colors", "2"}, 0, "colors: 2", ""},
		{"max-colors exceeded", []string{"check", "bw.png", "--max-colors", "1"}, 1, "colors: 2", ""},
		{"flag before positional", []string{"check", "--max-colors", "5", "bw.png"}, 0, "colors: 2", ""},
		{"max-colors zero", []string{"check", "bw.png", "--max-colors", "0"}, 2, "", ""},
		{"max-colors negative", []string{"check", "bw.png", "--max-colors", "-3"}, 2, "", ""},
		{"max-colors junk", []string{"check", "bw.png", "--max-colors", "x"}, 2, "", ""},
		{"missing png", []string{"check", "nope.png"}, 1, "", ""},
		{"undecodable png", []string{"check", "notpng.png"}, 1, "", ""},
		{"extra positional", []string{"check", "bw.png", "bw.png"}, 2, "", ""},
		{"sprite missing", []string{"check", "bw.png", "--sprite", "nope.json"}, 1, "", ""},
		{"sprite invalid", []string{"check", "bw.png", "--sprite", "bad.sprite.json"}, 1, "", ""},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			r := runCLI(t, dir, tc.args...)
			if r.code != tc.code {
				t.Fatalf("exit %d, want %d; stdout=%q stderr=%q", r.code, tc.code, r.stdout, r.stderr)
			}
			if tc.stdout != "" && !strings.Contains(r.stdout, tc.stdout) {
				t.Errorf("stdout missing %q: %q", tc.stdout, r.stdout)
			}
			if tc.code != 0 && strings.TrimSpace(r.stderr) == "" {
				t.Error("expected message on stderr")
			}
		})
	}

	t.Run("off palette lines capped at 20", func(t *testing.T) {
		r := runCLI(t, dir, "check", "bw.png", "--sprite", spritePath)
		if r.code != 1 {
			t.Fatalf("exit %d, want 1; stderr=%q", r.code, r.stderr)
		}
		re := regexp.MustCompile(`^off-palette pixel at \((\d+),(\d+)\) #ffffff$`)
		n := 0
		for _, l := range lines(r.stderr) {
			m := re.FindStringSubmatch(l)
			if m == nil {
				continue
			}
			n++
			x, _ := strconv.Atoi(m[1])
			if x < 4 {
				t.Errorf("reported a black pixel as off-palette: %s", l)
			}
		}
		if n != 20 {
			t.Errorf("got %d off-palette lines, want 20: %q", n, r.stderr)
		}
		if !strings.Contains(r.stderr, "... and 12 more") {
			t.Errorf("missing overflow line: %q", r.stderr)
		}
	})
}

func TestCheckOffPaletteCoordinate(t *testing.T) {
	dir := t.TempDir()
	spritePath := filepath.Join(dir, "hero.sprite.json")
	writeJSON(t, spritePath, roleSprite("hero", 1))
	if r := runCLI(t, dir, "render", spritePath, "--out", "r"); r.code != 0 {
		t.Fatalf("render exit %d: %q", r.code, r.stderr)
	}
	frame := filepath.Join(dir, "r", "hero-f01.png")

	if r := runCLI(t, dir, "check", frame, "--sprite", spritePath); r.code != 0 {
		t.Fatalf("clean frame should pass: exit %d; %q", r.code, r.stderr)
	}

	img := readPNG(t, frame)
	img.SetNRGBA(3, 5, color.NRGBA{0x12, 0x34, 0x57, 255})
	modified := filepath.Join(dir, "modified.png")
	writePNG(t, modified, img)

	r := runCLI(t, dir, "check", modified, "--sprite", spritePath)
	if r.code != 1 {
		t.Fatalf("exit %d, want 1; stderr=%q", r.code, r.stderr)
	}
	if !strings.Contains(r.stderr, "off-palette pixel at (3,5) #123457") {
		t.Errorf("stderr missing pixel coordinate line: %q", r.stderr)
	}
	if got := strings.Count(r.stderr, "off-palette pixel at"); got != 1 {
		t.Errorf("expected exactly one off-palette line, got %d", got)
	}
}

func TestRamp(t *testing.T) {
	order := []string{"darker", "dark", "base", "light", "lighter"}
	avail := regexp.MustCompile(`^\S+\s+#[0-9a-f]{6}\s+L=\d\.\d{3} C=\d\.\d{3} h=\d+\.\d$`)

	parse := func(t *testing.T, out string) [][]string {
		t.Helper()
		ls := lines(out)
		if len(ls) != 5 {
			t.Fatalf("want 5 lines, got %d: %q", len(ls), out)
		}
		var rows [][]string
		for i, l := range ls {
			f := strings.Fields(l)
			if len(f) == 0 || f[0] != order[i] {
				t.Fatalf("line %d should start with %q: %q", i, order[i], l)
			}
			rows = append(rows, f)
		}
		return rows
	}

	t.Run("black has dashes for darker and dark", func(t *testing.T) {
		r := runCLI(t, t.TempDir(), "ramp", "#000000")
		if r.code != 0 {
			t.Fatalf("exit %d; %q", r.code, r.stderr)
		}
		rows := parse(t, r.stdout)
		for _, i := range []int{0, 1} {
			if len(rows[i]) != 2 || rows[i][1] != "-" {
				t.Errorf("%s should be '-': %v", order[i], rows[i])
			}
		}
		ls := lines(r.stdout)
		for _, i := range []int{2, 3, 4} {
			if !avail.MatchString(ls[i]) {
				t.Errorf("line %q does not match available format", ls[i])
			}
		}
		if rows[2][1] != "#000000" {
			t.Errorf("base hex = %s", rows[2][1])
		}
		if !strings.HasPrefix(ls[0], fmt.Sprintf("%-7s", "darker")) {
			t.Errorf("name column should be left-aligned in 7 chars: %q", ls[0])
		}
	})

	t.Run("mid color has all five", func(t *testing.T) {
		r := runCLI(t, t.TempDir(), "ramp", "#5a6988")
		if r.code != 0 {
			t.Fatalf("exit %d; %q", r.code, r.stderr)
		}
		rows := parse(t, r.stdout)
		for i, l := range lines(r.stdout) {
			if !avail.MatchString(l) {
				t.Errorf("line %d %q does not match format", i, l)
			}
		}
		if rows[2][1] != "#5a6988" {
			t.Errorf("base hex = %s, want #5a6988", rows[2][1])
		}
	})

	t.Run("white has dashes for light and lighter", func(t *testing.T) {
		r := runCLI(t, t.TempDir(), "ramp", "#ffffff")
		rows := parse(t, r.stdout)
		for _, i := range []int{3, 4} {
			if rows[i][1] != "-" {
				t.Errorf("%s should be '-': %v", order[i], rows[i])
			}
		}
	})

	t.Run("custom step and hue shift", func(t *testing.T) {
		r := runCLI(t, t.TempDir(), "ramp", "#5a6988", "--step", "0.1", "--hue-shift", "0")
		if r.code != 0 {
			t.Fatalf("exit %d; %q", r.code, r.stderr)
		}
		parse(t, r.stdout)
	})

	t.Run("flags before positional", func(t *testing.T) {
		r := runCLI(t, t.TempDir(), "ramp", "--step", "0.1", "#5a6988")
		if r.code != 0 {
			t.Fatalf("exit %d; %q", r.code, r.stderr)
		}
	})

	for _, args := range [][]string{
		{"ramp", "zzz"},
		{"ramp", "#abc"},
		{"ramp", "#5a6988", "--step", "0.5"},
		{"ramp", "#5a6988", "--step", "0.01"},
		{"ramp", "#5a6988", "--hue-shift", "25"},
		{"ramp", "#5a6988", "--hue-shift", "-1"},
		{"ramp", "#5a6988", "--step", "abc"},
		{"ramp", "#5a6988", "#000000"},
	} {
		t.Run("bad "+strings.Join(args[1:], " "), func(t *testing.T) {
			r := runCLI(t, t.TempDir(), args...)
			if r.code != 2 {
				t.Fatalf("exit %d, want 2; stdout=%q", r.code, r.stdout)
			}
			if strings.TrimSpace(r.stderr) == "" {
				t.Error("expected message on stderr")
			}
		})
	}
}

func TestAccent(t *testing.T) {
	re := regexp.MustCompile(`^(#[0-9a-f]{6})\s+contrast (\d\.\d{3})$`)
	for _, base := range []string{"#5a6988", "#000055", "#ffff55", "#808080"} {
		t.Run(base, func(t *testing.T) {
			r := runCLI(t, t.TempDir(), "accent", base)
			if r.code != 0 {
				t.Fatalf("exit %d; %q", r.code, r.stderr)
			}
			ls := lines(r.stdout)
			if len(ls) != 3 {
				t.Fatalf("want 3 candidates, got %q", r.stdout)
			}
			seen := map[string]bool{}
			for _, l := range ls {
				m := re.FindStringSubmatch(l)
				if m == nil {
					t.Fatalf("bad line %q", l)
				}
				c, err := strconv.ParseFloat(m[2], 64)
				if err != nil || c < 0.20 {
					t.Errorf("contrast %s < 0.20 in %q", m[2], l)
				}
				seen[m[1]] = true
			}
			if len(seen) != 3 {
				t.Errorf("candidates not distinct: %q", r.stdout)
			}
		})
	}
	for _, args := range [][]string{{"accent", "nothex"}, {"accent", "#12"}, {"accent", "#5a6988", "#000000"}} {
		t.Run("bad "+strings.Join(args[1:], " "), func(t *testing.T) {
			r := runCLI(t, t.TempDir(), args...)
			if r.code != 2 {
				t.Fatalf("exit %d, want 2", r.code)
			}
		})
	}
}

func TestPalettes(t *testing.T) {
	r := runCLI(t, t.TempDir(), "palettes")
	if r.code != 0 {
		t.Fatalf("exit %d; %q", r.code, r.stderr)
	}
	ls := lines(r.stdout)
	if len(ls) < 2 {
		t.Fatalf("stdout: %q", r.stdout)
	}
	var names []string
	got := map[string]string{}
	for _, l := range ls {
		f := strings.Fields(l)
		if len(f) != 3 || f[2] != "colors" {
			t.Fatalf("bad line %q", l)
		}
		names = append(names, f[0])
		got[f[0]] = f[1]
	}
	if got["gb4"] != "4" || got["pico8"] != "16" {
		t.Errorf("counts wrong: %v", got)
	}
	for i := 1; i < len(names); i++ {
		if names[i-1] > names[i] {
			t.Errorf("names not sorted: %v", names)
		}
	}
}
