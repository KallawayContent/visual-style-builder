"""unicode_io: on Windows, OpenCV opens image and model files through the old ANSI code page, so a path with a letter such as
"é" (C:\\Users\\José\\...) cannot be read or written. Importing this module makes cv2.imread and cv2.imwrite work with any path:
the bytes go through numpy (np.fromfile / tofile) and cv2.imdecode / cv2.imencode. Plain ASCII paths use OpenCV's own functions."""
import os

import cv2
import numpy as np


def _plain(path):
    try:
        str(path).encode("ascii"); return True
    except UnicodeEncodeError:
        return False


if not getattr(cv2, "_unicode_io", False):
    _imread, _imwrite = cv2.imread, cv2.imwrite

    def imread(path, flags=cv2.IMREAD_COLOR):
        if _plain(path): return _imread(path, flags)
        try:
            data = np.fromfile(path, dtype=np.uint8)
        except OSError:
            return None
        return cv2.imdecode(data, flags) if data.size else None

    def imwrite(path, img, params=None):
        if _plain(path): return _imwrite(path, img) if params is None else _imwrite(path, img, params)
        ok, buf = cv2.imencode(os.path.splitext(str(path))[1] or ".png", img, [] if params is None else params)
        if ok: buf.tofile(path)
        return bool(ok)

    cv2.imread, cv2.imwrite, cv2._unicode_io = imread, imwrite, True


def read_bytes(path):
    """A file as a numpy uint8 array (for OpenCV functions that take a buffer instead of a path)."""
    return np.fromfile(path, dtype=np.uint8)
