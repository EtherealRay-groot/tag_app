"""把带烘焙圆角与白底的 800x824 展示图重建成方形满版 App 图标。

原图问题：
  1. 800x824 非正方形；
  2. 圆角外是白底 —— iOS 会自己裁圆角，白角会露出来；带圆角/透明的图上传会被拒；
  3. 圆角内缘有一圈描边与抗锯齿。

做法：
  - 背景是**竖向渐变**（上浅下深的蓝）。逐行取该行「纯背景」像素的中位色，
    重建出一条干净的背景条纹；
  - 只在四个圆角三角形区域内，用这条背景条纹覆盖；
  - 画面主体（设备、齿轮、信号弧）不在圆角区，完全不动。
"""

from pathlib import Path

import numpy as np
from PIL import Image

SRC = Path(r"D:\Flutter\tag_app\assets\icon\app_icon_source.png")
OUT = Path(r"D:\Flutter\tag_app\assets\icon\app_icon_1024.png")

CORNER_R = 175   # 圆角影响范围（原图实测 ~132，外扩吃掉内缘描边与抗锯齿弧线）
SIZE = 1024


def main() -> None:
    im = Image.open(SRC).convert("RGB")
    a = np.asarray(im).astype(np.float64)
    h, w, _ = a.shape

    # ---- 1. 逐行求背景条纹 ----
    # 背景像素的判据：饱和度高的蓝（B 明显大于 R，且不太亮/不太暗）
    r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
    is_bg = (b > r + 60) & (b > 150) & (r < 120)

    row_bg = np.zeros((h, 3), dtype=np.float64)
    for y in range(h):
        m = is_bg[y]
        if m.sum() >= 8:
            row_bg[y] = np.median(a[y, m], axis=0)
        else:
            row_bg[y] = row_bg[y - 1] if y > 0 else np.array([40, 150, 235], dtype=np.float64)

    # 竖直方向再做一次平滑，避免逐行跳变
    for _ in range(2):
        row_bg[1:-1] = (row_bg[:-2] + row_bg[1:-1] * 2 + row_bg[2:]) / 4

    # ---- 2. 圆角三角区覆盖 ----
    # 原图圆角（~132px）之外的整块都被背景渐变抹平，避免残留圆弧描边。
    yy, xx = np.mgrid[0:h, 0:w]
    cx = np.clip(xx, CORNER_R, w - 1 - CORNER_R)
    cy = np.clip(yy, CORNER_R, h - 1 - CORNER_R)
    in_corner = np.hypot(xx - cx, yy - cy) > (CORNER_R - 2)
    # 只保留四角
    zone = ((xx < CORNER_R) | (xx >= w - CORNER_R)) & ((yy < CORNER_R) | (yy >= h - CORNER_R))
    mask = in_corner & zone

    # 再加一条：图像最外圈的 1px 边框也一并抹成背景（抗锯齿白边）
    mask[0, :] = mask[-1, :] = True
    mask[:, 0] = mask[:, -1] = True

    out = a.copy()
    for y in range(h):
        m = mask[y]
        if m.any():
            out[y, m] = row_bg[y]

    img = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGB")

    # ---- 3. 正方形化 ----
    side = min(w, h)
    left = (w - side) // 2
    top = (h - side) // 2
    img = img.crop((left, top, left + side, top + side)).resize((SIZE, SIZE), Image.LANCZOS)
    img = img.convert("RGB")
    img.save(OUT, "PNG")

    chk = Image.open(OUT)
    print("out:", chk.size, chk.mode, "alpha:", chk.mode in ("RGBA", "LA"))
    for name, xy in [("TL", (0, 0)), ("TR", (SIZE - 1, 0)),
                     ("BL", (0, SIZE - 1)), ("BR", (SIZE - 1, SIZE - 1))]:
        px = chk.getpixel(xy)
        print(name, px, "white:", all(c > 232 for c in px))


if __name__ == "__main__":
    main()
