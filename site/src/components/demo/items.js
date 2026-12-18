// What the demo's Gauge knows: its modules, their menu bar items and the styles each item supports.
// Names, captions, order and defaults follow the app's own feature registry.
import { last } from './sim.js';

export const ALL_STYLES = ['value', 'labelValue', 'graph', 'ring', 'bar', 'histogram'];
export const STYLE_NAME = { value: 'Symbol & Value', labelValue: 'Label & Value', graph: 'Graph', ring: 'Ring', bar: 'Bar', histogram: 'Histogram' };

export const MODULES = {
  cpu: { name: 'CPU', glyph: 'cpu', tint: '#5b8def', about: 'Processor load, cores and the busiest processes.' },
  memory: { name: 'Memory', glyph: 'memory', tint: '#5fbf63', about: 'Memory use, pressure and the busiest processes.' },
  sensors: { name: 'Sensors', glyph: 'sensors', tint: '#f09a37', about: 'Temperatures, fan speeds and when they turn red.' },
  network: { name: 'Network', glyph: 'network', tint: '#b35be0', about: 'Upload and download speeds.' },
  disk: { name: 'Disk', glyph: 'disk', tint: '#8e8e93', about: 'Startup disk space and mounted volumes.' },
  battery: { name: 'Battery', glyph: 'battery', tint: '#5fbf63', about: 'Charge level, health, time remaining and Bluetooth devices.' },
  sound: { name: 'Sound', glyph: 'sound', tint: '#8e8e93', about: 'Output and input devices, app volume and Mic Mute.' },
};
export const MODULE_ORDER = ['cpu', 'memory', 'sensors', 'network', 'disk', 'battery', 'sound'];

export const ITEMS = {
  cpu: { module: 'cpu', title: 'CPU', caption: 'CPU', glyph: 'cpu', styles: ALL_STYLES, dropdown: 'cpu' },
  'cpu.load': { module: 'cpu', title: 'Load Average', caption: 'Load', glyph: 'load', styles: ['value', 'labelValue', 'graph', 'histogram'], dropdown: 'cpu' },
  'cpu.gpu': { module: 'cpu', title: 'GPU', caption: 'GPU', glyph: 'gpu', styles: ['value', 'labelValue', 'graph', 'ring', 'bar', 'histogram'], dropdown: 'cpu' },
  memory: { module: 'memory', title: 'Memory', caption: 'Memory', glyph: 'memory', styles: ALL_STYLES, dropdown: 'memory' },
  'memory.pages': { module: 'memory', title: 'Page Activity', caption: 'Pages', glyph: 'memory', styles: ['value'], dropdown: 'memory' },
  'memory.usedFree': { module: 'memory', title: 'Used and Free', caption: 'Memory', glyph: 'memory', styles: ['value', 'labelValue', 'bar'], dropdown: 'memory' },
  temperature: { module: 'sensors', title: 'Temperature', caption: 'Temp', glyph: 'sensors', styles: ALL_STYLES, dropdown: 'temperature' },
  fans: { module: 'sensors', title: 'Fans', caption: 'Fans', glyph: 'fan', styles: ALL_STYLES, dropdown: 'fans' },
  network: { module: 'network', title: 'Network', caption: 'Network', glyph: 'network', styles: ALL_STYLES, dropdown: 'network' },
  'network.vpn': { module: 'network', title: 'VPN', caption: 'VPN', glyph: 'lock', styles: ['value'], dropdown: 'network' },
  disk: { module: 'disk', title: 'Disk', caption: 'Disk', glyph: 'disk', styles: ALL_STYLES, dropdown: 'disk' },
  'disk.activity': { module: 'disk', title: 'Read and Write', caption: 'Disk', glyph: 'disk', styles: ['value', 'labelValue'], dropdown: 'disk' },
  battery: { module: 'battery', title: 'Battery', caption: 'Battery', glyph: 'battery', styles: ALL_STYLES, dropdown: 'battery' },
  'sound.volume': { module: 'sound', title: 'Volume', caption: 'Sound', glyph: 'sound', styles: ['value', 'labelValue', 'bar', 'ring'], dropdown: 'sound' },
  'sound.mic': { module: 'sound', title: 'Microphone', caption: 'Mic', glyph: 'mic', styles: ['value'], dropdown: 'sound' },
};
export const itemsOf = (module) => Object.keys(ITEMS).filter((id) => ITEMS[id].module === module);

// The menu bar on first launch: five items, all Symbol & Value.
let uidCounter = 0;
export const newInstance = (item, style = ITEMS[item]?.styles[0] ?? 'value', extra = {}) => ({ uid: `i${++uidCounter}`, item, style, showValue: false, width: 'regular', size: 'regular', ...extra });
export const initialInstances = () => ['cpu', 'memory', 'temperature', 'network', 'battery'].map((id) => newInstance(id, 'value'));

