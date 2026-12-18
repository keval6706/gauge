// "Try Gauge live": a Mac desktop with Gauge's menu bar, drawn in the browser.
// Readings move every second (still under Reduce Motion), each item opens its dropdown,
// and the Settings window turns modules on or off and changes their menu bar style.
// The data is made up for the demo; the layout follows the app's real dropdowns.
import { useEffect, useMemo, useRef, useState } from 'preact/hooks';

const W = 1280;
const H = 820;

const ICON = {
  cpu: 'M9 2v3M15 2v3M9 19v3M15 19v3M2 9h3M2 15h3M19 9h3M19 15h3M6 6h12v12H6z',
  mem: 'M3 7h18v10H3zM7 7v10M11 7v10M15 7v10',
  temp: 'M14 14.8V4a2 2 0 0 0-4 0v10.8a4 4 0 1 0 4 0z',
  net: 'M7 4v14M3 14l4 4 4-4M17 20V6M13 10l4-4 4 4',
  bat: 'M2 8h16v8H2zM21 11v2',
  snd: 'M11 5 6 9H3v6h3l5 4zM15.5 8.5a5 5 0 0 1 0 7',
};
const META = {
  cpu: { name: 'CPU', short: 'CPU', color: '#ff3b30', blurb: 'Processor load, cores and the busiest processes.', styles: ['value', 'label', 'graph', 'ring', 'bar'] },
  mem: { name: 'Memory', short: 'MEM', color: '#34c759', blurb: 'Memory used, pressure and swap.', styles: ['value', 'label', 'graph', 'ring', 'bar'] },
  temp: { name: 'Sensors', short: 'TEMP', color: '#ff9500', blurb: 'Temperatures and fans.', styles: ['value', 'label', 'graph'] },
  net: { name: 'Network', short: 'NET', color: '#af52de', blurb: 'Upload and download speeds.', styles: ['value', 'label', 'graph'] },
  bat: { name: 'Battery', short: 'BAT', color: '#30b0c7', blurb: 'Charge, health and power.', styles: ['value', 'ring', 'bar'] },
  snd: { name: 'Sound', short: 'VOL', color: '#007aff', blurb: 'Outputs, app volume and Mic Mute.', styles: ['value', 'label', 'bar'] },
};
const ORDER = ['cpu', 'mem', 'temp', 'net', 'bat', 'snd'];
const STYLE_LABEL = { value: 'Symbol and value', label: 'Label and value', graph: 'Graph', ring: 'Ring', bar: 'Bar' };
const itemWidth = (k, st) => ({ value: k === 'net' ? 92 : 64, label: k === 'net' ? 88 : 60, graph: 92, ring: 34, bar: 30 })[st];

const seed = (n, base, amp) => Array.from({ length: n }, (_, i) => Math.max(1, Math.min(99, base + Math.sin(i / 3) * amp + (i % 5) - 2)));
const line = (a, w, h, max) => a.map((v, i) => `${i ? 'L' : 'M'}${((i * w) / (a.length - 1)).toFixed(1)} ${(h - 1 - (v / max) * (h - 4)).toFixed(1)}`).join(' ');
const area = (a, w, h, max) => `${line(a, w, h, max)} L${w} ${h} L0 ${h} Z`;
const walk = (v, lo, hi, step) => Math.max(lo, Math.min(hi, v + (Math.random() - 0.5) * step));
const push = (a, v) => [...a.slice(1), v];
const last = (a) => Math.round(a[a.length - 1]);

function initialData() {
  return {
    cpu: seed(40, 14, 6), mem: seed(40, 78, 1), temp: seed(40, 46, 2), down: seed(40, 30, 18), up: seed(40, 8, 4),
    cores: [6, 4, 5, 3, 4, 7, 5, 4, 3, 2, 38, 30, 22, 18],
  };
}

function useReducedMotion() {
  const [reduced, setReduced] = useState(false);
  useEffect(() => {
    const mq = window.matchMedia('(prefers-reduced-motion: reduce)');
    const sync = () => setReduced(mq.matches);
    sync();
    mq.addEventListener('change', sync);
    return () => mq.removeEventListener('change', sync);
  }, []);
  return reduced;
}

