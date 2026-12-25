"""Resize the checked-in native app icon; do not generate a second logo."""
from pathlib import Path
from PIL import Image

root = Path("dist")
with Image.open(root / "icon.png") as original:
    if original.width != original.height or original.width < 512:
        raise ValueError("Expected the square native app icon")
    # Preserve the original artwork exactly apart from deterministic downsampling.
    for size in (180, 192, 512):
        original.resize((size, size), Image.Resampling.LANCZOS).save(
            root / f"icon-{size}.png", "PNG", optimize=True
        )