// Network rates as the app writes them: kB/s with a decimal under 10, then MB/s with three digits.
export function rate(kb) {
  if (kb < 0.95) return '0 kB/s';
  if (kb < 9.95) return `${kb.toFixed(1)} kB/s`;
  if (kb < 999.5) return `${Math.round(kb)} kB/s`;
  const mb = kb / 1000;
  if (mb < 9.995) return `${mb.toFixed(2)} MB/s`;
  if (mb < 99.95) return `${mb.toFixed(1)} MB/s`;
  return `${Math.round(mb)} MB/s`;
}
export const temp = (c, unit) => (unit === 'F' ? `${Math.round((c * 9) / 5 + 32)}°F` : `${Math.round(c)}°C`);
export const gb = (v) => `${v.toFixed(2)} GB`;
export const MEM_TOTAL = 36;
export const DISK = { used: 781, total: 2000 };

const norm = (a, max) => a.map((v) => Math.min(100, (v / max) * 100));

// One reading per item: the text, a 0–100 level for rings and bars, recent history, and whether it is past its warning.
export function read(id, s, app) {
  const o = app.opts;
  switch (id) {
    case 'cpu': {
      const total = s.sys.map((v, i) => v + s.user[i]);
      const v = last(total);
      return { text: `${Math.round(v)}%`, pct: v, hist: total, warn: o.cpuWarnOn && v > o.cpuWarn };
    }
    case 'cpu.load': {
      const v = last(s.load1);
      return { text: v.toFixed(2), pct: (v / 14) * 100, hist: norm(s.load1, 8), warn: o.loadWarnOn && v > 21 };
    }
    case 'cpu.gpu': return { text: `${Math.round(last(s.gpu))}%`, pct: last(s.gpu), hist: s.gpu };
    case 'memory': {
      const v = (s.memUsed / MEM_TOTAL) * 100;
      return { text: `${Math.round(v)}%`, pct: v, hist: s.pressure.map((p) => p + 22), warn: o.memWarnOn && last(s.pressure) > 80 };
    }
    case 'memory.pages': return { dots: [s.pageIns > 0, s.pageOuts > 0], text: '' };
    case 'memory.usedFree': return { lines: [`■ ${gb(s.memUsed)}`, `□ ${gb(MEM_TOTAL - s.memUsed)}`], pct: (s.memUsed / MEM_TOTAL) * 100, hist: [] };
    case 'temperature': {
      const v = last(s.hottest);
      return { text: temp(v, app.unit), pct: ((v - 20) / 85) * 100, hist: norm(s.hottest.map((t) => t - 20), 85), warn: o.tempWarnOn && v > o.tempWarn };
    }
    case 'fans': {
      const v = s.fans[0];
      return { text: `${v.toLocaleString('en-US')} rpm`, pct: ((v - 1200) / 4600) * 100, hist: s.hottest.map((t) => ((t - 38) / 30) * 100) };
    }
    case 'network': {
      const d = last(s.down);
      const u = last(s.up);
      return { lines: [`↓ ${rate(d)}`, `↑ ${rate(u)}`], text: rate(Math.max(d, u)), pct: (Math.max(d, u) / 9000) * 100, hist: norm(s.down.map((v, i) => Math.max(v, s.up[i])), 9000), pair: [(d / 9000) * 100, (u / 9000) * 100] };
    }
    case 'network.vpn': return { text: '', dim: true, glyphOnly: true };
    case 'disk': {
      const v = (DISK.used / DISK.total) * 100;
      return { text: `${Math.round(v)}%`, pct: v, hist: norm(s.read, 120), warn: o.diskWarnOn && v > o.diskWarn };
    }
    case 'disk.activity': return { lines: [`↓ ${last(s.read).toFixed(1)} MB/s`, `↑ ${last(s.write).toFixed(1)} MB/s`], text: '', pct: 0, hist: [] };
    case 'battery': return { text: `${s.charge}%`, pct: s.charge, hist: Array(60).fill(s.charge), charging: true };
    case 'sound.volume': return { text: app.sound.muted ? 'Muted' : `${app.sound.volume}%`, pct: app.sound.muted ? 0 : app.sound.volume, hist: [], glyph: app.sound.muted ? 'sound' : 'sound' };
    case 'sound.mic': return { text: '', glyphOnly: true, glyph: app.sound.micMute ? 'micOff' : 'mic' };
    default: return { text: '—', pct: 0, hist: [] };
  }
}