function useScale(ref) {
  const [scale, setScale] = useState(1);
  useEffect(() => {
    const observer = new ResizeObserver(([entry]) => setScale(Math.min(1, entry.contentRect.width / W)));
    observer.observe(ref.current);
    return () => observer.disconnect();
  }, []);
  return scale;
}

const Icon = ({ d, size = 14, color = 'currentColor', width = 2.2 }) => (
  <svg aria-hidden="true" viewBox="0 0 24 24" width={size} height={size} fill="none" stroke={color} stroke-width={width} stroke-linecap="round" stroke-linejoin="round"><path d={d} /></svg>
);
const Dot = ({ color }) => <span class="size-2 flex-none rounded-full" style={{ background: color }} />;

function dropdowns(d, text, pct) {
  const chart = (title, right, a, max, color) => ({ title, right, chart: { area: area(a, 280, 60, max), line: line(a, 280, 60, max), color } });
  const rows = (...r) => r.map(([label, value, color, meter]) => ({ label, value, color, meter }));
  return {
    cpu: { title: 'CPU', sub: 'Apple M4 Max, 14 cores', big: text.cpu, tiles: [
      { ...chart('LOAD', 'Last 40 s', d.cpu, 100, '#ff3b30'), rows: rows(['System', `${Math.round(pct.cpu * 0.4)}%`, '#ff3b30'], ['User', `${Math.round(pct.cpu * 0.6)}%`, '#007aff']) },
      { title: 'CORES', right: '10 Performance, 4 Efficiency', bars: d.cores },
      { title: 'TOP PROCESSES', right: '% CPU', rows: rows(['Safari', `${Math.round(pct.cpu * 0.35)}%`, '#007aff'], ['Xcode', `${Math.round(pct.cpu * 0.25)}%`, '#5ac8fa'], ['Music', '3%', '#ff2d55']) },
    ] },
    mem: { title: 'Memory', sub: '28.4 GB of 36 GB used', big: text.mem, tiles: [
      chart('PRESSURE', 'Normal', d.mem.map((v) => v * 0.55), 100, '#34c759'),
      { title: 'BREAKDOWN', rows: rows(['App', '9.6 GB', '#007aff', 34], ['Wired', '4.6 GB', '#ff9500', 16], ['Compressed', '14.2 GB', '#af52de', 50], ['Swap used', '769 MB', '#8e8e93']) },
    ] },
    temp: { title: 'Temperature', sub: 'Hottest: SoC sensor 5', big: text.temp, tiles: [
      chart('HOTTEST', `${pct.temp}°C`, d.temp, 100, '#ff9500'),
      { title: 'TEMPERATURES', rows: rows(['CPU, average of 10', `${pct.temp - 2}°C`, '#ff3b30'], ['GPU, average of 8', `${pct.temp - 6}°C`, '#af52de'], ['Storage', '33°C', '#8e8e93'], ['Battery', '31°C', '#30b0c7']) },
    ] },
    net: { title: 'Network', sub: 'Wi-Fi (en0)', big: text.net, tiles: [
      chart('DOWNLOAD', text.net, d.down, 100, '#af52de'),
      chart('UPLOAD', `${Math.round(last(d.up) * 10)} KB/s`, d.up, 100, '#ff9500'),
      { title: 'BUSIEST APPS', right: 'Down', rows: rows(['Safari', `${(pct.net / 14).toFixed(1)} MB/s`, '#007aff'], ['Music', '640 KB/s', '#ff2d55']) },
    ] },
    bat: { title: 'Battery', sub: 'On power adapter, charging', big: text.bat, tiles: [
      { title: 'CHARGE', right: '1 hr 05 min to full', rows: rows(['Charge', text.bat, '#34c759', pct.bat]) },
      { title: 'HEALTH', rows: rows(['Maximum capacity', '96%', '#30b0c7'], ['Cycle count', '142', '#8e8e93'], ['AirPods Pro', '72%', '#007aff']) },
    ] },
    snd: { title: 'Sound', sub: 'MacBook Pro Speakers', big: text.snd, tiles: [
      { title: 'OUTPUT', rows: rows(['Volume', text.snd, '#007aff', pct.snd], ['AirPods Pro', 'Bluetooth', '#8e8e93'], ['Studio Display', 'USB-C', '#8e8e93']) },
      { title: 'APP VOLUME', right: '3 playing', rows: rows(['Music', '140%', '#ff2d55', 70], ['Safari', '65%', '#007aff', 32], ['Slack', 'Muted', '#8e8e93', 0]) },
      { title: 'MICROPHONE', right: 'Mic Mute off', rows: rows(['MacBook Pro Microphone', '72%', '#34c759']) },
    ] },
  };
}

