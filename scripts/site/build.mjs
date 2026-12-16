// Builds the website into _site/: copies site/ and generates the content pages from the
// repository's docs (README, CHANGELOG, SECURITY, ACCESSIBILITY, CONTRIBUTING), so they
// never go stale. Also writes sitemap.xml and 404.html, and fails on broken internal links.
// Usage: node scripts/site/build.mjs   (SITE_URL overrides the published address)

import { execFileSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import { escapeHtml, formatDate, resolveInternalHref } from './content.mjs';
import { createRenderer } from './markdown.mjs';
import { FAQ, FOOTER_EXTRA, latestRelease, NAV, PAGES, REPO_PAGES } from './pages.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SOURCE = join(ROOT, 'site');
const OUT = join(ROOT, '_site');
const SITE_URL = withSlash(process.env.SITE_URL || 'https://kevalgangani.github.io/gauge/');
const SITE_PATH = new URL(SITE_URL).pathname;
const REPO_URL = 'https://github.com/kevalgangani/gauge';
const SITE_NAME = 'Gauge';

function withSlash(url) {
  return url.endsWith('/') ? url : `${url}/`;
}

function read(file) {
  return readFileSync(join(ROOT, file), 'utf8');
}

/** Last commit date (YYYY-MM-DD) touching any of `files`; today when git can't tell. */
function lastModified(files) {
  try {
    const date = execFileSync('git', ['log', '-1', '--format=%cs', '--', ...files], { cwd: ROOT, encoding: 'utf8' }).trim();
    if (/^\d{4}-\d{2}-\d{2}$/.test(date)) return date;
  } catch (error) {
    console.warn(`git log failed for ${files.join(', ')}: ${error.message}`);
  }
  return new Date().toISOString().slice(0, 10);
}

function fill(template, values) {
  return template.replace(/\{\{(\w+)\}\}/g, (match, key) => {
    if (!(key in values)) throw new Error(`Template value "${key}" is missing`);
    return values[key];
  });
}

/** JSON for a <script type="application/ld+json">, safe to embed in HTML. */
function jsonLd(data) {
  const json = JSON.stringify(data, null, 2).replace(/</g, '\\u003c');
  return `<script type="application/ld+json">\n${json}\n</script>`;
}

function navHtml(base, currentPath) {
  const links = NAV.map(({ path, label }) => {
    const current = path === currentPath ? ' aria-current="page"' : '';
    return `<li><a href="${base}${path}"${current}>${escapeHtml(label)}</a></li>`;
  }).join('\n          ');
  return `<header class="top">
    <div class="wrap">
      <a class="brand" href="${base || './'}"><img src="${base}assets/gauge-icon-macos-256.png" width="32" height="32" alt="">${SITE_NAME}</a>
      <nav aria-label="Main">
        <ul>
          ${links}
          <li><a href="${REPO_URL}">GitHub</a></li>
        </ul>
      </nav>
    </div>
  </header>`;
}

function footerHtml(base) {
  const pages = [...NAV, ...FOOTER_EXTRA].map(({ path, label }) => `<a href="${base}${path}">${escapeHtml(label)}</a>`).join('\n        ');
  return `<footer>
    <div class="wrap">
      <nav aria-label="Pages">
        <a href="${base || './'}">Home</a>
        ${pages}
      </nav>
      <nav aria-label="Project">
        <a href="${REPO_URL}">Source on GitHub</a>
        <a href="${REPO_URL}/issues">Report a problem</a>
        <a href="${REPO_URL}/releases">Releases</a>
      </nav>
      <p>Gauge is free software under the <a href="${REPO_URL}/blob/main/LICENSE">MIT licence</a>.</p>
    </div>
  </footer>`;
}

function tocHtml(headings) {
  const items = headings
    .filter((heading) => heading.level === 2)
    .map((heading) => `<li><a href="#${escapeHtml(heading.id)}">${heading.html.replace(/<\/?a\b[^>]*>/g, '')}</a></li>`)
    .join('\n        ');
  return `<nav class="toc" aria-labelledby="toc-title">
      <h2 id="toc-title">On this page</h2>
      <ol>
        ${items}
      </ol>
    </nav>`;
}

function structuredData(page) {
  const url = `${SITE_URL}${page.path}`;
  const graph = [
    {
      '@type': 'BreadcrumbList',
      itemListElement: [
        { '@type': 'ListItem', position: 1, name: SITE_NAME, item: SITE_URL },
        { '@type': 'ListItem', position: 2, name: page.title, item: url },
      ],
    },
  ];
  if (page.faq) {
    graph.push({
      '@type': 'FAQPage',
      '@id': `${url}#faq`,
      mainEntity: FAQ.map(({ q, a }) => ({ '@type': 'Question', name: q, acceptedAnswer: { '@type': 'Answer', text: a } })),
    });
  }
  return jsonLd({ '@context': 'https://schema.org', '@graph': graph });
}

function pageHtml(template, page, content, toc) {
  const depth = page.path.split('/').filter(Boolean).length;
  const base = page.absolute ? SITE_PATH : '../'.repeat(depth);
  if (!page.fullTitle) throw new Error(`Page ${page.path} has no fullTitle`);
  return fill(template, {
    title: escapeHtml(page.fullTitle),
    description: escapeHtml(page.description),
    url: `${SITE_URL}${page.path}`,
    siteUrl: SITE_URL,
    head: page.noindex ? '<meta name="robots" content="noindex">' : `<link rel="canonical" href="${SITE_URL}${page.path}">\n  ${structuredData(page)}`,
    base,
    nav: navHtml(base, page.path),
    heading: escapeHtml(page.title),
    lede: escapeHtml(page.lede),
    pageClass: toc ? ' has-toc' : '',
    toc: toc ?? '',
    content,
    footer: footerHtml(base),
  });
}

function releaseStrip(changelog) {
  const release = latestRelease(changelog);
  if (!release) return '';
  const date = release.date ? ` on ${escapeHtml(formatDate(release.date))}` : '';
  return `<p class="meta">Version <strong>${escapeHtml(release.version)}</strong>, released${date} · <a href="changelog/#${escapeHtml(release.version)}">What's new</a></p>`;
}

function buildHome(docs) {
  const release = latestRelease(docs.changelog);
  const html = read('site/index.html')
    .replace('<!-- site:nav -->', navHtml('', ''))
    .replace('<!-- site:footer -->', footerHtml(''))
    .replace('<!-- site:release -->', releaseStrip(docs.changelog))
    .replace(/"softwareVersion": "[^"]*"/, `"softwareVersion": "${release ? release.version : ''}"`);
  if (html.includes('<!-- site:')) throw new Error('site/index.html has a placeholder the build does not know');
  writeFileSync(join(OUT, 'index.html'), html);
}

function buildPages(docs, template) {
  for (const page of PAGES) {
    const md = createRenderer({ repoUrl: REPO_URL, pages: REPO_PAGES, base: '../' });
    const content = page.build(docs, md);
    const toc = page.toc ? tocHtml(md.headings()) : null;
    mkdirSync(join(OUT, page.path), { recursive: true });
    writeFileSync(join(OUT, page.path, 'index.html'), pageHtml(template, page, content, toc));
  }
}

function buildNotFound(template) {
  const page = {
    path: '404.html',
    title: 'Page not found',
    fullTitle: `Page not found · ${SITE_NAME}`,
    lede: 'The page you asked for does not exist, or it has moved.',
    description: 'This page of the Gauge website does not exist.',
    noindex: true,
    absolute: true,
  };
  const links = [...NAV, ...FOOTER_EXTRA].map(({ path, label }) => `<li><a href="${SITE_PATH}${path}">${escapeHtml(label)}</a></li>`).join('\n');
  const content = `<p>Try the <a href="${SITE_PATH}">home page</a>, or one of these pages:</p>\n<ul>\n${links}\n</ul>`;
  writeFileSync(join(OUT, '404.html'), pageHtml(template, page, content, null));
}

function buildSitemap() {
  const entries = [
    { path: '', sources: ['site/index.html', 'CHANGELOG.md'] },
    ...PAGES.map((page) => ({ path: page.path, sources: page.sources })),
  ];
  const urls = entries
    .map(({ path, sources }) => `  <url>\n    <loc>${SITE_URL}${path}</loc>\n    <lastmod>${lastModified(sources)}</lastmod>\n  </url>`)
    .join('\n');
  writeFileSync(
    join(OUT, 'sitemap.xml'),
    `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls}\n</urlset>\n`,
  );
}

function htmlFiles(dir) {
  return readdirSync(dir, { withFileTypes: true, recursive: true })
    .filter((entry) => entry.isFile() && entry.name.endsWith('.html'))
    .map((entry) => relative(OUT, join(entry.parentPath, entry.name)));
}

function idsIn(html) {
  return new Set([...html.matchAll(/\sid="([^"]+)"/g)].map((match) => match[1]));
}

/** Fails the build when a page links to a file or #fragment that is not in _site/. */
function checkLinks() {
  const files = htmlFiles(OUT);
  const ids = new Map(files.map((file) => [file, idsIn(readFileSync(join(OUT, file), 'utf8'))]));
  const problems = [];
  for (const file of files) {
    const html = readFileSync(join(OUT, file), 'utf8');
    for (const [, attr] of html.matchAll(/\s(?:href|src)="([^"]*)"/g)) {
      const href = attr.replace(/&amp;/g, '&');
      const local = href.startsWith(SITE_PATH) ? href.slice(SITE_PATH.length) || './' : href;
      if (local.startsWith('#')) {
        if (local.length > 1 && !ids.get(file).has(decodeURIComponent(local.slice(1)))) problems.push(`${file}: ${href}`);
        continue;
      }
      const target = resolveInternalHref(href.startsWith(SITE_PATH) ? '' : file, local);
      if (!target) continue;
      if (!target.file || !existsSync(join(OUT, target.file))) problems.push(`${file}: ${href}`);
      else if (target.fragment && ids.has(target.file) && !ids.get(target.file).has(decodeURIComponent(target.fragment))) {
        problems.push(`${file}: ${href} (no such anchor)`);
      }
    }
  }
  if (problems.length) throw new Error(`Broken internal links:\n  ${problems.join('\n  ')}`);
  return files.length;
}

function main() {
  const docs = {
    readme: read('README.md'),
    changelog: read('CHANGELOG.md'),
    security: read('SECURITY.md'),
    accessibility: read('ACCESSIBILITY.md'),
    contributing: read('CONTRIBUTING.md'),
    repoUrl: REPO_URL,
  };
  const template = read('site/_templates/page.html');

  rmSync(OUT, { recursive: true, force: true });
  cpSync(SOURCE, OUT, {
    recursive: true,
    filter: (source) => !relative(SOURCE, source).split('/').some((part) => part.startsWith('_')),
  });
  buildHome(docs);
  buildPages(docs, template);
  buildNotFound(template);
  buildSitemap();
  const count = checkLinks();
  console.log(`Built ${count} pages into ${relative(ROOT, OUT)}/ for ${SITE_URL}`);
}

main();
