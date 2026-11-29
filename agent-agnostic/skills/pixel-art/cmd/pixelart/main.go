package main

import (
	"errors"
	"flag"
	"fmt"
	"image"
	"image/color"
	_ "image/gif"
	_ "image/jpeg"
	"image/png"
	"io"
	"os"
	"path/filepath"
	"strings"

	"pixelart/internal/audit"
	"pixelart/internal/palette"
	"pixelart/internal/quantize"
	"pixelart/internal/render"
	"pixelart/internal/sprite"
)

const usageText = `usage: pixelart <command> [args]

commands:
  validate <file>                       validate a sprite file
  render <file> [--out dir] [--scale N] [--no-gif] [--no-sheet]
  quantize <img>... --size 16|32|64 [--mode roles|fixed] [--colors N] [--palette preset|file]
           [--dither none|fs] [--resample box|nearest] [--alpha-threshold 0..255]
           [--duration-ms D] [--name S] [--out file]
  check <file.png> [--max-colors N] [--sprite file]
  ramp <#RRGGBB> [--step S] [--hue-shift D]
  accent <#RRGGBB>
  palettes                              list preset palettes
`

const (
	exitOK    = 0
	exitFail  = 1
	exitUsage = 2
)

func main() { os.Exit(run(os.Args[1:], os.Stdout, os.Stderr)) }

func run(args []string, stdout, stderr io.Writer) int {
	if len(args) == 0 {
		fmt.Fprint(stderr, usageText)
		return exitUsage
	}
	rest := args[1:]
	switch args[0] {
	case "help", "-h", "--help":
		fmt.Fprint(stdout, usageText)
		return exitOK
	case "validate":
		return cmdValidate(rest, stdout, stderr)
	case "render":
		return cmdRender(rest, stdout, stderr)
	case "quantize":
		return cmdQuantize(rest, stdout, stderr)
	case "check":
		return cmdCheck(rest, stdout, stderr)
	case "ramp":
		return cmdRamp(rest, stdout, stderr)
	case "accent":
		return cmdAccent(rest, stdout, stderr)
	case "palettes":
		return cmdPalettes(rest, stdout, stderr)
	}
	fmt.Fprintf(stderr, "pixelart: unknown command %q\n", args[0])
	fmt.Fprint(stderr, usageText)
	return exitUsage
}

func newFlagSet(name string, stderr io.Writer) *flag.FlagSet {
	fs := flag.NewFlagSet(name, flag.ContinueOnError)
	fs.SetOutput(stderr)
	return fs
}

// parseInterspersed parses flags that may appear before or after positionals.
func parseInterspersed(fs *flag.FlagSet, args []string) ([]string, error) {
	var positionals []string
	for {
		if err := fs.Parse(args); err != nil {
			return nil, err
		}
		if fs.NArg() == 0 {
			return positionals, nil
		}
		positionals = append(positionals, fs.Arg(0))
		args = fs.Args()[1:]
	}
}

// parseArgs returns the positionals and the exit code (-1 to continue).
func parseArgs(fs *flag.FlagSet, args []string, minPos, maxPos int, stderr io.Writer) ([]string, int) {
	pos, err := parseInterspersed(fs, args)
	if err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return nil, exitOK
		}
		return nil, exitUsage
	}
	if len(pos) < minPos || (maxPos >= 0 && len(pos) > maxPos) {
		fmt.Fprintf(stderr, "pixelart %s: wrong number of arguments (got %d)\n", fs.Name(), len(pos))
		return nil, exitUsage
	}
	return pos, -1
}

func flagSet(fs *flag.FlagSet, name string) bool {
	set := false
	fs.Visit(func(f *flag.Flag) {
		if f.Name == name {
			set = true
		}
	})
	return set
}

func printProblems(res sprite.Result, stderr io.Writer) {
	for _, p := range res.Problems {
		fmt.Fprintln(stderr, p.String())
	}
}

func printReport(res sprite.Result, stderr io.Writer) {
	for _, w := range res.Warnings {
		fmt.Fprintf(stderr, "warning: %s\n", w)
	}
	fmt.Fprintf(stderr, "limit: %d (%s)\n", res.Limit, res.LimitSource)
	fmt.Fprintf(stderr, "base colors: %d\n", res.BaseCount)
	fmt.Fprintf(stderr, "rendered colors: %d\n", res.RenderedColors)
}

