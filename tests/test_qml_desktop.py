"""Render the actual QML and exercise input with isolated demo services."""
from pathlib import Path
from dataclasses import replace
import tempfile
import unittest
from unittest.mock import patch
import shutil
import sys

import shiboken6
from PySide6.QtCore import QObject, QPointF, Qt, qInstallMessageHandler
from PySide6.QtGui import QGuiApplication
from PySide6.QtTest import QTest

from hdusign.demo import DemoController, prepare_demo
from hdusign.qt_app import create_engine

APP = QGuiApplication.instance() or QGuiApplication([])
APP.setQuitOnLastWindowClosed(False)


class QmlDesktopTests(unittest.TestCase):
    def test_frozen_full_and_incremental_packages_load_their_bundled_qml(self):
        from hdusign import __version__
        source = Path(__file__).resolve().parents[1] / 'hdusign' / 'qml'
        for layout in ('hdusign/qml', 'qml-' + __version__):
            with self.subTest(layout=layout), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                shutil.copytree(source, root / layout)
                with patch('hdusign.qt_app.resource_root', return_value=root), \
                        patch.object(sys, 'frozen', True, create=True):
                    engine, window = create_engine(self.c, APP)
                try:
                    QTest.qWait(50)
                    self.assertIsNotNone(window.findChild(QObject, 'pageTitle'))
                finally:
                    window.setVisible(False)
                    shiboken6.delete(engine)

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        prepare_demo(self.root)
        self.c = DemoController(self.root)
        self.c._clock.stop()
        self.messages = []
        self.old_handler = qInstallMessageHandler(lambda kind, context, msg: self.messages.append(msg))
        self.engine, self.window = create_engine(self.c, APP)
        QTest.qWait(100)

    def tearDown(self):
        self.c.shutdown()
        if self.c.worker:
            self.c.worker.join(2)
        shiboken6.delete(self.engine)
        shiboken6.delete(self.c)
        self.tmp.cleanup()
        qInstallMessageHandler(self.old_handler)
        self.assertEqual(self.messages, [])

    def item(self, name):
        item = self.window.findChild(QObject, name)
        if item is None:
            # Repeater delegates belong to the visual tree, not necessarily
            # the QObject parent tree searched by findChild.
            pending = [self.window.contentItem()]
            while pending:
                node = pending.pop()
                if node.objectName() == name:
                    item = node
                    break
                pending.extend(node.childItems())
        self.assertIsNotNone(item, name)
        return item

    def click(self, name):
        # Complete the layout pass after a resize or model update before hit testing.
        QTest.qWait(32)
        item = self.item(name)
        pos = item.mapToScene(QPointF(item.width() / 2, item.height() / 2)).toPoint()
        QTest.mouseClick(self.window, Qt.MouseButton.LeftButton, Qt.KeyboardModifier.NoModifier, pos)
        QTest.qWait(50)

    def test_profile_avatar_stays_accessible_in_collapsed_sidebar(self):
        avatar = self.item('profileAvatar')
        self.assertEqual(self.item('profileName').property('text'), self.c._form['username'])
        self.assertFalse(avatar.property('monitoring'))
        self.c.populate_monitor()
        self.click('focusButton')
        self.assertTrue(avatar.property('monitoring'))
        self.assertTrue(avatar.isVisible())
        self.assertFalse(self.item('profileName').isVisible())
        self.assertLessEqual(avatar.x() + avatar.width(), self.item('profileButton').width())
        self.click('profileButton')
        self.assertFalse(self.window.property('collapsed'))
        self.assertTrue(self.window.property('settingsVisible'))
        self.assertTrue(self.item('field_username').isVisible())

    def test_quote_is_content_height_and_clamps_document_width(self):
        self.c.populate_monitor()
        QTest.qWait(30)
        quote, transcript = self.item('quoteBlock'), self.item('transcript')
        self.assertAlmostEqual(quote.height(), max(28, transcript.property('contentHeight')) + 8)
        initial = quote.height()
        self.c.consume(['[ASR 00:00:00] ' + '这是一段很长的课堂转写。' * 60])
        QTest.qWait(30)
        self.assertGreater(quote.height(), initial * 3)
        self.c.consume(['[ASR 00:00:01] 简短转写。'])
        QTest.qWait(30)
        self.assertAlmostEqual(quote.height(), initial)
        for width in (960, 1400, 1500):
            self.window.setWidth(width)
            QTest.qWait(40)
            self.assertLessEqual(self.item('document').width(), 1120)
            if width == 1400:
                self.assertGreater(self.item('document').width(), 760)
            card, button = self.item('codeCard'), self.item('copyButton')
            self.assertLess(button.mapToItem(card, QPointF(button.width(), 0)).x(), card.width())

    def test_long_preview_shows_latest_words_and_final_is_plain_text(self):
        self.c.populate_monitor()
        preview = '课堂实时转写' * 100 + '<最新内容>'
        self.c.consume(['…识别中: ' + preview])
        QTest.qWait(30)
        quote, transcript = self.item('quoteBlock'), self.item('transcript')
        self.assertLess(transcript.y(), 0)
        self.assertAlmostEqual(transcript.y() + transcript.height(), quote.height() - 4)
        self.assertEqual(self.item('transcriptPhase').property('text'), '识别中')
        self.c.consume(['[ASR 01:00:00] ' + preview])
        QTest.qWait(30)
        self.assertEqual(transcript.property('text'), preview)
        self.assertEqual(self.item('transcriptPhase').property('text'), '已定稿')
        self.assertAlmostEqual(transcript.y(), 4)
        self.click('themeButton')
        self.assertFalse(self.window.property('glassDark'))

    def test_notes_are_the_only_classroom_even_with_legacy_sound_preference(self):
        import yaml
        legacy = self.root / "legacy"
        legacy.mkdir()
        prepare_demo(legacy)
        config = legacy / "config.yaml"
        data = yaml.safe_load(config.read_text(encoding="utf-8"))
        data["ui"]["classroom_view"] = "sound"
        config.write_text(yaml.safe_dump(data, allow_unicode=True), encoding="utf-8")
        controller = DemoController(legacy)
        controller._clock.stop()
        engine, window = create_engine(controller, APP)
        try:
            QTest.qWait(80)
            self.assertTrue(window.findChild(QObject, "courseList").isVisible())
            self.assertTrue(window.findChild(QObject, "speechPanel").isVisible())
            self.assertTrue(window.findChild(QObject, "audioTrace").width() < 220)
            pending = [window.contentItem()]
            while pending:
                node = pending.pop()
                self.assertNotIn(node.objectName(), ("soundView", "notesView", "showLibrary"))
                pending.extend(node.childItems())
        finally:
            controller.shutdown()
            shiboken6.delete(engine)
            shiboken6.delete(controller)

    def test_notes_context_and_navigation_during_listening(self):
        self.c.populate_monitor()
        self.assertTrue(self.item("courseList").isVisible())
        self.c.consume(["[ASR 10:00:01] 第一段", "…识别中: 第", "…识别中: 第二"])
        self.assertTrue(self.item("previousTranscript").isVisible())
        self.assertEqual(self.item("previousTranscript").property("text"), "第一段")
        self.c.consume(["[ASR 10:00:02] 第二段", "[ASR 10:00:03] 第三段"])
        self.assertEqual(self.item("previousTranscript").property("text"), "第二段")
        self.click("navSettings")
        self.click("navLive")
        button = self.item("monitorButton")
        self.assertTrue(button.isVisible())
        self.assertTrue(self.window.contentItem().boundingRect().contains(button.mapRectToScene(button.boundingRect())))
        self.c.selectCourse(self.c.course_model.items[1]["url"])
        self.assertEqual(self.item("previousTranscript").property("text"), "")

    def test_audio_trace_clears_when_switching_away_from_monitor(self):
        self.c.services.levels = bytes([91]) * 160
        self.c.populate_monitor()
        QTest.qWait(120)
        trace = self.item("audioTrace")
        self.assertEqual(trace.property("levels"), self.c.services.levels.hex())
        self.c._publish(monitoring=False)
        QTest.qWait(70)
        self.assertEqual(trace.property("levels"), "")

    def test_live_panels_and_time_track_fit_compact_window(self):
        self.window.resize(960, 600)
        self.c.populate_monitor()
        QTest.qWait(60)
        hero = self.item('statusRow')
        self.assertTrue(hero.property('timed'))
        self.assertAlmostEqual(hero.property('progress'), 600 / 2700, delta=.01)
        self.assertEqual(self.item('courseTimer').property('text'), '00:02:18')
        speech, code = self.item('speechPanel'), self.item('codeCard')
        self.assertAlmostEqual(speech.width(), hero.width())
        self.assertAlmostEqual(code.width(), speech.width())
        self.assertLessEqual(speech.y() + speech.height(), code.y())
        self.assertLess(self.item('activityToggle').mapToScene(QPointF(0, 46)).y(), 600)
        before = self.item('transcript').height()
        for _ in range(8):
            self.click('fontLarger')
        self.assertFalse(self.item('fontLarger').isEnabled())
        self.assertGreater(self.item('transcript').height(), before)
        self.click('fontSmaller')
        self.assertTrue(self.item('fontLarger').isEnabled())
        self.click('copyTranscript')
        self.assertEqual(APP.clipboard().text(), self.c.state.value('transcript'))
        self.c.selectCourse(self.c.course_model.items[1]['url'])
        self.assertEqual(hero.property('progress'), 0)
        self.assertFalse(self.item('copyTranscript').isEnabled())

    def test_settings_section_bar_stays_accessible_after_jump(self):
        self.click('navSettings')
        settings = self.item('settingsPage')
        self.click('jumpSection3')
        self.assertTrue(self.item('jumpSection3').property('selected'))
        self.assertGreater(settings.property('contentY'), 300)
        self.click('jumpSection6')
        self.assertTrue(self.item('jumpSection6').property('selected'))
        self.click('jumpSection0')
        self.assertAlmostEqual(settings.property('contentY'), 0)

    def test_theme_copy_focus_and_activity_toggle_receive_mouse_input(self):
        self.c.populate_monitor()
        self.click('copyButton')
        self.assertEqual(APP.clipboard().text(), '2330')
        self.assertTrue(self.c._state['copied'])
        self.assertIsNone(self.window.findChild(QObject, 'logList'))
        self.click('activityToggle')
        self.assertTrue(self.window.property('activityExpanded'))
        self.assertIsNotNone(self.item('logList'))
        scroll = self.item('documentScroll')
        scroll.setProperty('contentY', scroll.property('contentHeight') - scroll.property('height'))
        QTest.qWait(50)
        follow = self.item('followToggle')
        self.assertTrue(follow.property('checked'))
        self.click('followToggle')
        self.assertFalse(self.window.property('followLogs'))
        self.assertFalse(follow.property('checked'))
        self.click('activityToggle')
        self.assertFalse(self.window.property('activityExpanded'))
        self.assertIsNone(self.window.findChild(QObject, 'logList'))
        self.click('focusButton')
        self.assertTrue(self.window.property('collapsed'))
        self.c.toggleTheme()
        QTest.qWait(30)
        appearance = self.engine.rootContext().contextProperty('appearance')
        self.assertFalse(self.window.property('glassDark'))
        if appearance and appearance.active:
            self.assertEqual(self.window.color().alpha(), 0)
        else:
            self.assertEqual(self.window.color().name(), '#ffffff')
        self.assertFalse(self.window.grabWindow().isNull())

    def test_text_entry_survives_timer_and_transcript_updates(self):
        self.click('navSettings')
        field = self.item('field_username')
        self.click('field_username')
        QTest.keyClick(self.window, Qt.Key.Key_A, Qt.KeyboardModifier.ControlModifier)
        for character in '12345':
            QTest.keyClick(self.window, ord(character))
        before = field.property('cursorPosition')
        self.c._publish(elapsed='00:00:41', transcript='新的转写')
        QTest.qWait(20)
        self.assertEqual(field.property('text'), '12345')
        self.assertEqual(field.property('cursorPosition'), before)
        self.assertEqual(self.c._form['username'], '12345')

    def test_invalid_field_is_scrolled_into_view(self):
        self.c.setField('webhook', 'invalid')
        self.c.runAction('webhook')
        QTest.qWait(80)
        field = self.item('field_webhook')
        self.assertTrue(self.window.property('settingsVisible'))
        self.assertTrue(field.hasActiveFocus())
        top = field.mapToScene(QPointF()).y()
        self.assertGreater(top, 160)
        self.assertLess(top + field.height(), self.window.height() - 80)

    def test_settings_is_a_workspace_page_with_existing_actions(self):
        self.click('navSettings')
        settings = self.item('settingsPage')
        self.assertTrue(settings.isVisible())
        self.assertFalse(self.item('documentScroll').isVisible())
        self.assertEqual(self.item('pageBreadcrumb').property('text'), '设置')
        self.assertGreater(settings.width(), 700)
        self.assertTrue(self.item('field_username').isVisible())
        for name in ('field_password', 'field_url', 'field_latitude', 'field_longitude',
                     'field_rules', 'field_webhook'):
            self.assertIsNotNone(self.item(name), name)
        for name in ('autoSignToggle', 'locateButton', 'signinButton'):
            self.assertIsNotNone(self.window.findChild(QObject, name))
        self.assertTrue(self.item('liveAudioToggle').isVisible())
        self.assertFalse(self.item('liveAudioOnlyNotice').isVisible())
        self.assertIsNotNone(self.item('navLive'))
        self.assertIsNotNone(self.item('monitorButton'))

    def test_global_glass_slider_previews_and_saves_separately_from_account(self):
        from hdusign.appearance import Appearance
        self.click('navSettings')
        settings = self.item('settingsPage')
        settings.setProperty('contentY', max(0, settings.property('contentHeight') - settings.height()))
        QTest.qWait(30)
        appearance = self.engine.rootContext().contextProperty('appearance')
        account_before = self.c.config_path.read_bytes()
        slider = self.item('glassSlider_transparency')
        pos = slider.mapToScene(QPointF(slider.width() * .8, slider.height() / 2)).toPoint()
        QTest.mouseClick(self.window, Qt.LeftButton, Qt.NoModifier, pos)
        QTest.qWait(30)
        self.assertGreater(appearance.values.value('transparency'), 70)
        self.assertTrue(appearance.dirty)
        self.click('saveGlassButton')
        restored = Appearance(self.root)
        self.assertEqual(restored.values.value('transparency'), appearance.values.value('transparency'))
        self.assertFalse(appearance.dirty)
        self.assertEqual(self.c.config_path.read_bytes(), account_before)

    def test_course_page_title_and_breadcrumb_follow_selection(self):
        self.assertEqual(self.window.property('title'), '')
        self.assertEqual(self.item('pageBreadcrumb').property('text'), '计算机网络')
        self.assertEqual(self.item('pageTitle').property('text'), '计算机网络')
        self.assertEqual(self.item('courseLibraryHeading').property('text'), '课程库')
        self.assertIn('王老师', self.item('pageSubtitle').property('text'))
        self.assertIsNone(self.window.findChild(QObject, 'accountMenu'))
        self.c.selectCourse(self.c.course_model.items[1]['url'])
        QTest.qWait(30)
        self.assertEqual(self.item('pageTitle').property('text'), '数据库原理')
        self.assertEqual(self.item('pageBreadcrumb').property('text'), '数据库原理')
        self.assertIn('李老师', self.item('pageSubtitle').property('text'))
        self.assertEqual(self.item('monitorButton').property('text'), '预约直播')
        self.c.setField('live', False)
        QTest.qWait(30)
        self.assertEqual(self.item('pageTitle').property('text'), '电脑声音')

    def test_settings_and_course_page_share_alignment_at_supported_widths(self):
        self.c.set_courses([replace(self.c._courses[0], title='计算机网络与分布式系统：课程实验及教学研讨')])
        for width in (960, 1180, 1500):
            self.window.setWidth(width)
            self.click('navSettings')
            settings = self.item('settingsDocument')
            course = self.item('document')
            self.assertAlmostEqual(settings.width(), course.width())
            self.assertAlmostEqual(settings.mapToScene(QPointF()).x(), course.mapToScene(QPointF()).x())
            self.click('navLive')
            self.assertLess(self.item('courseList').property('contentHeight'), 100)
            button = self.item('monitorButton')
            title = self.item('pageTitle')
            title_rect = title.mapRectToScene(title.boundingRect())
            button_rect = button.mapRectToScene(button.boundingRect())
            self.assertFalse(title_rect.intersects(button_rect))
            self.assertTrue(button.isVisible())
            self.assertLessEqual(button.mapToScene(QPointF(button.width(), 0)).x(), self.window.width() - 24)

    def test_empty_courses_and_failed_load_show_distinct_recoverable_states(self):
        self.c.setField('url', '')
        self.c.set_courses([])
        QTest.qWait(30)
        self.assertEqual(self.item('courseNoticeTitle').property('text'), '今明暂无直播课程')
        self.assertFalse(self.item('monitorButton').isEnabled())
        self.assertEqual(self.item('codeValue').property('text'), '等待识别')
        self.assertFalse(self.item('copyButton').isEnabled())
        self.c._publish(courseLoadState='error', courseError='课程暂时不可用')
        QTest.qWait(50)
        self.assertEqual(self.item('courseNoticeTitle').property('text'), '课程加载失败')
        self.click('retryCoursesButton')
        for _ in range(150):
            if not self.c._task:
                break
            QTest.qWait(20)
        self.assertEqual(self.c._state['courseLoadState'], 'ready')
        self.assertEqual(self.c._state['courseError'], '')
        self.assertEqual(self.item('courseNoticeTitle').property('text'), '选择一节课程')

    def test_stop_action_remains_reachable_from_settings(self):
        self.click('monitorButton')
        self.click('navSettings')
        self.assertTrue(self.item('ongoingAction').isVisible())
        self.click('ongoingAction')
        for _ in range(150):
            if not self.c._task:
                break
            QTest.qWait(20)
        self.assertFalse(self.c._state['monitoring'])
        self.assertFalse(self.item('ongoingAction').isVisible())

    def test_monitor_stop_and_close_complete_without_blocking_window(self):
        self.click('monitorButton')
        self.assertEqual(self.c._task, 'monitor')
        self.assertTrue(self.c._state['monitoring'])
        self.assertFalse(self.window.close())
        for _ in range(150):
            if not self.c._task:
                break
            QTest.qWait(20)
        self.assertFalse(self.c._task)
        self.assertFalse(self.window.isVisible())


if __name__ == '__main__':
    unittest.main()