function MenuItem({ k, style, text, pct, spark, open, onToggle }) {
  const showIcon = style === 'value' || style === 'graph';
  return (
    <button type="button" aria-label={`${META[k].name} ${text}`} aria-expanded={open ? 'true' : 'false'} onClick={onToggle}
      class="inline-flex h-6 cursor-pointer items-center justify-center gap-[5px] rounded-[5px] px-[7px] text-[12.5px] font-semibold whitespace-nowrap text-white tabular-nums hover:bg-white/15"
      style={{ width: `${itemWidth(k, style)}px`, background: open ? 'rgba(255,255,255,.22)' : undefined }}>
      {showIcon && <Icon d={ICON[k]} />}
      {style === 'label' && <span class="flex flex-col items-start gap-px leading-none"><span class="text-[8.5px] opacity-80">{META[k].short}</span><span>{text}</span></span>}
      {style === 'graph' && <svg aria-hidden="true" viewBox="0 0 40 16" width="40" height="16"><path d={spark} fill="none" stroke="#fff" stroke-width="1.5" stroke-linejoin="round" /></svg>}
      {style === 'ring' && (
        <svg aria-hidden="true" viewBox="0 0 16 16" width="15" height="15">
          <circle cx="8" cy="8" r="6" fill="none" stroke="rgba(255,255,255,.3)" stroke-width="2.4" />
          <circle cx="8" cy="8" r="6" fill="none" stroke="#fff" stroke-width="2.4" stroke-dasharray={`${((pct / 100) * 37.7).toFixed(1)} 40`} transform="rotate(-90 8 8)" />
        </svg>
      )}
      {style === 'bar' && <span class="flex h-3.5 w-1.5 items-end overflow-hidden rounded-sm bg-white/30"><span class="w-full bg-white" style={{ height: `${Math.min(100, pct)}%` }} /></span>}
      {showIcon && <span>{text}</span>}
    </button>
  );
}

