"""System playback and WAV sources, resampling, and streaming speech recognition."""
from __future__ import annotations

import math
import queue
import tempfile
import threading
import time
import warnings
import wave
from pathlib import Path
from typing import Iterator, List, Optional, Tuple

import numpy as np

from hdusign.runtime import ASR_FILES, ASR_FOLDER

SAMPLE_RATE = 16000
DEFAULT_CHUNK_SECONDS = 0.08


class StreamingASR:
    def __init__(self, model_dir: str, num_threads: int = 1, provider: str = "cpu",
                 hotwords: Optional[List[str]] = None, hotwords_score: float = 1.5,
                 decoding_method: Optional[str] = None):
        d = Path(model_dir)
        files = {}
        for key, pattern in (("tokens", "tokens.txt"), ("encoder", "encoder*.onnx"),
                             ("decoder", "decoder*.onnx"), ("joiner", "joiner*.onnx")):
            candidates = sorted(p for p in d.glob(pattern) if p.is_file())
            if not candidates:
                raise FileNotFoundError(f"语音模型不完整，缺少 {pattern}，请检查模型目录 {d}")
            files[key] = str(candidates[0])
        if num_threads < 1:
            raise ValueError("语音识别线程数必须大于零")
        if isinstance(hotwords, str):
            hotwords = [hotwords]
        hotwords = [str(h).strip() for h in (hotwords or []) if h is not None and str(h).strip()]
        options = {"decoding_method": decoding_method or "greedy_search"}
        # Skip the recognizer's extra model probe only for the shipped bundle.
        if d.name == ASR_FOLDER and {Path(value).name for value in files.values()} == set(ASR_FILES):
            options["model_type"] = "zipformer2"
        import sherpa_onnx

        hotwords_file: Optional[Path] = None
        if hotwords:
            # Contextual biasing needs beam search; phrases are spelt one token per
            # character for this character-level Chinese model. The file is only
            # read while the recognizer is being built.
            handle, name = tempfile.mkstemp(prefix="hdusign-hotwords-", suffix=".txt")
            hotwords_file = Path(name)
            with open(handle, "w", encoding="utf-8") as stream:
                stream.write("\n".join(" ".join(h.replace(" ", "")) for h in hotwords) + "\n")
            options.update(hotwords_file=name, hotwords_score=float(hotwords_score),
                           modeling_unit="cjkchar", decoding_method="modified_beam_search")
        try:
            self._rec = sherpa_onnx.OnlineRecognizer.from_transducer(
                **files,
                num_threads=num_threads,
                sample_rate=SAMPLE_RATE,
                feature_dim=80,
                enable_endpoint_detection=True,
                rule1_min_trailing_silence=2.4,
                # Lecturers can speak for minutes without a long pause.
                # Prefer natural pauses and bound the amount of uncommitted text.
                rule2_min_trailing_silence=0.8,
                rule3_min_utterance_length=20,
                provider=provider,
                **options,
            )
        finally:
            if hotwords_file is not None:
                try:
                    hotwords_file.unlink()
                except OSError:
                    pass
        self.restart()

    def accept(self, samples: np.ndarray) -> Tuple[List[str], str]:
        """Feed one chunk. Returns (finalized sentences since last call, live partial)."""
        samples = np.asarray(samples, dtype=np.float32)
        if samples.ndim != 1:
            raise ValueError("语音识别输入必须为单声道音频")
        if not samples.size:
            return [], self._partial
        self._has_audio = True
        self._stream.accept_waveform(SAMPLE_RATE, samples.tolist())
        finals = []
        while self._rec.is_ready(self._stream):
            self._rec.decode_stream(self._stream)
            self.revision += 1
            # A large input block can cross an endpoint. Check every decoder
            # step, but never fetch the same hypothesis on buffering calls.
            self._partial = self._rec.get_result(self._stream).strip()
            if self._rec.is_endpoint(self._stream):
                if self._partial:
                    finals.append(self._partial)
                self._rec.reset(self._stream)
                self._partial = ""
        return finals, self._partial

    def flush(self) -> List[str]:
        """Finish decoding buffered audio before committing the final utterance."""
        if not self._has_audio:
            return []
        # The streaming model needs right context for its last frames. Reading
        # get_result() directly can promote an incomplete digit prefix to a code.
        self._stream.accept_waveform(SAMPLE_RATE, [0.0] * int(0.3 * SAMPLE_RATE))
        self._stream.input_finished()
        while self._rec.is_ready(self._stream):
            self._rec.decode_stream(self._stream)
        tail = self._rec.get_result(self._stream).strip()
        self.restart()
        return [tail] if tail else []

    def restart(self) -> None:
        """Start a fresh stream so one loaded model can serve several recordings."""
        self._stream = self._rec.create_stream()
        self._partial = ""
        self._has_audio = False
        self.revision = 0


