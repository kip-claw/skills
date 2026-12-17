"""Build fresh morning-message facts without reading calendar or personal data."""

import re
import subprocess
from datetime import datetime
from pathlib import Path
from urllib.parse import quote, urlsplit
from zoneinfo import ZoneInfo

import click

EASTERN = ZoneInfo("America/New_York")
CHARTBEAT = Path.home() / "bin/chartbeat-top-stories.sh"


def news_time(now: datetime) -> str:
    """Format the Eastern date and clock from one instant, including minutes."""
    local = now.astimezone(EASTERN)
    period = "a.m." if local.hour < 12 else "p.m."
    return (
        f"It is {local:%A, %B} {local.day}. "
        f"The news time is {local.hour % 12 or 12}:{local.minute:02d} {period}"
    )


def story_line(output: str) -> str:
    """Keep the first ranked headline paired with its own Reuters story link."""
    lines = output.strip().splitlines()
    first = (
        re.fullmatch(r"1\. \[[\d,]+ readers?\] (.+)", lines[0])
        if len(lines) >= 2
        else None
    )
    if not first or first[1].strip() in {"", "(no title)"}:
        raise ValueError("Missing top headline")
    url = lines[1].strip()
    parsed = urlsplit(url)
    if (
        parsed.scheme != "https"
        or parsed.netloc not in {"reuters.com", "www.reuters.com"}
        or not parsed.path.strip("/")
        or any(c.isspace() or c in "<>\\" or not c.isprintable() for c in url)
    ):
        raise ValueError("Invalid Reuters story link")
    title = re.sub(r"([\\\[\]*_<>~\x60])", r"\\\1", first[1].strip())
    link = quote(url, safe=":/?#%=&+;,@!$'~-")
    return f'📰 The top story on Chartbeat is ["{title}"]({link})'


@click.command()
def main() -> None:
    """Fetch one live story with a timeout and print only the two draft fragments."""
    try:
        result = subprocess.run(
            [str(CHARTBEAT), "stories", "1"],
            capture_output=True,
            check=True,
            timeout=20,
            encoding="utf-8",
        )
        story = story_line(result.stdout)
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        raise click.ClickException(
            "No verified Chartbeat story. Check the feed or request the headline and URL."
        ) from exc
    click.echo(news_time(datetime.now(EASTERN)))
    click.echo(story)


if __name__ == "__main__":
    main()
