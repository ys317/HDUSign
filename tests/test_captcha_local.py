"""验证码本地解题链与大模型兜底的可达性、可观测性契约（无浏览器、无网络）。"""
from __future__ import annotations

import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

import requests

from hdusign import captcha_local as cl


def _output(printed) -> str:
    return " ".join(str(call.args[0]) for call in printed.call_args_list)


class SolverConfigTests(unittest.TestCase):
    def test_solver_config_is_read_from_the_account_data_root(self):
        # 多账号/打包运行时账号配置在 HDUSIGN_ACCOUNT_ROOT 下，而不是安装目录。
        with tempfile.TemporaryDirectory() as root:
            Path(root, "config.yaml").write_text(
                "auto_sign:\n  captcha_solver:\n    enabled: true\n"
                "    api_key: fixture-key\n    model: fixture-model\n",
                encoding="utf-8")
            with patch.dict(os.environ, {"HDUSIGN_ACCOUNT_ROOT": root}):
                solver = cl._load_solver_config()
        self.assertEqual(solver, {"enabled": True, "api_key": "fixture-key",
                                  "model": "fixture-model"})

    def test_missing_config_is_reported_instead_of_silently_disabled(self):
        with tempfile.TemporaryDirectory() as root:
            with patch.dict(os.environ, {"HDUSIGN_ACCOUNT_ROOT": root}), \
                    patch("builtins.print") as printed:
                self.assertEqual(cl._load_solver_config(), {})
        self.assertIn("兜底配置不存在", _output(printed))


class VisionFallbackTests(unittest.TestCase):
    def setUp(self):
        self.addCleanup(setattr, cl, "_VISION_FAILURES", 0)
        self.addCleanup(setattr, cl, "_VISION_DISABLED_UNTIL", 0.0)
        cl._VISION_FAILURES = 0
        cl._VISION_DISABLED_UNTIL = 0.0

    @staticmethod
    def solver(**overrides):
        cfg = {"enabled": True, "api_key": "fixture-key", "model": "fixture-model",
               "timeout_seconds": 5}
        cfg.update(overrides)
        return cfg

    def test_disabled_or_missing_key_short_circuits_with_a_reason(self):
        cases = ((self.solver(enabled=False), "未启用"),
                 (self.solver(api_key=""), "缺少 api_key"))
        for cfg, needle in cases:
            with self.subTest(needle=needle), \
                    patch.object(cl, "_load_solver_config", return_value=cfg), \
                    patch("requests.post") as post, patch("builtins.print") as printed:
                self.assertIsNone(cl._vision_gap_ratio(b"png"))
            post.assert_not_called()
            self.assertIn(needle, _output(printed))

    def test_success_returns_ratio_and_resets_the_breaker(self):
        response = Mock(status_code=200)
        response.json.return_value = {"choices": [{"message": {"content": "0.42"}}]}
        with patch.object(cl, "_load_solver_config", return_value=self.solver()), \
                patch("requests.post", return_value=response) as post:
            self.assertAlmostEqual(cl._vision_gap_ratio(b"png"), 0.42)
        post.assert_called_once()
        self.assertEqual(cl._VISION_FAILURES, 0)

    def test_http_error_is_logged_and_counted(self):
        response = Mock(status_code=500)
        with patch.object(cl, "_load_solver_config", return_value=self.solver()), \
                patch("requests.post", return_value=response), patch("builtins.print") as printed:
            self.assertIsNone(cl._vision_gap_ratio(b"png"))
        self.assertEqual(cl._VISION_FAILURES, 1)
        self.assertIn("HTTP 500", _output(printed))

    def test_timeout_is_downgraded_to_none_instead_of_raising(self):
        with patch.object(cl, "_load_solver_config", return_value=self.solver()), \
                patch("requests.post", side_effect=requests.Timeout("slow")):
            self.assertIsNone(cl._vision_gap_ratio(b"png"))
        self.assertEqual(cl._VISION_FAILURES, 1)

    def test_consecutive_failures_trip_the_breaker(self):
        response = Mock(status_code=503)
        with patch.object(cl, "_load_solver_config", return_value=self.solver()), \
                patch("requests.post", return_value=response) as post:
            for _ in range(cl._VISION_MAX_FAILURES):
                self.assertIsNone(cl._vision_gap_ratio(b"png"))
            self.assertGreater(cl._VISION_DISABLED_UNTIL, 0)
            self.assertIsNone(cl._vision_gap_ratio(b"png"))
        self.assertEqual(post.call_count, cl._VISION_MAX_FAILURES)

    def test_iframe_captcha_skips_the_llm_instead_of_sending_a_wrong_crop(self):
        frame = Mock()
        frame.parent_frame = Mock()
        with patch.object(cl, "_vision_gap_ratio") as vision, patch("builtins.print") as printed:
            self.assertIsNone(cl._vision_gap_ratio_for(
                Mock(), frame, {"x": 0, "y": 0, "w": 100, "h": 50}))
        vision.assert_not_called()
        self.assertIn("iframe", _output(printed))

    def test_background_is_cropped_before_the_llm_sees_it(self):
        page = Mock()
        page.screenshot.return_value = b"PNGDATA"
        main = Mock()
        main.parent_frame = None
        track = {"x": 10, "y": 20, "w": 300, "h": 120}
        with patch.object(cl, "_vision_gap_ratio", return_value=0.5) as vision:
            self.assertEqual(cl._vision_gap_ratio_for(page, main, track), 0.5)
        vision.assert_called_once_with(b"PNGDATA")
        self.assertEqual(page.screenshot.call_args.kwargs["clip"],
                         {"x": 10, "y": 20, "width": 300, "height": 120})


class ChainReachabilityTests(unittest.TestCase):
    def test_try_solve_is_inert_when_no_captcha_is_visible(self):
        with patch.object(cl, "page_is_visible", return_value=False), \
                patch.object(cl, "solve_slider") as slider:
            self.assertFalse(cl.try_solve(Mock()))
        slider.assert_not_called()

    def test_missing_slider_is_logged_before_handing_over(self):
        page = Mock()
        with patch.object(cl, "_probe_slider", return_value=(None, None)), \
                patch.object(cl, "_SLIDER_RENDER_WAIT", 0.0), \
                patch("builtins.print") as printed:
            self.assertFalse(cl.solve_slider(page))
        self.assertIn("未检测到滑块控件", _output(printed))

    def test_point_click_without_local_ocr_reports_that_there_is_no_fallback(self):
        page = Mock()
        locator = Mock()
        locator.locator.return_value = locator
        locator.bounding_box.return_value = {"x": 0, "y": 0, "width": 200, "height": 150}
        locator.inner_text.return_value = "请依次点击：甲乙丙"
        locator.count.return_value = 1
        page.locator.return_value.filter.return_value.first = locator
        wrapper = Mock()
        locator.locator.return_value = wrapper
        wrapper.bounding_box.return_value = {"x": 0, "y": 0, "width": 200, "height": 150}
        image = Mock()
        image.is_visible.return_value = True
        image.bounding_box.return_value = {"x": 0, "y": 0, "width": 200, "height": 150}
        image.screenshot.return_value = b"PNG"
        wrapper.locator.return_value.all.return_value = [image]
        with patch.object(cl, "_ocr_points", return_value=[]), patch("builtins.print") as printed:
            self.assertFalse(cl.solve_point_click(page))
        self.assertIn("无大模型兜底", _output(printed))


if __name__ == "__main__":
    unittest.main()
