# Local development and writing content

The site is a Jekyll build of the Massively theme (HTML5 UP, CC BY 3.0). Jekyll runs only at build time; the deployed site is static files.

## Layout

```
_config.yml        site settings
_layouts/          default.html (nav + footer), post.html
_posts/            blog posts, YYYY-MM-DD-title.md
index.md about.md projects.md blog.md contact.md ...   pages
assets/ images/    CSS, JS, images
_site/             generated output (not committed)
docs/              repo documentation (not part of the site)
```

Nav and footer live in `_layouts/default.html` only, so a change there applies to every page.

## Run it

```bash
bundle install
bundle exec jekyll serve --host 0.0.0.0 --port 4000
# http://localhost:4000 (the dev container forwards port 4000)
```

Build only: `bundle exec jekyll build` (add `--trace` for full errors).

Ruby: CI and the dev container should use a supported Ruby. Ruby 3.0 and 3.2 are end-of-life; 3.4 is the target. Test the build after changing versions.

Troubleshooting: missing gems -> `bundle install`; port 4000 not reachable -> check the Ports tab and forward it; stale output -> hard refresh or restart the server.

## Writing a post

Create `_posts/YYYY-MM-DD-title.md`:

```markdown
---
layout: post
title: "Post title"
date: 2026-12-23
tags: [aws, security]
image: /images/<your-image>.jpg
description: "One-sentence summary used on the blog index and in previews"
---

Content in Markdown (or HTML where you need exact layout).
```

The post appears on the blog page automatically after the next build. Check the date and image path before pushing.

## Pages and URLs

- `about.md` builds to `/about/`.
- Posts build under `/blog/YYYY/MM/DD/title/` (check `_config.yml` permalink settings if this differs).
- `assets/` and `images/` are served as-is.

## Deploying

Push to `main`. GitHub Actions builds the site, syncs `_site/` to S3 and invalidates CloudFront (see `ci-cd.md`). Only changes under the workflow's path filter (pages, layouts, posts, assets, images, config, Gemfile) trigger a deploy.

Keep `docs/` and any backup folders out of the build by listing them under `exclude:` in `_config.yml`.
