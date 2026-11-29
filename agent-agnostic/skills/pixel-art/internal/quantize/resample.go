package quantize

import (
	"image"
	"image/color"

	"pixelart/internal/palette"
)

type cell struct {
	col   palette.Color
	alpha uint8
}

func nrgbaAt(img image.Image, x, y int) color.NRGBA {
	return color.NRGBAModel.Convert(img.At(x, y)).(color.NRGBA)
}

// resampleCells center-crops img to a square and resamples it to size x size cells, row-major.
func resampleCells(img image.Image, size int, resample string) []cell {
	cells := make([]cell, size*size)
	b := img.Bounds()
	side := min(b.Dx(), b.Dy())
	if side <= 0 {
		return cells
	}
	ox := b.Min.X + (b.Dx()-side)/2
	oy := b.Min.Y + (b.Dy()-side)/2
	for y := 0; y < size; y++ {
		for x := 0; x < size; x++ {
			if resample == ResampleNearest {
				sx := (2*x + 1) * side / (2 * size)
				sy := (2*y + 1) * side / (2 * size)
				p := nrgbaAt(img, ox+sx, oy+sy)
				cells[y*size+x] = cell{col: palette.Color{R: p.R, G: p.G, B: p.B}, alpha: p.A}
				continue
			}
			cells[y*size+x] = boxCell(img, ox, oy, side, size, x, y)
		}
	}
	return cells
}

func boxCell(img image.Image, ox, oy, side, size, x, y int) cell {
	x0 := x * side / size
	x1 := max(x0+1, (x+1)*side/size)
	y0 := y * side / size
	y1 := max(y0+1, (y+1)*side/size)
	var sumA, sumR, sumG, sumB, n int
	for sy := y0; sy < y1; sy++ {
		for sx := x0; sx < x1; sx++ {
			p := nrgbaAt(img, ox+sx, oy+sy)
			a := int(p.A)
			sumA += a
			sumR += int(p.R) * a
			sumG += int(p.G) * a
			sumB += int(p.B) * a
			n++
		}
	}
	if sumA == 0 {
		return cell{}
	}
	return cell{
		col: palette.Color{
			R: uint8((sumR + sumA/2) / sumA),
			G: uint8((sumG + sumA/2) / sumA),
			B: uint8((sumB + sumA/2) / sumA),
		},
		alpha: uint8((sumA + n/2) / n),
	}
}

// Mask returns the opaque mask of img at size x size, row-major, true meaning opaque.
func Mask(img image.Image, size int, resample string, alphaThreshold int) []bool {
	cells := resampleCells(img, size, resample)
	mask := make([]bool, len(cells))
	for i, c := range cells {
		mask[i] = int(c.alpha) >= alphaThreshold
	}
	return mask
}
