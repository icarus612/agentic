package palette

import "math"

// OKLab is a color in the OKLab space.
type OKLab struct{ L, A, B float64 }

// OKLCH is the polar form of OKLab; H is in degrees, [0,360).
type OKLCH struct{ L, C, H float64 }

const gamutEpsilon = 1e-6

func srgbDecode(v float64) float64 {
	if v <= 0.04045 {
		return v / 12.92
	}
	return math.Pow((v+0.055)/1.055, 2.4)
}

func srgbEncode(v float64) float64 {
	if v <= 0.0031308 {
		return 12.92 * v
	}
	return 1.055*math.Pow(v, 1/2.4) - 0.055
}

// ToOKLab converts an sRGB color to OKLab.
func ToOKLab(c Color) OKLab {
	r := srgbDecode(float64(c.R) / 255)
	g := srgbDecode(float64(c.G) / 255)
	b := srgbDecode(float64(c.B) / 255)

	x := 506752.0/1228815.0*r + 87881.0/245763.0*g + 12673.0/70218.0*b
	y := 87098.0/409605.0*r + 175762.0/245763.0*g + 12673.0/175545.0*b
	z := 7918.0/409605.0*r + 87881.0/737289.0*g + 1001167.0/1053270.0*b

	l := math.Cbrt(0.8190224379967030*x + 0.3619062600528904*y - 0.1288737815209879*z)
	m := math.Cbrt(0.0329836539323885*x + 0.9292868615863434*y + 0.0361446663506424*z)
	s := math.Cbrt(0.0481771893596242*x + 0.2642395317527308*y + 0.6335478284694309*z)

	return OKLab{
		L: 0.2104542683093140*l + 0.7936177747023054*m - 0.0040720430116193*s,
		A: 1.9779985324311684*l - 2.4285922420485799*m + 0.4505937096174110*s,
		B: 0.0259040424655478*l + 0.7827717124575296*m - 0.8086757549230774*s,
	}
}

func linearSRGB(lab OKLab) (r, g, b float64) {
	l := lab.L + 0.3963377773761749*lab.A + 0.2158037573099136*lab.B
	m := lab.L - 0.1055613458156586*lab.A - 0.0638541728258133*lab.B
	s := lab.L - 0.0894841775298119*lab.A - 1.2914855480194092*lab.B
	l, m, s = l*l*l, m*m*m, s*s*s

	x := 1.2268798758459243*l - 0.5578149944602171*m + 0.2813910456659647*s
	y := -0.0405757452148008*l + 1.1122868032803170*m - 0.0717110580655164*s
	z := -0.0763729366746601*l - 0.4214933324022432*m + 1.5869240198367816*s

	r = 12831.0/3959.0*x - 329.0/214.0*y - 1974.0/3959.0*z
	g = -851781.0/878810.0*x + 1648619.0/878810.0*y + 36519.0/878810.0*z
	b = 705.0/12673.0*x - 2585.0/12673.0*y + 705.0/667.0*z
	return r, g, b
}

// ToOKLCH converts an sRGB color to OKLCH.
func ToOKLCH(c Color) OKLCH { return LabToLCH(ToOKLab(c)) }

// LabToLCH converts OKLab to its polar form.
func LabToLCH(l OKLab) OKLCH {
	h := math.Atan2(l.B, l.A) * 180 / math.Pi
	if h < 0 {
		h += 360
	}
	if h >= 360 {
		h -= 360
	}
	return OKLCH{L: l.L, C: math.Hypot(l.A, l.B), H: h}
}

// LCHToLab converts OKLCH to OKLab.
func LCHToLab(l OKLCH) OKLab {
	rad := l.H * math.Pi / 180
	return OKLab{L: l.L, A: l.C * math.Cos(rad), B: l.C * math.Sin(rad)}
}

func channel8(linear float64) uint8 {
	v := math.Min(1, math.Max(0, linear))
	return uint8(math.Round(srgbEncode(v) * 255))
}

// FromOKLab converts OKLab to sRGB, clamping each channel without gamut mapping.
func FromOKLab(l OKLab) Color {
	r, g, b := linearSRGB(l)
	return Color{R: channel8(r), G: channel8(g), B: channel8(b)}
}

// InGamut reports whether the OKLCH color is representable in sRGB.
func InGamut(l OKLCH) bool {
	r, g, b := linearSRGB(LCHToLab(l))
	for _, v := range [3]float64{r, g, b} {
		if v < -gamutEpsilon || v > 1+gamutEpsilon {
			return false
		}
	}
	return true
}

// GamutMap converts OKLCH to sRGB, reducing chroma at fixed L and H when out of gamut.
func GamutMap(l OKLCH) Color {
	if InGamut(l) {
		return FromOKLab(LCHToLab(l))
	}
	lo, hi := 0.0, l.C
	for range 40 {
		mid := (lo + hi) / 2
		if InGamut(OKLCH{L: l.L, C: mid, H: l.H}) {
			lo = mid
		} else {
			hi = mid
		}
	}
	return FromOKLab(LCHToLab(OKLCH{L: l.L, C: lo, H: l.H}))
}

// Distance is the Euclidean distance between two OKLab colors.
func Distance(a, b OKLab) float64 {
	return math.Sqrt((a.L-b.L)*(a.L-b.L) + (a.A-b.A)*(a.A-b.A) + (a.B-b.B)*(a.B-b.B))
}

// Nearest returns the index of the color closest to c in OKLab, lowest index on ties, or -1 if colors is empty.
func Nearest(colors []Color, c Color) int {
	labs := make([]OKLab, len(colors))
	for i, col := range colors {
		labs[i] = ToOKLab(col)
	}
	return NearestLab(labs, ToOKLab(c))
}

// NearestLab is Nearest over precomputed OKLab values.
func NearestLab(labs []OKLab, t OKLab) int {
	best := -1
	bestDist := math.Inf(1)
	for i, lab := range labs {
		if d := Distance(lab, t); d < bestDist {
			best, bestDist = i, d
		}
	}
	return best
}
