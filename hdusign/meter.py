"""A rolling four-second display envelope. No PCM crosses the worker boundary."""
from contextlib import contextmanager
import mmap


WIDTH = 160
BLOCK = 400  # 25 ms at 16 kHz


class Envelope:
    def __init__(self, publish):
        self.publish = publish
        self.tail = None
        self.history = bytes(WIDTH)

    def __call__(self, samples):
        import numpy as np

        data = np.asarray(samples, dtype=np.float32).reshape(-1)
        if self.tail is not None:
            data = np.concatenate((self.tail, data))
        end = len(data) // BLOCK * BLOCK
        self.tail = data[end:].copy() if len(data) > end else None
        if not end:
            return
        blocks = data[max(0, end - WIDTH * BLOCK):end].reshape(-1, BLOCK)
        rms = np.sqrt(np.mean(blocks * blocks, axis=1))
        # Compress the range for quiet speech. Digital silence remains zero.
        peaks = (255 * np.minimum(1, np.sqrt(rms * 4))).astype(np.uint8)
        self.history = (self.history + peaks.tobytes())[-WIDTH:]
        self.publish(self.history)


@contextmanager
def display_buffer(directory, *, create=False):
    """One fixed-size snapshot in the existing temporary account job folder."""
    try:
        with (directory / "meter").open("w+b" if create else "r+b") as file:
            if create:
                file.truncate(WIDTH)
            buffer = mmap.mmap(file.fileno(), WIDTH)
    except (OSError, ValueError):
        # The monitor must also run when a preview cannot be created.
        yield None
        return
    with buffer:
        yield buffer
