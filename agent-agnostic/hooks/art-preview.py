#!/usr/bin/env python3
import argparse
import base64
import hashlib
import io
import json
import math
import os
import sys

CELL_W = 96
CELL_H = 112
COLS = 16
ROWS = 10
PER_SHEET = COLS * ROWS
BOX_TOP = 20
BOX_SIZE = 64
LABEL_Y = 88
LABEL_MAX = 92
BG = (24, 24, 28, 255)
FG = (220, 220, 225, 255)
GREY = (128, 128, 128, 255)

PIL_MISSING = "art-preview: the Pillow image library is missing; install it with: python3 -m pip install Pillow"


DESCRIPTION = """\
Lay out existing art files as preview sheets (PNG). Needs Pillow.
Nothing is drawn or changed: sheets only arrange the listed files,
labelled by sprite name, never by path."""

EPILOG = """\
List file: one absolute path per line, each a .png or .sprite.json file.

Output (stdout, one item per line):
  chat      then 1 or 2 PNG paths: show those pictures in the chat.
  artifact  then a page path, then PNG paths (3 or more PNGs, over 320
            images): publish the page as a temporary private artifact
            page and give the user the link; offer removal after they
            answer.

--variants a,b,c  colour variants: shows each base sprite once, plus one
                  sprite in all its colours.

A strip's top image is its first frame; no animation frames are needed."""


class Parser(argparse.ArgumentParser):
    def error(self, message):
        fail(2, f"art-preview: {message}")


def fail(code, message):
    sys.stderr.write(message.splitlines()[0] + "\n")
    sys.exit(code)


def item_name(path):
    base = os.path.basename(path)
    if base.endswith(".sprite.json"):
        return base[: -len(".sprite.json")]
    return base[: -len(".png")]


def read_list(list_path):
    try:
        with open(list_path, "rb") as fh:
            raw = fh.read()
        text = raw.decode("utf-8")
    except (OSError, UnicodeDecodeError):
        fail(2, f"art-preview: cannot read list file {os.path.basename(list_path)}")
    lines = [ln for ln in text.splitlines() if ln != ""]
    return lines, hashlib.sha256(raw).hexdigest()[:12]


def collect_items(lines):
    items = {}
    order = []
    missing = 0
    for line in lines:
        if line.endswith(".png"):
            kind = "png"
        elif line.endswith(".sprite.json"):
            kind = "sprite"
        else:
            continue
        if not os.path.isfile(line):
            missing += 1
            continue
        name = item_name(line)
        if name not in items:
            items[name] = {}
            order.append(name)
        items[name].setdefault(kind, line)
    return items, order, missing


def split_variant(name, variants):
    for v in variants:
        suffix = f"_{v}"
        if name.endswith(suffix) and len(name) > len(suffix):
            return name[: -len(suffix)], v
    return None, None


def build_entries(items, order, variants):
    if not variants:
        return list(order)
    entries = []
    groups = {}
    for name in order:
        base, v = split_variant(name, variants)
        if base is None:
            entries.append(name)
            continue
        if base not in groups:
            groups[base] = {}
            entries.append(("group", base))
        groups[base][v] = name
    resolved = []
    for entry in entries:
        if isinstance(entry, tuple):
            have = groups[entry[1]]
            resolved.append(next(have[v] for v in variants if v in have))
        else:
            resolved.append(entry)
    if groups:
        have = groups[sorted(groups)[0]]
        resolved.extend(have[v] for v in variants if v in have)
    return resolved


def frame_count(sprite_path):
    try:
        with open(sprite_path, encoding="utf-8") as fh:
            frames = json.load(fh).get("frames")
    except (OSError, ValueError, AttributeError):
        return 1
    if isinstance(frames, bool):
        return 1
    if isinstance(frames, int):
        return frames
    if isinstance(frames, list):
        return len(frames)
    return 1


def parse_color(Image, value):
    from PIL import ImageColor

    try:
        return ImageColor.getcolor(str(value), "RGBA")
    except ValueError:
        return GREY


def sprite_palette(Image, data):
    palette = {}
    for entry in data.get("colors") or []:
        if isinstance(entry, dict) and entry.get("key") and entry.get("color"):
            palette[str(entry["key"])] = parse_color(Image, entry["color"])
    roles = data.get("roles")
    if isinstance(roles, dict):
        blocks = []
        for block in roles.values():
            blocks.extend(block if isinstance(block, list) else [block])
        for block in blocks:
            if not isinstance(block, dict) or not block.get("base"):
                continue
            keys = block.get("keys")
            if isinstance(keys, dict):
                base = parse_color(Image, block["base"])
                for char in keys.values():
                    palette.setdefault(str(char), base)
    return palette


def render_sprite(Image, sprite_path):
    try:
        with open(sprite_path, encoding="utf-8") as fh:
            data = json.load(fh)
        rows = data["frames"][0]["rows"]
        width = max(len(r) for r in rows)
        palette = sprite_palette(Image, data)
        img = Image.new("RGBA", (width, len(rows)), (0, 0, 0, 0))
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                if ch != ".":
                    img.putpixel((x, y), palette.get(ch, GREY))
        return img
    except (OSError, ValueError, KeyError, IndexError, TypeError):
        return None


