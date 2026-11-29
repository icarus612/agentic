package quantize

import (
	"fmt"
	"math"
	"sort"

	"pixelart/internal/palette"
	"pixelart/internal/sprite"
)

// HueMergeDistance is the (a,b) centroid distance below which chromatic groups merge.
const HueMergeDistance = 0.06

const (
	neutralChroma      = 0.05
	neutralSplitBudget = 8
	neutralSplitSpan   = 0.3
	chromaBoxes        = 12
	maxChromaSlots     = 12
	maxAuxRamps        = 6
	generatedNeutralL  = 0.15
	rampHueShift       = 6.0
	rampStepDivisor    = 4.0
)

type group struct {
	members []int
	count   int
	a, b    float64
	medL    float64
	l10     float64
	l90     float64
	hue     float64
	base    palette.Color
}

func newGroup(entries []entry, members []int) group {
	g := group{members: members}
	var sa, sb float64
	for _, m := range members {
		e := entries[m]
		g.count += e.n
		sa += e.lab.A * float64(e.n)
		sb += e.lab.B * float64(e.n)
	}
	g.a, g.b = sa/float64(g.count), sb/float64(g.count)
	return g
}

func (g *group) finish(entries []entry) {
	sorted := append([]int(nil), g.members...)
	sort.SliceStable(sorted, func(i, j int) bool {
		li, lj := entries[sorted[i]].lab.L, entries[sorted[j]].lab.L
		if li != lj {
			return li < lj
		}
		return sorted[i] < sorted[j]
	})
	percentile := func(p float64) float64 {
		rank := max(1, int(math.Ceil(p*float64(g.count))))
		cum := 0
		for _, m := range sorted {
			cum += entries[m].n
			if cum >= rank {
				return entries[m].lab.L
			}
		}
		return entries[sorted[len(sorted)-1]].lab.L
	}
	g.medL, g.l10, g.l90 = percentile(0.5), percentile(0.1), percentile(0.9)
	g.base = palette.FromOKLab(palette.OKLab{L: g.medL, A: g.a, B: g.b})
	g.hue = palette.LabToLCH(palette.OKLab{A: g.a, B: g.b}).H
}

func groupDistance(x, y group) float64 { return math.Hypot(x.a-y.a, x.b-y.b) }

// mergeClosest merges the closest pair (lowest indices on ties) into the lower index.
func mergeClosest(entries []entry, groups []group, threshold float64) ([]group, bool) {
	bi, bj, best := -1, -1, math.Inf(1)
	for i := range groups {
		for j := i + 1; j < len(groups); j++ {
			if d := groupDistance(groups[i], groups[j]); d < best {
				bi, bj, best = i, j, d
			}
		}
	}
	if bi < 0 || best >= threshold {
		return groups, false
	}
	members := append(append([]int(nil), groups[bi].members...), groups[bj].members...)
	groups[bi] = newGroup(entries, members)
	return append(groups[:bj], groups[bj+1:]...), true
}

func splitNeutrals(entries []entry, members []int) [][]int {
	if len(members) < 2 {
		return [][]int{members}
	}
	sorted := append([]int(nil), members...)
	sort.SliceStable(sorted, func(i, j int) bool {
		li, lj := entries[sorted[i]].lab.L, entries[sorted[j]].lab.L
		if li != lj {
			return li < lj
		}
		return sorted[i] < sorted[j]
	})
	lo, hi := entries[sorted[0]].lab.L, entries[sorted[len(sorted)-1]].lab.L
	if hi-lo < neutralSplitSpan {
		return [][]int{members}
	}
	total := 0
	for _, m := range sorted {
		total += entries[m].n
	}
	mid, cum := 0, 0
	for i, m := range sorted {
		cum += entries[m].n
		if cum*2 >= total {
			mid = i
			break
		}
	}
	cut := mid
	for cut+1 < len(sorted) && entries[sorted[cut+1]].lab.L == entries[sorted[cut]].lab.L {
		cut++
	}
	if cut == len(sorted)-1 {
		cut = mid
		for cut > 0 && entries[sorted[cut-1]].lab.L == entries[sorted[cut]].lab.L {
			cut--
		}
		cut--
	}
	if cut < 0 || cut >= len(sorted)-1 {
		return [][]int{members}
	}
	return [][]int{sorted[:cut+1], sorted[cut+1:]}
}