function Dropdown({ dd, right, paused, onPause, onSettings }) {
  return (
    <div role="dialog" aria-label={`${dd.title} dropdown`} class="demo-pop absolute top-8 z-20 max-h-[770px] w-80 overflow-auto rounded-[13px] border border-black/10 bg-[#f6f7f9]/95 p-3 text-[#1d1d1f] shadow-[0_18px_50px_rgba(0,0,0,.35)] backdrop-blur-2xl" style={{ right: `${right}px` }}>
      <div class="flex items-start justify-between px-1 pt-0.5 pb-2.5">
        <div><div class="text-sm font-bold">{dd.title}</div><div class="text-[11.5px] text-[#5e6470]">{dd.sub}</div></div>
        <div class="text-[27px] font-light tracking-tight tabular-nums">{dd.big}</div>
      </div>
      {dd.tiles.map((t) => (
        <div key={t.title} class="mb-2 rounded-[10px] border border-black/5 bg-white/75 px-[11px] py-2.5">
          <div class="mb-1.5 flex justify-between text-[10px] font-bold text-[#3a3f48]"><span>{t.title}</span><span class="font-medium text-[#6b717c]">{t.right}</span></div>
          {t.chart && (
            <svg aria-hidden="true" viewBox="0 0 280 60" width="100%" height="60" preserveAspectRatio="none" class="block">
              <path d={t.chart.area} fill={`${t.chart.color}33`} />
              <path d={t.chart.line} fill="none" stroke={t.chart.color} stroke-width="1.6" stroke-linejoin="round" />
            </svg>
          )}
          {t.bars && (
            <div class="flex h-[34px] items-end gap-[3px]">
              {t.bars.map((v, i) => <div key={i} class="flex-1 rounded-sm" style={{ height: `${Math.max(6, v)}%`, background: i > 9 ? '#5ac8fa' : '#007aff' }} />)}
            </div>
          )}
          {(t.rows ?? []).map((r) => (
            <div key={r.label}>
              <div class="flex items-center gap-[7px] py-[3px] text-[12.5px]"><Dot color={r.color} /><span class="min-w-0 flex-1 truncate">{r.label}</span><span class="text-[#3a3f48] tabular-nums">{r.value}</span></div>
              {r.meter !== undefined && <div class="mt-px mb-1.5 h-[5px] rounded-full bg-black/10"><div class="h-[5px] rounded-full" style={{ width: `${Math.round(r.meter)}%`, background: r.color }} /></div>}
            </div>
          ))}
        </div>
      ))}
      <div class="mt-1.5 border-t border-black/10 px-1 pt-1.5">
        <button type="button" class="block w-full cursor-pointer py-1 text-left text-[13.5px] hover:text-[#0a6cff]" onClick={onPause}>{paused ? 'Resume Monitoring' : 'Pause Monitoring'}</button>
        <button type="button" class="flex w-full cursor-pointer justify-between py-1 text-left text-[13.5px] hover:text-[#0a6cff]" onClick={onSettings}><span>Gauge Settings…</span><span class="text-[#6b717c]">⌘,</span></button>
      </div>
    </div>
  );
}

function Settings({ mods, page, onPage, onToggle, onStyle, onClose }) {
  const m = mods[page];
  const chip = (c, n) => ({ width: `${n}px`, height: `${n}px`, borderRadius: `${n / 4}px`, background: c });
  return (
    <div role="dialog" aria-label="Gauge Settings" class="demo-pop absolute top-[120px] left-[200px] z-30 flex h-[470px] w-[700px] overflow-hidden rounded-xl border border-black/20 text-[#1d1d1f] shadow-[0_30px_80px_rgba(0,0,0,.45)]">
      <div class="flex w-[210px] flex-col gap-0.5 bg-[#e8eaee]/95 px-2.5 py-3">
        <div class="flex gap-2 px-1 pb-3.5 pt-0.5">
          <button type="button" aria-label="Close Settings" onClick={onClose} class="size-3 cursor-pointer rounded-full bg-[#ff5f57]" />
          <span class="size-3 rounded-full bg-[#d0d2d6]" /><span class="size-3 rounded-full bg-[#d0d2d6]" />
        </div>
        <div class="px-2 pb-1 text-[11px] font-semibold text-[#6b717c]">Modules</div>
        {ORDER.map((k) => (
          <button type="button" key={k} onClick={() => onPage(k)} aria-current={k === page ? 'page' : undefined}
            class={`flex w-full cursor-pointer items-center gap-2 rounded-[7px] px-2 py-1.5 text-left text-[13.5px] font-medium ${k === page ? 'bg-[#0a6cff] text-white' : ''}`}>
            <span class="flex flex-none items-center justify-center" style={chip(META[k].color, 20)}><Icon d={ICON[k]} size={12} color="#fff" width={2.6} /></span>
            <span class="flex-1">{META[k].name}</span>
            {!mods[k].on && <span class="text-[11px] opacity-70">Off</span>}
          </button>
        ))}
      </div>
      <div class="flex-1 overflow-auto bg-[#fbfbfc] px-6 py-[22px]">
        <div class="mb-5 flex items-center gap-3">
          <span class="flex flex-none items-center justify-center" style={chip(META[page].color, 40)}><Icon d={ICON[page]} size={22} color="#fff" /></span>
          <div><div class="text-xl font-bold">{META[page].name}</div><div class="text-[12.5px] text-[#5e6470]">{META[page].blurb}</div></div>
        </div>
        <div class="mb-[18px] flex items-center justify-between rounded-[10px] border border-[#e3e5e9] bg-white px-3.5 py-3">
          <span class="text-[13.5px]">Show in the menu bar</span>
          <button type="button" role="switch" aria-checked={m.on ? 'true' : 'false'} aria-label={`Show ${META[page].name} in the menu bar`} onClick={onToggle}
            class="relative h-[22px] w-[38px] flex-none cursor-pointer rounded-full transition-colors" style={{ background: m.on ? '#34c759' : '#d1d3d8' }}>
            <span class="absolute top-0.5 size-[18px] rounded-full bg-white shadow transition-[left]" style={{ left: m.on ? '18px' : '2px' }} />
          </button>
        </div>
        <div class="mb-2.5 text-[13px] font-bold">Menu bar style</div>
        <div class="flex flex-wrap gap-2">
          {META[page].styles.map((st) => (
            <button type="button" key={st} aria-pressed={m.style === st ? 'true' : 'false'} onClick={() => onStyle(st)}
              class={`min-h-9 cursor-pointer rounded-lg border px-3 py-2 text-[13px] font-medium ${m.style === st ? 'border-[#0a6cff] bg-[#0a6cff] text-white' : 'border-[#d8dbe1] bg-white'}`}>
              {STYLE_LABEL[st]}
            </button>
          ))}
        </div>
        <p class="mt-[18px] text-[12.5px] leading-relaxed text-[#5e6470]">Changes apply to the menu bar at once. Open a reading to see its dropdown.</p>
      </div>
    </div>
  );
}

