package palette

import (
	"embed"
	"fmt"
	"sort"
	"strings"
)

//go:embed presets/*.hex
var presetFS embed.FS

// PresetNames returns the sorted names of the embedded presets.
func PresetNames() []string {
	entries, err := presetFS.ReadDir("presets")
	if err != nil {
		return nil
	}
	names := make([]string, 0, len(entries))
	for _, e := range entries {
		names = append(names, strings.TrimSuffix(e.Name(), ".hex"))
	}
	sort.Strings(names)
	return names
}

// Preset returns the embedded palette with the given name.
func Preset(name string) (Palette, error) {
	data, err := presetFS.ReadFile("presets/" + name + ".hex")
	if err != nil {
		return Palette{}, fmt.Errorf("unknown preset %q (known: %s): %w", name, strings.Join(PresetNames(), ", "), err)
	}
	pal, err := Load(name, data)
	if err != nil {
		return Palette{}, fmt.Errorf("preset %q: %w", name, err)
	}
	return pal, nil
}
