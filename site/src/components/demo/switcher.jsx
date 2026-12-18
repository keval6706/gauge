// The App Switcher panel in its three layouts: window previews, large icons and a simple list.
import { APPS } from './dropdowns.jsx';
import { AppIcon } from './ui.jsx';

const WINDOWS = [
  { app: 'finder', title: 'Downloads' },
  { app: 'safari', title: 'Gauge on GitHub' },
  { app: 'xcode', title: 'Gauge — GaugeKit' },
  { app: 'safari', title: 'Astro Docs' },
  { app: 'music', title: 'Music' },
  { app: 'terminal', title: 'zsh — 120×32' },
  { app: 'slack', title: '#releases' },
  { app: 'notes', title: 'Release notes', minimized: true },
  { app: 'mail', windowless: true },
];

export function buildEntries(sw, front, query) {
  let list = WINDOWS.filter((w) => (sw.minimized || !w.minimized) && (sw.windowless || !w.windowless));
  // The front app comes first, as it does in the real switcher.
  list = [...list.filter((w) => APPS[w.app].name === front), ...list.filter((w) => APPS[w.app].name !== front)];
  if (sw.perApp) list = list.filter((w, i) => list.findIndex((x) => x.app === w.app) === i);
  const total = list.length;
  if (query) {
    const q = query.toLowerCase();
    list = list.filter((w) => APPS[w.app].name.toLowerCase().includes(q) || (w.title ?? '').toLowerCase().includes(q));
  }
  return { list, total };
}

// A drawn stand-in for a window's picture.
function Thumb({ w, width, height }) {
  const dark = w.app === 'terminal' || w.app === 'xcode' || w.app === 'music';
  const accent = { safari: '#1468e6', xcode: '#5ab0ff', music: '#f2224a', terminal: '#30d158', slack: '#4a154b', notes: '#f5c400', finder: '#2b7ff0' }[w.app] ?? '#8e8e93';
  return (
    <div class="overflow-hidden rounded-md border border-black/20 shadow" style={{ width: `${width}px`, height: `${height}px`, background: dark ? '#1e1e20' : '#fff' }}>
      <div class="flex h-[14%] min-h-3 items-center gap-1 px-1.5" style={{ background: dark ? '#2c2c2e' : '#ececee' }}>
        {['#ff5f57', '#febc2e', '#28c840'].map((c) => <span key={c} class="size-1.5 rounded-full" style={{ background: c }} />)}
      </div>
      <div class="flex h-[86%] gap-1.5 p-1.5">
        {(w.app === 'finder' || w.app === 'notes' || w.app === 'slack' || w.app === 'music') && <div class="w-1/4 rounded-sm" style={{ background: dark ? '#2c2c2e' : '#f2f2f4' }} />}
        <div class="flex flex-1 flex-col gap-1">
          {w.app === 'music' && <div class="h-1/2 rounded" style={{ background: `linear-gradient(135deg, ${accent}, #7a1cac)` }} />}
          {w.app === 'safari' && <div class="h-1/3 rounded" style={{ background: `linear-gradient(135deg, ${accent}55, ${accent}22)` }} />}
          {[0.9, 0.7, 0.8, 0.5, 0.75, 0.6].map((f, i) => <div key={i} class="h-[5px] rounded-full" style={{ width: `${f * 100}%`, background: i === 0 ? accent : dark ? '#3a3a3c' : '#e3e3e6' }} />)}
        </div>
      </div>
    </div>
  );
}

const Badge = ({ w }) => w.minimized && <span title="Minimized" class="absolute right-1.5 bottom-1.5 rounded bg-black/60 px-1 text-[10px] text-white">–</span>;

