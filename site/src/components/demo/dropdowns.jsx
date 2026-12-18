// Every module's dropdown, tile for tile, plus the History popover that opens beside a graph.
import { useEffect, useRef, useState } from 'preact/hooks';
import { last } from './sim.js';
import { DISK, MEM_TOTAL, MODULES, gb, rate, temp } from './items.js';
import {
  AppIcon, Chart, DeviceRow, Divider, Glyph, Legend, MenuRow, Meter, PillSlider, Row, SegmentBar, ThinSlider, Tile, areaPath, linePath,
} from './ui.jsx';

export const APPS = {
  activity: { name: 'Activity Monitor', bg: '#1c1c1e', glyph: 'wave' },
  diskutil: { name: 'Disk Utility', bg: 'linear-gradient(#e9e9ee,#b9bac2)', glyph: 'disk' },
  midi: { name: 'Audio MIDI Setup', bg: '#2b2b30', glyph: 'speaker' },
  safari: { name: 'Safari', bg: 'linear-gradient(#4fb2ff,#1468e6)', glyph: 'globe' },
  xcode: { name: 'Xcode', bg: 'linear-gradient(#5ab0ff,#1a5fd6)', mark: 'X' },
  music: { name: 'Music', bg: 'linear-gradient(#ff5f6d,#f2224a)', mark: '♪' },
  zoom: { name: 'zoom.us', bg: '#2d8cff', mark: 'Z' },
  discord: { name: 'Discord', bg: '#5865f2', mark: 'D' },
  slack: { name: 'Slack', bg: '#4a154b', mark: 'S' },
  mail: { name: 'Mail', bg: 'linear-gradient(#5ec2ff,#1d7cf2)', mark: '✉' },
  notes: { name: 'Notes', bg: 'linear-gradient(#ffe27a,#f5c400)', mark: '✎' },
  terminal: { name: 'Terminal', bg: '#1c1c1e', mark: '>_' },
  finder: { name: 'Finder', bg: 'linear-gradient(#6cc4ff,#2b7ff0)', mark: '☺' },
  photos: { name: 'Photos', bg: 'conic-gradient(#ff9f0a,#ffd60a,#30d158,#64d2ff,#5e5ce6,#ff375f,#ff9f0a)', mark: '' },
  window: { name: 'WindowServer', bg: '#3a3a3c', glyph: 'display' },
  dropbox: { name: 'Dropbox', bg: '#0061fe', mark: '◆' },
};

const CORES_P = 10;
const SENSOR_GROUPS = [
  { key: 'CPU', count: 10, off: -2 }, { key: 'GPU', count: 0, off: -6 }, { key: 'SoC', count: 8, off: -7 },
  { key: 'Memory', count: 0, off: -9 }, { key: 'Storage', count: 1, off: -12 }, { key: 'Battery', count: 4, off: -14 },
];
const OUTPUTS = [
  { id: 'lg', name: 'LG UltraFine', kind: 'DisplayPort', glyph: 'display' },
  { id: 'mbp', name: 'MacBook Pro Speakers', kind: 'Built-in', glyph: 'sound' },
  { id: 'airpods', name: 'AirPods Pro', kind: 'Bluetooth', glyph: 'headphones' },
];
const INPUTS = [
  { id: 'iphone', name: 'iPhone Microphone', kind: 'Continuity', glyph: 'mic' },
  { id: 'mbp', name: 'MacBook Pro Microphone', kind: 'Built-in', glyph: 'mic' },
  { id: 'airpods', name: 'AirPods Pro', kind: 'Bluetooth', glyph: 'headphones' },
];
export const SOUND_APPS = [
  { key: 'music', playing: true, volume: 140, pinned: true },
  { key: 'zoom', playing: false, volume: 100, pinned: true },
  { key: 'discord', playing: true, volume: 40, output: 'lg' },
  { key: 'safari', playing: true, volume: 65 },
  { key: 'slack', playing: false, volume: 100, muted: true },
];

// The sections each dropdown can show, in their default order. Edit Dropdown hides or reorders them.
export const SECTIONS = {
  cpu: [['graph', 'Graph'], ['gpu', 'GPU'], ['load', 'Load Average'], ['cores', 'Cores'], ['processes', 'Top Processes'], ['apps', 'Apps']],
  memory: [['pressure', 'Pressure'], ['breakdown', 'Breakdown'], ['pages', 'Pages'], ['processes', 'Top Processes'], ['apps', 'Apps']],
  temperature: [['graph', 'Graph'], ['temps', 'Temperatures']],
  fans: [['graph', 'Graph'], ['fans', 'Fans']],
  network: [['graph', 'Graph'], ['interfaces', 'Interfaces'], ['addresses', 'Addresses'], ['processes', 'Processes'], ['session', 'This Session']],
  disk: [['activity', 'Activity'], ['disks', 'Disks'], ['apps', 'Apps']],
  battery: [['graph', 'Graph'], ['health', 'Health'], ['power', 'Power'], ['devices', 'Devices']],
  sound: [['volume', 'Volume'], ['output', 'Output'], ['appVolume', 'App Volume'], ['mic', 'Microphone'], ['apps', 'Apps']],
};
export const DROPDOWN_MODULE = { cpu: 'cpu', memory: 'memory', temperature: 'sensors', fans: 'sensors', network: 'network', disk: 'disk', battery: 'battery', sound: 'sound' };
export const DROPDOWN_TITLE = { cpu: 'CPU', memory: 'Memory', temperature: 'Temperature', fans: 'Fans', network: 'Network', disk: 'Disk', battery: 'Battery', sound: 'Sound' };