export default function LiveDemo({ fallbackSrc, fallbackAlt }) {
  const frame = useRef(null);
  const scale = useScale(frame);
  const reduced = useReducedMotion();
  const [data, setData] = useState(initialData);
  const [open, setOpen] = useState('cpu');
  const [settings, setSettings] = useState(false);
  const [page, setPage] = useState('cpu');
  const [paused, setPaused] = useState(false);
  const [touched, setTouched] = useState(false);
  const [mods, setMods] = useState({
    cpu: { on: true, style: 'graph' }, mem: { on: true, style: 'value' }, temp: { on: true, style: 'value' },
    net: { on: true, style: 'label' }, bat: { on: true, style: 'ring' }, snd: { on: true, style: 'value' },
  });

  useEffect(() => {
    if (reduced || paused) return undefined;
    const timer = setInterval(() => {
      setData((d) => {
        const c = walk(d.cpu[39], 3, 70, 14);
        return {
          cpu: push(d.cpu, c), mem: push(d.mem, walk(d.mem[39], 72, 86, 2)), temp: push(d.temp, walk(d.temp[39], 40, 64, 3)),
          down: push(d.down, walk(d.down[39], 1, 95, 30)), up: push(d.up, walk(d.up[39], 1, 40, 8)),
          cores: d.cores.map((v, i) => walk(v, 1, i > 9 ? 80 : 40, 18)),
        };
      });
    }, 1000);
    return () => clearInterval(timer);
  }, [reduced, paused]);

  useEffect(() => {
    if (!open && !settings) return undefined;
    const onKey = (event) => { if (event.key === 'Escape') { setOpen(null); setSettings(false); } };
    frame.current.addEventListener('keydown', onKey);
    const node = frame.current;
    return () => node.removeEventListener('keydown', onKey);
  }, [open, settings]);

  const pct = { cpu: last(data.cpu), mem: last(data.mem), temp: last(data.temp), net: last(data.down), bat: 87, snd: 38 };
  const text = { cpu: `${pct.cpu}%`, mem: `${pct.mem}%`, temp: `${pct.temp}°C`, net: `${(pct.net / 10).toFixed(1)} MB/s`, bat: '87%', snd: '38%' };
  const hist = { cpu: data.cpu, mem: data.mem, temp: data.temp, net: data.down, bat: data.cpu, snd: data.cpu };
  const shown = ORDER.filter((k) => mods[k].on);
  const dds = useMemo(() => dropdowns(data, text, pct), [data]);

  let dropRight = 160;
  if (open && mods[open].on) {
    let right = 10 + 128;
    for (let i = shown.length - 1; i > shown.indexOf(open); i--) right += itemWidth(shown[i], mods[shown[i]].style) + 2;
    dropRight = Math.max(8, right + itemWidth(open, mods[open].style) / 2 - 160);
  }
  const setMod = (k, patch) => setMods((all) => ({ ...all, [k]: { ...all[k], ...patch } }));
  const openSettings = () => { setSettings(true); setOpen(null); setTouched(true); };

  return (
    <div ref={frame} class="relative w-full" style={{ height: scale < 0.55 ? 'auto' : `${H * scale}px` }}>
      {scale < 0.55 ? (
        <figure class="m-0 text-center">
          <img src={fallbackSrc} alt={fallbackAlt} width="394" height="813" class="mx-auto h-auto w-[min(100%,320px)]" />
          <figcaption class="mt-3 text-sm text-muted">Open this page on a wider screen to try Gauge live.</figcaption>
        </figure>
      ) : (
        <div class="absolute top-0 left-0 origin-top-left overflow-hidden rounded-[18px] border border-[#2c323d] font-sans shadow-[0_40px_90px_-40px_rgba(0,0,0,.9)]"
          style={{ width: `${W}px`, height: `${H}px`, transform: `scale(${scale})`, background: 'radial-gradient(130% 100% at 75% 0%,#5a76a8 0%,#33456b 40%,#1b2337 100%)' }}>
          <div class="absolute inset-x-0 top-0 z-30 flex h-7 items-center justify-between bg-[#121620]/45 pr-2.5 pl-4 text-white backdrop-blur-2xl">
            <div class="flex gap-[18px] text-[13px] font-semibold"><span>Finder</span><span class="font-normal opacity-85">File</span><span class="font-normal opacity-85">Edit</span><span class="font-normal opacity-85">View</span></div>
            <div role="toolbar" aria-label="Gauge menu bar items" class="flex items-center gap-0.5">
              {shown.map((k) => (
                <MenuItem key={k} k={k} style={mods[k].style} text={text[k]} pct={pct[k]} open={open === k}
                  spark={line(hist[k].slice(-20), 40, 16, k === 'mem' ? 100 : 70)}
                  onToggle={() => { setOpen(open === k ? null : k); setTouched(true); }} />
              ))}
              <span class="pr-1 pl-2.5 text-[13px]">Thu 18 Dec  14:05</span>
            </div>
          </div>
          {open && mods[open].on && (
            <>
              <button type="button" aria-label="Close the dropdown" onClick={() => setOpen(null)} class="absolute inset-x-0 top-7 bottom-0 z-10 cursor-default" />
              <Dropdown dd={dds[open]} right={dropRight} paused={paused} onPause={() => setPaused(!paused)} onSettings={openSettings} />
            </>
          )}
          {settings && (
            <Settings mods={mods} page={page} onPage={setPage} onClose={() => setSettings(false)}
              onToggle={() => setMod(page, { on: !mods[page].on })} onStyle={(st) => setMod(page, { style: st, on: true })} />
          )}
          {!touched && !settings && (
            <div class="absolute bottom-11 left-1/2 z-20 flex -translate-x-1/2 items-center gap-4 rounded-2xl border border-white/15 bg-[#0a0e16]/60 px-5 py-3.5 text-[15px] text-white backdrop-blur-xl">
              <span>Click any reading in the menu bar, or change how it looks.</span>
              <button type="button" onClick={openSettings} class="min-h-9 cursor-pointer rounded-lg bg-white px-3 py-2 text-[13px] font-semibold text-[#1d1d1f]">Open Settings</button>
            </div>
          )}
        </div>
      )}
    </div>
  );
}
