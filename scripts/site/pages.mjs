// What each website page is made of: which parts of which repository docs, in what order.
// Every builder takes the loaded docs and a Markdown renderer and returns the page body.
// Text comes from the docs; the few sentences written here only frame it.

import { escapeHtml, extractSection, formatDate, listItems, slugify, splitChangelog, splitSections } from './content.mjs';

/** Repository files that have their own page, mapped to the page path. */
export const REPO_PAGES = {
  'README.md': '',
  'CHANGELOG.md': 'changelog/',
  'SECURITY.md': 'security/',
  'ACCESSIBILITY.md': 'accessibility/',
  'CONTRIBUTING.md': 'contributing/',
};

/** Site navigation, in order. */
export const NAV = [
  { path: 'features/', label: 'Features' },
  { path: 'download/', label: 'Download' },
  { path: 'privacy/', label: 'Privacy' },
  { path: 'faq/', label: 'FAQ' },
  { path: 'changelog/', label: 'Changelog' },
];

/** Pages linked from the footer only, besides NAV. */
export const FOOTER_EXTRA = [
  { path: 'accessibility/', label: 'Accessibility' },
  { path: 'security/', label: 'Security' },
  { path: 'contributing/', label: 'Contributing' },
];

/**
 * Feature groups for the Features page. Each takes README "## Features" bullets, matched by
 * their bold label (`- **CPU:** …`) or, for bullets without one, by how they start. Bullets no
 * group names still appear, under "More features", so nothing is lost.
 */
const FEATURE_GROUPS = [
  { id: 'menu-bar', title: 'Menu bar items and dropdowns', match: ['One menu bar item', 'A popover per item'] },
  { id: 'cpu', title: 'CPU usage monitor', match: ['CPU'] },
  { id: 'memory', title: 'Memory and memory pressure', match: ['Memory'] },
  { id: 'temperature', title: 'Temperature sensors and fan speed', match: ['Temperature and Fans'] },
  { id: 'network', title: 'Network speed monitor', match: ['Network'] },
  { id: 'disk', title: 'Disk usage and activity', match: ['Disk'] },
  { id: 'battery', title: 'Battery health', match: ['Battery'] },
  { id: 'settings', title: 'Settings', match: ['A System Settings'] },
  { id: 'native', title: 'Native macOS design', match: ['Native Apple look'] },
];

/** Questions for the FAQ page and its FAQPage structured data. Answers are plain text. */
export const FAQ = [
  {
    q: 'Is Gauge free?',
    a: 'Yes. Gauge is free and open source under the MIT licence. There is no paid tier and no account.',
  },
  {
    q: 'Which Macs does Gauge run on?',
    a: 'Apple Silicon Macs (M1 and later) running macOS 14 Sonoma or later. Intel Macs are not supported.',
  },
  {
    q: 'Does Gauge collect any data?',
    a: 'No. Gauge has no analytics and no crash reporting. Readings and history stay on your Mac. It makes only two kinds of network request, update checks and an optional public IP lookup, and both need your consent.',
  },
  {
    q: 'Can Gauge show CPU temperature and fan speed on an M-series Mac?',
    a: "Yes. Gauge reads the hottest CPU, GPU or SoC temperature and the fastest fan's speed, and lists every sensor and fan in its Sensors dropdown.",
  },
  {
    q: 'Can I see network upload and download speed in the menu bar?',
    a: 'Yes. The Network item shows download and upload rates, with a history graph, each Wi-Fi and Ethernet adapter and the totals for this session in its dropdown.',
  },
  {
    q: 'How long does Gauge keep history?',
    a: 'Up to 30 days of readings for the items shown in the menu bar, in a file on your Mac only. You can clear it or turn history off in Settings.',
  },
  {
    q: 'How do I update Gauge?',
    a: 'Gauge checks for updates with Sparkle once you allow it, on its second launch. You can change this, or check now, in Settings › General › Updates.',
  },
  {
    q: 'Is Gauge signed and notarized?',
    a: 'Yes. Releases are signed with an Apple Developer ID and notarized by Apple, and every release is built from the tagged source by a public GitHub Actions workflow.',
  },
  {
    q: 'Does Gauge work with VoiceOver?',
    a: 'Every menu bar item has a label and a live value for VoiceOver, and the history charts can be played as sound with Audio Graphs. See the accessibility page for details and known limits.',
  },
];

function requireSection(markdown, title, depth, file) {
  const body = extractSection(markdown, title, depth);
  if (body === null) throw new Error(`${file} has no "${'#'.repeat(depth)} ${title}" section`);
  return body;
}

function itemMatches(item, key) {
  return item.label === key || item.markdown.startsWith(`- ${key}`);
}

