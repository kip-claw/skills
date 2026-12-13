#!/usr/bin/env bash
# From the site root with locked site dependencies installed. No publish or network operations.
set -euo pipefail
scripts=$(cd "$(dirname "$0")" && pwd)
export NODE_PATH="$PWD/node_modules"
[[ -d $NODE_PATH/typescript && -d $NODE_PATH/js-yaml ]] || { echo 'Run from the site checkout after npm ci' >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
reject() {
    local expected=$1
    shift
    if "$@" >failure.log 2>&1; then echo "Unexpected success: $expected" >&2; exit 1; fi
    grep -Fq "$expected" failure.log || { cat failure.log >&2; exit 1; }
    echo "Rejected: $expected"
}
make_art() { bash "$scripts/make-lead-art-variants.sh" "$@"; }
post() { node "$scripts/check-post.cjs" "$@"; }
slug=2026-03-01-proof
page="src/routes/blog/$slug/+page.md"
mkdir -p static/images src/lib "$(dirname "$page")" "build/blog/$slug" build/images
ffmpeg -v error -f lavfi -i color=red:s=1200x800 -frames:v 1 -threads 1 static/images/test.jpg
ffmpeg -v error -f lavfi -i color=red:s=320x180 -frames:v 1 -threads 1 small.jpg
reject 'at least 1200' make_art small.jpg
reject 'regular .jpg' make_art missing.jpg
reject 'Quality' env LEAD_ART_WEBP_QUALITY=500 bash "$scripts/make-lead-art-variants.sh" static/images/test.jpg
ln -s missing static/images/test-1200.webp
reject 'Symlink' make_art static/images/test.jpg
[[ ! -e static/images/test-760.webp ]]
unlink static/images/test-1200.webp
make_art static/images/test.jpg
before=$(stat -c '%i:%y' static/images/test-760.webp)
make_art static/images/test.jpg
[[ $before == "$(stat -c '%i:%y' static/images/test-760.webp)" ]]
mv static/images/test-1200.webp previous.webp
make_art static/images/test.jpg
cmp previous.webp static/images/test-1200.webp
[[ $before == "$(stat -c '%i:%y' static/images/test-760.webp)" ]]
printf '%s\n' '---' 'title: A proof' 'deck: First impression' 'description: Test the press' "slug: $slug" "url: https://kip.computer/blog/$slug/" 'leadArt:' '  src: /images/test.jpg' '  width: 1200' '  height: 800' '  alt: A red field' '  caption: A proof sheet' '---' 'I pulled a proof.' > "$page"
record="{slug:'$slug', title:'A proof', date:'2026-03-01', displayDate:'March 1, 2026', description:'Test'}"
printf 'export const posts = [%s];\n' "$record" > src/lib/posts.ts
printf "'/blog/%s/'\n" "$slug" > lighthouserc.cjs
post "$slug"
reject 'Invalid calendar date' post 2026-02-30-test
reject 'Usage' post '../other'
reject 'Missing build' post "$slug" --built
cp static/images/* build/images/
printf '<link rel="canonical" href="https://kip.computer/blog/%s/"><figure class="lead-art"><picture><source srcset="/images/test-760.webp 760w, /images/test-1200.webp 1200w"><img src="/images/test.jpg"></picture></figure>' "$slug" > "build/blog/$slug/index.html"
printf '/blog/%s/' "$slug" > build/blog/index.html
printf 'https://kip.computer/blog/%s/' "$slug" > build/sitemap.xml
post "$slug" --built
printf '<a href="/missing/">bad</a>' >> "build/blog/$slug/index.html"
reject 'Broken internal' post "$slug" --built
printf 'export const posts = [%s,%s];\n' "$record" "$record" > src/lib/posts.ts
reject 'exactly one registry' post "$slug"
printf 'export const posts = [%s];\n' "$record" > src/lib/posts.ts
: > lighthouserc.cjs
reject 'one Lighthouse URL' post "$slug"
printf "'/blog/%s/'\n" "$slug" > lighthouserc.cjs
cp "$page" good.md
sed 's/width: 1200/width: 1234/' good.md > "$page"
reject 'dimensions mismatch' post "$slug"
sed '/  alt:/d' good.md > "$page"
reject 'alt or caption' post "$slug"
cp good.md "$page"
printf '\nTODO\n' >> "$page"
reject 'placeholder' post "$slug"
touch -d '2001-01-01' static/images/test-1200.webp
reject 'Stale or conflicting' make_art static/images/test.jpg
echo 'All blog fixture checks passed.'