type rampSlot struct {
	role      string
	group     *group
	genBase   palette.Color
	cands     []int
	step      float64
	needsBase bool
}

type candidate struct {
	col   palette.Color
	slot  int
	shade palette.Shade
}

type roleBuild struct {
	roles  *sprite.Roles
	frames []sprite.Frame
	notes  []string
}

func clampStep(g group) float64 {
	return math.Min(palette.MaxStep, math.Max(palette.MinStep, (g.l90-g.l10)/rampStepDivisor))
}

func quantizeRoles(entries []entry, frames []frameData, s settings) (roleBuild, error) {
	budget := min(s.budget, sprite.RoleModeCap)
	var notes []string

	var neutralMembers, chromaMembers []int
	for i, e := range entries {
		if e.lch.C < neutralChroma {
			neutralMembers = append(neutralMembers, i)
		} else {
			chromaMembers = append(chromaMembers, i)
		}
	}

	var neutrals []group
	var genNeutral *palette.Color
	if len(neutralMembers) == 0 {
		c := palette.FromOKLab(palette.OKLab{L: generatedNeutralL})
		genNeutral = &c
		notes = append(notes, "no neutral pixels: generated a dark neutral base")
	} else {
		parts := [][]int{neutralMembers}
		if budget >= neutralSplitBudget {
			parts = splitNeutrals(entries, neutralMembers)
		}
		for _, p := range parts {
			neutrals = append(neutrals, newGroup(entries, p))
		}
	}
	neutralCount := max(len(neutrals), 1)

	if len(chromaMembers) == 0 {
		return roleBuild{}, noChromaError()
	}
	boxes := medianCut(entries, chromaMembers, []int{axisA, axisB}, chromaBoxes)
	groups := make([]group, len(boxes))
	for i, box := range boxes {
		groups[i] = newGroup(entries, box)
	}
	for merged := true; merged && len(groups) > 1; {
		groups, merged = mergeClosest(entries, groups, HueMergeDistance)
	}
	slots := min(budget-neutralCount, maxChromaSlots)
	for len(groups) > slots && len(groups) > 1 {
		groups, _ = mergeClosest(entries, groups, math.Inf(1))
	}
	if len(groups) < 3 {
		return roleBuild{}, noChromaError()
	}
	for i := range groups {
		groups[i].finish(entries)
	}
	for i := range neutrals {
		neutrals[i].finish(entries)
	}

	order := make([]int, len(groups))
	for i := range order {
		order[i] = i
	}
	sortGroups := func(idx []int) {
		sort.SliceStable(idx, func(i, j int) bool {
			gi, gj := groups[idx[i]], groups[idx[j]]
			if gi.count != gj.count {
				return gi.count > gj.count
			}
			if gi.hue != gj.hue {
				return gi.hue < gj.hue
			}
			return idx[i] < idx[j]
		})
	}
	sortGroups(order)
	mains := order[:3]
	assigned := map[int]bool{mains[0]: true, mains[1]: true, mains[2]: true}
	accents := make([]int, 3)
	for i, m := range mains {
		accents[i] = -1
		for _, gi := range order {
			if assigned[gi] || palette.Contrast(groups[gi].base, groups[m].base) < palette.MinAccentContrast {
				continue
			}
			accents[i] = gi
			assigned[gi] = true
			break
		}
	}
	var aux []int
	for _, gi := range order {
		if !assigned[gi] {
			aux = append(aux, gi)
		}
	}
	if len(aux) > maxAuxRamps {
		aux = aux[:maxAuxRamps]
	}
	for 6+neutralCount+len(aux) > budget && len(aux) > 0 {
		aux = aux[:len(aux)-1]
		notes = append(notes, "dropped a least-covered aux group to fit the color budget")
	}

	var rs []rampSlot
	addReal := func(role string, gi int) {
		g := groups[gi]
		rs = append(rs, rampSlot{role: role, group: &g, step: clampStep(g)})
	}
	for i, name := range []string{"primary", "secondary", "tertiary"} {
		addReal(name, mains[i])
		if accents[i] >= 0 {
			addReal(name+"_accent", accents[i])
		} else {
			rs = append(rs, rampSlot{role: name + "_accent", needsBase: true})
		}
	}
	for i := range neutrals {
		g := neutrals[i]
		rs = append(rs, rampSlot{role: "neutral", group: &g, step: clampStep(g)})
	}
	if genNeutral != nil {
		rs = append(rs, rampSlot{role: "neutral", genBase: *genNeutral})
	}
	for _, gi := range aux {
		addReal("aux", gi)
	}

	var cands []candidate
	seen := map[palette.Color]bool{}
	for si := range rs {
		sl := &rs[si]
		if sl.group == nil {
			continue
		}
		ramp, err := palette.GenerateRamp(sl.group.base, sl.step, rampHueShift)
		if err != nil {
			return roleBuild{}, fmt.Errorf("ramp for %s: %w", sl.role, err)
		}
		for sh := palette.Darker; sh <= palette.Lighter; sh++ {
			col := ramp.Shades[sh]
			if !ramp.Available[sh] || seen[col] {
				continue
			}
			seen[col] = true
			sl.cands = append(sl.cands, len(cands))
			cands = append(cands, candidate{col: col, slot: si, shade: sh})
		}
	}
	taken := map[palette.Color]bool{}
	for c := range seen {
		taken[c] = true
	}
	if genNeutral != nil {
		taken[*genNeutral] = true
	}
	mainBase := func(name string) palette.Color {
		for _, sl := range rs {
			if sl.role == name {
				return sl.group.base
			}
		}
		return palette.Color{}
	}
	for i := range rs {
		if !rs[i].needsBase {
			continue
		}
		main := mainBase(rs[i].role[:len(rs[i].role)-len("_accent")])
		picked := false
		for _, acc := range palette.SuggestAccents(main) {
			if taken[acc.Color] || acc.Contrast < palette.MinAccentContrast {
				continue
			}
			rs[i].genBase, picked = acc.Color, true
			taken[acc.Color] = true
			break
		}
		if !picked {
			return roleBuild{}, unquantizableError(fmt.Sprintf("could not generate an accent for %s", main.Hex()))
		}
	}

	labs := make([]palette.OKLab, len(cands))
	for i, c := range cands {
		labs[i] = palette.ToOKLab(c.col)
	}
	assign := assignCells(frames, s.size, labs, s.dither)
	used := usedSet(assign, len(cands))

	need := 0
	for _, sl := range rs {
		if sl.group == nil {
			need++
			continue
		}
		for _, ci := range sl.cands {
			if used[ci] {
				need++
			}
		}
	}
	keys, err := keySequence(need)
	if err != nil {
		return roleBuild{}, err
	}
	keyOf := make([]byte, len(cands))
	defs := make([]sprite.RampDef, len(rs))
	next := 0
	for si, sl := range rs {
		def := &defs[si]
		if sl.group == nil {
			def.Base = sl.genBase.Hex()
			def.Keys.Base = string(keys[next])
			next++
			continue
		}
		step, shift := sl.step, rampHueShift
		def.Base, def.Step, def.HueShift = sl.group.base.Hex(), &step, &shift
		for _, ci := range sl.cands {
			if !used[ci] {
				continue
			}
			keyOf[ci] = keys[next]
			setShadeKey(&def.Keys, cands[ci].shade, string(keys[next]))
			next++
		}
	}

	roles := &sprite.Roles{
		Primary: &defs[0], PrimaryAccent: &defs[1],
		Secondary: &defs[2], SecondaryAccent: &defs[3],
		Tertiary: &defs[4], TertiaryAccent: &defs[5],
		Neutrals: defs[6 : 6+neutralCount],
		Aux:      defs[6+neutralCount:],
	}
	if len(roles.Aux) == 0 {
		roles.Aux = nil
	}
	return roleBuild{roles: roles, frames: buildFrames(assign, keyOf, s.size, s.durationMS), notes: notes}, nil
}

func noChromaError() error {
	return unquantizableError("the image has fewer than 3 distinct hues, which role mode needs; use --mode fixed, or draw the sprite directly as sprite JSON")
}

func setShadeKey(k *sprite.Keys, sh palette.Shade, key string) {
	switch sh {
	case palette.Darker:
		k.Darker = key
	case palette.Dark:
		k.Dark = key
	case palette.Base:
		k.Base = key
	case palette.Light:
		k.Light = key
	default:
		k.Lighter = key
	}
}
