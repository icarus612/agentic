package quantize_test

import (
	"testing"

	"pixelart/internal/quantize"
)

func TestHueMergeDistanceExported(t *testing.T) {
	if quantize.HueMergeDistance != 0.06 {
		t.Fatalf("HueMergeDistance = %v", quantize.HueMergeDistance)
	}
}

func TestRoleShadeStepRecorded(t *testing.T) {
	res := mustQuantize(t, one(threeBlocks(t, 32)), opts(32, "", 0))
	r := res.Sprite.Roles
	for _, d := range []struct {
		name string
		step *float64
		hs   *float64
	}{
		{"primary", r.Primary.Step, r.Primary.HueShift},
		{"secondary", r.Secondary.Step, r.Secondary.HueShift},
		{"tertiary", r.Tertiary.Step, r.Tertiary.HueShift},
	} {
		if d.step == nil || *d.step < 0.04 || *d.step > 0.20 {
			t.Errorf("%s step %v outside [0.04, 0.20]", d.name, d.step)
		}
		if d.hs == nil || *d.hs != 6 {
			t.Errorf("%s hue_shift %v, want 6", d.name, d.hs)
		}
	}
}
