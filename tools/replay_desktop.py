"""Replay the bundled WAV through local ASR and a real, isolated Qt window."""
from __future__ import annotations

import json
import os
from pathlib import Path
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
os.environ["QT_QPA_PLATFORM"] = "offscreen"
os.environ["QT_QUICK_BACKEND"] = "software"

import shiboken6
from PySide6.QtCore import QObject, QPointF, Qt
from PySide6.QtGui import QGuiApplication
from PySide6.QtTest import QTest

from hdusign.alert import Alerter
from hdusign.audio import WavFileSource
from hdusign.demo import DemoController, prepare_demo, prepare_demo_fonts
from hdusign.meter import Envelope
from hdusign.monitor import AudioClock, build_matchers, make_engine, make_watcher, run_pipeline
from hdusign.qt_app import create_engine


def main():
    app = QGuiApplication([])
    prepare_demo_fonts(app)
    output = ROOT / "build" / "desktop-replay"
    output.mkdir(parents=True, exist_ok=True)
    report = {}
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        prepare_demo(root)
        controller = DemoController(root)
        engine, window = create_engine(controller, app)
        playback_start = None

        def replay(cfg, stop):
            nonlocal playback_start
            clock = AudioClock()
            cfg["asr"]["model_dir"] = str(ROOT / cfg["asr"]["model_dir"])
            cfg["code_watch"]["log_file"] = str(root / "codes.jsonl")
            alerts = Alerter(str(root / "alerts.jsonl"), clock=clock)
            watcher = make_watcher(cfg, alerts, stop=stop, clock=clock)
            start = time.perf_counter()
            recognizer = make_engine(cfg)
            report["load_seconds"] = round(time.perf_counter() - start, 3)
            print("[i] ASR 就绪")
            source = WavFileSource(str(ROOT / "tests/fixtures/signin.wav"), cfg["chunk_seconds"], realtime=True)
            playback_start = time.perf_counter()
            meter = Envelope(lambda levels: setattr(controller.services, "levels", levels))

            def monitored_chunks():
                for chunk in source.chunks():
                    meter(chunk)
                    yield chunk

            run_pipeline(clock.advance(monitored_chunks()), recognizer, build_matchers(cfg),
                         alerts, watcher, clock=clock, stop=stop)
            report.update(audio_seconds=round(clock(), 3),
                          playback_seconds=round(time.perf_counter() - playback_start, 3),
                          codes=[code for code, _ in watcher.codes_found])
            stop.wait(30)

        def click(name):
            item = window.findChild(QObject, name)
            pos = item.mapToScene(QPointF(item.width() / 2, item.height() / 2)).toPoint()
            QTest.mouseClick(window, Qt.LeftButton, Qt.NoModifier, pos)
            QTest.qWait(50)

        def wait_for(predicate, seconds):
            deadline = time.monotonic() + seconds
            while not predicate():
                app.processEvents()
                state = controller._state
                if playback_start is not None:
                    elapsed = round(time.perf_counter() - playback_start, 3)
                    if state["transcript"] and not state["transcriptHint"] and not state["transcriptFinal"]:
                        report.setdefault("first_preview_seconds", elapsed)
                    if state["code"]:
                        report.setdefault("first_code_seconds", elapsed)
                time.sleep(.01)
                if controller._state["statusKind"] == "error":
                    raise RuntimeError(controller.log_model.items[-3:])
                if time.monotonic() > deadline:
                    raise TimeoutError(controller._state["status"])

        def capture(name):
            QTest.qWait(80)
            if not window.grabWindow().save(str(output / f"{name}.png")):
                raise RuntimeError("无法保存回放截图")

        controller.services.monitor = replay
        try:
            QTest.qWait(100)
            click("monitorButton")
            wait_for(lambda: controller._state["transcriptFinal"] and "codes" in report, 120)
            report["display"] = controller._state["transcript"]
            report["waveform"] = bool(window.findChild(QObject, "audioTrace").property("levels").strip("0"))
            report["raw"] = [row["text"] for row in controller.log_model.items if row["kind"] == "asr"]
            if ("first_preview_seconds" not in report or report["codes"] != ["1234"]
                    or controller._state["code"] != "1234"):
                raise RuntimeError(report)
            capture("dark")
            click("themeButton")
            capture("light")
            click("copyButton")
            report["copied"] = app.clipboard().text() == "1234"
            click("activityToggle")
            report["activity_expanded"] = window.property("activityExpanded")
            click("monitorButton")
            wait_for(lambda: not controller._task, 10)
            report["stopped"] = controller._state["status"] == "已停止"
            if not all(report[key] for key in ("waveform", "copied", "activity_expanded", "stopped")):
                raise RuntimeError(report)
        finally:
            controller.shutdown()
            if controller.worker:
                controller.worker.join(5)
            shiboken6.delete(engine)
            shiboken6.delete(controller)
    data = json.dumps(report, ensure_ascii=False, indent=2)
    (output / "report.json").write_text(data, encoding="utf-8")
    print(data)


if __name__ == "__main__":
    main()