/** Splits README's Features list into the groups above. */
export function featureGroups(readme) {
  const { items } = listItems(requireSection(readme, 'Features', 2, 'README.md'));
  const used = new Set();
  const groups = FEATURE_GROUPS.map((group) => {
    const bullets = items.filter((item) => !used.has(item) && group.match.some((key) => itemMatches(item, key)));
    bullets.forEach((item) => used.add(item));
    return { ...group, bullets: bullets.map((item) => item.markdown) };
  });
  const leftover = items.filter((item) => !used.has(item)).map((item) => item.markdown);
  if (leftover.length) groups.push({ id: 'more', title: 'More features', bullets: leftover });
  return groups.filter((group) => group.bullets.length);
}

function section(md, title, id, markdownParts) {
  const body = markdownParts.map((part) => md.render(part)).join('');
  return `<section>${md.heading(2, escapeHtml(title), id ?? slugify(title))}${body}</section>`;
}

/** The body of a doc without its `# Title` line and without the named `##` sections. */
function docBody(markdown, skip = []) {
  const { preamble, sections } = splitSections(markdown.replace(/^#\s+.*\n/, ''), 2);
  const kept = sections.filter(({ title }) => !skip.includes(title));
  return { preamble, sections: kept };
}

function renderDoc(md, markdown, skip, extra = []) {
  const { preamble, sections } = docBody(markdown, skip);
  return [
    preamble ? md.render(preamble) : '',
    ...sections.map(({ title, body }) => section(md, title, undefined, [body])),
    ...extra,
  ].join('\n');
}

function renderFeatures(docs, md) {
  return featureGroups(docs.readme)
    .map((group) => section(md, group.title, group.id, [group.bullets.join('\n')]))
    .concat(
      section(md, 'Get Gauge', 'get-gauge', [
        'Gauge is free. [Download it](site:download/) for any Apple Silicon Mac with macOS 14 Sonoma or later, or read [how it handles your data](site:privacy/).',
      ]),
    )
    .join('\n');
}

function renderDownload(docs, md) {
  const button = `<p><a class="btn primary" href="${escapeHtml(docs.repoUrl)}/releases/latest">Download the latest release</a></p>`;
  return [
    button,
    section(md, 'Requirements', 'requirements', [requireSection(docs.readme, 'Requirements', 2, 'README.md')]),
    section(md, 'Install', 'install', [requireSection(docs.readme, 'Install', 2, 'README.md')]),
    section(md, 'Build from source', 'build-in-3-steps', [requireSection(docs.readme, 'Build in 3 steps', 2, 'README.md')]),
    section(md, 'Updates', 'updates', [
      "Gauge updates itself with [Sparkle](https://sparkle-project.org) once you allow it. See [what changed in each version](site:changelog/).",
    ]),
  ].join('\n');
}

function renderPrivacy(docs, md) {
  const privacy = requireSection(docs.readme, 'Privacy', 2, 'README.md');
  const [telemetry, history, ...network] = privacy.split(/\n\s*\n/);
  return [
    section(md, 'No telemetry', 'no-telemetry', [telemetry]),
    section(md, 'History stays on your Mac', 'history', [history]),
    section(md, 'Network requests', 'network-requests', [network.join('\n\n')]),
    section(md, 'Security', 'security', [
      'To report a security problem privately, follow the [security policy](site:security/).',
    ]),
  ].join('\n');
}

function renderFaq(docs, md) {
  const items = FAQ.map(
    ({ q, a }) => `<details>\n  <summary>${escapeHtml(q)}</summary>\n  <p>${escapeHtml(a)}</p>\n</details>`,
  ).join('\n');
  const more = md.render(`Something else? [Open an issue on GitHub](${docs.repoUrl}/issues).`);
  return `<div class="faq">\n${items}\n</div>\n${more}`;
}

function renderChangelog(docs, md) {
  const { intro, releases, links } = splitChangelog(docs.changelog);
  const definitions = Object.entries(links)
    .map(([label, url]) => `[${label}]: ${url}`)
    .join('\n');
  const parts = releases.map((release) => {
    const unreleased = release.version.toLowerCase() === 'unreleased';
    const tagUrl = `${docs.repoUrl}/releases/tag/v${release.version}`;
    const meta = unreleased
      ? '<p class="release-meta">Changes not in a release yet.</p>'
      : `<p class="release-meta">${release.date ? `Released ${escapeHtml(formatDate(release.date))}. ` : ''}<a href="${escapeHtml(tagUrl)}">Release ${escapeHtml(release.version)} on GitHub</a></p>`;
    const title = unreleased ? 'Unreleased' : `Version ${escapeHtml(release.version)}`;
    const heading = md.heading(2, title, unreleased ? 'unreleased' : release.version);
    return `<section class="release">${heading}${meta}${md.render(`${release.body}\n\n${definitions}`)}</section>`;
  });
  return `${md.render(intro)}\n${parts.join('\n')}`;
}

function renderSecurity(docs, md) {
  return renderDoc(md, docs.security, ['Privacy'], [
    section(md, 'Privacy', 'privacy', ['Gauge has no telemetry. See the [privacy page](site:privacy/) for every network request it makes.']),
  ]);
}

function renderAccessibility(docs, md) {
  return renderDoc(md, docs.accessibility, []);
}

function renderContributing(docs, md) {
  return renderDoc(md, docs.contributing, ['Maintainer note: social preview'], [
    section(md, 'Code of conduct', 'code-of-conduct', [
      'Everyone taking part is expected to follow the [code of conduct](CODE_OF_CONDUCT.md).',
    ]),
  ]);
}

/** Every generated page: output path, metadata, source files and body builder. */
export const PAGES = [
  {
    path: 'features/',
    fullTitle: 'Gauge Features: CPU, Temperature and Network in Your Menu Bar',
    title: 'Features',
    lede: 'Everything Gauge shows in your menu bar, from CPU load to battery health.',
    description: 'Gauge features: CPU, memory pressure, CPU and GPU temperature, fan speed, network speed, disk and battery health in the Mac menu bar, with history graphs.',
    sources: ['README.md'],
    toc: true,
    build: renderFeatures,
  },
  {
    path: 'download/',
    fullTitle: 'Download Gauge: Free Menu Bar System Monitor for Mac',
    title: 'Download Gauge for Mac',
    lede: 'Free for Apple Silicon Macs running macOS 14 Sonoma or later.',
    description: 'Download Gauge, the free menu bar system monitor for Mac. Signed and notarized, for Apple Silicon and macOS 14 Sonoma or later. Or build it from source.',
    sources: ['README.md'],
    toc: true,
    build: renderDownload,
  },
  {
    path: 'privacy/',
    fullTitle: 'Privacy: A Mac System Monitor With No Telemetry · Gauge',
    title: 'Privacy',
    lede: 'No analytics, no crash reporting, no account. Your readings never leave your Mac.',
    description: 'Gauge has no telemetry. Readings and 30-day history stay on your Mac, and its only network requests, update checks and an optional IP lookup, need consent.',
    sources: ['README.md'],
    toc: true,
    build: renderPrivacy,
  },
  {
    path: 'faq/',
    fullTitle: 'Gauge FAQ: Free Mac Menu Bar System Monitor',
    title: 'Frequently asked questions',
    lede: 'Quick answers about Gauge, the free menu bar system monitor for Mac.',
    description: 'Answers about Gauge: is it free, which Macs it supports, CPU temperature and fan speed on Apple Silicon, privacy, history, updates and VoiceOver.',
    sources: ['scripts/site/pages.mjs'],
    toc: false,
    faq: true,
    build: renderFaq,
  },
  {
    path: 'changelog/',
    fullTitle: 'Changelog: Gauge Release Notes',
    title: 'Changelog',
    lede: 'What changed in each release of Gauge.',
    description: 'Release notes for every version of Gauge, the free and open-source menu bar system monitor for macOS.',
    sources: ['CHANGELOG.md'],
    toc: true,
    build: renderChangelog,
  },
  {
    path: 'accessibility/',
    fullTitle: 'Accessibility: VoiceOver and Keyboard Support · Gauge',
    title: 'Accessibility',
    lede: 'How Gauge works with VoiceOver, the keyboard and macOS accessibility settings.',
    description: 'Gauge accessibility: VoiceOver labels, Audio Graph charts, keyboard hotkeys, Reduce Motion and system contrast settings, plus known limits.',
    sources: ['ACCESSIBILITY.md'],
    toc: true,
    build: renderAccessibility,
  },
  {
    path: 'security/',
    fullTitle: 'Security Policy · Gauge',
    title: 'Security',
    lede: 'How to report a vulnerability in Gauge, and what is in scope.',
    description: 'Report a security vulnerability in Gauge privately, and see which versions get fixes and what is in scope.',
    sources: ['SECURITY.md'],
    toc: false,
    build: renderSecurity,
  },
  {
    path: 'contributing/',
    fullTitle: 'Contribute to Gauge: Open-Source Swift App for macOS',
    title: 'Contributing',
    lede: 'Gauge is free and open source. Sensor labels, bug fixes and new features are welcome.',
    description: 'How to build, test and contribute to Gauge, the open-source Swift menu bar system monitor for macOS.',
    sources: ['CONTRIBUTING.md', 'CODE_OF_CONDUCT.md'],
    toc: true,
    build: renderContributing,
  },
];

/** The newest release in the changelog, or null when there is none. */
export function latestRelease(changelog) {
  return splitChangelog(changelog).releases.find((release) => release.version.toLowerCase() !== 'unreleased') ?? null;
}
