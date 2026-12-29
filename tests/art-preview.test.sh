#!/usr/bin/env bash
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/agent-agnostic/hooks/art-preview.py"

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); printf '  PASS  %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  FAIL  %s\n       %s\n' "$1" "${2:-}"; }
check_eq() { [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected '$3', got '$2'"; }
check_has() { [[ "$2" == *"$3"* ]] && ok "$1" || bad "$1" "expected substring '$3' in '$2'"; }
check_lacks() { [[ "$2" != *"$3"* ]] && ok "$1" || bad "$1" "unexpected substring '$3' in '$2'"; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

HELP="$TMP/helper.py"
cat > "$HELP" <<'PY'
import io, os, sys
from PIL import Image

def hx(s):
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))

def fmt(t):
    return '%02x%02x%02x' % tuple(t[:3])

def load(p):
    return Image.open(p).convert('RGB')

def bg(im):
    return im.getpixel((1, 18))

def region(im, x0, y0, x1, y1):
    return list(im.crop((x0, y0, x1, y1)).getdata())

cmd, a = sys.argv[1], sys.argv[2:]
if cmd == 'solid':
    Image.new('RGB', (int(a[1]), int(a[2])), hx(a[3])).save(a[0])
elif cmd == 'halves':
    w, h = int(a[1]), int(a[2])
    im = Image.new('RGB', (w, h), hx(a[3]))
    im.paste(hx(a[4]), (w // 2, 0, w, h))
    im.save(a[0])
elif cmd == 'strip':
    fw, fh, cols = int(a[1]), int(a[2]), a[3:]
    im = Image.new('RGB', (fw * len(cols), fh))
    for i, c in enumerate(cols):
        im.paste(hx(c), (i * fw, 0, (i + 1) * fw, fh))
    im.save(a[0])
elif cmd == 'checker':
    w, h = int(a[1]), int(a[2])
    im = Image.new('RGB', (w, h))
    for y in range(h):
        for x in range(w):
            im.putpixel((x, y), hx(a[3] if (x + y) % 2 == 0 else a[4]))
    im.save(a[0])
elif cmd == 'bulk':
    d, prefix, n, lst = a[0], a[1], int(a[2]), a[3]
    buf = io.BytesIO()
    Image.new('RGB', (4, 4), (255, 136, 0)).save(buf, 'PNG')
    data = buf.getvalue()
    with open(lst, 'w') as lf:
        for i in range(n):
            p = '%s/%s%d.png' % (d, prefix, i)
            with open(p, 'wb') as f:
                f.write(data)
            lf.write(p + '\n')
elif cmd == 'bulkvar':
    d, nb, lst, variants = a[0], int(a[1]), a[2], a[3:]
    buf = io.BytesIO()
    Image.new('RGB', (4, 4), (255, 136, 0)).save(buf, 'PNG')
    data = buf.getvalue()
    with open(lst, 'w') as lf:
        for i in range(nb):
            for v in variants:
                p = '%s/b%05d_%s.png' % (d, i, v)
                with open(p, 'wb') as f:
                    f.write(data)
                lf.write(p + '\n')
elif cmd == 'dims':
    print('%dx%d' % Image.open(a[0]).size)
elif cmd == 'cell':
    i = int(a[1])
    print(fmt(load(a[0]).getpixel(((i % 16) * 96 + 48, (i // 16) * 112 + 52))))
elif cmd == 'px':
    print(fmt(load(a[0]).getpixel((int(a[1]), int(a[2])))))
elif cmd == 'bgcolor':
    print(fmt(bg(load(a[0]))))
elif cmd == 'count':
    im = load(a[0])
    want = hx(a[5])
    print(sum(1 for p in region(im, *map(int, a[1:5])) if p == want))
elif cmd == 'colors':
    im = load(a[0])
    print(' '.join(sorted({fmt(p) for p in region(im, *map(int, a[1:5]))})))
elif cmd == 'greyfill':
    im = load(a[0])
    b = bg(im)
    print(sum(1 for p in region(im, *map(int, a[1:5])) if p[0] == p[1] == p[2] and p != b))
elif cmd == 'hasnonbg':
    im = load(a[0])
    b = bg(im)
    print(1 if any(p != b for p in region(im, *map(int, a[1:5]))) else 0)
elif cmd == 'nonbgcells':
    im = load(a[0])
    b = bg(im)
    n = 0
    for r in range(im.size[1] // 112):
        for c in range(16):
            x, y = c * 96, r * 112
            if any(p != b for p in region(im, x, y + 20, x + 96, y + 84)):
                n += 1
    print(n)
PY

h() { python3 "$HELP" "$@"; }

PP=""
CASE=0
D=""
newcase() { CASE=$((CASE+1)); D="$TMP/case$CASE"; mkdir -p "$D/imgs" "$D/cwd"; }
run() {
  RC=0
  OUT=$(PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$PP" python3 "$SCRIPT" "$@" 2>"$TMP/err") || RC=$?
  ERR=$(cat "$TMP/err")
}
nlines() { if [ -z "$1" ]; then echo 0; else printf '%s\n' "$1" | wc -l | tr -d ' '; fi; }
line() { printf '%s\n' "$1" | sed -n "${2}p"; }

declare -A COL
IDX=0
mkimg() {
  IDX=$((IDX+1))
  COL[$2]=$(printf 'ff%02x%02x' $((IDX*10)) $((255-IDX*10)))
  h solid "$1/$2.png" 4 4 "${COL[$2]}"
}
sumcells() {
  local t=0 f
  for f in "$@"; do t=$((t + $(h nonbgcells "$f"))); done
  echo "$t"
}

echo "art-preview contract"

[ -x "$SCRIPT" ] && ok "art-preview.py is executable" || bad "art-preview.py is executable" "missing +x on $SCRIPT"

echo "first frame of a strip"
newcase
h strip "$D/imgs/s.png" 8 8 ff0000 00ff00 0000ff ffff00
printf '{"frames":[{"rows":["."]},{"rows":["."]},{"rows":["."]},{"rows":["."]}]}' > "$D/imgs/s.sprite.json"
printf '%s\n%s\n' "$D/imgs/s.png" "$D/imgs/s.sprite.json" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "rc 0" "$RC" "0"
check_eq "chat mode" "$(line "$OUT" 1)" "chat"
check_eq "one png path, absolute" "$(line "$OUT" 2)" "$D/list-1.png"
check_eq "stdout is exactly two lines" "$(nlines "$OUT")" "2"
check_eq "strip+sprite is one picture" "$(h nonbgcells "$D/list-1.png")" "1"
check_eq "first frame fills box" "$(h count "$D/list-1.png" 0 20 96 84 ff0000)" "4096"
check_eq "no other frame colours" "$(( $(h count "$D/list-1.png" 0 20 96 84 00ff00) + $(h count "$D/list-1.png" 0 20 96 84 0000ff) + $(h count "$D/list-1.png" 0 20 96 84 ffff00) ))" "0"
check_eq "png is 16 cols x 1 row" "$(h dims "$D/list-1.png")" "1536x112"

echo "frames as integer"
newcase
h strip "$D/imgs/s.png" 8 8 ff0000 00ff00 0000ff ffff00
printf '{"frames":4}' > "$D/imgs/s.sprite.json"
printf '%s\n%s\n' "$D/imgs/s.png" "$D/imgs/s.sprite.json" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "int frames: first frame only" "$(h count "$D/list-1.png" 0 20 96 84 ff0000)" "4096"
check_eq "int frames: no second frame" "$(h count "$D/list-1.png" 0 20 96 84 00ff00)" "0"

echo "strip with no sprite file is shown whole"
newcase
h strip "$D/imgs/s.png" 8 8 ff0000 00ff00 0000ff ffff00
printf '%s\n' "$D/imgs/s.png" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "whole strip: 32x8 scaled x2 = 64x16" "$(h count "$D/list-1.png" 0 20 96 84 ff0000)" "256"
check_eq "whole strip: last frame present" "$(h count "$D/list-1.png" 0 20 96 84 ffff00)" "256"

echo "frame count that does not divide the width"
newcase
h halves "$D/imgs/s.png" 10 5 ff0000 0000ff
printf '{"frames":[{"rows":["."]},{"rows":["."]},{"rows":["."]}]}' > "$D/imgs/s.sprite.json"
printf '%s\n%s\n' "$D/imgs/s.png" "$D/imgs/s.sprite.json" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "non-dividing: both halves shown (red)" "$([ "$(h count "$D/list-1.png" 0 20 96 84 ff0000)" -gt 0 ] && echo y)" "y"
check_eq "non-dividing: both halves shown (blue)" "$([ "$(h count "$D/list-1.png" 0 20 96 84 0000ff)" -gt 0 ] && echo y)" "y"

echo "frame count below 1"
newcase
h halves "$D/imgs/s.png" 10 5 ff0000 0000ff
printf '{"frames":[]}' > "$D/imgs/s.sprite.json"
printf '%s\n%s\n' "$D/imgs/s.png" "$D/imgs/s.sprite.json" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "empty frames: rc 0" "$RC" "0"
check_eq "empty frames: whole strip (blue present)" "$([ "$(h count "$D/list-1.png" 0 20 96 84 0000ff)" -gt 0 ] && echo y)" "y"

echo "pairing and list order"
newcase
mkimg "$D/imgs" y
h strip "$D/imgs/x.png" 4 4 aa0000 00aa00
printf '{"frames":[{"rows":["."]},{"rows":["."]}]}' > "$D/imgs/x.sprite.json"
printf '%s\n%s\n%s\n' "$D/imgs/x.sprite.json" "$D/imgs/y.png" "$D/imgs/x.png" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "chat mode" "$(line "$OUT" 1)" "chat"
check_eq "paired item is one picture" "$(h nonbgcells "$D/list-1.png")" "2"
check_eq "paired item sits at first position" "$(h cell "$D/list-1.png" 0)" "aa0000"
check_eq "next item follows" "$(h cell "$D/list-1.png" 1)" "${COL[y]}"

echo "unpaired sprite file"
newcase
printf '{"frames":[{"rows":["A.","BA"]}],"colors":[{"key":"A","color":"#ff0000"},{"key":"B","color":"#0000ff"}]}' > "$D/imgs/u.sprite.json"
printf '%s\n' "$D/imgs/u.sprite.json" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "rc 0" "$RC" "0"
BGC=$(h bgcolor "$D/list-1.png")
check_eq "fixed colour A top-left" "$(h px "$D/list-1.png" 32 36)" "ff0000"
check_eq "transparent cell is background" "$(h px "$D/list-1.png" 64 36)" "$BGC"
check_eq "fixed colour B bottom-left" "$(h px "$D/list-1.png" 32 68)" "0000ff"
check_eq "fixed colour A bottom-right" "$(h px "$D/list-1.png" 64 68)" "ff0000"

echo "unpaired sprite file, roles mode"
newcase
printf '{"frames":[{"rows":["AA","AA"]}],"roles":{"primary":{"base":"#00ff00","keys":{"mid":"A"}}}}' > "$D/imgs/r.sprite.json"
printf '%s\n' "$D/imgs/r.sprite.json" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "role base colour fills box" "$(h count "$D/list-1.png" 0 20 96 84 00ff00)" "4096"

echo "unpaired sprite file, unmapped key"
newcase
printf '{"frames":[{"rows":["ZZ","ZZ"]}],"colors":[]}' > "$D/imgs/g.sprite.json"
printf '%s\n' "$D/imgs/g.sprite.json" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "mid-grey fill" "$(h greyfill "$D/list-1.png" 0 20 96 84)" "4096"

echo "whole-number nearest scaling"
for spec in "10 10 3600" "100 50 1250" "1 1 4096" "64 64 4096" "65 65 1024"; do
  set -- $spec
  newcase
  h solid "$D/imgs/p.png" "$1" "$2" ff8800
  printf '%s\n' "$D/imgs/p.png" > "$D/list.txt"
  run --list "$D/list.txt"
  check_eq "scale ${1}x${2}" "$(h count "$D/list-1.png" 0 20 96 84 ff8800)" "$3"
done
newcase
h checker "$D/imgs/c.png" 3 3 ff0000 0000ff
printf '%s\n' "$D/imgs/c.png" > "$D/list.txt"
run --list "$D/list.txt"
BGC=$(h bgcolor "$D/list-1.png")
check_eq "no smoothing: only source colours and background" "$(h colors "$D/list-1.png" 0 20 96 84)" "$(printf '%s\n' "$BGC" 0000ff ff0000 | sort | tr '\n' ' ' | sed 's/ $//')"

echo "labels and header"
newcase
LONG=$(printf 'w%.0s' $(seq 1 80))
mkimg "$D/imgs" "$LONG"
printf '%s\n' "$D/imgs/$LONG.png" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "header text drawn" "$(h hasnonbg "$D/list-1.png" 0 0 1536 16)" "1"
check_eq "name drawn under image" "$(h hasnonbg "$D/list-1.png" 0 86 96 112)" "1"
check_eq "long name truncated inside cell" "$(h hasnonbg "$D/list-1.png" 94 86 96 112)" "0"

echo "variants"
newcase
for b in cy bob ann; do for v in red blue green gold; do mkimg "$D/imgs" "${b}_$v"; done; done
: > "$D/list.txt"
for b in cy bob ann; do for v in red blue green gold; do echo "$D/imgs/${b}_$v.png" >> "$D/list.txt"; done; done
run --list "$D/list.txt" --variants red,blue,green,gold
check_eq "rc 0" "$RC" "0"
check_eq "chat mode" "$(line "$OUT" 1)" "chat"
check_eq "3 bases x 4 variants -> 7 pictures" "$(h nonbgcells "$D/list-1.png")" "7"
check_eq "cell 0: first-appearing base, first variant" "$(h cell "$D/list-1.png" 0)" "${COL[cy_red]}"
check_eq "cell 1" "$(h cell "$D/list-1.png" 1)" "${COL[bob_red]}"
check_eq "cell 2" "$(h cell "$D/list-1.png" 2)" "${COL[ann_red]}"
check_eq "cell 3: first base by name, variant 1" "$(h cell "$D/list-1.png" 3)" "${COL[ann_red]}"
check_eq "cell 4: variant 2" "$(h cell "$D/list-1.png" 4)" "${COL[ann_blue]}"
check_eq "cell 5: variant 3" "$(h cell "$D/list-1.png" 5)" "${COL[ann_green]}"
check_eq "cell 6: variant 4" "$(h cell "$D/list-1.png" 6)" "${COL[ann_gold]}"
check_eq "cell 7 empty" "$(h hasnonbg "$D/list-1.png" 672 20 768 84)" "0"

echo "variants, missing variants"
newcase
for v in red blue gold; do mkimg "$D/imgs" "ann_$v"; done
for v in blue green; do mkimg "$D/imgs" "bob_$v"; done
: > "$D/list.txt"
for f in ann_red ann_blue ann_gold bob_blue bob_green; do echo "$D/imgs/$f.png" >> "$D/list.txt"; done
run --list "$D/list.txt" --variants red,blue,green,gold
check_eq "5 pictures" "$(h nonbgcells "$D/list-1.png")" "5"
check_eq "cell 0 ann_red" "$(h cell "$D/list-1.png" 0)" "${COL[ann_red]}"
check_eq "cell 1 bob falls to first variant it has" "$(h cell "$D/list-1.png" 1)" "${COL[bob_blue]}"
check_eq "cell 2 ann_red" "$(h cell "$D/list-1.png" 2)" "${COL[ann_red]}"
check_eq "cell 3 ann_blue" "$(h cell "$D/list-1.png" 3)" "${COL[ann_blue]}"
check_eq "cell 4 ann_gold (green skipped)" "$(h cell "$D/list-1.png" 4)" "${COL[ann_gold]}"

echo "variants, plain item"
newcase
mkimg "$D/imgs" ann_red
mkimg "$D/imgs" ann_blue
mkimg "$D/imgs" plain
printf '%s\n' "$D/imgs/plain.png" "$D/imgs/ann_red.png" "$D/imgs/ann_blue.png" > "$D/list.txt"
run --list "$D/list.txt" --variants red,blue
check_eq "plain + ann_red + ann_red + ann_blue" "$(h nonbgcells "$D/list-1.png")" "4"

echo "no variants: every item once"
newcase
for v in red blue; do mkimg "$D/imgs" "ann_$v"; done
printf '%s\n' "$D/imgs/ann_red.png" "$D/imgs/ann_blue.png" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "two pictures" "$(h nonbgcells "$D/list-1.png")" "2"

echo "path with carriage return or form feed stays one entry"
newcase
mkimg "$D/imgs" "cr"
cp "$D/imgs/cr.png" "$D/imgs/a"$'\r'"b.png"
cp "$D/imgs/cr.png" "$D/imgs/c"$'\f'"d.png"
printf '%s\n' "$D/imgs/a"$'\r'"b.png" "$D/imgs/c"$'\f'"d.png" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "rc 0" "$RC" "0"
check_eq "two pictures, none skipped" "$(h nonbgcells "$D/list-1.png")" "2"
check_lacks "nothing reported missing" "$ERR" "do not exist"

echo "PNG counts and modes"
for spec in "5 chat 1" "160 chat 1" "161 chat 2" "320 chat 2" "321 artifact 3"; do
  set -- $spec
  newcase
  h bulk "$D/imgs" f "$1" "$D/list.txt"
  run --list "$D/list.txt"
  check_eq "$1 images: rc 0" "$RC" "0"
  check_eq "$1 images: mode" "$(line "$OUT" 1)" "$2"
  if [ "$2" = chat ]; then
    check_eq "$1 images: line count" "$(nlines "$OUT")" "$((1 + $3))"
    check_eq "$1 images: no html written" "$([ -e "$D/list.html" ] && echo y || echo n)" "n"
  else
    check_eq "$1 images: line count" "$(nlines "$OUT")" "$((2 + $3))"
    check_eq "$1 images: page path" "$(line "$OUT" 2)" "$D/list.html"
    check_eq "$1 images: page exists" "$([ -f "$D/list.html" ] && echo y || echo n)" "y"
  fi
  n=0; missing=0
  while IFS= read -r l; do
    case "$l" in *.png) n=$((n+1)); [ -f "$l" ] || missing=$((missing+1)); [ "$l" = "$D/list-$n.png" ] || missing=$((missing+1));; esac
  done <<< "$OUT"
  check_eq "$1 images: $3 numbered absolute PNGs exist" "$n/$missing" "$3/0"
done
check_eq "160 images: full sheet size" "$(h dims "$TMP/case$((CASE-3))/list-1.png")" "1536x1120"
check_eq "161 images: second sheet one row" "$(h dims "$TMP/case$((CASE-2))/list-2.png")" "1536x112"
check_eq "321 images: third sheet one row" "$(h dims "$D/list-3.png")" "1536x112"
check_eq "321 images: first sheet full" "$(h dims "$D/list-1.png")" "1536x1120"
check_eq "17 images -> two rows" "$(newcase; h bulk "$D/imgs" f 17 "$D/list.txt"; run --list "$D/list.txt"; h dims "$D/list-1.png")" "1536x224"

echo "html page and no path text"
newcase
h bulk "$D/imgs" zebraunique 321 "$D/list.txt"
run --list "$D/list.txt" --out-dir "$D/out"
check_eq "artifact mode" "$(line "$OUT" 1)" "artifact"
check_eq "page path" "$(line "$OUT" 2)" "$D/out/list.html"
check_eq "png path 1" "$(line "$OUT" 3)" "$D/out/list-1.png"
check_eq "png path 3" "$(line "$OUT" 5)" "$D/out/list-3.png"
check_eq "stdout is mode, page, 3 pngs" "$(nlines "$OUT")" "5"
HTML=$(cat "$D/out/list.html" 2>/dev/null)
check_eq "html has 3 embedded images" "$(printf '%s' "$HTML" | grep -o '<img' | wc -l | tr -d ' ')" "3"
check_has "html uses data URI" "$HTML" "data:image/png;base64,"
check_lacks "html has no temp path" "$HTML" "$TMP"
check_lacks "html has no item stem" "$HTML" "zebraunique"
check_lacks "html has no .png name" "$HTML" ".png"
check_eq "png carries no path text" "$(grep -caF "$TMP" "$D/out/list-1.png")" "0"
check_eq "png carries no stem text" "$(grep -caF zebraunique "$D/out/list-1.png")" "0"

echo "html page with more than 320 images"
newcase
h bulk "$D/imgs" q 330 "$D/list.txt"
run --list "$D/list.txt"
check_eq "3 embedded images" "$(grep -o '<img' "$D/list.html" | wc -l | tr -d ' ')" "3"
check_lacks "no temp path in page" "$(cat "$D/list.html")" "$TMP"

echo "writes only into --out-dir"
newcase
mkdir -p "$D/lists"
for n in a b c; do mkimg "$D/imgs" "$n"; done
printf '%s\n' "$D/imgs/a.png" "$D/imgs/b.png" "$D/imgs/c.png" > "$D/lists/my.txt"
snap() { { find "$D" -path "$D/out" -prune -o -type f -exec sha256sum {} +; find "$D" -path "$D/out" -prune -o -print; } | sort; }
BEFORE=$(snap)
cd "$D/cwd" || exit 1
run --list "$D/lists/my.txt" --out-dir "$D/out/new/deep"
cd "$TMP" || exit 1
AFTER=$(snap)
check_eq "rc 0" "$RC" "0"
check_eq "tree outside out-dir unchanged" "$AFTER" "$BEFORE"
check_eq "out-dir created with outputs named after list stem" "$(ls "$D/out/new/deep" | tr '\n' ' ')" "my-1.png "
check_eq "chat mode" "$(line "$OUT" 1)" "chat"
check_eq "png path in out-dir" "$(line "$OUT" 2)" "$D/out/new/deep/my-1.png"

echo "default out-dir is the list's directory"
newcase
mkdir -p "$D/lists"
mkimg "$D/imgs" a
printf '%s\n' "$D/imgs/a.png" > "$D/lists/my.txt"
run --list "$D/lists/my.txt"
check_eq "png beside the list" "$(line "$OUT" 2)" "$D/lists/my-1.png"
check_eq "only the png added" "$(ls "$D/lists" | tr '\n' ' ')" "my-1.png my.txt "

echo "empty lines and missing files"
newcase
mkimg "$D/imgs" a
printf '\n%s\n\n%s\n\n' "$D/imgs/a.png" "$D/imgs/gone.png" > "$D/list.txt"
run --list "$D/list.txt"
check_eq "rc 0" "$RC" "0"
check_eq "stdout is chat + one png" "$(nlines "$OUT")" "2"
check_lacks "stdout never mentions missing file" "$OUT" "gone"
check_eq "stderr notes the skip" "$([ -n "$ERR" ] && echo y || echo n)" "y"
check_has "stderr counts one missing" "$ERR" "1"
check_eq "one picture" "$(h nonbgcells "$D/list-1.png")" "1"

echo "Pillow missing"
newcase
mkimg "$D/imgs" a
printf '%s\n' "$D/imgs/a.png" > "$D/list.txt"
mkdir -p "$D/shadow"
printf 'raise ImportError("blocked for test")\n' > "$D/shadow/PIL.py"
BEFORE=$(snap)
PP="$D/shadow"
run --list "$D/list.txt" --out-dir "$D/out"
PP=""
AFTER=$(snap)
check_eq "exit 1" "$RC" "1"
check_eq "nothing on stdout" "$OUT" ""
check_has "stderr names Pillow" "$ERR" "Pillow"
check_has "stderr gives install command" "$ERR" "python3 -m pip install Pillow"
check_eq "single stderr line" "$(nlines "$ERR")" "1"
check_lacks "no traceback" "$ERR" "Traceback"
check_eq "nothing written" "$AFTER" "$BEFORE"
check_eq "out-dir not created" "$([ -e "$D/out" ] && echo y || echo n)" "n"

echo "bad arguments"
newcase
run
check_eq "no args: exit 2" "$RC" "2"
check_eq "no args: one stderr line" "$(nlines "$ERR")" "1"
check_eq "no args: empty stdout" "$OUT" ""
run --list "$D/nope.txt"
check_eq "unreadable list: exit 2" "$RC" "2"
check_eq "unreadable list: one stderr line" "$(nlines "$ERR")" "1"
check_eq "unreadable list: empty stdout" "$OUT" ""
mkimg "$D/imgs" a
printf '%s\n' "$D/imgs/a.png" > "$D/list.txt"
run --list "$D/list.txt" --bogus
check_eq "unknown flag: exit 2" "$RC" "2"
check_eq "unknown flag: one stderr line" "$(nlines "$ERR")" "1"
check_eq "unknown flag: nothing written" "$(ls "$D" | tr '\n' ' ')" "cwd imgs list.txt "

echo "performance"
newcase
h bulkvar "$D/imgs" 5096 "$D/list.txt" v1 v2 v3 v4
check_eq "list has 20384 lines" "$(wc -l < "$D/list.txt" | tr -d ' ')" "20384"
START=$(date +%s)
run --list "$D/list.txt" --variants v1,v2,v3,v4 --out-dir "$D/out"
ELAPSED=$(( $(date +%s) - START ))
check_eq "rc 0" "$RC" "0"
check_eq "artifact mode" "$(line "$OUT" 1)" "artifact"
check_eq "5100 pictures -> 32 sheets" "$(nlines "$OUT")" "34"
[ "$ELAPSED" -lt 30 ] && ok "20384-line list under 30s (${ELAPSED}s)" || bad "20384-line list under 30s" "took ${ELAPSED}s"

echo
echo "$PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
