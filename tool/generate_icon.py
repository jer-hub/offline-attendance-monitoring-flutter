"""Generate the ClassMark app icon (1024x1024 master) and derive platform icons.

Design: indigo rounded square (matches the app's indigo seed theme) with a
white clipboard + bold checkmark — attendance at a glance, readable at
16px in the dock/taskbar and on the Android home screen.

Run: python tool/generate_icon.py
Outputs:
  assets/icon/icon-1024.png                 (master, for flutter_launcher_icons)
  windows/runner/resources/app_icon.ico     (16..256 multi-size)
  android/.../mipmap-*/ic_launcher.png      (mdpi..xxxhdpi, legacy launcher)
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SIZE = 1024
INDIGO = (63, 81, 181)          # #3F51B5
WHITE = (255, 255, 255)
GREEN = (76, 175, 80)           # #4CAF50  (present check badge)


def rounded_rect(draw, box, radius, fill):
    draw.rounded_rectangle(box, radius=radius, fill=fill)


def load_font(size):
    candidates = [
        r"C:\Windows\Fonts\arialbd.ttf",
        r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\segoeuib.ttf",
    ]
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except OSError:
                continue
    return ImageFont.load_default()


def draw_icon():
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Background: flat indigo rounded square (corners stay transparent
    # for the launcher mask; flat reads cleanest at dock sizes).
    margin = 24
    r = 220
    rounded_rect(d, [margin, margin, SIZE - margin, SIZE - margin], r, INDIGO)

    # Clipboard (white) centered, leaving room for the green badge.
    cx, cy = SIZE // 2 - 40, SIZE // 2 - 10
    cw, ch = 430, 560          # width, height
    cr = 48
    x0, y0 = cx - cw // 2, cy - ch // 2
    x1, y1 = cx + cw // 2, cy + ch // 2
    rounded_rect(d, [x0, y0, x1, y1], cr, WHITE)

    # Clipboard clip (indigo tab at top center)
    clip_w, clip_h = 200, 84
    cx0, cy0 = cx - clip_w // 2, y0 - 26
    cx1, cy1 = cx + clip_w // 2, y0 + clip_h - 26
    rounded_rect(d, [cx0, cy0, cx1, cy1], 36, INDIGO)
    # clip hole (white dot)
    d.ellipse([cx - 26, cy0 + 26, cx + 26, cy0 + 78], fill=WHITE)

    # Checkmark inside the clipboard (indigo, bold)
    s = 150  # stroke half-width scale
    p1 = (cx - 120, cy + 10)
    p2 = (cx - 30, cy + 105)
    p3 = (cx + 135, cy - 115)
    d.line([p1, p2], fill=INDIGO, width=64, joint="curve")
    d.line([p2, p3], fill=INDIGO, width=64, joint="curve")
    # round caps
    for (px, py) in (p1, p2, p3):
        d.ellipse([px - 32, py - 32, px + 32, py + 32], fill=INDIGO)
    _ = s

    # Green "present" badge circle, bottom-right overlapping the clipboard.
    bx, by, br = cx + 235, cy + 225, 165
    d.ellipse([bx - br, by - br, bx + br, by + br], fill=GREEN)
    d.ellipse([bx - br, by - br, bx + br, by + br], outline=WHITE, width=18)
    # white check in badge
    q1 = (bx - 78, by + 6)
    q2 = (bx - 18, by + 66)
    q3 = (bx + 88, by - 74)
    d.line([q1, q2], fill=WHITE, width=44, joint="curve")
    d.line([q2, q3], fill=WHITE, width=44, joint="curve")
    for (px, py) in (q1, q2, q3):
        d.ellipse([px - 22, py - 22, px + 22, py + 22], fill=WHITE)

    return img


def save_all(img):
    assets_dir = os.path.join(ROOT, "assets", "icon")
    os.makedirs(assets_dir, exist_ok=True)
    master = os.path.join(assets_dir, "icon-1024.png")
    img.save(master, "PNG")
    print("master:", master)

    ico_path = os.path.join(ROOT, "windows", "runner", "resources", "app_icon.ico")
    img.save(
        ico_path, "ICO",
        sizes=[(16, 16), (20, 20), (24, 24), (32, 32), (40, 40),
               (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    print("ico:", ico_path)

    density = {
        "mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192,
    }
    base = os.path.join(ROOT, "android", "app", "src", "main", "res")
    for name, px in density.items():
        out_dir = os.path.join(base, f"mipmap-{name}")
        os.makedirs(out_dir, exist_ok=True)
        out = os.path.join(out_dir, "ic_launcher.png")
        img.resize((px, px), Image.LANCZOS).convert("RGBA").save(out, "PNG")
        print(f"android {name} ({px}):", out)


if __name__ == "__main__":
    save_all(draw_icon())
