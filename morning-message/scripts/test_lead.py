"""Offline tests for the morning lead. Never contact Chartbeat or send a draft."""

import subprocess
import unittest
from datetime import UTC, datetime
from pathlib import Path
from unittest.mock import patch

from click.testing import CliRunner
from lead import CHARTBEAT, main, news_time, story_line

STORY = "1. [1,234 readers] Oil [live] rises $5\n  https://www.reuters.com/a(b)/\n by someone"


class LeadTests(unittest.TestCase):
    """Protect the copy and the failure path."""

    def test_examples(self):
        """Keep both examples copy-ready and in the required order."""
        path = Path(__file__).resolve().parents[1] / "references/checks.md"
        samples = [
            p.splitlines() for p in path.read_text().split("\n\n") if p.startswith("☀️")
        ]
        self.assertEqual([len(lines) for lines in samples], [4, 5])
        for lines in samples:
            self.assertEqual(
                [line.split(" ")[0] for line in lines],
                ["☀️", "📰", "🗓️", "🪿", "🏃"][: len(lines)],
            )
            self.assertIn('["Example headline"](https://', lines[1])
            self.assertTrue(
                all(not line.split(" ", 1)[1].startswith(" ") for line in lines)
            )

    def test_clock(self):
        """Handle rollover, noon, midnight and the Eastern daylight-saving jump."""
        cases = [
            ("2026-01-01T04:59", "Wednesday, December 31. The news time is 11:59 p.m."),
            ("2026-01-01T05:00", "Thursday, January 1. The news time is 12:00 a.m."),
            ("2026-07-01T16:01", "Wednesday, July 1. The news time is 12:01 p.m."),
            ("2026-03-08T06:59", "Sunday, March 8. The news time is 1:59 a.m."),
            ("2026-03-08T07:00", "Sunday, March 8. The news time is 3:00 a.m."),
        ]
        for stamp, expected in cases:
            with self.subTest(stamp=stamp):
                self.assertEqual(
                    news_time(datetime.fromisoformat(stamp).replace(tzinfo=UTC)),
                    "It is " + expected,
                )

    def test_headline(self):
        """Quote and link only the first story and escape Markdown delimiters."""
        self.assertEqual(
            story_line(STORY + "\n2. [1 reader] Other\nhttps://reuters.com/b/"),
            r'📰 The top story on Chartbeat is ["Oil \[live\] rises $5"](https://www.reuters.com/a%28b%29/)',
        )

    def test_bad_links(self):
        """Reject missing, spoofed, root and unsafe links."""
        for url in (
            "",
            "https://reuters.com/",
            "https://reuters.com.evil.test/a",
            "https://reuters.com@evil.test/x",
            "http://reuters.com/a",
            "https://reuters.com/a b",
            "javascript:alert(1)",
        ):
            with self.subTest(url=url), self.assertRaises(ValueError):
                story_line("1. [1 reader] Test\n" + url)

    def test_empty_feed(self):
        """A successful exit can still mean there is no usable story."""
        for output in (
            "",
            "No pages returned.",
            STORY.replace("1.", "2."),
            STORY.replace("Oil [live] rises $5", "(no title)"),
        ):
            with self.assertRaises(ValueError):
                story_line(output)

    @patch("lead.subprocess.run")
    def test_fetch(self, run):
        """Require one filtered fetch and no byline or extra lines."""
        run.return_value.stdout = STORY
        result = CliRunner().invoke(main)
        self.assertEqual(result.exit_code, 0)
        self.assertEqual(len(result.output.splitlines()), 2)
        self.assertNotIn("someone", result.output)
        run.assert_called_once()
        self.assertEqual(run.call_args.args[0], [str(CHARTBEAT), "stories", "1"])
        self.assertEqual(run.call_args.kwargs["timeout"], 20)

    @patch("lead.subprocess.run")
    def test_failure(self, run):
        """Never expose raw errors or return partial draft text."""
        for error in (
            FileNotFoundError("sensitive"),
            subprocess.TimeoutExpired("sensitive", 20),
            subprocess.CalledProcessError(1, "sensitive"),
        ):
            run.side_effect = error
            result = CliRunner().invoke(main)
            self.assertEqual(result.exit_code, 1)
            self.assertNotIn("sensitive", result.output)
            self.assertNotIn("news time", result.output)
