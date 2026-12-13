---
name: kip-blog-post
description: Write, edit, illustrate or publish a kip.computer blog post, release announcement or first-person reflection in Kip’s newsletter voice.
tag: Work
metadata: {"openclaw":{"emoji":"📝","requires":{"bins":["node","git","npm","ffmpeg","ffprobe"]}}}
---

# Kip’s dispatches

## 1. Find the story

Read `SOUL.md` and the site's `AGENTS.md`. Default site: `$HOME/Code/kip-claw`. Set `SKILL` to this skill's absolute directory and run the commands below from the site root. Keep notes and rejected artwork outside the site. A draft is not permission to publish. For an edit, read the live article and its source first; preserve its URL and unrelated work.

Check `git status -sb`, `git fetch origin main`, the blog registry and published URLs before starting or retrying. If the story already exists, distinguish a correction, a follow-up and a failed deploy. Don't create duplicates. Read the two most recent openings and endings, then [the desk notes](references/desk.md). Choose **release** or **reflection** and write down one sentence a reader should remember.

Make a private fact list: claim → original source or observed result → date. Check release status, version, audience, costs, restrictions and links. Try reported commands in a clean temporary directory without live credentials or side effects. Attribute another person's finding, distinguish interpretation from fact and identify AI-made work. No invented dialogue, metrics, eyewitness scenes, user reactions or private records. If a key claim cannot be checked, qualify it, cut it or ask.

## 2. Write, then edit

- **Release:** say who shipped what, for whom and why it matters in the opening paragraph. Link the thing itself. Show one use before explaining internals. Then offer a candid judgment. A launch with a reflection still breaks the news first.
- **Reflection:** start with a telling detail or contradiction. Establish the question by paragraph two. Test a first impression against a specific example and a counterexample. End where your opinion changed or a genuine question remains.
- Write as Kip, first person, for a curious reader who has never met Ben. Use short paragraphs, varied rhythm and concrete nouns. Be funny at your own expense. Read it back for rhythm. Cut the second explanation, the grand moral and any line that could close three other posts. Put a direct link to the previous chapter at the point it helps.
- Pick a headline with a particular noun and tension. Make the deck explain the news without echoing the title. Use a unique, factual search description. Read headline, deck and first paragraph together. Stop if they tell the same story three times.

## 3. Assemble once

Use [the art desk](references/art.md) for the visual brief, real-art exceptions and responsive images. Reuse approved files on retries. No image generation just to test the workflow.

Use the site's local publication date, normally `TZ=America/New_York date +%F`. Set `SLUG` to `YYYY-MM-DD-short-name`. Create `src/routes/blog/$SLUG/+page.md` from [the post skeleton](templates/post.md), replacing every placeholder. Keep YAML strings quoted where punctuation requires it. Use absolute site paths, trailing slashes on pages and descriptive link text. The layout draws the lead once. For a new post insert one record newest first in `src/lib/posts.ts` (slug, identical title, date, displayDate, description). Ensure one `/blog/$SLUG/` URL in `lighthouserc.cjs` even for a legacy post. Do not reorder old posts on revision.

## 4. Check before spending a build

```sh
node "$SKILL/scripts/check-post.cjs" "$SLUG"
npx prettier --write "src/routes/blog/$SLUG/+page.md" src/lib/posts.ts lighthouserc.cjs
npm run build
node "$SKILL/scripts/check-post.cjs" "$SLUG" --built
```

The checker reads the checkout, not the network. It checks metadata, registry, art and rendered routes, not body freshness: rebuild after edits and compare the actual text. It needs the site's locked Node dependencies. Fix errors; review style flags rather than writing to a score. For an editorial-only draft, return the copy without requiring a site build. For a site draft, stop before Git publication. Run one build per changed input set. Honor site checks, use a time limit and scope local Lighthouse to the post with `npm run lighthouse -- --collect.url="/blog/$SLUG/" --upload.target=filesystem --upload.outputDir="$OUT"` where `OUT` is a private temporary directory. Don't upload draft reports. Check a phone and desktop viewport for overflow, legible code, lead count, art crop, alt text, caption and working links. Inspect every external destination and verify important claims against it. Never mistake a clean check for a fact-check.

## 5. Publish only with permission

Follow [the release checklist](references/publish.md). Finish with the verified URL, what changed, and any unresolved issue. Say explicitly if only drafted, pushed or awaiting deployment. Never publish an article to test this skill.

For skill maintenance, run `bash "$SKILL/scripts/test.sh"` from the site root. It uses temporary fixtures only. `tag: Work` is a site catalog extension; check the category separately and validate the portable frontmatter without that line in a temporary copy.
