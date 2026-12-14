"""Signal-quality and streaming regressions using synthetic audio only."""
from pathlib import Path
from types import SimpleNamespace
import tempfile
import unittest
from unittest.mock import Mock, patch
import wave

import numpy as np

from hdusign.audio import SAMPLE_RATE, StreamingASR, StreamingResampler, WavFileSource, resample_to_16k
from hdusign.runtime import ASR_FILES, ASR_FOLDER
from hdusign.meter import BLOCK, WIDTH, Envelope, display_buffer


class MeterTests(unittest.TestCase):
    def test_envelope_is_chunk_independent_and_silence_clears_history(self):
        samples = np.linspace(0, .3, WIDTH * BLOCK + 51, dtype=np.float32)
        whole, parts = Envelope(lambda _: None), Envelope(lambda _: None)
        whole(samples)
        for chunk in np.array_split(samples, 195):
            parts(chunk)
        self.assertEqual(whole.history, parts.history)
        self.assertLess(parts.history[0], parts.history[-1])
        parts(np.zeros((WIDTH + 1) * BLOCK))
        self.assertEqual(parts.history, bytes(WIDTH))

    def test_worker_envelopes_are_bounded_and_separate_per_job(self):
        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            with display_buffer(Path(a), create=True) as first, display_buffer(Path(b), create=True) as other:
                with display_buffer(Path(a)) as writer:
                    writer[:] = bytes([127]) * WIDTH
                self.assertEqual(first[:], bytes([127]) * WIDTH)
                self.assertEqual(other[:], bytes(WIDTH))
            with display_buffer(Path(b) / "missing") as unavailable:
                self.assertIsNone(unavailable)


class FinalizationTests(unittest.TestCase):
    def test_only_packaged_zipformer_skips_type_detection(self):
        with tempfile.TemporaryDirectory() as tmp, patch("sherpa_onnx.OnlineRecognizer.from_transducer") as factory:
            for name in (ASR_FOLDER, "another-model"):
                directory = Path(tmp) / name
                directory.mkdir()
                for filename in ASR_FILES:
                    (directory / filename).touch()
                StreamingASR(str(directory))
                expected = "zipformer2" if name == ASR_FOLDER else None
                self.assertEqual(factory.call_args.kwargs.get("model_type"), expected)
                self.assertEqual(factory.call_args.kwargs["rule2_min_trailing_silence"], .8)
                self.assertEqual(factory.call_args.kwargs["rule3_min_utterance_length"], 20)

    def test_incomplete_model_names_the_missing_file(self):
        with tempfile.TemporaryDirectory() as folder:
            with self.assertRaisesRegex(FileNotFoundError, "tokens.txt"):
                StreamingASR(folder)

    def test_large_block_keeps_endpoints_and_buffering_reuses_latest_result(self):
        asr = StreamingASR.__new__(StreamingASR)
        asr._rec = rec = Mock()
        rec.is_ready.side_effect = [True, True, True, False, False]
        rec.get_result.side_effect = ["第一句", "第二句", "后续"]
        rec.is_endpoint.side_effect = [True, True, False]
        asr.restart()
        samples = np.zeros(16000, dtype=np.float32)
        self.assertEqual(asr.accept(samples), (["第一句", "第二句"], "后续"))
        self.assertEqual(asr.accept(samples[:80]), ([], "后续"))
        self.assertEqual(rec.get_result.call_count, 3)
        self.assertEqual(rec.reset.call_count, 2)
        asr.restart()
        self.assertEqual(asr.accept(samples[:0]), ([], ""))
        with self.assertRaisesRegex(ValueError, "单声道"):
            asr.accept(samples.reshape(-1, 2))

    def test_revision_changes_only_when_fresh_audio_is_actually_decoded(self):
        recognizer = Mock()
        recognizer.is_ready.side_effect = [True, True, False, False, True, False]
        recognizer.is_endpoint.return_value = False
        recognizer.get_result.return_value = "一二三四"
        asr = StreamingASR.__new__(StreamingASR)
        asr._rec = recognizer
        asr.restart()
        asr.accept(np.zeros(4000, dtype=np.float32))
        self.assertEqual(asr.revision, 2)
        asr.accept(np.zeros(4000, dtype=np.float32))
        self.assertEqual(asr.revision, 2)
        asr.accept(np.zeros(4000, dtype=np.float32))
        self.assertEqual(asr.revision, 3)

    def test_flush_decodes_the_tail_instead_of_committing_an_incomplete_prefix(self):
        state = SimpleNamespace(finished=False, remaining=2)
        stream = Mock()
        stream.input_finished.side_effect = lambda: setattr(state, "finished", True)
        recognizer = Mock()
        recognizer.is_ready.side_effect = lambda _: state.finished and state.remaining > 0
        recognizer.decode_stream.side_effect = lambda _: setattr(state, "remaining", state.remaining - 1)
        recognizer.get_result.side_effect = lambda _: "12345" if state.remaining == 0 else "1234"
        asr = StreamingASR.__new__(StreamingASR)
        asr._rec, asr._stream, asr._has_audio = recognizer, stream, True

        self.assertEqual(asr.flush(), ["12345"])
        self.assertIs(asr._stream, recognizer.create_stream.return_value)
        self.assertEqual(asr.flush(), [], "Flushing twice must not emit the previous code again")

    def test_restart_discards_previous_recording_and_does_not_flush_empty_audio(self):
        asr = StreamingASR.__new__(StreamingASR)
        asr._rec = Mock()
        asr.restart()
        self.assertEqual(asr.flush(), [])
        asr._rec.decode_stream.assert_not_called()


