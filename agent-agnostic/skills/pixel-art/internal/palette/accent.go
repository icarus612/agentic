package palette

import "math"

// MinAccentContrast is the smallest allowed Contrast between a main color and its accent.
const MinAccentContrast = 0.20

const (
	accentLStep      = 0.02
	accentMinChroma  = 0.12
	grayChromaCutoff = 0.02
	grayAccentChroma = 0.10
	accentMirrorSum  = 1.10
	accentFarSwitch  = 0.55
)

// Contrast is the OKLab Euclidean distance between two colors.
func Contrast(a, b Color) float64 {
	return Distance(ToOKLab(a), ToOKLab(b))
}

// Accent is a suggested accent color and its contrast against the main color.
type Accent struct {
	Color    Color
	Contrast float64
}

// SuggestAccents returns three deterministic accent colors, each with Contrast >= MinAccentContrast against main.
func SuggestAccents(main Color) []Accent {
	base := ToOKLCH(main)
	seedL := math.Min(rampMaxL, math.Max(rampMinL, accentMirrorSum-base.L))
	farEnd := rampMinL
	if base.L < accentFarSwitch {
		farEnd = rampMaxL
	}

	var hues [3]float64
	chroma := base.C
	if base.C >= grayChromaCutoff {
		hues = [3]float64{base.H + 180, base.H + 150, base.H - 150}
	} else {
		hues = [3]float64{85, 265, 25}
		chroma = grayAccentChroma
	}

	accents := make([]Accent, 0, 3)
	taken := map[Color]bool{}
	for _, hue := range hues {
		lch := OKLCH{L: seedL, C: chroma, H: math.Mod(hue+720, 360)}
		col := GamutMap(lch)
		passes := func() bool { return Contrast(main, col) >= MinAccentContrast }

		if !passes() {
			lch.C = math.Max(lch.C, accentMinChroma)
			col = GamutMap(lch)
		}
		for !passes() && lch.L != farEnd {
			lch.L = stepToward(lch.L, farEnd)
			col = GamutMap(lch)
		}
		for (taken[col] || !passes()) && lch.L != farEnd {
			lch.L = stepToward(lch.L, farEnd)
			col = GamutMap(lch)
		}
		taken[col] = true
		accents = append(accents, Accent{Color: col, Contrast: Contrast(main, col)})
	}
	return accents
}

func stepToward(l, end float64) float64 {
	if end > l {
		return math.Min(l+accentLStep, end)
	}
	return math.Max(l-accentLStep, end)
}
