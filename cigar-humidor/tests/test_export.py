"""Synthetic checks: no Sheets credentials, inventory or network required."""

import runpy
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

MODULE = runpy.run_path(
    str(Path(__file__).resolve().parents[1] / "src/bin/humidor-report-export-data.py")
)
parse = MODULE["parse"]
headers = MODULE["HEADERS"]
cigars, packs, sensor = (MODULE[k] for k in ("INVENTORY", "PACKS", "SENSOR"))
item = ["2024-01-01", "Example", "Demo"]
reading = ["2024-11-03 1:00:00", 70, 71.5, "Meter"]


class SnapshotTests(unittest.TestCase):
    def test_valid(self) -> None:
        """Check repeats and blank rows.

        Args:
            None.
        Returns:
            None; assertions check output.
        Example:
            Run with unittest discovery.
        """
        result = parse(cigars, [headers[cigars], item, [], item])
        self.assertEqual(len(result), 2)
        self.assertEqual(result[0]["notes"], "")
        result = parse(sensor, [headers[sensor], reading, reading])
        self.assertEqual(len(result), 2)
        self.assertEqual(
            result[0],
            {
                "date": "2024-11-03",
                "time": "01:00:00",
                "rh": "70",
                "temperatureF": "71.5",
                "notes": "",
            },
        )
        self.assertEqual(
            parse(packs, [headers[packs], ["2024-01-01"]])[0]["packCount"], ""
        )

    def test_reject(self) -> None:
        """Exercise corrupt ranges and incomplete rows.

        Args:
            None.
        Returns:
            None; expects validation errors.
        Example:
            Run with unittest discovery.
        """
        for source, raw in [
            (sensor, None),
            (sensor, []),
            (sensor, [headers[sensor]]),
            (cigars, [headers[packs], item]),
            (cigars, [headers[cigars], item[:2]]),
            (cigars, [headers[cigars], ["2024-02-31", "A", "B"]]),
            (packs, [headers[packs], ["2024-01-01", "72% RH", "2"]]),
            (packs, [headers[packs], ["2024-01-01", "", "72", "0"]]),
        ]:
            with self.subTest(source=source, raw=raw), self.assertRaises(ValueError):
                parse(source, raw)
        for index, bad in [
            (0, "2024-03-01"),
            (1, "NaN"),
            (1, "101"),
            (1, ""),
            (2, "inf"),
            (3, ""),
        ]:
            row = reading.copy()
            row[index] = bad
            with self.subTest(index=index, bad=bad), self.assertRaises(ValueError):
                parse(sensor, [headers[sensor], row])

    def test_preserve_output(self) -> None:
        """Ensure a malformed last range cannot replace a valid snapshot.

        Args:
            None.
        Returns:
            None; checks file and request count.
        Example:
            Run with unittest discovery.
        """
        with TemporaryDirectory() as temp:
            path = Path(temp) / "snapshot.json"
            path.write_text("previous")
            with (
                patch("sys.argv", ["export", str(path), "log", "sensor", "account"]),
                patch("subprocess.run") as run,
                patch("sys.stderr"),
            ):
                import json

                run.side_effect = [
                    type("Result", (), {"stdout": json.dumps(rows)})
                    for rows in [
                        [headers[cigars], item],
                        [headers[packs], ["2024-01-01"]],
                        [],
                    ]
                ]
                self.assertEqual(MODULE["main"](), 1)
                self.assertEqual(run.call_count, 3)
                self.assertEqual(path.read_text(), "previous")
