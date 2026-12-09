from pathlib import Path
import sys

from PIL import Image

from rembg import new_session, remove

source_dir = Path(sys.argv[1])
output_dir = Path(sys.argv[2])
session = new_session('u2net')

for source in sorted(source_dir.rglob('*.png')):
    relative = source.relative_to(source_dir)
    target = output_dir / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    result = remove(source.read_bytes(), session=session, post_process_mask=True)
    target.write_bytes(result)
    with Image.open(target) as image:
        if image.width != image.height or 'A' not in image.getbands():
            raise RuntimeError(f'Invalid transparent square PNG: {relative}')
        alpha = image.getchannel('A')
        if alpha.getextrema()[0] != 0:
            raise RuntimeError(f'Background removal produced no transparent pixels: {relative}')
    print(f'Processed {relative.as_posix()}')
