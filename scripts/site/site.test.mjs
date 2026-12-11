// Tests for the website build helpers. Run: npm test --prefix scripts/site

import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { extractSection, listItems, resolveInternalHref, rewriteHref, splitChangelog } from './content.mjs';
import { FAQ, featureGroups, latestRelease, NAV, PAGES } from './pages.mjs';

const readme = readFileSync(new URL('../../README.md', import.meta.url), 'utf8');
const changelog = readFileSync(new URL('../../CHANGELOG.md', import.meta.url), 'utf8');
const repo = { repoUrl: 'https://github.com/o/r', pages: { 'README.md': '', 'CHANGELOG.md': 'changelog/' }, base: '../' };

test('every README feature bullet lands in exactly one feature group', () => {
  const bullets = listItems(extractSection(readme, 'Features', 2)).items.map((item) => item.markdown);
  const grouped = featureGroups(readme).flatMap((group) => group.bullets);
  assert.deepEqual([...grouped].sort(), [...bullets].sort());
  assert.ok(!featureGroups(readme).some((group) => group.id === 'more'), 'a bullet fell through to "More features"');
});

test('the home page anchors into features exist as groups', () => {
  const ids = featureGroups(readme).map((group) => group.id);
  for (const id of ['cpu', 'memory', 'temperature', 'network', 'disk', 'battery']) assert.ok(ids.includes(id), id);
});

test('rewriteHref maps repo files, GitHub-relative links and unsafe schemes', () => {
  assert.equal(rewriteHref('CHANGELOG.md', repo), '../changelog/');
  assert.equal(rewriteHref('README.md#privacy', repo), '../#privacy');
  assert.equal(rewriteHref('docs/ARCHITECTURE.md', repo), 'https://github.com/o/r/blob/main/docs/ARCHITECTURE.md');
  assert.equal(rewriteHref('../../releases', repo), 'https://github.com/o/r/releases');
  assert.equal(rewriteHref('site:faq/', repo), '../faq/');
  assert.equal(rewriteHref('javascript:alert(1)', repo), null);
  assert.equal(rewriteHref('https://example.com', repo), 'https://example.com');
});

test('resolveInternalHref resolves folder links to index.html', () => {
  assert.deepEqual(resolveInternalHref('features/index.html', '../download/#install'), { file: 'download/index.html', fragment: 'install' });
  assert.equal(resolveInternalHref('index.html', 'https://github.com'), null);
});

test('the changelog splits into releases and the latest is a real version', () => {
  const { releases } = splitChangelog(changelog);
  assert.ok(releases.length > 1);
  assert.match(latestRelease(changelog).version, /^\d+\.\d+\.\d+/);
});

test('every page has a unique path, an SEO title and a description of a sensible length', () => {
  const paths = PAGES.map((page) => page.path);
  assert.equal(new Set(paths).size, paths.length);
  for (const page of PAGES) {
    assert.ok(page.fullTitle && page.fullTitle.length <= 65, `${page.path} title: ${page.fullTitle?.length}`);
    assert.ok(page.description.length >= 70 && page.description.length <= 160, `${page.path} description: ${page.description.length}`);
  }
  for (const { path } of NAV) assert.ok(paths.includes(path), `nav links to missing page ${path}`);
});

test('FAQ entries are complete', () => {
  assert.ok(FAQ.length >= 5);
  for (const { q, a } of FAQ) assert.ok(q.endsWith('?') && a.length > 20, q);
});