class ResamplerTests(unittest.TestCase):
    def test_realtime_wav_subtracts_time_spent_in_consumer(self):
        path = Path(__file__).parent / "fixtures" / "signin.wav"
        with patch("hdusign.audio.time.monotonic", side_effect=[1, 1, 1.35]), \
                patch("hdusign.audio.time.sleep") as sleep:
            chunks = WavFileSource(str(path), .25, realtime=True).chunks()
            seconds = (len(next(chunks)) + len(next(chunks))) / SAMPLE_RATE
            chunks.close()
            self.assertAlmostEqual(sleep.call_args.args[0], seconds - .35)
        for value in (0, -1, float("inf"), float("nan"), 1e-12):
            with self.subTest(value=value), self.assertRaises(ValueError):
                next(WavFileSource(str(path), value).chunks())

    def test_speech_band_is_preserved_and_aliases_are_attenuated(self):
        for rate in (44100, 48000):
            time = np.arange(rate) / rate
            for frequency in (1000, 6000, 9000, 12000):
                with self.subTest(rate=rate, frequency=frequency):
                    signal = np.sin(2 * np.pi * frequency * time).astype(np.float32)
                    output = resample_to_16k(signal, rate)
                    self.assertEqual(len(output), SAMPLE_RATE)
                    # Exclude clip padding when measuring steady-state response.
                    rms = float(np.sqrt(np.mean(output[100:-100] ** 2)))
                    if frequency < SAMPLE_RATE / 2:
                        self.assertAlmostEqual(rms, np.sqrt(0.5), delta=0.003)
                    else:
                        self.assertLess(rms, 0.0003)  # > 67 dB below the input tone.

    def test_arbitrary_chunks_preserve_phase_samples_and_final_tail(self):
        rng = np.random.default_rng(7)
        for rate in (8000, 16000, 22050, 44100, 48000):
            with self.subTest(rate=rate):
                signal = rng.normal(0, 0.1, rate // 5 + 17).astype(np.float32)
                converter = StreamingResampler(rate)
                parts = []
                position = 0
                while position < len(signal):
                    count = int(rng.integers(1, 512))
                    parts.append(converter.accept(signal[position:position + count]))
                    parts.append(converter.accept(np.empty(0)))
                    position += count
                parts.append(converter.flush())
                output = np.concatenate(parts)
                expected_length = (len(signal) * SAMPLE_RATE + rate - 1) // rate
                self.assertEqual(len(output), expected_length)
                self.assertEqual(output.dtype, np.float32)
                np.testing.assert_allclose(output, resample_to_16k(signal, rate), atol=2e-6, rtol=0)
                self.assertEqual(len(converter.flush()), 0)

    def test_empty_and_sub_filter_length_clips(self):
        for rate in (16000, 44100, 48000):
            for length in (0, 1, 5):
                with self.subTest(rate=rate, length=length):
                    signal = np.ones(length, dtype=np.float32)
                    output = resample_to_16k(signal, rate)
                    self.assertEqual(len(output), (length * SAMPLE_RATE + rate - 1) // rate)
                    self.assertTrue(np.isfinite(output).all())

    def test_native_16k_is_unchanged(self):
        signal = np.random.default_rng(0).normal(size=107).astype(np.float32)
        np.testing.assert_array_equal(resample_to_16k(signal, SAMPLE_RATE), signal)

    def test_stereo_wav_replay_is_independent_of_chunk_size(self):
        rate = 44100
        time = np.arange(rate // 4 + 13) / rate
        pcm = np.column_stack((np.sin(2 * np.pi * 1000 * time),
                               np.sin(2 * np.pi * 2300 * time)))
        pcm = np.round(pcm * 10000).astype("<i2")
        expected = resample_to_16k(pcm.astype(np.float32).mean(axis=1) / 32768, rate)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "stereo.wav"
            with wave.open(str(path), "wb") as output:
                output.setnchannels(2)
                output.setsampwidth(2)
                output.setframerate(rate)
                output.writeframes(pcm.tobytes())
            for chunk_seconds in (0.001, 0.25):
                with self.subTest(chunk_seconds=chunk_seconds):
                    actual = np.concatenate(list(WavFileSource(str(path), chunk_seconds).chunks()))
                    np.testing.assert_allclose(actual, expected, atol=2e-6, rtol=0)


if __name__ == "__main__":
    unittest.main()