const AppsTile = ({ keys, act }) => (
  <Tile title="APPS">
    <div class="flex gap-2">{keys.map((k) => (
      <button type="button" key={k} title={APPS[k].name} aria-label={`Open ${APPS[k].name}`} onClick={() => act.toast(`In Gauge, this opens ${APPS[k].name}.`)} class="cursor-pointer rounded-md hover:brightness-110">
        <AppIcon app={APPS[k]} size={28} />
      </button>
    ))}</div>
  </Tile>
);

function Processes({ rows, unit, note = true }) {
  return (
    <Tile title="TOP PROCESSES" right={unit}>
      {rows.map(([k, v]) => <Row key={k} label={APPS[k].name} value={v} icon={<AppIcon app={APPS[k]} size={18} />} />)}
      {note && <p class="mt-1 text-[10.5px] text-[#86868b]">Processes of other users and the system aren't shown.</p>}
    </Tile>
  );
}

// Two series mirrored around a middle line: the first above, the second below.
function MirrorChart({ upper, lower, max, colors, height = 64, overlaid }) {
  const w = 280;
  const half = height / 2;
  if (overlaid) return <Chart series={[{ data: upper.map((v) => (v / max) * 100), color: colors[0] }, { data: lower.map((v) => (v / max) * 100), color: colors[1] }]} height={height} />;
  const up = upper.map((v) => Math.min(1, v / max) * (half - 2));
  const dn = lower.map((v) => Math.min(1, v / max) * (half - 2));
  const x = (i) => ((i * w) / (upper.length - 1)).toFixed(1);
  const top = up.map((v, i) => `${i ? 'L' : 'M'}${x(i)} ${(half - v).toFixed(1)}`).join(' ');
  const bot = dn.map((v, i) => `${i ? 'L' : 'M'}${x(i)} ${(half + v).toFixed(1)}`).join(' ');
  return (
    <svg aria-hidden="true" viewBox={`0 0 ${w} ${height}`} width="100%" height={height} preserveAspectRatio="none" class="block">
      <path d={`${top} L${w} ${half} L0 ${half} Z`} fill={colors[0]} fill-opacity=".22" />
      <path d={top} fill="none" stroke={colors[0]} stroke-width="1.5" vector-effect="non-scaling-stroke" />
      <path d={`${bot} L${w} ${half} L0 ${half} Z`} fill={colors[1]} fill-opacity=".22" />
      <path d={bot} fill="none" stroke={colors[1]} stroke-width="1.5" vector-effect="non-scaling-stroke" />
      <line x1="0" x2={w} y1={half} y2={half} stroke="rgba(0,0,0,.15)" vector-effect="non-scaling-stroke" />
    </svg>
  );
}

function CopyRow({ label, value }) {
  const [copied, setCopied] = useState(false);
  const copy = () => {
    navigator.clipboard?.writeText(value).catch(() => {});
    setCopied(true);
    setTimeout(() => setCopied(false), 1200);
  };
  return (
    <button type="button" onClick={copy} title="Copy Address" class="group -mx-1.5 flex w-[calc(100%+12px)] cursor-pointer items-center gap-2 rounded-md px-1.5 py-[3px] text-left text-[12.5px] hover:bg-[#5b7cf0] hover:text-white">
      <span class="flex-1">{label}</span>
      <span class="truncate text-[#3a3a3c] tabular-nums group-hover:text-white">{copied ? 'Copied' : value}</span>
    </button>
  );
}

function SensorsList({ hottest, unit, groups }) {
  const [open, setOpen] = useState(false);
  const shown = SENSOR_GROUPS.filter((g) => g.count && groups[g.key] !== false);
  const all = SENSOR_GROUPS.flatMap((g) => Array.from({ length: g.count }, (_, i) => [`${g.key === 'Storage' ? 'NAND' : `${g.key} Sensor`}${g.count > 1 ? ` ${i + 1}` : ''}`, hottest + g.off - ((i * 3) % 5)]));
  return (
    <Tile title="TEMPERATURES">
      {shown.map((g) => <Row key={g.key} label={g.key} sub={g.count > 1 ? `avg of ${g.count}` : undefined} value={temp(hottest + g.off, unit)} />)}
      <button type="button" aria-expanded={open ? 'true' : 'false'} onClick={() => setOpen(!open)} class="flex cursor-pointer items-center gap-1 py-[3px] text-[12.5px]">
        <span class="transition-transform" style={{ transform: open ? 'rotate(90deg)' : 'none' }}><Glyph name="chevron" size={11} /></span>Show all {all.length} sensors
      </button>
      {open && <div class="demo-pop pl-4">{all.map(([n, v]) => <Row key={n} label={n} value={temp(v, unit)} />)}</div>}
    </Tile>
  );
}

function SoundAppRow({ a, app, act }) {
  const meta = APPS[a.key];
  const out = a.output && OUTPUTS.find((o) => o.id === a.output);
  return (
    <div class="flex items-center gap-2.5 py-1">
      <button type="button" aria-label={`${meta.name} volume options`} onClick={() => act.setSound({ page: a.key })} class="relative cursor-pointer">
        <AppIcon app={meta} size={26} />
        {a.playing && !a.muted && <span class="absolute -right-0.5 -bottom-0.5 size-2 rounded-full border border-white bg-[#30d158]" />}
        {a.muted && <span class="absolute -right-1 -bottom-1 flex size-3 items-center justify-center rounded-full border border-white bg-[#ff3b30] text-[7px] text-white">✕</span>}
      </button>
      <div class="min-w-0 flex-1">
        <div class="flex items-center gap-1 text-[12.5px]">
          <button type="button" onClick={() => act.setSound({ page: a.key })} class="cursor-pointer truncate font-medium hover:underline">{meta.name}</button>
          {a.pinned && <Glyph name="pin" size={10} color="#8e8e93" />}
          {out && <span class="ml-auto flex items-center gap-1 text-[10.5px] text-[#6e6e73]"><Glyph name="sound" size={10} />{out.name}</span>}
        </div>
        <div class="flex items-center gap-2">
          <ThinSlider value={a.volume} muted={a.muted} label={`${meta.name} volume`} onChange={(v) => act.setSoundApp(a.key, { volume: v, muted: false })} />
          <span class={`w-11 text-right text-[11.5px] tabular-nums ${a.volume > 100 && !a.muted ? 'text-[#e8901a]' : 'text-[#3a3a3c]'}`}>{a.muted ? 'Muted' : `${a.volume > 100 ? '⚡' : ''}${a.volume}%`}</span>
        </div>
      </div>
    </div>
  );
}

function SoundAppPage({ a, act }) {
  const meta = APPS[a.key];
  return (
    <div class="demo-pop">
      <button type="button" onClick={() => act.setSound({ page: null })} class="mb-2 cursor-pointer text-[12px] text-[#5b7cf0] hover:underline">‹ App Volume</button>
      <div class="mb-2 flex items-center gap-3">
        <AppIcon app={meta} size={36} />
        <div class="flex-1"><div class="text-[13px] font-semibold">{meta.name}</div><div class="text-[11px] text-[#6e6e73]">{a.muted ? 'Muted' : a.playing ? 'Playing' : 'Not playing'}</div></div>
        <div class="text-[22px] font-light tabular-nums">{a.volume}%</div>
      </div>
      <ThinSlider value={a.volume} muted={a.muted} label={`${meta.name} volume`} onChange={(v) => act.setSoundApp(a.key, { volume: Math.abs(v - 100) < 6 ? 100 : v, muted: false })} />
      <div class="mt-0.5 flex justify-between text-[10px] text-[#86868b]"><span>0%</span><span>100%</span><span>200%</span></div>
      <div class="mt-2.5 flex gap-2">
        <button type="button" aria-pressed={a.muted ? 'true' : 'false'} onClick={() => act.setSoundApp(a.key, { muted: !a.muted })} class={`cursor-pointer rounded-md px-3 py-1 text-[12px] ${a.muted ? 'bg-[#ff3b30] text-white' : 'bg-black/[.07]'}`}>Mute</button>
        <button type="button" aria-pressed={a.pinned ? 'true' : 'false'} onClick={() => act.setSoundApp(a.key, { pinned: !a.pinned })} class={`cursor-pointer rounded-md px-3 py-1 text-[12px] ${a.pinned ? 'bg-[#5b7cf0] text-white' : 'bg-black/[.07]'}`}>{a.pinned ? 'Pinned' : 'Pin to Top'}</button>
      </div>
      <div class="mt-3 mb-1 text-[9.5px] font-semibold tracking-wide text-[#6e6e73]">PLAY THROUGH</div>
      {[{ id: undefined, name: 'Default Output' }, ...OUTPUTS].map((o) => (
        <button type="button" key={o.name} onClick={() => act.setSoundApp(a.key, { output: o.id })} class="flex w-full cursor-pointer items-center gap-2 py-[3px] text-left text-[12.5px] hover:text-[#5b7cf0]">
          <span class="w-3">{a.output === o.id && <Glyph name="check" size={11} />}</span>{o.name}
        </button>
      ))}
      <button type="button" onClick={() => act.setSoundApp(a.key, { volume: 100, output: undefined, muted: false })} class="mt-2 cursor-pointer text-[12px] text-[#5b7cf0] hover:underline">Reset to 100% and Default Output</button>
    </div>
  );
}

const uptime = (tick) => `2 days, 14 hr, ${10 + Math.floor(tick / 30)} min`;

// Builds what a dropdown shows from the current readings.
export function buildDropdown(key, s, app, act) {
  const { unit, opts, sound } = app;
  switch (key) {
    case 'cpu': {
      const sys = last(s.sys);
      const user = last(s.user);
      const total = sys + user;
      const k = total / 12;
      return {
        title: 'CPU', context: 'Apple M4 Max · 14 cores', value: `${Math.round(total)}%`,
        commands: ['Open Activity Monitor'],
        sections: {
          graph: { history: 'cpu', node: <Tile><Chart stacked series={[{ data: s.user, color: '#0a84ff' }, { data: s.sys, color: '#ff3b30' }]} max={60} /><Legend items={[['System', `${Math.round(sys)}%`, '#ff3b30'], ['User', `${Math.round(user)}%`, '#0a84ff'], ['Idle', `${Math.round(100 - total)}%`]]} /></Tile> },
          gpu: { node: <Tile title="GPU"><div class="mb-1 text-[11px] text-[#6e6e73]">Apple M4 Max · 32 cores</div><Row label="Utilization" value={`${Math.round(last(s.gpu))}%`} /><div class="my-1"><Meter value={last(s.gpu)} color="#bf40d6" /></div><Chart series={[{ data: s.gpu, color: '#bf40d6' }]} height={40} /></Tile> },
          load: { node: <Tile title="LOAD AVERAGE" right="1 · 5 · 15 min"><Chart series={[{ data: s.load15, color: '#18b5c4', fill: 0.1 }, { data: s.load5, color: '#bf40d6', fill: 0.1 }, { data: s.load1, color: '#0a84ff', fill: 0.15 }]} max={6} height={48} /><Legend items={[['1 min', last(s.load1).toFixed(2), '#0a84ff'], ['5 min', last(s.load5).toFixed(2), '#bf40d6'], ['15 min', last(s.load15).toFixed(2), '#18b5c4']]} /><div class="mt-1.5"><Row label="Uptime" value={uptime(s.tick)} /></div></Tile> },
          cores: opts.showCores && { node: (
            <Tile title="CORES" right={`${CORES_P} Performance · ${s.cores.length - CORES_P} Efficiency`}>
              <div class="flex h-10 items-end gap-[3px]">
                {s.cores.map((v, i) => <div key={i} class="flex-1 rounded-[2px]" style={{ height: `${Math.max(4, v)}%`, background: i < CORES_P ? '#0a84ff' : '#18b5c4', marginLeft: i === CORES_P && opts.groupCores ? '6px' : 0 }} />)}
              </div>
            </Tile>
          ) },
          processes: opts.topProcesses > 0 && { node: <Processes unit="% CPU" rows={[['safari', 3.1], ['xcode', 2.2], ['window', 1.1], ['music', 0.6], ['slack', 0.4], ['dropbox', 0.3], ['mail', 0.2], ['notes', 0.15], ['terminal', 0.1], ['finder', 0.05]].slice(0, opts.topProcesses).map(([a, f]) => [a, `${(total * f).toFixed(1)}%`])} /> },
          apps: { node: <AppsTile keys={['activity']} act={act} /> },
        },
      };
    }
    case 'memory': {
      const used = s.memUsed;
      const p = last(s.pressure);
      const level = p > 80 ? 'Critical' : p > 55 ? 'Warning' : 'Normal';
      const color = { Normal: '#30d158', Warning: '#f5c400', Critical: '#ff3b30' }[level];
      const wired = 3.71;
      const compressed = 16.94 + (used - 28.6) * 0.5;
      const appMem = used - wired - compressed;
      return {
        title: 'Memory', context: `${gb(used)} of ${MEM_TOTAL} GB used`, value: `${Math.round((used / MEM_TOTAL) * 100)}%`,
        commands: ['Open Activity Monitor'],
        sections: {
          pressure: { history: 'memory', node: <Tile title="PRESSURE" right={level}><Chart series={[{ data: s.pressure, color, fill: 0.3 }]} /><Legend items={[['Pressure', `${Math.round(p)}%`, color]]} /></Tile> },
          breakdown: { node: (
            <Tile title="BREAKDOWN">
              <div class="mb-1.5"><SegmentBar total={MEM_TOTAL} parts={[[appMem, '#0a84ff'], [wired, '#ff9f0a'], [compressed, '#bf40d6']]} /></div>
              <Row label="App" dot="#0a84ff" value={gb(appMem)} /><Row label="Wired" dot="#ff9f0a" value={gb(wired)} /><Row label="Compressed" dot="#bf40d6" value={gb(compressed)} />
              <Divider /><Row label="Swap Used" value="761.4 MB" />
            </Tile>
          ) },
          pages: { node: <Tile title="PAGES"><Row label="Page-ins" value={`${s.pageIns}/s`} /><Row label="Page-outs" value={`${s.pageOuts}/s`} /></Tile> },
          processes: opts.memTopProcesses > 0 && { node: <Processes unit="Memory" rows={[['xcode', '3.12 GB'], ['safari', '1.84 GB'], ['slack', '912 MB'], ['music', '604 MB'], ['window', '488 MB'], ['mail', '402 MB'], ['notes', '233 MB'], ['dropbox', '198 MB'], ['finder', '152 MB'], ['terminal', '88 MB']].slice(0, opts.memTopProcesses)} /> },
          apps: { node: <AppsTile keys={['activity']} act={act} /> },
        },
      };
    }
    case 'temperature': {
      const h = last(s.hottest);
      return {
        title: 'Temperature', context: 'Hottest: SoC Sensor 5', value: `${Math.round(unit === 'F' ? (h * 9) / 5 + 32 : h)}`, unit: unit === 'F' ? '°F' : '°C',
        commands: [],
        sections: {
          graph: { history: 'temperature', node: <Tile><Chart series={[{ data: s.hottest.map((t) => t - 20), color: '#ff9f0a', fill: 0.3 }]} max={85} /><Legend items={[['Hottest', temp(h, unit), '#ff9f0a']]} /></Tile> },
          temps: { node: <SensorsList hottest={h} unit={unit} groups={opts.sensorGroups} /> },
        },
      };
    }
    case 'fans': {
      const rpm = s.fans[0];
      const hist = s.hottest.map((t) => 1200 + (t - 40) * 70);
      return {
        title: 'Fans', context: 'Fastest: Fan 1', value: rpm.toLocaleString('en-US'), unit: 'rpm', commands: [],
        sections: {
          graph: { history: 'fans', node: <Tile><Chart series={[{ data: hist, color: '#18b5c4' }]} max={Math.max(1000, Math.max(...hist) * 1.15)} /><Legend items={[['Fan 1', `${rpm.toLocaleString('en-US')} rpm`, '#18b5c4']]} /></Tile> },
          fans: { node: <Tile title="FANS"><Row label="Fan 1" value={`${rpm.toLocaleString('en-US')} rpm`} /><div class="my-1"><Meter value={((rpm - 1200) / 4600) * 100} color="#18b5c4" /></div><div class="text-[10.5px] text-[#86868b]">1,200 rpm – 5,800 rpm</div></Tile> },
        },
      };
    }
    case 'network': {
      const d = last(s.down);
      const u = last(s.up);
      const peak = Math.max(...s.down, ...s.up);
      return {
        title: 'Network', context: opts.showSSID ? 'Wi-Fi · Home' : 'Wi-Fi', valueLines: [`↓ ${rate(d)}`, `↑ ${rate(u)}`],
        commands: ['Open Network Settings'],
        sections: {
          graph: { history: 'network', node: <Tile right={`Peak ${rate(peak)}`}><MirrorChart upper={s.down} lower={s.up} max={peak} colors={['#0a84ff', '#ff3b30']} overlaid={opts.netGraph === 'overlaid'} /><Legend items={[['Download', rate(d), '#0a84ff'], ['Upload', rate(u), '#ff3b30']]} /></Tile> },
          interfaces: { node: (
            <Tile title="INTERFACES">
              <Row label="Wi-Fi" sub={opts.bsdNames ? 'en0' : undefined} value={`↓ ${rate(d)}  ↑ ${rate(u)}`} strong />
              <div class="text-[10.5px] leading-snug text-[#86868b]">192.168.1.24<br />Channel 36 (5 GHz) · −52 dBm · 866 Mbps</div>
              {opts.showOffAdapters && <><Divider /><Row label="Thunderbolt Bridge" sub={opts.bsdNames ? 'bridge0' : undefined} value="Not Connected" /><Row label="Ethernet" sub={opts.bsdNames ? 'en7' : undefined} value="Not Connected" /></>}
            </Tile>
          ) },
          addresses: { node: (
            <Tile title="ADDRESSES">
              <CopyRow label="Interface" value="Wi-Fi (en0)" /><CopyRow label="IPv4" value="192.168.1.24" /><CopyRow label="IPv6" value="fe80::1c4b:9aff:fe21:7d3e" />
              <CopyRow label="Router" value="192.168.1.1" /><CopyRow label="DNS" value="192.168.1.1" /><Row label="VPN" value="Not connected" />
            </Tile>
          ) },
          processes: { node: (
            <Tile title="PROCESSES">
              {[['safari', 0.62, 0.3], ['music', 0.25, 0.05], ['dropbox', 0.08, 0.55], ['slack', 0.05, 0.1]].map(([a, fd, fu]) => <Row key={a} label={APPS[a].name} value={`↓ ${rate(d * fd)}  ↑ ${rate(u * fu)}`} icon={<AppIcon app={APPS[a]} size={18} />} />)}
            </Tile>
          ) },
          session: { node: <Tile title="THIS SESSION"><Row label="Downloaded" value={`${(app.session.down / 1e6).toFixed(2)} GB`} /><Row label="Uploaded" value={`${(app.session.up / 1e3).toFixed(0)} MB`} /></Tile> },
        },
      };
    }
    case 'disk': {
      const r = last(s.read);
      const w = last(s.write);
      const peak = Math.max(...s.read, ...s.write, 1);
      return {
        title: 'Disk', context: `Macintosh HD · ${((DISK.total - DISK.used) / 1000).toFixed(2)} TB free`, value: `${Math.round((DISK.used / DISK.total) * 100)}%`,
        commands: ['Open Disk Utility'],
        sections: {
          activity: { history: 'disk', node: <Tile><MirrorChart upper={s.read} lower={s.write} max={peak} colors={['#30d158', '#ff9f0a']} /><Legend items={[['Read', `${r.toFixed(1)} MB/s`, '#30d158'], ['Write', `${w.toFixed(1)} MB/s`, '#ff9f0a']]} /></Tile> },
          disks: { node: (
            <Tile title="DISKS">
              <Row label="Macintosh HD" value={`${DISK.used} GB of 2 TB`} /><div class="mt-0.5 mb-2"><Meter value={(DISK.used / DISK.total) * 100} color="#0a84ff" /></div>
              {opts.showRemovable && <><Row label="Backup" sub="External" value="1.62 TB of 4 TB" /><div class="mt-0.5"><Meter value={40.5} color="#0a84ff" /></div></>}
            </Tile>
          ) },
          apps: { node: <AppsTile keys={['diskutil']} act={act} /> },
        },
      };
    }
    case 'battery': {
      const left = Math.max(5, Math.round((100 - s.charge) * 4.4));
      return {
        title: 'Battery', context: s.charge >= 100 ? 'Plugged In · Fully Charged' : `Charging · Full in ${left >= 60 ? `1 hr, ${left - 60} min` : `${left} min`}`, value: `${s.charge}%`,
        commands: ['Open Battery Settings'],
        sections: {
          graph: { history: 'battery', node: <Tile><Chart series={[{ data: Array.from({ length: 60 }, (_, i) => s.charge - (59 - i) * 0.18), color: '#30d158', fill: 0.3 }]} /><Legend items={[['Charge', `${s.charge}%`, '#30d158']]} /></Tile> },
          health: { node: <Tile title="HEALTH"><Row label="Condition" value="Normal" /><Row label="Maximum Capacity" value="96%" /><Row label="Cycle Count" value="142" /></Tile> },
          power: { node: <Tile title="POWER"><Row label="Power Source" value="Power Adapter" /><Row label="Adapter" value="96 W" /><Row label="Charging" value={`${(28 + (s.tick % 7) * 0.3).toFixed(1)} W`} /><Row label="Temperature" value={temp(31, unit)} /></Tile> },
          devices: { node: (
            <Tile title="DEVICES">
              {[['AirPods Pro', 72], ['Magic Mouse', 54]].map(([n, v]) => <div key={n}><Row label={n} value={`${v}%`} /><div class="mt-0.5 mb-1.5"><Meter value={v} color="#30d158" /></div></div>)}
            </Tile>
          ) },
        },
      };
    }
    case 'sound': {
      const out = OUTPUTS.find((o) => o.id === sound.output);
      const pageApp = sound.page && sound.apps.find((a) => a.key === sound.page);
      const playing = sound.apps.filter((a) => a.playing).length;
      const apps = sound.apps.filter((a) => !opts.hideSilent || a.playing).sort((a, b) => (b.pinned ? 1 : 0) - (a.pinned ? 1 : 0));
      return {
        title: 'Sound', context: out.name, value: sound.muted ? 'Muted' : `${sound.volume}%`,
        commands: ['Open Sound Settings'],
        sections: {
          volume: { node: (
            <Tile title="VOLUME" right={sound.muted ? 'Muted' : undefined}>
              <div class="flex items-center gap-2">
                <button type="button" aria-label={sound.muted ? 'Unmute' : 'Mute'} title={sound.muted ? 'Unmute' : 'Mute'} onClick={() => act.setSound({ muted: !sound.muted })}
                  class="flex size-7 flex-none cursor-pointer items-center justify-center rounded-full" style={{ background: sound.muted ? '#8e8e93' : 'rgba(0,0,0,.08)' }}>
                  <Glyph name="sound" size={14} color={sound.muted ? '#fff' : '#3a3a3c'} />
                </button>
                <div class="flex-1"><PillSlider value={sound.muted ? 0 : sound.volume} glyph="sound" label="Output volume" color={sound.muted ? '#8e8e93' : '#5b7cf0'} onChange={(v) => act.setSound({ volume: v, muted: false })} /></div>
              </div>
            </Tile>
          ) },
          output: { node: <Tile title="OUTPUT">{OUTPUTS.map((o) => <DeviceRow key={o.id} glyph={o.glyph} name={o.name} kind={o.kind} active={o.id === sound.output} onClick={() => act.setSound({ output: o.id })} />)}</Tile> },
          appVolume: { node: (
            <Tile title="APP VOLUME" right={pageApp ? undefined : `${playing} playing`}>
              {pageApp ? <SoundAppPage a={pageApp} act={act} /> : apps.map((a) => <SoundAppRow key={a.key} a={a} app={app} act={act} />)}
              {!pageApp && !apps.length && <p class="text-[12px] text-[#86868b]">No apps are playing audio.</p>}
            </Tile>
          ) },
          mic: { node: (
            <Tile title="MICROPHONE" right={sound.micMute ? 'Mic Mute On' : undefined}>
              <div class="flex items-center gap-2">
                <button type="button" aria-pressed={sound.micMute ? 'true' : 'false'} aria-label={sound.micMute ? 'Turn Off Mic Mute' : 'Mic Mute'} title={sound.micMute ? 'Turn Off Mic Mute' : 'Mic Mute'} onClick={act.toggleMicMute}
                  class="flex size-7 flex-none cursor-pointer items-center justify-center rounded-full" style={{ background: sound.micMute ? '#ff3b30' : 'rgba(0,0,0,.08)' }}>
                  <Glyph name={sound.micMute ? 'micOff' : 'mic'} size={14} color={sound.micMute ? '#fff' : '#3a3a3c'} />
                </button>
                <div class="flex-1"><PillSlider value={sound.micMute ? 0 : sound.micLevel} glyph="mic" label="Input level" color={sound.micMute ? '#8e8e93' : '#5b7cf0'} onChange={(v) => act.setSound({ micLevel: v })} /></div>
              </div>
              <div class="mt-1.5">{INPUTS.map((o) => <DeviceRow key={o.id} glyph={o.glyph} name={o.name} kind={o.kind} active={o.id === sound.input} onClick={() => act.setSound({ input: o.id })} />)}</div>
            </Tile>
          ) },
          apps: { node: <AppsTile keys={['midi']} act={act} /> },
        },
      };
    }
    default: return null;
  }
}

// The dropdown's frame: header, tiles in the chosen order, the module's commands, Pause and Settings.
export function Dropdown({ dd, order, anchorX, paused, act, onHistory, children }) {
  const width = 320;
  const left = Math.max(8, Math.min(1280 - width - 8, anchorX - width / 2));
  const tiles = order.map(([id]) => [id, dd.sections[id]]).filter(([, sec]) => sec);
  return (
    <div role="dialog" aria-label={`${dd.title} dropdown`} class="demo-pop absolute top-[31px] z-20" style={{ left: `${left}px`, width: `${width}px` }}>
      <span class="absolute -top-[6px] size-3 rotate-45 rounded-[2px] border-t border-l border-black/10 bg-[#f7f7f8]" style={{ left: `${anchorX - left - 6}px` }} />
      <div class="max-h-[776px] overflow-y-auto rounded-[14px] border border-black/10 bg-[#f7f7f8] text-[#1d1d1f] shadow-[0_16px_44px_rgba(0,0,0,.35)]">
        <div class="flex items-start justify-between px-3.5 pt-3 pb-2.5">
          <div>
            <div class="text-[13.5px] font-bold">{dd.title}</div>
            {dd.context && <div class="text-[11px] text-[#6e6e73]">{dd.context}{paused ? ' · Paused' : ''}</div>}
          </div>
          {dd.valueLines ? (
            <div class="text-right text-[15px] leading-tight font-light tabular-nums">{dd.valueLines.map((l) => <div key={l}>{l}</div>)}</div>
          ) : (
            <div class="text-[26px] leading-none font-light tabular-nums">{dd.value}{dd.unit && <span class="ml-0.5 text-[15px] text-[#6e6e73]">{dd.unit}</span>}</div>
          )}
        </div>
        <div class="flex flex-col gap-2 px-2.5">
          {children ?? tiles.map(([id, sec]) => (
            <div key={id} onMouseEnter={sec.history ? (e) => onHistory(sec.history, e.currentTarget.offsetTop) : undefined} onMouseLeave={sec.history ? () => onHistory(null) : undefined}>
              {sec.node}
            </div>
          ))}
        </div>
        <div class="mx-3.5 mt-2.5 h-px bg-black/10" />
        <div class="px-1.5 pt-1 pb-1.5">
          {(dd.commands ?? []).map((c) => <MenuRow key={c} onClick={() => act.toast(`In Gauge, this opens ${c.replace('Open ', '')}.`)}>{c}</MenuRow>)}
          {dd.title !== 'Combined' && <MenuRow onClick={act.togglePause}>{paused ? 'Resume Monitoring' : 'Pause Monitoring'}</MenuRow>}
          <MenuRow shortcut="⌘," onClick={() => act.openSettings()}>Gauge Settings</MenuRow>
        </div>
      </div>
    </div>
  );
}

// ---- History ------------------------------------------------------------------------------------

const RANGES = [['1h', '1 Hour', 60, 60e3], ['24h', '24 Hours', 96, 15 * 60e3], ['7d', '7 Days', 84, 2 * 3600e3], ['30d', '30 Days', 90, 8 * 3600e3]];
const HISTORY = {
  cpu: [{ title: 'CPU', unit: '%', series: [['Total', '#0a84ff', 18, 12]] }],
  memory: [{ title: 'Memory Used', unit: '%', series: [['Used', '#30d158', 76, 6]] }, { title: 'Pressure', unit: '%', series: [['Pressure', '#f5c400', 52, 8]] }],
  temperature: [{ title: 'Temperature', unit: '°C', series: [['Hottest', '#ff9f0a', 47, 8]] }],
  fans: [{ title: 'Fans', unit: ' rpm', series: [['Fan 1', '#18b5c4', 1700, 500]] }],
  network: [{ title: 'Network', unit: ' MB/s', series: [['Download', '#0a84ff', 2.4, 2], ['Upload', '#ff3b30', 0.4, 0.3]] }],
  disk: [{ title: 'Disk', unit: ' MB/s', series: [['Read', '#30d158', 22, 18], ['Write', '#ff9f0a', 8, 6]] }],
  battery: [{ title: 'Battery', unit: '%', series: [['Charge', '#30d158', 70, 22]] }],
};
const NOW = new Date(2026, 11, 18, 14, 5).getTime();

function noise(seed) {
  let x = seed;
  return () => { x = (x * 9301 + 49297) % 233280; return x / 233280; };
}
function seriesFor(name, base, amp, points, seed) {
  const rnd = noise(seed + name.length * 97);
  return Array.from({ length: points }, (_, i) => {
    const avg = Math.max(0, base + Math.sin(i / 7 + seed) * amp * 0.5 + (rnd() - 0.5) * amp * 0.6);
    const spread = amp * (0.15 + rnd() * 0.35);
    return { avg, min: Math.max(0, avg - spread), max: avg + spread };
  });
}

function HistoryChart({ group, range, seed }) {
  const [hover, setHover] = useState(null);
  const [, , points, stepMs] = range;
  const data = group.series.map(([name, color, base, amp], i) => ({ name, color, pts: seriesFor(name, base, amp, points, seed + i * 13) }));
  const max = Math.max(...data.flatMap((d) => d.pts.map((p) => p.max))) * 1.1 || 1;
  const w = 420;
  const h = 150;
  const x = (i) => (i * w) / (points - 1);
  const y = (v) => h - (v / max) * (h - 6);
  const fmt = (v) => (group.unit === ' MB/s' ? v.toFixed(1) : Math.round(v).toLocaleString('en-US')) + group.unit;
  const when = (i) => {
    const t = new Date(NOW - (points - 1 - i) * stepMs);
    return range[0] === '1h' || range[0] === '24h' ? t.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' }) : t.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }) + (range[0] === '7d' ? `, ${t.getHours()}:00` : '');
  };
  return (
    <div class="mb-3">
      <div class="mb-1 text-[13px] font-semibold">{group.title}</div>
      <div class="relative" onMouseMove={(e) => { const r = e.currentTarget.getBoundingClientRect(); setHover(Math.round(((e.clientX - r.left) / r.width) * (points - 1))); }} onMouseLeave={() => setHover(null)}>
        <svg aria-hidden="true" viewBox={`0 0 ${w} ${h}`} width="100%" height={h} preserveAspectRatio="none" class="block rounded-md bg-black/[.03]">
          {[0.25, 0.5, 0.75].map((f) => <line key={f} x1="0" x2={w} y1={h * f} y2={h * f} stroke="rgba(0,0,0,.06)" />)}
          {data.map((d) => (
            <g key={d.name}>
              <path d={`${d.pts.map((p, i) => `${i ? 'L' : 'M'}${x(i)} ${y(p.max)}`).join(' ')} ${d.pts.map((p, i) => `L${x(points - 1 - i)} ${y(d.pts[points - 1 - i].min)}`).join(' ')} Z`} fill={d.color} fill-opacity=".18" />
              <path d={d.pts.map((p, i) => `${i ? 'L' : 'M'}${x(i)} ${y(p.avg)}`).join(' ')} fill="none" stroke={d.color} stroke-width="1.5" vector-effect="non-scaling-stroke" />
            </g>
          ))}
          {hover !== null && <line x1={x(hover)} x2={x(hover)} y1="0" y2={h} stroke="rgba(0,0,0,.35)" vector-effect="non-scaling-stroke" />}
        </svg>
        {hover !== null && hover >= 0 && hover < points && (
          <div class="pointer-events-none absolute top-1 rounded-md border border-black/10 bg-white px-2 py-1 text-[11px] shadow" style={{ left: `${Math.min(68, (hover / points) * 100)}%` }}>
            <div class="font-semibold">{when(hover)}</div>
            {data.map((d) => <div key={d.name} class="flex items-center gap-1"><span class="size-[7px] rounded-full" style={{ background: d.color }} />{d.name} <span class="tabular-nums">{fmt(d.pts[hover].avg)}</span></div>)}
          </div>
        )}
      </div>
      <div class="mt-1 flex justify-between text-[10px] text-[#86868b]"><span>{when(0)}</span><span>{when(points - 1)}</span></div>
      <Legend items={data.map((d) => [d.name, `avg ${fmt(d.pts.reduce((a, p) => a + p.avg, 0) / points)}`, d.color])} />
    </div>
  );
}

export function HistoryPopover({ kind, top, left, history, onEnter, onLeave, onOpenSettings }) {
  const [range, setRange] = useState(1);
  const groups = HISTORY[kind] ?? [];
  const height = 300 + (groups.length - 1) * 200;
  let body;
  if (!history.keep) body = <div class="py-16 text-center"><div class="text-[15px] font-semibold">History Is Off</div><button type="button" onClick={onOpenSettings} class="mt-2 cursor-pointer rounded-md bg-black/[.07] px-3 py-1 text-[12px]">Open Settings</button></div>;
  else if (history.cleared) body = <div class="py-16 text-center text-[15px] font-semibold">No History Yet<div class="mt-1 text-[12px] font-normal text-[#6e6e73]">Gauge records a point every few seconds.</div></div>;
  else body = groups.map((g, i) => <HistoryChart key={`${g.title}${range}`} group={g} range={RANGES[range]} seed={range * 31 + i * 7 + kind.length} />);
  return (
    <div role="dialog" aria-label="History" onMouseEnter={onEnter} onMouseLeave={onLeave}
      class="demo-pop absolute z-30 w-[460px] rounded-[14px] border border-black/10 bg-[#f7f7f8] p-4 text-[#1d1d1f] shadow-[0_16px_44px_rgba(0,0,0,.35)]"
      style={{ top: `${Math.min(top, 820 - height - 12)}px`, left: `${left}px`, minHeight: `${height}px` }}>
      <div class="mb-3 flex justify-center">
        <div role="radiogroup" aria-label="Range" class="inline-flex rounded-md bg-black/[.07] p-0.5 text-[12px]">
          {RANGES.map(([id, label], i) => (
            <button type="button" role="radio" aria-checked={i === range ? 'true' : 'false'} key={id} onClick={() => setRange(i)}
              class={`cursor-pointer rounded-[5px] px-3 py-0.5 ${i === range ? 'bg-white shadow-sm' : ''}`}>{label}</button>
          ))}
        </div>
      </div>
      {body}
    </div>
  );
}

// ---- Combined -------------------------------------------------------------------------------

export function CombinedBody({ modules, s, app, act, sectionsOrder, onOpen }) {
  if (!modules.length) return <p class="px-2 py-3 text-[12.5px] text-[#6e6e73]">Choose modules for this dropdown in Settings.</p>;
  return modules.map((key) => {
    const dd = buildDropdown(key, s, app, act);
    const first = sectionsOrder(key).map(([id]) => dd.sections[id]).find(Boolean);
    return (
      <div key={key}>
        <button type="button" onClick={() => onOpen(key)} class="mb-1 flex w-full cursor-pointer items-center gap-1.5 rounded-md px-1 py-0.5 text-left text-[12.5px] font-semibold hover:bg-black/[.05]">
          <Glyph name={MODULES[DROPDOWN_MODULE[key]].glyph} size={14} /> {DROPDOWN_TITLE[key]}<span class="ml-auto text-[#8e8e93]"><Glyph name="chevron" size={12} /></span>
        </button>
        {first?.node}
      </div>
    );
  });
}

export function useDelayed(fn, ms) {
  const t = useRef(null);
  useEffect(() => () => clearTimeout(t.current), []);
  return (...args) => { clearTimeout(t.current); t.current = setTimeout(() => fn(...args), ms); };
}

export { areaPath, linePath };