func badName(name string) bool {
	return name == "" || name == "." || name == ".." || strings.ContainsAny(name, `/\`)
}

func cmdValidate(args []string, stdout, stderr io.Writer) int {
	fs := newFlagSet("validate", stderr)
	pos, code := parseArgs(fs, args, 1, 1, stderr)
	if code >= 0 {
		return code
	}
	s, err := sprite.Load(pos[0])
	if err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return exitFail
	}
	res := sprite.Validate(s)
	printProblems(res, stderr)
	printReport(res, stderr)
	if !res.OK() {
		return exitFail
	}
	return exitOK
}

func writeOut(path string, data []byte, stdout io.Writer) error {
	if err := os.WriteFile(path, data, 0o644); err != nil {
		return err
	}
	fmt.Fprintln(stdout, path)
	return nil
}

func cmdRender(args []string, stdout, stderr io.Writer) int {
	fs := newFlagSet("render", stderr)
	outDir := fs.String("out", "", "output directory")
	scale := fs.Int("scale", 0, "integer upscale factor (1..64)")
	noGIF := fs.Bool("no-gif", false, "skip GIF output")
	noSheet := fs.Bool("no-sheet", false, "skip sheet output")
	pos, code := parseArgs(fs, args, 1, 1, stderr)
	if code >= 0 {
		return code
	}
	if flagSet(fs, "scale") && (*scale < 1 || *scale > 64) {
		fmt.Fprintln(stderr, "pixelart render: --scale must be 1..64")
		return exitUsage
	}
	s, err := sprite.Load(pos[0])
	if err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return exitFail
	}
	res := sprite.Validate(s)
	if !res.OK() {
		printProblems(res, stderr)
		printReport(res, stderr)
		return exitFail
	}
	if badName(s.Name) {
		fmt.Fprintf(stderr, "pixelart: sprite name %q is not usable as a file name\n", s.Name)
		return exitFail
	}
	n := *scale
	if !flagSet(fs, "scale") {
		n = 512 / s.Size
	}
	dir := *outDir
	if dir == "" {
		dir = filepath.Join(".", "pixel-art", s.Name)
	}
	frames, err := render.Frames(s)
	if err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return exitFail
	}
	if err := os.MkdirAll(dir, 0o755); err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return exitFail
	}
	if err := renderFiles(s, frames, dir, n, !*noSheet, !*noGIF, stdout); err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return exitFail
	}
	printReport(res, stderr)
	return exitOK
}

func renderFiles(s *sprite.Sprite, frames []*image.Paletted, dir string, n int, sheet, gif bool, stdout io.Writer) error {
	writePNG := func(name string, img *image.Paletted) error {
		data, err := render.EncodePNG(img)
		if err != nil {
			return err
		}
		return writeOut(filepath.Join(dir, name), data, stdout)
	}
	writeScaledPNG := func(base, suffix string, img *image.Paletted) error {
		if err := writePNG(base+suffix+".png", img); err != nil {
			return err
		}
		big, err := render.Upscale(img, n)
		if err != nil {
			return err
		}
		return writePNG(fmt.Sprintf("%s%s@%dx.png", base, suffix, n), big)
	}
	for i, f := range frames {
		if err := writeScaledPNG(s.Name, fmt.Sprintf("-f%02d", i+1), f); err != nil {
			return err
		}
	}
	if sheet {
		sh, err := render.Sheet(frames)
		if err != nil {
			return err
		}
		if err := writeScaledPNG(s.Name, "-sheet", sh); err != nil {
			return err
		}
	}
	if gif && len(frames) >= 2 {
		outputs := []struct {
			scale int
			name  string
		}{
			{1, s.Name + ".gif"},
			{n, fmt.Sprintf("%s@%dx.gif", s.Name, n)},
		}
		for _, o := range outputs {
			data, err := render.EncodeGIF(s, frames, o.scale)
			if err != nil {
				return err
			}
			if err := writeOut(filepath.Join(dir, o.name), data, stdout); err != nil {
				return err
			}
		}
	}
	return nil
}

func defaultSpriteName(path string) string {
	base := filepath.Base(path)
	base = strings.TrimSuffix(base, filepath.Ext(base))
	var b strings.Builder
	for _, r := range strings.ToLower(base) {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') || r == '_' || r == '-' {
			b.WriteRune(r)
		} else {
			b.WriteByte('-')
		}
	}
	if b.Len() == 0 {
		return "sprite"
	}
	return b.String()
}

func loadPalette(spec string) (palette.Palette, bool) {
	if p, err := palette.Preset(spec); err == nil {
		return p, true
	}
	if p, err := palette.LoadFile(spec); err == nil {
		return p, true
	}
	return palette.Palette{}, false
}

func cmdQuantize(args []string, stdout, stderr io.Writer) int {
	fs := newFlagSet("quantize", stderr)
	size := fs.Int("size", 0, "sprite size: 16, 32 or 64")
	mode := fs.String("mode", "", "roles or fixed")
	colors := fs.Int("colors", 0, "colour count (0 = engine default)")
	palSpec := fs.String("palette", "", "preset name or palette file")
	dither := fs.String("dither", quantize.DitherNone, "none or fs")
	resample := fs.String("resample", quantize.ResampleBox, "box or nearest")
	alpha := fs.Int("alpha-threshold", quantize.DefaultAlphaThreshold, "alpha cutoff 0..255")
	durationMS := fs.Int("duration-ms", quantize.DefaultDurationMS, "frame duration in ms")
	name := fs.String("name", "", "sprite name")
	out := fs.String("out", "", "output sprite file")
	pos, code := parseArgs(fs, args, 1, -1, stderr)
	if code >= 0 {
		return code
	}
	if !flagSet(fs, "size") {
		fmt.Fprintln(stderr, "pixelart quantize: --size is required (16, 32 or 64)")
		return exitUsage
	}
	if flagSet(fs, "name") && badName(*name) {
		fmt.Fprintf(stderr, "pixelart quantize: invalid --name %q\n", *name)
		return exitUsage
	}
	if *alpha < 0 || *alpha > 255 {
		fmt.Fprintln(stderr, "pixelart quantize: --alpha-threshold must be 0..255")
		return exitUsage
	}
	opt := quantize.DefaultOptions(*size)
	opt.Mode = *mode
	opt.Colors = *colors
	opt.Dither = *dither
	opt.Resample = *resample
	opt.AlphaThreshold = *alpha
	opt.DurationMS = *durationMS
	if flagSet(fs, "palette") {
		p, ok := loadPalette(*palSpec)
		if !ok {
			fmt.Fprintf(stderr, "pixelart quantize: --palette %q is not a preset or readable palette file; presets: %s\n",
				*palSpec, strings.Join(palette.PresetNames(), ", "))
			return exitUsage
		}
		opt.Palette = &p
	}
	spriteName := *name
	if !flagSet(fs, "name") {
		spriteName = defaultSpriteName(pos[0])
	}
	opt.Name = spriteName

	images := make([]image.Image, 0, len(pos))
	for _, path := range pos {
		img, err := decodeImage(path)
		if err != nil {
			fmt.Fprintf(stderr, "pixelart: %s: %v\n", path, err)
			return exitFail
		}
		images = append(images, img)
	}
	res, err := quantize.Quantize(images, opt)
	if err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		if errors.Is(err, quantize.ErrUsage) {
			return exitUsage
		}
		return exitFail
	}
	target := *out
	if target == "" {
		target = filepath.Join(".", "pixel-art", spriteName, spriteName+".sprite.json")
	}
	if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return exitFail
	}
	if err := sprite.Save(target, res.Sprite); err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return exitFail
	}
	fmt.Fprintln(stdout, target)
	for _, w := range res.Warnings {
		fmt.Fprintf(stderr, "warning: %s\n", w)
	}
	return exitOK
}

func decodeImage(path string) (image.Image, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	img, _, err := image.Decode(f)
	return img, err
}

func cmdCheck(args []string, stdout, stderr io.Writer) int {
	fs := newFlagSet("check", stderr)
	maxColors := fs.Int("max-colors", 0, "fail when more colours than N")
	spritePath := fs.String("sprite", "", "sprite file whose palette the PNG must match")
	pos, code := parseArgs(fs, args, 1, 1, stderr)
	if code >= 0 {
		return code
	}
	if flagSet(fs, "max-colors") && *maxColors < 1 {
		fmt.Fprintln(stderr, "pixelart check: --max-colors must be >= 1")
		return exitUsage
	}
	f, err := os.Open(pos[0])
	if err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return exitFail
	}
	defer f.Close()
	img, err := png.Decode(f)
	if err != nil {
		fmt.Fprintf(stderr, "pixelart: %s: %v\n", pos[0], err)
		return exitFail
	}
	count := audit.CountColors(img, quantize.DefaultAlphaThreshold)
	fmt.Fprintf(stdout, "colors: %d\n", count)
	status := exitOK
	if flagSet(fs, "max-colors") && count > *maxColors {
		fmt.Fprintf(stderr, "pixelart: %d colors exceeds --max-colors %d\n", count, *maxColors)
		status = exitFail
	}
	if flagSet(fs, "sprite") {
		if !checkSprite(img, *spritePath, stderr) {
			status = exitFail
		}
	}
	return status
}

// checkSprite reports false when the sprite is unusable or one pixel is off-palette.
func checkSprite(img image.Image, path string, stderr io.Writer) bool {
	s, err := sprite.Load(path)
	if err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return false
	}
	if res := sprite.Validate(s); !res.OK() {
		printProblems(res, stderr)
		return false
	}
	resolved, err := sprite.Resolve(s)
	if err != nil {
		fmt.Fprintf(stderr, "pixelart: %v\n", err)
		return false
	}
	outside := audit.OutsidePalette(img, resolved.Colors(), quantize.DefaultAlphaThreshold)
	const maxLines = 20
	for i, pt := range outside {
		if i == maxLines {
			fmt.Fprintf(stderr, "... and %d more\n", len(outside)-maxLines)
			break
		}
		c := color.NRGBAModel.Convert(img.At(pt.X, pt.Y)).(color.NRGBA)
		fmt.Fprintf(stderr, "off-palette pixel at (%d,%d) #%02x%02x%02x\n", pt.X, pt.Y, c.R, c.G, c.B)
	}
	return len(outside) == 0
}

func cmdRamp(args []string, stdout, stderr io.Writer) int {
	fs := newFlagSet("ramp", stderr)
	step := fs.Float64("step", palette.DefaultStep, "lightness step")
	hueShift := fs.Float64("hue-shift", palette.DefaultHueShift, "hue shift in degrees")
	pos, code := parseArgs(fs, args, 1, 1, stderr)
	if code >= 0 {
		return code
	}
	base, err := palette.ParseColor(pos[0])
	if err != nil {
		fmt.Fprintf(stderr, "pixelart ramp: %v\n", err)
		return exitUsage
	}
	ramp, err := palette.GenerateRamp(base, *step, *hueShift)
	if err != nil {
		fmt.Fprintf(stderr, "pixelart ramp: %v\n", err)
		return exitUsage
	}
	for i, c := range ramp.Shades {
		name := palette.Shade(i).String()
		if !ramp.Available[i] {
			fmt.Fprintf(stdout, "%-7s  -\n", name)
			continue
		}
		lch := palette.ToOKLCH(c)
		fmt.Fprintf(stdout, "%-7s  %s  L=%.3f C=%.3f h=%.1f\n", name, c.Hex(), lch.L, lch.C, lch.H)
	}
	return exitOK
}

func cmdAccent(args []string, stdout, stderr io.Writer) int {
	fs := newFlagSet("accent", stderr)
	pos, code := parseArgs(fs, args, 1, 1, stderr)
	if code >= 0 {
		return code
	}
	main, err := palette.ParseColor(pos[0])
	if err != nil {
		fmt.Fprintf(stderr, "pixelart accent: %v\n", err)
		return exitUsage
	}
	for _, a := range palette.SuggestAccents(main) {
		fmt.Fprintf(stdout, "%s  contrast %.3f\n", a.Color.Hex(), a.Contrast)
	}
	return exitOK
}

func cmdPalettes(args []string, stdout, stderr io.Writer) int {
	fs := newFlagSet("palettes", stderr)
	if _, code := parseArgs(fs, args, 0, 0, stderr); code >= 0 {
		return code
	}
	for _, name := range palette.PresetNames() {
		p, err := palette.Preset(name)
		if err != nil {
			fmt.Fprintf(stderr, "pixelart: %v\n", err)
			return exitFail
		}
		fmt.Fprintf(stdout, "%s  %d colors\n", name, len(p.Colors))
	}
	return exitOK
}