export function SwitcherPanel({ sw, entries, total, sel, query, onHover, onPick }) {
  const size = sw.size;
  const anim = sw.instant ? '' : 'transition-[transform,background-color] duration-150';
  const chip = query && (
    <div class="mx-auto mb-3 w-fit rounded-full bg-black/55 px-3 py-1 text-[13px] text-white">🔍 {query} <span class="opacity-60">{entries.length}/{total}</span></div>
  );
  const empty = !entries.length && <div class="px-16 py-10 text-[15px] text-white/80">No matches</div>;
  const selected = entries[sel];

  if (sw.layout === 'previews') {
    const cw = Math.round(200 * size);
    const th = Math.round(124 * size);
    const cols = Math.min(4, Math.max(1, entries.length));
    return (
      <div role="listbox" aria-label="App Switcher" class="demo-pop rounded-[24px] border border-white/15 bg-[#2a2c33]/75 p-5 shadow-[0_30px_80px_rgba(0,0,0,.5)] backdrop-blur-2xl">
        {chip}{empty}
        <div class="grid gap-3" style={{ gridTemplateColumns: `repeat(${cols}, ${cw}px)` }}>
          {entries.map((w, i) => (
            <button type="button" role="option" aria-selected={i === sel ? 'true' : 'false'} key={`${w.app}${w.title}`} onMouseEnter={() => onHover(i)} onClick={() => onPick(i)}
              class={`cursor-pointer rounded-[14px] border-2 p-2 text-left text-white ${anim} ${i === sel ? 'scale-100 border-[#5b7cf0] bg-white/15' : 'scale-[.97] border-transparent'}`}>
              <div class="relative flex items-center justify-center" style={{ height: `${th}px` }}>
                {w.windowless ? <AppIcon app={APPS[w.app]} size={Math.round(64 * size)} /> : <Thumb w={w} width={cw - 16} height={th} />}
                {!w.windowless && <span class="absolute bottom-1 left-1"><AppIcon app={APPS[w.app]} size={Math.round(28 * size)} /></span>}
                <Badge w={w} />
              </div>
              <div class="mt-1.5 truncate text-[12.5px] font-medium">{w.windowless ? APPS[w.app].name : w.title}</div>
              <div class="truncate text-[11px] text-white/60">{w.windowless ? 'No open window' : APPS[w.app].name}</div>
            </button>
          ))}
        </div>
      </div>
    );
  }

  // Large icons and Simple list: one icon per app, the selected app's windows above.
  const apps = entries.filter((w, i) => entries.findIndex((x) => x.app === w.app) === i);
  const selApp = selected?.app;
  const windows = entries.filter((w) => w.app === selApp && !w.windowless);
  const icon = Math.round(60 * size);
  return (
    <div class="demo-pop flex flex-col items-center gap-3">
      {chip}
      {selApp && windows.length > 0 && (
        <div class="flex gap-2.5 rounded-2xl border border-white/15 bg-[#2a2c33]/80 p-2.5 backdrop-blur-2xl">
          {windows.map((w) => sw.layout === 'icons'
            ? <div key={w.title} class="w-[160px] text-white"><div class="relative"><Thumb w={w} width={160} height={104} /><Badge w={w} /></div><div class="mt-1 truncate text-[11.5px]">{w.title}</div></div>
            : <span key={w.title} class="rounded-full bg-white/15 px-3 py-1 text-[12.5px] text-white">{w.title}</span>)}
        </div>
      )}
      <div role="listbox" aria-label="App Switcher" class="flex items-end gap-2 rounded-[22px] border border-white/15 bg-[#2a2c33]/80 px-4 py-3 shadow-[0_30px_80px_rgba(0,0,0,.5)] backdrop-blur-2xl">
        {empty}
        {apps.map((w) => {
          const i = entries.indexOf(w);
          const on = w.app === selApp;
          return (
            <button type="button" role="option" aria-selected={on ? 'true' : 'false'} key={w.app} title={APPS[w.app].name} onMouseEnter={() => onHover(i)} onClick={() => onPick(i)}
              class={`flex cursor-pointer flex-col items-center rounded-2xl p-1.5 ${anim} ${on ? 'bg-white/20' : ''} ${w.windowless ? 'opacity-70' : ''}`}>
              <AppIcon app={APPS[w.app]} size={on ? Math.round(icon * 1.15) : icon} />
            </button>
          );
        })}
      </div>
      <div class="rounded-full bg-black/45 px-3 py-1 text-[11.5px] text-white/85">{selected ? APPS[selected.app].name : ''} · Apps ⌘⇥ | Windows ⌘`</div>
    </div>
  );
}
