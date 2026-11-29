package palette

import (
	"fmt"
	"math"
)

// Shade names a position on a five-step ramp.
type Shade int

// The five shades of a ramp, darkest to lightest.
const (
	Darker Shade = iota
	Dark
	Base
	Light
	Lighter
)

const (
	// DefaultStep is the default lightness step between shades.
	DefaultStep = 0.12
	// MinStep is the smallest allowed lightness step.
	MinStep = 0.04
	// MaxStep is the largest allowed lightness step.
	MaxStep = 0.20
	// DefaultHueShift is the default hue rotation in degrees per step.
	DefaultHueShift = 6.0
	// MaxHueShift is the largest allowed hue rotation in degrees per step.
	MaxHueShift = 20.0

	rampMinL         = 0.10
	rampMaxL         = 0.96
	shadowHue        = 265.0
	highlightHue     = 85.0
	minShiftChroma   = 0.02
	nearChromaFactor = 0.90
	farChromaFactor  = 0.75
)

var shadeNames = [5]string{"darker", "dark", "base", "light", "lighter"}

// String returns the lowercase shade name.
func (s Shade) String() string {
	if s < Darker || s > Lighter {
		return fmt.Sprintf("shade(%d)", int(s))
	}
	return shadeNames[s]
}

// ParseShade converts a shade name to a Shade.
func ParseShade(name string) (Shade, bool) {
	for i, n := range shadeNames {
		if n == name {
			return Shade(i), true
		}
	}
	return 0, false
}

// Ramp holds five shades indexed by Shade; unavailable entries are the zero Color.
type Ramp struct {
	Shades    [5]Color
	Available [5]bool
}

func shiftHue(h, target, amount float64) float64 {
	diff := math.Mod(target-h+540, 360) - 180
	delta := math.Max(-amount, math.Min(amount, diff))
	return math.Mod(h+delta+360, 360)
}

// GenerateRamp builds a five-shade ramp around base.
func GenerateRamp(base Color, step, hueShift float64) (Ramp, error) {
	if step < MinStep || step > MaxStep {
		return Ramp{}, fmt.Errorf("ramp step %g outside [%g, %g]", step, MinStep, MaxStep)
	}
	if hueShift < 0 || hueShift > MaxHueShift {
		return Ramp{}, fmt.Errorf("ramp hue shift %g outside [0, %g]", hueShift, MaxHueShift)
	}

	var ramp Ramp
	ramp.Shades[Base] = base
	ramp.Available[Base] = true
	emitted := map[Color]bool{base: true}

	lch := ToOKLCH(base)
	shift := lch.C >= minShiftChroma

	type side struct {
		shades    [2]Shade
		direction float64
		headroom  float64
		hue       float64
	}
	sides := [2]side{
		{[2]Shade{Dark, Darker}, -1, lch.L - rampMinL, shadowHue},
		{[2]Shade{Light, Lighter}, 1, rampMaxL - lch.L, highlightHue},
	}

	for level := 1; level <= 2; level++ {
		chromaFactor := nearChromaFactor
		if level == 2 {
			chromaFactor = farChromaFactor
		}
		for _, sd := range sides {
			if sd.headroom <= 0 {
				continue
			}
			sideStep := step
			if sd.headroom < 2*step {
				sideStep = sd.headroom / 2
			}
			hue := lch.H
			if shift {
				hue = shiftHue(lch.H, sd.hue, hueShift*float64(level))
			}
			target := OKLCH{L: lch.L + sd.direction*sideStep*float64(level), C: lch.C * chromaFactor, H: hue}
			col := GamutMap(target)
			if emitted[col] {
				continue
			}
			emitted[col] = true
			shade := sd.shades[level-1]
			ramp.Shades[shade] = col
			ramp.Available[shade] = true
		}
	}
	return ramp, nil
}