def top_image(Image, entry):
    png = entry.get("png")
    sprite = entry.get("sprite")
    if png:
        try:
            img = Image.open(png)
            img.load()
        except (OSError, ValueError):
            return None
        img = img.convert("RGBA")
        if sprite:
            count = frame_count(sprite)
            if count >= 1 and img.width % count == 0:
                img = img.crop((0, 0, img.width // count, img.height))
        return img
    return render_sprite(Image, sprite)


def fit(Image, img):
    longest = max(img.size)
    if longest <= BOX_SIZE:
        scale = BOX_SIZE // longest
        size = (img.width * scale, img.height * scale)
    else:
        div = math.ceil(longest / BOX_SIZE)
        size = (max(1, img.width // div), max(1, img.height // div))
    return img.resize(size, Image.NEAREST)


def truncate(draw, font, text):
    while text and draw.textlength(text, font=font) > LABEL_MAX:
        text = text[:-1]
    return text


def make_sheet(modules, cells, header):
    Image, ImageDraw, ImageFont = modules
    rows = math.ceil(len(cells) / COLS)
    sheet = Image.new("RGBA", (CELL_W * COLS, CELL_H * rows), BG)
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default()
    draw.text((2, 2), header, fill=FG, font=font)
    for idx, (name, img) in enumerate(cells):
        cx = (idx % COLS) * CELL_W
        cy = (idx // COLS) * CELL_H
        if img is not None:
            shown = fit(Image, img)
            x = cx + (CELL_W - shown.width) // 2
            y = cy + BOX_TOP + (BOX_SIZE - shown.height) // 2
            sheet.paste(shown, (x, y), shown)
        label = truncate(draw, font, name)
        lx = cx + (CELL_W - draw.textlength(label, font=font)) / 2
        draw.text((lx, cy + LABEL_Y), label, fill=FG, font=font)
    return sheet


def write_html(path, header, png_paths):
    imgs = []
    for p in png_paths:
        with open(p, "rb") as fh:
            encoded = base64.b64encode(fh.read()).decode("ascii")
        imgs.append(f'<img src="data:image/png;base64,{encoded}" alt="sheet">')
    body = "\n".join(imgs)
    page = (
        "<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\">"
        "<title>Art preview</title>"
        "<style>body{background:#18181c;color:#dcdce1;font-family:monospace}"
        "img{display:block;max-width:100%;image-rendering:pixelated;margin:8px 0}</style>"
        f"</head><body>\n<p>{header}</p>\n{body}\n</body></html>\n"
    )
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(page)


def main():
    parser = Parser(
        prog="art-preview.py",
        add_help=True,
        formatter_class=argparse.RawDescriptionHelpFormatter,
        description=DESCRIPTION,
        epilog=EPILOG,
    )
    parser.add_argument("--list", required=True, dest="list_file", help="file with one absolute path per line (.png or .sprite.json)")
    parser.add_argument("--variants", default="", help="comma-separated colour variant names, e.g. a,b,c")
    parser.add_argument("--out-dir", default=None, help="where sheets are written (default: the list file's folder)")
    args = parser.parse_args()

    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError:
        fail(1, PIL_MISSING)

    list_path = os.path.abspath(args.list_file)
    variants = [v for v in args.variants.split(",") if v]
    out_dir = os.path.abspath(args.out_dir or os.path.dirname(list_path))
    stem = os.path.basename(list_path)
    stem = os.path.splitext(stem)[0]

    lines, digest = read_list(list_path)
    items, order, missing = collect_items(lines)
    if missing:
        sys.stderr.write(f"art-preview: skipped {missing} listed file(s) that do not exist\n")

    cells = []
    for name in build_entries(items, order, variants):
        cells.append((name, top_image(Image, items[name])))

    header = f"{len(lines)} files  {digest}"
    try:
        os.makedirs(out_dir, exist_ok=True)
    except OSError:
        fail(2, "art-preview: cannot create the output directory")

    png_paths = []
    modules = (Image, ImageDraw, ImageFont)
    for n, start in enumerate(range(0, len(cells), PER_SHEET), start=1):
        sheet = make_sheet(modules, cells[start:start + PER_SHEET], header)
        path = os.path.join(out_dir, f"{stem}-{n}.png")
        buf = io.BytesIO()
        sheet.save(buf, "PNG")
        with open(path, "wb") as fh:
            fh.write(buf.getvalue())
        png_paths.append(path)

    if len(png_paths) >= 3:
        html_path = os.path.join(out_dir, f"{stem}.html")
        write_html(html_path, header, png_paths)
        out = ["artifact", html_path, *png_paths]
    else:
        out = ["chat", *png_paths]
    sys.stdout.write("\n".join(out) + "\n")


if __name__ == "__main__":
    main()
