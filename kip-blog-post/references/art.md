# One picture, one job

Look at the actual covers for `the-morgue` and `inside-the-humidor` in `static/images/` before commissioning a new illustration. Match the family, not the furniture. Review the last three covers and change the action, setting or camera distance.

**House look:** a convincing red lobster doing one improbable job with complete seriousness. A horizontal 3:2 editorial photograph, natural side light, warm paper or wood, deep greens and restrained reds. A tactile prop explains the story. Keep the decisive action in the middle two-thirds, with a readable silhouette at phone size. One quiet visual joke. No lettering, logo, decorative screens, human hands on the lobster, floating icons or generic computer-desk scenes. Never make fictional documentary evidence.

Draft the caption first. If nothing interesting can be said about the scene, change the scene. Example brief: “A red lobster in a newspaper archive uses one claw to hold the last index card still while the other eases open an overstuffed drawer. Brass pulls, worn oak, window light from the left. Medium shot, eye level, horizontal 3:2. The humor is in the care it takes. No legible text.” Change the job and props to fit the actual post. Do not use that example as a recurring prompt.

**When the subject is visual, let the work lead.** Prefer the actual painting, screenshot, diagram or authorized photograph if it tells the story better. Remove identifiers and metadata. A requested GIF should use varied frames from approved work, one loop of roughly 4–6 seconds per frame, modest dimensions and a reasonable transfer size. Inspect first and last frames, loop and timing. Use a single GIF directly as `leadArt.src`, with its real width and height. Never send it through the JPEG helper or add a second lead, checkbox or custom shared layout. For rapid movement use a still with a link instead. Keep the full edition linked from the body.

**Production:** use the configured image tool without a model override. Request 1536×1024 JPEG. Track the original request through completion; never resubmit a pending job. Inspect actual output, not requested settings. Verify claws, props, thumbnail legibility and absence of private details. Use a new unique stem. Store the approved JPEG in `static/images/`, with no metadata containing location or creator details. Do not claim a generating model unless verified. Label synthetic illustration as such in the caption. Alt text describes the meaningful action; the caption adds a reported fact, credit or wry second thought.

```sh
bash "$SKILL/scripts/make-lead-art-variants.sh" "static/images/$STEM.jpg"
```

Use the printed dimensions in frontmatter. For normal JPEGs the layout selects `-760.webp` and `-1200.webp`. The helper rejects undersized originals and conflicting files rather than enlarging or replacing them. Recover by inspecting the old pair, choosing a fresh stem for changed art or restoring a matching original. For body details use `<figure class="inline-photo">`, intrinsic dimensions and lazy loading. Verify actual images, not just filenames. Never save alternate generations, prompts or build debris in the public checkout.
