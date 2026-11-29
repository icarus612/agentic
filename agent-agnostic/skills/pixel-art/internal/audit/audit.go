// Package audit measures palette usage in images.
package audit

import (
	"image"
	"image/color"
)

type rgb struct{ r, g, b uint8 }

func opaquePixel(img image.Image, x, y int, alphaThreshold uint8) (rgb, bool) {
	c := color.NRGBAModel.Convert(img.At(x, y)).(color.NRGBA)
	if c.A < alphaThreshold {
		return rgb{}, false
	}
	return rgb{c.R, c.G, c.B}, true
}

// CountColors returns the number of distinct RGB values among pixels whose
// alpha is at least alphaThreshold. Alpha is not part of a color's identity.
func CountColors(img image.Image, alphaThreshold uint8) int {
	bounds := img.Bounds()
	seen := make(map[rgb]struct{})
	for y := bounds.Min.Y; y < bounds.Max.Y; y++ {
		for x := bounds.Min.X; x < bounds.Max.X; x++ {
			if pixel, ok := opaquePixel(img, x, y, alphaThreshold); ok {
				seen[pixel] = struct{}{}
			}
		}
	}
	return len(seen)
}

// OutsidePalette returns the coordinates, in row-major order, of pixels whose
// alpha is at least alphaThreshold and whose RGB is not in allowed.
func OutsidePalette(img image.Image, allowed []color.NRGBA, alphaThreshold uint8) []image.Point {
	members := make(map[rgb]struct{}, len(allowed))
	for _, c := range allowed {
		members[rgb{c.R, c.G, c.B}] = struct{}{}
	}

	bounds := img.Bounds()
	outside := []image.Point{}
	for y := bounds.Min.Y; y < bounds.Max.Y; y++ {
		for x := bounds.Min.X; x < bounds.Max.X; x++ {
			pixel, ok := opaquePixel(img, x, y, alphaThreshold)
			if !ok {
				continue
			}
			if _, member := members[pixel]; !member {
				outside = append(outside, image.Point{X: x, Y: y})
			}
		}
	}
	return outside
}
