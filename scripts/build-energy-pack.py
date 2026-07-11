#!/usr/bin/env python3
"""Build one v2 pet energy collection with three quota-driven atlas states."""

from __future__ import annotations

import argparse
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

CELL_W = 192
CELL_H = 208
ATLAS_SIZE = (1536, 2288)
FRAME_COUNT = 6
CONTACT_LABEL_WIDTH = 130
STATE_LABELS = {
    3: "Lively\n70-100%",
    2: "Drowsy\n30-69%",
    1: "Sleepy\n0-29%",
}


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base-atlas", type=Path, required=True)
    parser.add_argument("--frames-root", type=Path, required=True)
    parser.add_argument("--output-root", type=Path, required=True)
    parser.add_argument("--qa-root", type=Path, required=True)
    parser.add_argument("--base-pet-id", required=True)
    parser.add_argument("--display-name")
    parser.add_argument(
        "--description",
        default="A private local pet with three quota-driven energy states.",
    )
    return parser.parse_args()


def load_frames(root: Path, level: int) -> list[Image.Image]:
    frames: list[Image.Image] = []
    for index in range(FRAME_COUNT):
        path = root / f"energy-{level}" / f"{index:02d}.png"
        image = Image.open(path).convert("RGBA")
        if image.size != (CELL_W, CELL_H):
            raise ValueError(f"{path} is {image.size}, expected {(CELL_W, CELL_H)}")
        if image.getbbox() is None:
            raise ValueError(f"{path} is empty")
        frames.append(image)
    return frames


def build_variant(base: Image.Image, frames: list[Image.Image]) -> Image.Image:
    atlas = base.copy()
    # Preserve v2's dedicated neutral/front cell at row 0, column 6.
    atlas.paste((0, 0, 0, 0), (0, 0, FRAME_COUNT * CELL_W, CELL_H))
    for index, frame in enumerate(frames):
        atlas.alpha_composite(frame, (index * CELL_W, 0))
    return atlas


def save_preview(frames: list[Image.Image], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    durations = [280, 110, 110, 140, 140, 320]
    frames[0].save(
        path,
        save_all=True,
        append_images=frames[1:],
        duration=durations,
        loop=0,
        disposal=2,
        transparency=0,
    )


def main() -> None:
    args = parse_args()
    base = Image.open(args.base_atlas).convert("RGBA")
    if base.size != ATLAS_SIZE:
        raise ValueError(f"base atlas is {base.size}, expected {ATLAS_SIZE}")

    args.output_root.mkdir(parents=True, exist_ok=True)
    args.qa_root.mkdir(parents=True, exist_ok=True)
    level_assets: dict[str, str] = {}
    legacy_pet_ids: dict[str, str] = {}
    contact = Image.new(
        "RGBA",
        (FRAME_COUNT * 96 + CONTACT_LABEL_WIDTH, 3 * 104),
        (24, 24, 28, 255),
    )
    draw = ImageDraw.Draw(contact)
    font = ImageFont.load_default()

    for row, level in enumerate(range(3, 0, -1)):
        frames = load_frames(args.frames_root, level)
        level_assets[str(level)] = f"levels/{level}/spritesheet.webp"
        legacy_pet_ids[str(level)] = f"{args.base_pet_id}-energy-{level}"
        level_dir = args.output_root / "levels" / str(level)
        level_dir.mkdir(parents=True, exist_ok=True)

        atlas = build_variant(base, frames)
        atlas.save(level_dir / "spritesheet.webp", "WEBP", lossless=True, method=6, exact=True)
        (level_dir / "pet.json").unlink(missing_ok=True)
        save_preview(frames, args.qa_root / "previews" / f"energy-{level}.gif")

        y = row * 104
        draw.multiline_text(
            (8, y + 37),
            STATE_LABELS[level],
            fill=(255, 255, 255, 255),
            font=font,
            spacing=3,
        )
        for index, frame in enumerate(frames):
            thumb = frame.resize((96, 104), Image.Resampling.LANCZOS)
            contact.alpha_composite(thumb, (CONTACT_LABEL_WIDTH + index * 96, y))

    manifest = {
        "schemaVersion": 2,
        "petID": args.base_pet_id,
        "petManifest": "pet.json",
        "spritesheetPath": "spritesheet.webp",
        "defaultLevel": 3,
        "levels": level_assets,
        "legacyPetIDs": legacy_pet_ids,
        "thresholds": {"3": "70-100", "2": "30-69", "1": "0-29"},
    }
    (args.output_root / "pack.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    (args.output_root / "pet.json").write_text(
        json.dumps(
            {
                "id": args.base_pet_id,
                "displayName": args.display_name or args.base_pet_id,
                "description": args.description,
                "spriteVersionNumber": 2,
                "spritesheetPath": "spritesheet.webp",
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    contact.save(args.qa_root / "energy-contact-sheet.png")


if __name__ == "__main__":
    main()
