// Shared pieces of the demo, drawn to match Gauge's own dropdown and Settings chrome.
import { useRef } from 'preact/hooks';

// Line glyphs standing in for the SF Symbols the app uses.
export const GLYPH = {
  cpu: 'M9 2v3M15 2v3M9 19v3M15 19v3M2 9h3M2 15h3M19 9h3M19 15h3M6 6h12v12H6zM10 10h4v4h-4z',
  memory: 'M3 7h18v9H3zM6 16v3M10 16v3M14 16v3M18 16v3M7 10v3M11 10v3M15 10v3',
  sensors: 'M14 14.8V4a2 2 0 0 0-4 0v10.8a4 4 0 1 0 4 0zM12 9v8',
  network: 'M8 4v15M4 15l4 4 4-4M16 20V5M12 9l4-4 4 4',
  disk: 'M3 13h18v6H3zM3 13l3-8h12l3 8M17 16h.01',
  battery: 'M2 8h17v8H2zM22 11v2M5 11h8v2H5z',
  sound: 'M11 5 6 9H3v6h3l5 4zM15.5 8.5a5 5 0 0 1 0 7M18.5 6a9 9 0 0 1 0 12',
  combined: 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z',
  switcher: 'M8 3h13v12H8zM3 8h3M3 8v13h13v-3',
  general: 'M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM12 2v3M12 19v3M4.2 4.2l2.1 2.1M17.7 17.7l2.1 2.1M2 12h3M19 12h3M4.2 19.8l2.1-2.1M17.7 6.3l2.1-2.1',
  about: 'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20zM12 11v6M12 7h.01',
  load: 'M2 12h4l3-8 4 16 3-8h6',
  gpu: 'M2 6h20v12H2zM6 18v3M10 18v3M7 10h4v4H7zM15 10h3M15 14h3',
  fan: 'M12 12m-2 0a2 2 0 1 0 4 0 2 2 0 1 0-4 0M12 10c0-4 1-7 4-7s3 4-2 7M14 12c4 0 7 1 7 4s-4 3-7-2M12 14c0 4-1 7-4 7s-3-4 2-7M10 12c-4 0-7-1-7-4s4-3 7 2',
  mic: 'M9 4a3 3 0 0 1 6 0v7a3 3 0 0 1-6 0zM5 11a7 7 0 0 0 14 0M12 18v3',
  micOff: 'M3 3l18 18M9 9v2a3 3 0 0 0 5 2.2M15 9.3V4a3 3 0 0 0-5.7-1.3M5 11a7 7 0 0 0 11.5 5.4M19 11a7 7 0 0 1-.6 2.8M12 18v3',
  display: 'M3 4h18v12H3zM8 20h8M12 16v4',
  speaker: 'M6 3h12v18H6zM12 15m-3 0a3 3 0 1 0 6 0 3 3 0 1 0-6 0M12 7h.01',
  headphones: 'M4 15v-3a8 8 0 0 1 16 0v3M4 15h3v6H4zM17 15h3v6h-3z',
  wave: 'M3 12h2M7 8v8M11 5v14M15 8v8M19 11v2',
  lock: 'M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4',
  globe: 'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20zM2 12h20M12 2a15 15 0 0 1 0 20M12 2a15 15 0 0 0 0 20',
  wifi: 'M2 9a15 15 0 0 1 20 0M5 12.5a10 10 0 0 1 14 0M8.5 16a5 5 0 0 1 7 0M12 19.5h.01',
  bolt: 'M13 2 4 14h7l-1 8 9-12h-7z',
  plug: 'M9 2v6M15 2v6M6 8h12v4a6 6 0 0 1-12 0zM12 18v4',
  copy: 'M9 9h11v11H9zM5 15H4V4h11v1',
  pin: 'M12 17v5M5 17h14l-2-4V4H7v9z',
  eject: 'M12 5l7 9H5zM5 18h14',
  chevron: 'M9 6l6 6-6 6',
  search: 'M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14zM16 16l5 5',
  drag: 'M4 9h16M4 15h16',
  check: 'M5 12l5 5L20 7',
  spacer: 'M4 12h16M4 8v8M20 8v8',
};

