"""Apply high-res Nanobanana art masters from assets/nanobanana/ into assets/gen/.

Usage:
    python tools/apply_nanobanana_art.py

Master folders (drop .jpg / .jpeg / .png / .webp files here):
    assets/nanobanana/heroes/<id>.<ext>     -> assets/gen/heroes/<id>.png (200x200, rounded corners r=17)
    assets/nanobanana/abilities/<name>.<ext> -> assets/gen/ui/<name>.png    (128x128, rounded square r=14; only for art_*)
    assets/nanobanana/cards/<name>.<ext>    -> assets/gen/ui/<name>.png    (136x188, rounded rect r=12; only for card_back*)

Existing atlas entries stay untouched in name and pixel size, so Defold atlases
and Lua views keep working without code changes.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parent.parent
SRC_ROOT = ROOT / "assets" / "nanobanana"
GEN_HEROES = ROOT / "assets" / "gen" / "heroes"
GEN_UI = ROOT / "assets" / "gen" / "ui"

EXTS = (".png", ".jpg", ".jpeg", ".webp")
HERO_NAMES = {p.stem for p in GEN_HEROES.glob("*.png")}
ABILITY_NAMES = {"art_strike", "art_magic", "art_support", "art_spell"}
CARD_BACK_NAMES = {"card_back", "card_back_enemy"}


def rounded_mask(size, radius, scale=4):
    w, h = size
    mask = Image.new("L", (w * scale, h * scale), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle(
        [0, 0, w * scale - 1, h * scale - 1],
        radius=radius * scale,
        fill=255,
    )
    return mask.resize(size, Image.Resampling.LANCZOS)


def convert_image(src_path, dst_path, size, radius):
    with Image.open(src_path) as im:
        im = ImageOps.exif_transpose(im).convert("RGBA")
        fitted = ImageOps.fit(
            im,
            size,
            method=Image.Resampling.LANCZOS,
            centering=(0.5, 0.45),
        )
    mask = rounded_mask(size, radius)
    fitted.putalpha(mask)
    dst_path.parent.mkdir(parents=True, exist_ok=True)
    fitted.save(dst_path, format="PNG", optimize=True)


def find_masters(folder):
    if not folder.exists():
        return []
    found = {}
    for p in sorted(folder.iterdir()):
        if p.is_file() and p.suffix.lower() in EXTS:
            # Prefer png over jpg if both exist for the same stem
            if p.stem not in found or p.suffix.lower() == ".png":
                found[p.stem] = p
    return sorted(found.items())


def main():
    applied = []
    skipped = []

    for stem, src in find_masters(SRC_ROOT / "heroes"):
        if stem in HERO_NAMES:
            dst = GEN_HEROES / f"{stem}.png"
            convert_image(src, dst, (200, 200), radius=17)
            applied.append((src, dst, "200x200"))
        else:
            skipped.append((src, "unknown hero id"))

    for stem, src in find_masters(SRC_ROOT / "abilities"):
        if stem in ABILITY_NAMES:
            dst = GEN_UI / f"{stem}.png"
            convert_image(src, dst, (128, 128), radius=14)
            applied.append((src, dst, "128x128"))
        else:
            skipped.append((src, "master only (not wired into ui.atlas yet)"))

    for stem, src in find_masters(SRC_ROOT / "cards"):
        if stem in CARD_BACK_NAMES:
            dst = GEN_UI / f"{stem}.png"
            convert_image(src, dst, (136, 188), radius=12)
            applied.append((src, dst, "136x188"))
        else:
            skipped.append((src, "master only"))

    print(f"Applied {len(applied)} sprite(s):")
    for src, dst, dims in applied:
        print(f"  {src.relative_to(ROOT)} -> {dst.relative_to(ROOT)} ({dims})")
    if skipped:
        print(f"Skipped {len(skipped)} file(s):")
        for src, reason in skipped:
            print(f"  {src.relative_to(ROOT)}: {reason}")


if __name__ == "__main__":
    main()
