#!/usr/bin/env bash
# Render reviewed JPEGs only. Never replace an existing derivative.
set -euo pipefail
fail() { printf 'Lead art: %s\n' "$1" >&2; exit 1; }
[[ $# == 1 ]] || fail 'Usage: make-lead-art-variants.sh FILE.jpg'
[[ $1 == *.jpg && -f $1 && ! -L $1 ]] || fail 'Expected a regular .jpg file.'
for tool in ffmpeg ffprobe mktemp timeout; do command -v "$tool" >/dev/null || fail "Missing $tool"; done
quality=${LEAD_ART_WEBP_QUALITY:-82}
[[ $quality =~ ^([1-9][0-9]?|100)$ ]] || fail 'Quality must be 1–100.'
source_file=$(realpath -- "$1")
stem=${source_file%.jpg}
probe() {
    timeout 20 ffprobe -v error -protocol_whitelist file -select_streams v:0 -show_entries stream=codec_name,width,height -of csv=p=0 "$1"
}
info=$(probe "$source_file") || fail 'Cannot read JPEG.'
IFS=, read -r codec width height <<< "$info"
[[ $codec == mjpeg ]] || fail 'Input is not JPEG.'
((width >= 1200 && height > 0 && width * height <= 50000000)) || fail 'Use a JPEG at least 1200 px wide and at most 50 megapixels.'
work=$(mktemp -d -- "$(dirname -- "$source_file")/.lead-XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
for size in 760 1200; do
    target="$stem-$size.webp"
    [[ ! -L $target ]] || fail 'Symlink at destination.'
    if [[ -e $target ]]; then
        [[ -f $target && $target -nt $source_file ]] || fail 'Stale or conflicting output. Review before retrying.'
        candidate=$target
    else
        candidate="$work/$size.webp"
        timeout 75 ffmpeg -nostdin -v error -xerror -protocol_whitelist file -threads 1 -i "$source_file" \
            -map_metadata -1 -frames:v 1 -vf "scale=$size:-1:flags=lanczos" -threads 1 -c:v libwebp -quality "$quality" "$candidate"
    fi
    details=$(probe "$candidate") || fail 'Unreadable output.'
    expected=$(((height * size + width / 2) / width))
    [[ $details == "webp,$size,$expected" ]] || fail 'Unexpected WebP dimensions. Check orientation and originals.'
done
# Validate both before exposing either. An interrupted install can resume.
for size in 760 1200; do
    if [[ -f $work/$size.webp ]]; then
        ln -T -- "$work/$size.webp" "$stem-$size.webp"
        printf 'Created %s px WebP\n' "$size"
    else
        printf 'Reused %s px WebP; verify visual match\n' "$size"
    fi
done
printf '  width: %s\n  height: %s\n' "$width" "$height"