export function Glyph({ name, size = 14, color = 'currentColor', width = 2, class: cls }) {
  return (
    <svg aria-hidden="true" viewBox="0 0 24 24" width={size} height={size} class={cls} fill="none" stroke={color}
      stroke-width={width} stroke-linecap="round" stroke-linejoin="round"><path d={GLYPH[name]} /></svg>
  );
}

// An app icon: a rounded square in the app's colour with its initial or glyph.
export function AppIcon({ app, size = 22 }) {
  return (
    <span class="relative inline-flex flex-none items-center justify-center font-bold text-white"
      style={{ width: `${size}px`, height: `${size}px`, borderRadius: `${size * 0.24}px`, background: app.bg, fontSize: `${size * 0.46}px` }}>
      {app.glyph ? <Glyph name={app.glyph} size={size * 0.6} color="#fff" width={2.2} /> : app.mark}
    </span>
  );
}

// Coloured square used for module icons in Settings.
export function ModuleIcon({ color, glyph, size = 20 }) {
  return (
    <span class="inline-flex flex-none items-center justify-center"
      style={{ width: `${size}px`, height: `${size}px`, borderRadius: `${size * 0.26}px`, background: color }}>
      <Glyph name={glyph} size={size * 0.62} color="#fff" width={2.2} />
    </span>
  );
}

// ---- Charts ---------------------------------------------------------------------------------

const yOf = (v, h, max) => (h - 1 - (Math.min(v, max) / max) * (h - 3)).toFixed(1);
export const linePath = (a, w, h, max) => a.map((v, i) => `${i ? 'L' : 'M'}${((i * w) / (a.length - 1)).toFixed(1)} ${yOf(v, h, max)}`).join(' ');
export const areaPath = (a, w, h, max) => `${linePath(a, w, h, max)} L${w} ${h} L0 ${h} Z`;

// A history chart: stacked series fill from the bottom, each with its own line.
export function Chart({ series, max = 100, height = 64, stacked = false }) {
  const w = 280;
  let base = series[0].data.map(() => 0);
  const layers = series.map((s) => {
    const top = stacked ? s.data.map((v, i) => v + base[i]) : s.data;
    const out = { ...s, top, bottom: stacked ? base : null };
    if (stacked) base = top;
    return out;
  });
  return (
    <svg aria-hidden="true" viewBox={`0 0 ${w} ${height}`} width="100%" height={height} preserveAspectRatio="none" class="block">
      {layers.slice().reverse().map((s) => (
        <g key={s.color}>
          <path d={areaPath(s.top, w, height, max)} fill={s.color} fill-opacity={s.fill ?? 0.22} />
          <path d={linePath(s.top, w, height, max)} fill="none" stroke={s.color} stroke-width="1.5" stroke-linejoin="round" vector-effect="non-scaling-stroke" />
        </g>
      ))}
    </svg>
  );
}

// ---- Dropdown chrome ------------------------------------------------------------------------

export function Tile({ title, right, children, class: cls = '' }) {
  return (
    <section class={`rounded-xl bg-black/[.045] px-3 py-2.5 ${cls}`}>
      {(title || right) && (
        <div class="mb-1.5 flex items-baseline justify-between gap-2 text-[9.5px] font-semibold tracking-wide text-[#6e6e73]">
          <span>{title}</span>
          {right && <span class="font-normal tracking-normal">{right}</span>}
        </div>
      )}
      {children}
    </section>
  );
}

export function Legend({ items }) {
  return (
    <div class="mt-1 flex flex-wrap gap-x-3 text-[10.5px]">
      {items.map(([label, value, color]) => (
        <span key={label} class="inline-flex items-center gap-1">
          {color && <span class="size-[7px] rounded-full" style={{ background: color }} />}
          <span>{label}</span><span class="text-[#6e6e73] tabular-nums">{value}</span>
        </span>
      ))}
    </div>
  );
}