class StreamingResampler:
    """Band-limited mono resampling with shared filter history and sample phase.

    A Blackman-windowed sinc leaves a transition band below the lower Nyquist
    frequency. About 2 ms of lookahead avoids padding every capture block; only
    the start and the final flush are zero-padded.
    """

    def __init__(self, src_rate: int):
        if src_rate <= 0:
            raise ValueError("采样率必须大于零")
        self.src_rate = src_rate
        self._received = 0
        self._output = 0
        self._finished = False
        self._radius = math.ceil(32 * max(1, src_rate / SAMPLE_RATE))
        self._origin = -self._radius
        self._buffer = np.zeros(self._radius, dtype=np.float32)
        if src_rate == SAMPLE_RATE:
            return

        divisor = math.gcd(src_rate, SAMPLE_RATE)
        self._up = SAMPLE_RATE // divisor
        self._down = src_rate // divisor
        offsets = np.arange(-self._radius, self._radius + 1)
        distance = offsets[None, :] - np.arange(self._up)[:, None] / self._up
        window = (0.42 + 0.5 * np.cos(np.pi * distance / self._radius)
                  + 0.08 * np.cos(2 * np.pi * distance / self._radius))
        window[np.abs(distance) > self._radius] = 0
        cutoff = 0.9 * min(1, SAMPLE_RATE / src_rate)
        weights = cutoff * np.sinc(cutoff * distance) * window
        weights /= weights.sum(axis=1, keepdims=True)
        self._weights = weights.astype(np.float32)

    def accept(self, data: np.ndarray, *, final: bool = False) -> np.ndarray:
        if self._finished:
            raise RuntimeError("重采样已结束，请为新的音频创建重采样器")
        data = np.asarray(data, dtype=np.float32)
        if data.ndim != 1:
            raise ValueError("重采样输入必须为单声道音频")
        self._finished = final
        if self.src_rate == SAMPLE_RATE:
            return data

        self._received += len(data)
        self._buffer = np.concatenate((self._buffer, data))
        available = self._received - (0 if final else self._radius)
        end = max(0, (available * SAMPLE_RATE + self.src_rate - 1) // self.src_rate)
        if final:
            self._buffer = np.pad(self._buffer, (0, self._radius))
        if end <= self._output:
            return np.empty(0, dtype=np.float32)

        windows = np.lib.stride_tricks.sliding_window_view(
            self._buffer, 2 * self._radius + 1)
        if self._up == 1:
            # 48 kHz loopback needs only one phase. Keep a strided view instead
            # of materializing two full (output frames x filter taps) arrays.
            start = self._output * self._down - self._radius - self._origin
            frames = windows[start:start + (end - self._output) * self._down:self._down]
            result = np.einsum("ij,j->i", frames, self._weights[0])
        else:
            # Limit scratch space even when replaying a complete recording.
            result = np.empty(end - self._output, dtype=np.float32)
            for offset in range(0, len(result), 512):
                part = result[offset:offset + 512]
                first = self._output + offset
                positions = np.arange(first, first + len(part), dtype=np.int64) * self._down
                centers, phases = np.divmod(positions, self._up)
                starts = centers - self._radius - self._origin
                np.einsum("ij,ij->i", windows[starts], self._weights[phases], out=part)
        self._output = end
        keep_from = end * self._down // self._up - self._radius
        discard = max(0, keep_from - self._origin)
        self._buffer = self._buffer[discard:].copy()
        self._origin += discard
        return result

    def flush(self) -> np.ndarray:
        if self._finished:
            return np.empty(0, dtype=np.float32)
        return self.accept(np.empty(0, dtype=np.float32), final=True)


def resample_to_16k(data: np.ndarray, src_rate: int) -> np.ndarray:
    """Resample a complete clip; live sources retain a StreamingResampler instead."""
    return StreamingResampler(src_rate).accept(data, final=True)


class LoopbackSource:
    """Capture what the default (or chosen) speaker is playing via WASAPI loopback."""

    RECORD_RATE = 48000

    def __init__(self, name_hint: Optional[str] = None, chunk_seconds: float = DEFAULT_CHUNK_SECONDS):
        if not 0.01 <= chunk_seconds <= 2.0:
            raise ValueError("采集音频块时长应在 0.01 至 2 秒之间")
        import soundcard as sc

        # soundcard 在导入时会 simplefilter('always', SoundcardRuntimeWarning) 顶掉
        # 模块顶部的 ignore, 因此必须在导入 soundcard 之后再注册:
        warnings.filterwarnings("ignore", message="data discontinuity in recording")

        if name_hint:
            speakers = [s for s in sc.all_speakers() if name_hint.lower() in s.name.lower()]
            if not speakers:
                raise RuntimeError(f"找不到名称包含 {name_hint!r} 的输出设备, 用 devices 命令查看")
            speaker = speakers[0]
        else:
            speaker = sc.default_speaker()
        self.speaker_name = speaker.name
        self._mic = sc.get_microphone(speaker.name, include_loopback=True)
        self.chunk_frames = int(self.RECORD_RATE * chunk_seconds)

    def chunks(self, stop: threading.Event | None = None) -> Iterator[np.ndarray]:
        """Capture in a dedicated thread so ASR decode time never stalls the
        recorder (stalls cause WASAPI buffer gaps / 'data discontinuity').
        If ASR falls behind, oldest chunks are dropped to keep latency bounded."""
        buf: queue.Queue[tuple[int, np.ndarray]] = queue.Queue(maxsize=40)
        self.discontinuities = 0
        expected = 0
        shutdown = threading.Event()
        finished = threading.Event()
        errors: queue.Queue[Exception] = queue.Queue(maxsize=1)

        def stopping():
            return shutdown.is_set() or (stop is not None and stop.is_set())

        if stopping():
            return

        def _worker():
            try:
                resampler = StreamingResampler(self.RECORD_RATE)
                sequence = 0
                with self._mic.recorder(samplerate=self.RECORD_RATE, channels=1) as rec:
                    while not stopping():
                        block = rec.record(numframes=self.chunk_frames)
                        if stopping():
                            break
                        mono = block.mean(axis=1) if block.ndim > 1 else block
                        data = resampler.accept(mono)
                        if not len(data):
                            continue
                        try:
                            buf.put_nowait((sequence, data))
                        except queue.Full:
                            try:
                                buf.get_nowait()
                            except queue.Empty:
                                pass
                            buf.put_nowait((sequence, data))
                        sequence += 1
            except Exception as exc:
                errors.put_nowait(exc)
            finally:
                finished.set()

        worker = threading.Thread(target=_worker, name="HDUSign audio capture", daemon=True)
        worker.start()
        try:
            while not stopping():
                if finished.is_set():
                    if not errors.empty():
                        exc = errors.get_nowait()
                        raise RuntimeError(f"音频采集失败：{exc}") from exc
                    if buf.empty():
                        break
                try:
                    sequence, data = buf.get(timeout=0.1)
                except queue.Empty:
                    continue
                if not stopping():
                    if sequence != expected:
                        self.discontinuities += 1
                    expected = sequence + 1
                    yield data
        finally:
            shutdown.set()
            worker.join(timeout=max(2.0, 3 * self.chunk_frames / self.RECORD_RATE))
            if worker.is_alive():
                raise RuntimeError("音频设备未响应停止，请关闭程序后检查输出设备")


class WavFileSource:
    """Feed a WAV file through the same pipeline (for offline testing / replay)."""

    def __init__(self, path: str, chunk_seconds: float = DEFAULT_CHUNK_SECONDS, realtime: bool = False):
        if not math.isfinite(chunk_seconds) or chunk_seconds <= 0:
            raise ValueError("回放音频块时长必须为正数")
        self.path = path
        self.chunk_seconds = chunk_seconds
        self.realtime = realtime

    def chunks(self) -> Iterator[np.ndarray]:
        with wave.open(self.path, "rb") as wf:
            src_rate = wf.getframerate()
            nch = wf.getnchannels()
            width = wf.getsampwidth()
            frames_per_chunk = int(src_rate * self.chunk_seconds)
            if frames_per_chunk < 1:
                raise ValueError("回放音频块时长不足一个采样点")
            deadline = time.monotonic()
            resampler = StreamingResampler(src_rate)
            while True:
                raw = wf.readframes(frames_per_chunk)
                if not raw:
                    break
                if width == 2:
                    data = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
                elif width == 4:
                    data = np.frombuffer(raw, dtype=np.int32).astype(np.float32) / 2**31
                else:
                    raise RuntimeError(f"不支持的采样位宽: {width * 8}bit")
                if nch > 1:
                    data = data[: len(data) - (len(data) % nch)].reshape(-1, nch).mean(axis=1)
                out = resampler.accept(data)
                if not len(out):
                    continue
                if self.realtime:
                    deadline += len(out) / SAMPLE_RATE
                    time.sleep(max(0.0, deadline - time.monotonic()))
                yield out
            tail = resampler.flush()
            if len(tail):
                if self.realtime:
                    deadline += len(tail) / SAMPLE_RATE
                    time.sleep(max(0.0, deadline - time.monotonic()))
                yield tail
