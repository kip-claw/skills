#!/usr/bin/env node
// Read-only preflight. Parse site data without importing the site's application code.
const fs = require("node:fs");
const path = require("node:path");
const { createRequire } = require("node:module");
const { execFileSync } = require("node:child_process");
const site = createRequire(path.resolve("package.json"));
const check = (ok, message) => {
  if (!ok) throw new Error(message);
};
const text = (file) => {
  check(fs.existsSync(file), `Missing ${file}`);
  return fs.readFileSync(file, "utf8");
};
function probe(file) {
  check(
    fs.existsSync(file) && fs.lstatSync(file).isFile(),
    `Missing or unsafe image: ${file}`,
  );
  const result = execFileSync(
    "ffprobe",
    [
      "-v",
      "error",
      "-protocol_whitelist",
      "file",
      "-select_streams",
      "v:0",
      "-show_entries",
      "stream=codec_name,width,height",
      "-of",
      "json",
      file,
    ],
    { timeout: 15000, stdio: ["ignore", "pipe", "pipe"] },
  );
  return JSON.parse(result).streams[0];
}
function registry() {
  const ts = site("typescript");
  const file = "src/lib/posts.ts";
  const ast = ts.createSourceFile(file, text(file), ts.ScriptTarget.Latest);
  const list = ast.statements
    .filter(ts.isVariableStatement)
    .flatMap((s) => s.declarationList.declarations)
    .find((d) => d.name.text === "posts")?.initializer;
  check(
    !ast.parseDiagnostics.length && list && ts.isArrayLiteralExpression(list),
    "Cannot parse posts registry",
  );
  return list.elements.map((e) => {
    check(ts.isObjectLiteralExpression(e), "Expected a literal post record");
    return Object.fromEntries(
      e.properties.map((p) => {
        check(
          ts.isPropertyAssignment(p) && ts.isStringLiteralLike(p.initializer),
          "Expected string fields in posts registry",
        );
        return [p.name.text, p.initializer.text];
      }),
    );
  });
}
function main() {
  const [slug, mode, ...extra] = process.argv.slice(2);
  check(
    /^\d{4}-\d{2}-\d{2}-[a-z0-9]+(?:-[a-z0-9]+)*$/.test(slug) &&
      (!mode || mode === "--built") &&
      !extra.length,
    "Usage: node check-post.cjs YYYY-MM-DD-slug [--built]",
  );
  const date = slug.slice(0, 10);
  check(
    Number.isFinite(Date.parse(date)) &&
      new Date(date).toISOString().startsWith(date),
    "Invalid calendar date",
  );
  const route = `/blog/${slug}/`;
  const raw = text(`src/routes${route}+page.md`).replaceAll("\r\n", "\n");
  const match = raw.match(/^---\n([\s\S]*?)\n---\n([\s\S]*)$/);
  check(match && match[2].trim(), "Missing frontmatter or body");
  check(
    !/\b(REPLACE|TODO|FIXME|TK)\b/.test(raw),
    "Unresolved editorial placeholder",
  );
  const yaml = site("js-yaml");
  const meta = yaml.load(match[1], { schema: yaml.JSON_SCHEMA });
  const art = meta?.leadArt;
  for (const key of ["title", "description", "deck", "slug", "url"])
    check(
      typeof meta?.[key] === "string" && meta[key].trim(),
      `Missing ${key}`,
    );
  check(
    meta.slug === slug && meta.url === `https://kip.computer${route}`,
    "Canonical URL or slug mismatch",
  );
  const posts = registry();
  const hits = posts.filter((p) => p.slug === slug);
  check(hits.length === 1, "Expected exactly one registry entry");
  const [record] = hits;
  const display = new Intl.DateTimeFormat("en-US", {
    dateStyle: "long",
    timeZone: "UTC",
  }).format(new Date(date));
  check(
    record.date === date &&
      record.displayDate === display &&
      record.title === meta.title &&
      record.description?.trim(),
    "Registry date, title or description mismatch",
  );
  check(
    posts.every((p, i) => !i || posts[i - 1].date >= p.date),
    "Registry is not newest first",
  );
  check(
    text("lighthouserc.cjs").split(route).length === 2,
    "Expected one Lighthouse URL",
  );
  check(
    art &&
      ["alt", "caption", "src"].every(
        (k) => typeof art[k] === "string" && art[k].trim(),
      ),
    "Missing lead art, alt or caption",
  );
  check(
    /^\/images\/[a-zA-Z0-9_-]+(?:\/[a-zA-Z0-9_-]+)*\.(jpg|gif|webp|png)$/.test(
      art.src,
    ),
    "Use a local lead under /images/",
  );
  const file = `static${art.src}`;
  const im = probe(file);
  const type = path.extname(file).slice(1);
  check(
    im &&
      im.codec_name === (type === "jpg" ? "mjpeg" : type) &&
      im.width === art.width &&
      im.height === art.height,
    "Lead format or dimensions mismatch",
  );
  const assets = [art.src];
  if (type === "jpg")
    for (const size of [760, 1200]) {
      const src = art.src.replace(/\.jpg$/, `-${size}.webp`);
      const variant = probe(`static${src}`);
      const width = size === 760 ? 760 : (art.largeWidth ?? 1200);
      check(
        variant?.codec_name === "webp" &&
          variant.width === width &&
          Math.abs(variant.height - (im.height * width) / im.width) <= 1,
        `Invalid ${size} variant`,
      );
      assets.push(src);
    }
  const body = match[2];
  check(
    !body.includes(`src="${art.src}"`) && !body.includes(`](${art.src})`),
    "Lead appears again in article",
  );
  const prose = body.replace(/```[\s\S]*?```|<[^>]+>|\]\([^)]+\)/g, " ");
  const words =
    prose.match(/[\p{L}\p{N}]+(?:[’'-][\p{L}\p{N}]+)*/gu)?.length || 0;
  const flags = [];
  if (words > 700) flags.push("long read: check the payoff");
  if (
    /\b(plumbing|excited to announce|game.changer|invisible visible|delve into)\b/i.test(
      prose,
    )
  )
    flags.push("stock phrasing");
  if (prose.split(/\n\s*\n/).some((p) => p.trim().split(/\s+/).length > 95))
    flags.push("long paragraph");
  if (fs.statSync(file).size > 2500000)
    flags.push("large lead: check mobile transfer");
  if (mode) {
    const html = text(`build${route}index.html`);
    const figure =
      html.match(
        /<figure\b[^>]*class="[^"]*lead-art[^>]*>[\s\S]*?<\/figure>/,
      )?.[0] || "";
    check(
      html.includes(meta.url) &&
        figure.includes(`src="${art.src}"`) &&
        (figure.match(/<img\b/g) || []).length === 1,
      "Missing canonical or incorrect rendered lead",
    );
    for (const src of assets)
      check(
        figure.includes(src) &&
          fs
            .readFileSync(`static${src}`)
            .equals(fs.readFileSync(`build${src}`)),
        "Stale or missing rendered image",
      );
    check(
      text("build/blog/index.html").includes(route) &&
        text("build/sitemap.xml").includes(meta.url),
      "Missing from index or sitemap",
    );
    for (const [, link] of html.matchAll(
      /\b(?:src|href)="(\/(?!\/)[^"?#]*)/g,
    )) {
      const target = path.resolve(
        "build",
        "." + link + (link.endsWith("/") ? "index.html" : ""),
      );
      check(
        target.startsWith(path.resolve("build") + path.sep) &&
          fs.existsSync(target),
        "Broken internal page or asset",
      );
    }
  }
  console.log(
    `PASS ${slug} · ${mode ? "built" : "source"} · ~${words} words · ${im.width}×${im.height} ${type}`,
  );
  for (const flag of flags) console.warn(`Editor: ${flag}`);
}
try {
  main();
} catch (e) {
  console.error(
    "FAIL:",
    e.name === "YAMLException"
      ? "Invalid YAML frontmatter"
      : e.message.split("\n")[0],
  );
  process.exitCode = 1;
}
