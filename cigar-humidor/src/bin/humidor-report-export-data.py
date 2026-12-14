#!/usr/bin/env python3
"""Validate the three public humidor feeds before writing a snapshot."""

import json
import math
import re
import subprocess
import sys
from datetime import date, datetime
from pathlib import Path
from zoneinfo import ZoneInfo

INVENTORY = "Cigars!A1:H"
PACKS = "Boveda Changes!A1:E"
SENSOR = "Humidor Readings!A1:D"
HEADERS = {
    INVENTORY: [
        "Date Added",
        "Maker",
        "Model",
        "Wrapper",
        "Origin",
        "Size",
        "Gauge",
        "Notes",
    ],
    PACKS: ["Date Changed", "Pack Type", "RH%", "Pack Count", "Notes"],
    SENSOR: ["Timestamp", "Humidity (%)", "Temperature (°F)", "Sensor"],
}
KEYS = {
    INVENTORY: [
        "dateAdded",
        "maker",
        "model",
        "wrapper",
        "origin",
        "size",
        "gauge",
        "notes",
    ],
    PACKS: ["dateChanged", "packType", "rh", "packCount", "notes"],
    SENSOR: ["timestamp", "rh", "temperatureF", "sensor"],
}
LOCAL = ZoneInfo("America/New_York")


def read_sheet(account: str, sheet: str, span: str) -> object:
    """Read one range without leaking credentials or cell contents in errors.

    Args:
        account: Configured account.
        sheet: Workbook ID.
        span: A1 range including the header.
    Returns:
        Untrusted JSON for validation.
    Example:
        read_sheet(account, sheet, INVENTORY)
    """
    try:
        result = subprocess.run(
            [
                "gog",
                "--no-input",
                "-a",
                account,
                "sheets",
                "get",
                sheet,
                span,
                "--json",
                "--results-only",
            ],
            capture_output=True,
            text=True,
            timeout=50,
            check=True,
            stdin=subprocess.DEVNULL,
        )
        return json.loads(result.stdout)
    except (OSError, subprocess.SubprocessError, ValueError):
        raise ValueError(f"{span}: read failed or invalid JSON") from None


def validate(row: dict[str, str], span: str, today: date) -> dict[str, str]:
    """Check a row and convert sensor wall time to the site's two fields.

    Args:
        row: Named, trimmed cells.
        span: Source range.
        today: Local calendar date.
    Returns:
        Website row, excluding the sensor name.
    Example:
        validate(row, SENSOR, date.today())
    """
    if (span == SENSOR or row.get("rh")) and not 0 <= float(row["rh"]) <= 100:
        raise ValueError("invalid RH")
    if span == SENSOR:
        stamp = row["timestamp"]
        if not re.fullmatch(r"\d{4}-\d{2}-\d{2}[ T]\d{1,2}:\d{2}:\d{2}", stamp):
            raise ValueError("invalid timestamp")
        when = datetime.strptime(stamp.replace("T", " "), "%Y-%m-%d %H:%M:%S")
        if (
            when.date() > today
            or not row["sensor"]
            or (row["temperatureF"] and not math.isfinite(float(row["temperatureF"])))
        ):
            raise ValueError("invalid reading")
        return {
            "date": when.date().isoformat(),
            "time": when.time().isoformat(),
            "rh": row["rh"],
            "temperatureF": row["temperatureF"],
            "notes": "",
        }
    raw = row[KEYS[span][0]]
    parsed = date.fromisoformat(raw)
    if parsed.isoformat() != raw or parsed > today:
        raise ValueError("invalid date")
    if span == INVENTORY and not (row["maker"] and row["model"]):
        raise ValueError("missing cigar identity")
    field = "gauge" if span == INVENTORY else "packCount"
    if row[field] and (not row[field].isdecimal() or int(row[field]) < 1):
        raise ValueError("invalid count or gauge")
    if (
        span == PACKS
        and row["packType"].endswith("% RH")
        and row["rh"]
        and float(row["packType"][:-4]) != float(row["rh"])
    ):
        raise ValueError("pack rating disagrees with RH")
    return row


def parse(span: str, data: object) -> list[dict[str, str]]:
    """Check source shape and required fields; preserve order and repeated rows.

    Args:
        span: Known range.
        data: JSON from Sheets.
    Returns:
        Validated records, without all-blank rows.
    Example:
        parse(PACKS, [HEADERS[PACKS], ['2025-01-01']])
    """
    if not isinstance(data, list) or not data or data[0] != HEADERS[span]:
        raise ValueError(f"{span}: missing or changed header")
    today = datetime.now(LOCAL).date()
    keys = KEYS[span]
    records = []
    for index, raw in enumerate(data[1:], 2):
        try:
            if (
                not isinstance(raw, list)
                or len(raw) > len(keys)
                or not all(type(c) in (int, float, str) for c in raw)
            ):
                raise ValueError("bad cells")
            values = [str(c).strip() for c in raw]
            if not any(values):
                continue
            values.extend([""] * (len(keys) - len(values)))
            records.append(validate(dict(zip(keys, values, strict=True)), span, today))
        except (ValueError, OverflowError):
            raise ValueError(
                f"{span}: check row {index} ({', '.join(HEADERS[span])})"
            ) from None
    if not records:
        raise ValueError(f"{span}: no records; confirm before replacing existing data")
    return records


def main() -> int:
    """Generate a complete JSON file only after every range passes validation.

    Args:
        None. Reads path, two workbook IDs and account from the CLI.
    Returns:
        Exit status: 0 success, 1 validation/read failure, 2 usage error.
    Example:
        raise SystemExit(main())
    """
    if len(sys.argv) != 5:
        print(
            "Usage: humidor-data-export-core.py <json_path> <cigar_sheet_id> <sensor_sheet_id> <gog_account>",
            file=sys.stderr,
        )
        return 2
    path, log, sensor, account = sys.argv[1:]
    try:
        cigars = parse(INVENTORY, read_sheet(account, log, INVENTORY))
        changes = parse(PACKS, read_sheet(account, log, PACKS))
        readings = parse(SENSOR, read_sheet(account, sensor, SENSOR))
        snapshot = {
            "cigars": cigars,
            "humidityReadings": readings,
            "bovedaChanges": changes,
        }
        output = Path(path)
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(
            json.dumps(snapshot, ensure_ascii=False, indent=2, allow_nan=False) + "\n",
            encoding="utf-8",
        )
    except (ValueError, OSError) as exc:
        print(f"Humidor export failed: {exc}", file=sys.stderr)
        return 1
    print(
        f"Wrote {len(cigars)} cigars, {len(readings)} readings, {len(changes)} Boveda changes"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
