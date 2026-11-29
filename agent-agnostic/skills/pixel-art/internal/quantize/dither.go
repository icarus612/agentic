package quantize

import "pixelart/internal/palette"

// assignCells maps every opaque cell to a candidate index (-1 for transparent cells).
// With dither, Floyd-Steinberg runs over the candidates that plain mapping uses.
func assignCells(frames []frameData, size int, candLabs []palette.OKLab, dither bool) [][]int {
	assign := make([][]int, len(frames))
	for fi, f := range frames {
		cells := make([]int, len(f.opaque))
		for i, ok := range f.opaque {
			cells[i] = -1
			if ok {
				cells[i] = palette.NearestLab(candLabs, f.labs[i])
			}
		}
		assign[fi] = cells
	}
	if !dither {
		return assign
	}

	used := usedSet(assign, len(candLabs))
	var sub []int
	var subLabs []palette.OKLab
	for i, ok := range used {
		if ok {
			sub = append(sub, i)
			subLabs = append(subLabs, candLabs[i])
		}
	}
	for fi, f := range frames {
		assign[fi] = ditherFrame(f, size, sub, subLabs)
	}
	return assign
}

type diffusion struct{ dx, dy, weight int }

var floydSteinberg = [4]diffusion{{1, 0, 7}, {-1, 1, 3}, {0, 1, 5}, {1, 1, 1}}

func ditherFrame(f frameData, size int, sub []int, subLabs []palette.OKLab) []int {
	out := make([]int, len(f.opaque))
	errs := make([]palette.OKLab, len(f.opaque))
	for i := range out {
		out[i] = -1
	}
	for y := 0; y < size; y++ {
		for x := 0; x < size; x++ {
			i := y*size + x
			if !f.opaque[i] {
				continue
			}
			target := palette.OKLab{L: f.labs[i].L + errs[i].L, A: f.labs[i].A + errs[i].A, B: f.labs[i].B + errs[i].B}
			k := palette.NearestLab(subLabs, target)
			out[i] = sub[k]
			diff := palette.OKLab{L: target.L - subLabs[k].L, A: target.A - subLabs[k].A, B: target.B - subLabs[k].B}
			for _, d := range floydSteinberg {
				nx, ny := x+d.dx, y+d.dy
				if nx < 0 || nx >= size || ny >= size {
					continue
				}
				ni := ny*size + nx
				if !f.opaque[ni] {
					continue
				}
				w := float64(d.weight) / 16
				errs[ni].L += diff.L * w
				errs[ni].A += diff.A * w
				errs[ni].B += diff.B * w
			}
		}
	}
	return out
}