export function Row({ label, sub, value, dot, icon, strong, children }) {
  return (
    <div class={`flex min-h-[23px] items-center gap-2 text-[12.5px] ${strong ? 'font-medium' : ''}`}>
      {dot && <span class="size-[7px] flex-none rounded-full" style={{ background: dot }} />}
      {icon}
      <span class="min-w-0 flex-1 truncate">{label}{sub && <span class="ml-1.5 text-[#86868b]">{sub}</span>}</span>
      {children}
      {value !== undefined && <span class="flex-none text-[#3a3a3c] tabular-nums">{value}</span>}
    </div>
  );
}

export function Meter({ value, color, height = 6, track = 'rgba(0,0,0,.09)' }) {
  return (
    <div class="overflow-hidden rounded-full" style={{ height: `${height}px`, background: track }}>
      <div class="h-full rounded-full" style={{ width: `${Math.max(0, Math.min(100, value))}%`, background: color }} />
    </div>
  );
}

export function SegmentBar({ parts, total, height = 6 }) {
  return (
    <div class="flex overflow-hidden rounded-full bg-black/[.09]" style={{ height: `${height}px` }}>
      {parts.map(([v, c], i) => <div key={i} style={{ width: `${(v / total) * 100}%`, background: c }} />)}
    </div>
  );
}

export const Divider = () => <div class="my-1.5 h-px bg-black/[.08]" />;

// A row in the dropdown's footer menu.
export function MenuRow({ children, shortcut, onClick, disabled }) {
  return (
    <button type="button" disabled={disabled} onClick={onClick}
      class="flex w-full cursor-pointer items-center justify-between rounded-md px-2.5 py-[3px] text-left text-[13px] hover:bg-[#0a6cff] hover:text-white disabled:cursor-default disabled:opacity-40 disabled:hover:bg-transparent disabled:hover:text-inherit">
      <span>{children}</span>{shortcut && <span class="opacity-60">{shortcut}</span>}
    </button>
  );
}

// ---- Controls -------------------------------------------------------------------------------

export function Switch({ on, onChange, label, small }) {
  const w = small ? 32 : 38;
  const h = small ? 18 : 22;
  return (
    <button type="button" role="switch" aria-checked={on ? 'true' : 'false'} aria-label={label} onClick={(e) => { e.stopPropagation(); onChange(!on); }}
      class="relative flex-none cursor-pointer rounded-full transition-colors" style={{ width: `${w}px`, height: `${h}px`, background: on ? '#5b7cf0' : 'rgba(0,0,0,.14)' }}>
      <span class="absolute top-0.5 rounded-full bg-white shadow transition-[left]" style={{ width: `${h - 4}px`, height: `${h - 4}px`, left: on ? `${w - h + 2}px` : '2px' }} />
    </button>
  );
}

// The big pill slider the Sound dropdown uses for volume and the microphone.
export function PillSlider({ value, onChange, glyph, label, color = '#5b7cf0' }) {
  const ref = useRef(null);
  const set = (clientX) => {
    const r = ref.current.getBoundingClientRect();
    onChange(Math.round(Math.max(0, Math.min(1, (clientX - r.left) / r.width)) * 100));
  };
  const drag = (e) => {
    set(e.clientX);
    const move = (ev) => set(ev.clientX);
    const up = () => { window.removeEventListener('pointermove', move); window.removeEventListener('pointerup', up); };
    window.addEventListener('pointermove', move);
    window.addEventListener('pointerup', up);
  };
  const key = (e) => {
    if (e.key === 'ArrowRight' || e.key === 'ArrowUp') { e.preventDefault(); onChange(Math.min(100, value + 5)); }
    if (e.key === 'ArrowLeft' || e.key === 'ArrowDown') { e.preventDefault(); onChange(Math.max(0, value - 5)); }
  };
  const pos = Math.max(11, value);
  return (
    <div ref={ref} role="slider" tabIndex={0} aria-label={label} aria-valuemin="0" aria-valuemax="100" aria-valuenow={value}
      onPointerDown={drag} onKeyDown={key} class="relative h-[26px] cursor-pointer touch-none rounded-full bg-black/[.09]">
      <div class="absolute inset-y-0 left-0 rounded-full" style={{ width: `calc(${pos}% + 2px)`, background: color }} />
      <span class="absolute top-1/2 left-2 -translate-y-1/2"><Glyph name={glyph} size={13} color="#fff" width={2.4} /></span>
      <span class="absolute top-1/2 size-6 -translate-y-1/2 rounded-full bg-white shadow-[0_1px_3px_rgba(0,0,0,.3)]" style={{ left: `calc(${pos}% - 12px)` }} />
    </div>
  );
}

