#!/usr/bin/env python3
"""从 icon_source.webp 生成 1024×1024 的 macOS 图标 PNG。

用法：
    python3 make_icon.py [--content 960] [--out icon_1024.png]

--content 是图标实体在 1024 画布中的边长（默认 960，即四周留 32px）。
官方 macOS 图标网格通常用 824，本图视觉偏小，因此放大到 960。
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", default=str(HERE / "icon_source.webp"))
    ap.add_argument("--out", default=str(HERE / "icon_1024.png"))
    ap.add_argument("--content", type=int, default=960, help="图标实体边长，1024 画布内")
    ap.add_argument("--alpha-threshold", type=int, default=100)
    args = ap.parse_args()

    im = Image.open(args.source).convert("RGBA")
    alpha = np.array(im.getchannel("A"))
    ys, xs = np.where(alpha >= args.alpha_threshold)
    if len(xs) == 0:
        raise SystemExit("源图没有非透明像素")

    pad = 2
    box = (xs.min() - pad, ys.min() - pad, xs.max() + pad + 1, ys.max() + pad + 1)
    crop = im.crop(box)

    side = max(crop.size)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(crop, ((side - crop.width) // 2, (side - crop.height) // 2))

    content = max(1, min(1024, args.content))
    icon = square.resize((content, content), Image.LANCZOS)
    canvas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    offset = (1024 - content) // 2
    canvas.paste(icon, (offset, offset), icon)
    canvas.save(args.out)
    print(f"wrote {args.out} (content={content}px, margin={offset}px)")


if __name__ == "__main__":
    main()
