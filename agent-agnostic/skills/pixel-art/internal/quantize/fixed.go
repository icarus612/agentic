package quantize

import (
	"sort"

	"pixelart/internal/palette"
	"pixelart/internal/sprite"
)

const (
	axisL = iota
	axisA
	axisB
)

type fixedBuild struct {
	colors []sprite.FixedColor
	frames []sprite.Frame
}

func axisValue(e entry, axis int) float64 {
	switch axis {
	case axisL:
		return e.lab.L
	case axisA:
		return e.lab.A
	default:
		return e.lab.B
	}
}

// extent returns the largest range among axes over members and the axis that has it (first axis wins ties).
func extent(entries []entry, members, axes []int) (float64, int) {
	best, bestAxis := 0.0, axes[0]
	for _, axis := range axes {
		lo, hi := axisValue(entries[members[0]], axis), axisValue(entries[members[0]], axis)
		for _, m := range members[1:] {
			v := axisValue(entries[m], axis)
			lo, hi = min(lo, v), max(hi, v)
		}
		if hi-lo > best {
			best, bestAxis = hi-lo, axis
		}
	}
	return best, bestAxis
}

// splitWeighted splits members at the pixel-weighted median along axis; both halves are non-empty.
func splitWeighted(entries []entry, members []int, axis int) ([]int, []int) {
	sorted := append([]int(nil), members...)
	sort.SliceStable(sorted, func(i, j int) bool {
		vi, vj := axisValue(entries[sorted[i]], axis), axisValue(entries[sorted[j]], axis)
		if vi != vj {
			return vi < vj
		}
		return sorted[i] < sorted[j]
	})
	total := 0
	for _, m := range sorted {
		total += entries[m].n
	}
	cum, cut := 0, len(sorted)-2
	for i, m := range sorted[:len(sorted)-1] {
		cum += entries[m].n
		if cum*2 >= total {
			cut = i
			break
		}
	}
	return sorted[:cut+1], sorted[cut+1:]
}

// medianCut splits members into at most k boxes, always cutting the box with the largest extent.
func medianCut(entries []entry, members, axes []int, k int) [][]int {
	boxes := [][]int{members}
	for len(boxes) < k {
		best, bestExt, bestAxis := -1, 0.0, 0
		for i, box := range boxes {
			if len(box) < 2 {
				continue
			}
			if ext, axis := extent(entries, box, axes); ext > bestExt {
				best, bestExt, bestAxis = i, ext, axis
			}
		}
		if best < 0 {
			break
		}
		left, right := splitWeighted(entries, boxes[best], bestAxis)
		boxes[best] = left
		boxes = append(boxes, right)
	}
	return boxes
}

func quantizeFixed(entries []entry, frames []frameData, s settings) (fixedBuild, error) {
	var cols []palette.Color
	if s.pal != nil {
		cols = fitPalette(frames, s)
	} else {
		cols = cutPalette(entries, s.budget)
	}
	labs := make([]palette.OKLab, len(cols))
	for i, c := range cols {
		labs[i] = palette.ToOKLab(c)
	}
	assign := assignCells(frames, s.size, labs, s.dither)
	used := usedSet(assign, len(cols))

	count := 0
	for _, u := range used {
		if u {
			count++
		}
	}
	keys, err := keySequence(count)
	if err != nil {
		return fixedBuild{}, err
	}
	keyOf := make([]byte, len(cols))
	var out []sprite.FixedColor
	for i, c := range cols {
		if !used[i] {
			continue
		}
		keyOf[i] = keys[len(out)]
		out = append(out, sprite.FixedColor{Key: string(keyOf[i]), Color: c.Hex()})
	}
	return fixedBuild{colors: out, frames: buildFrames(assign, keyOf, s.size, s.durationMS)}, nil
}

// fitPalette keeps the palette colors that cells map to, dropping the least used until the budget fits.
func fitPalette(frames []frameData, s settings) []palette.Color {
	cols := append([]palette.Color(nil), s.pal.Colors...)
	for {
		labs := make([]palette.OKLab, len(cols))
		for i, c := range cols {
			labs[i] = palette.ToOKLab(c)
		}
		counts := make([]int, len(cols))
		for _, f := range frames {
			for i, ok := range f.opaque {
				if ok {
					counts[palette.NearestLab(labs, f.labs[i])]++
				}
			}
		}
		kept := cols[:0:0]
		keptCounts := counts[:0:0]
		for i, c := range cols {
			if counts[i] > 0 {
				kept = append(kept, c)
				keptCounts = append(keptCounts, counts[i])
			}
		}
		if len(kept) <= s.budget {
			return kept
		}
		drop := 0
		for i, n := range keptCounts {
			if n <= keptCounts[drop] {
				drop = i
			}
		}
		cols = append(kept[:drop:drop], kept[drop+1:]...)
	}
}

// cutPalette median-cuts the distinct colors in OKLab into at most budget colors ordered by lightness.
func cutPalette(entries []entry, budget int) []palette.Color {
	all := make([]int, len(entries))
	for i := range all {
		all[i] = i
	}
	seen := map[palette.Color]bool{}
	var cols []palette.Color
	for _, box := range medianCut(entries, all, []int{axisL, axisA, axisB}, budget) {
		c := boxColor(entries, box)
		if !seen[c] {
			seen[c] = true
			cols = append(cols, c)
		}
	}
	sort.Slice(cols, func(i, j int) bool {
		li, lj := palette.ToOKLab(cols[i]).L, palette.ToOKLab(cols[j]).L
		if li != lj {
			return li < lj
		}
		return cols[i].Hex() < cols[j].Hex()
	})
	return cols
}

func boxColor(entries []entry, box []int) palette.Color {
	if len(box) == 1 {
		return entries[box[0]].col
	}
	var sum palette.OKLab
	total := 0
	for _, m := range box {
		e := entries[m]
		w := float64(e.n)
		sum.L += e.lab.L * w
		sum.A += e.lab.A * w
		sum.B += e.lab.B * w
		total += e.n
	}
	t := float64(total)
	return palette.FromOKLab(palette.OKLab{L: sum.L / t, A: sum.A / t, B: sum.B / t})
}
