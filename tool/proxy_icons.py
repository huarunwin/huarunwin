"""Regenerate H status marks with Pillow; pass a CJK font to also render the TV banner."""
from pathlib import Path
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
BRAND = ROOT / "assets/brand"
TRAY = BRAND / "tray"
COLORS = ["#868B96", "#0878DB", "#8957D5", "#F59E0B"]


def mark(color, size):
    mask = Image.new("L", (480, 480))
    pen = ImageDraw.Draw(mask)
    for left in [40, 320]:
        pen.rounded_rectangle((left, 35, left + 120, 445), 60, 255)
    pen.rectangle((140, 200, 340, 275), 255)
    for x in [100, 380]:
        pen.ellipse((x - 80, 35, x + 80, 195), 255)
    image = Image.new("RGBA", mask.size, color)
    image.putalpha(mask)
    return image.resize((size, size), Image.Resampling.LANCZOS)


def icons():
    windows = TRAY / "windows"
    windows.mkdir(parents=True, exist_ok=True)
    for index, color in enumerate(COLORS, 1):
        name = f"status_{index}"
        mark(color, 256).save(windows / f"{name}.ico",
                              sizes=[(s, s) for s in (16, 20, 24, 32, 40, 48, 64, 128, 256)])
        for platform in ["unix", "macos"]:
            if platform == "macos" and index not in (1, 4):
                continue
            for scale in range(1, 5):
                folder = TRAY / platform
                if scale > 1:
                    folder /= f"{scale}.0x"
                folder.mkdir(parents=True, exist_ok=True)
                mark("#000000" if platform == "macos" else color, 18 * scale).save(folder / f"{name}.png")


def banner(font):
    image = Image.new("RGB", (1280, 720), "#0071e3")
    image.paste(mark("white", 300), (142, 210), mark("white", 300))
    ImageDraw.Draw(image).text((792, 350), "华润赢", font=ImageFont.truetype(font, 200),
                               anchor="mm", fill="white")
    folder = ROOT / "android/app/src/main/res/drawable-xhdpi"
    folder.mkdir(parents=True, exist_ok=True)
    image.resize((320, 180), Image.Resampling.LANCZOS).save(folder / "tv_banner.png")


if __name__ == "__main__":
    icons()
    if len(sys.argv) == 2:
        banner(sys.argv[1])