// The thin slider of an app volume row; 100% sits at the tick, the range goes to 200%.
export function ThinSlider({ value, max = 200, onChange, label, color = '#5b7cf0', muted }) {
  const ref = useRef(null);
  const set = (clientX) => {
    const r = ref.current.getBoundingClientRect();
    onChange(Math.round((Math.max(0, Math.min(1, (clientX - r.left) / r.width)) * max) / 5) * 5);
  };
  const drag = (e) => {
    set(e.clientX);
    const move = (ev) => set(ev.clientX);
    const up = () => { window.removeEventListener('pointermove', move); window.removeEventListener('pointerup', up); };
    window.addEventListener('pointermove', move);
    window.addEventListener('pointerup', up);
  };
  const key = (e) => {
    if (e.key === 'ArrowRight' || e.key === 'ArrowUp') { e.preventDefault(); onChange(Math.min(max, value + 5)); }
    if (e.key === 'ArrowLeft' || e.key === 'ArrowDown') { e.preventDefault(); onChange(Math.max(0, value - 5)); }
  };
  const p = (value / max) * 100;
  const fill = muted ? '#8e8e93' : color;
  return (
    <div ref={ref} role="slider" tabIndex={0} aria-label={label} aria-valuemin="0" aria-valuemax={max} aria-valuenow={value}
      onPointerDown={drag} onKeyDown={key} class="relative h-4 flex-1 cursor-pointer touch-none">
      <div class="absolute top-1/2 h-1 w-full -translate-y-1/2 rounded-full bg-black/[.12]" />
      <div class="absolute top-1/2 left-0 h-1 -translate-y-1/2 rounded-full" style={{ width: `${Math.min(p, 50)}%`, background: fill }} />
      {p > 50 && <div class="absolute top-1/2 left-1/2 h-1 -translate-y-1/2 rounded-full bg-[#f0a030]" style={{ width: `${p - 50}%` }} />}
      <div class="absolute top-1/2 left-1/2 h-2 w-px -translate-y-1/2 bg-black/30" />
      <span class="absolute top-1/2 size-[15px] -translate-y-1/2 rounded-full border border-black/10 bg-white shadow-[0_1px_2px_rgba(0,0,0,.3)]" style={{ left: `calc(${p}% - 7.5px)` }} />
    </div>
  );
}

// A device row with a round icon, as in Sound's Output and Microphone tiles.
export function DeviceRow({ glyph, name, kind, active, onClick }) {
  return (
    <button type="button" onClick={onClick} aria-pressed={active ? 'true' : 'false'}
      class="flex w-full cursor-pointer items-center gap-2.5 rounded-lg px-1 py-[3px] text-left hover:bg-black/[.04]">
      <span class="flex size-[26px] flex-none items-center justify-center rounded-full" style={{ background: active ? '#5b7cf0' : 'rgba(0,0,0,.08)' }}>
        <Glyph name={glyph} size={14} color={active ? '#fff' : '#3a3a3c'} />
      </span>
      <span class="min-w-0 leading-tight">
        <span class="block truncate text-[12.5px]">{name}</span>
        {kind && <span class="block text-[10.5px] text-[#86868b]">{kind}</span>}
      </span>
    </button>
  );
}
