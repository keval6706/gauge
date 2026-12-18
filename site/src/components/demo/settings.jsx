// Gauge Settings: General, a page per module, Combined, App Switcher and About, as in the app.
import { useState } from 'preact/hooks';
import { ITEMS, MODULES, MODULE_ORDER, STYLE_NAME, itemsOf, read } from './items.js';
import { ItemFace } from './menubar.jsx';
import { DROPDOWN_TITLE, SECTIONS } from './dropdowns.jsx';
import { Glyph, ModuleIcon, Switch } from './ui.jsx';

const PAGES = {
  general: { name: 'General', glyph: 'general', tint: '#8e8e93', about: 'Startup, menu bar order, refresh rate, units and updates.' },
  ...MODULES,
  combined: { name: 'Combined', glyph: 'combined', tint: '#6e5ce6', about: 'One menu bar item that shows several readings side by side. Saves room next to the notch.' },
  switcher: { name: 'App Switcher', glyph: 'switcher', tint: '#b35be0', about: 'Switch between apps and windows with ⌘Tab, with previews.' },
  about: { name: 'About', glyph: 'about', tint: '#8e8e93', about: 'Version, licence, source code and updates.' },
};
const FREQS = [['Very Slow', 5], ['Slow', 3], ['Medium', 2], ['Fast', 1]];

// ---- Form parts ------------------------------------------------------------------------------

const Group = ({ title, children, footer, right }) => (
  <section class="mb-5">
    {(title || right) && <div class="mb-2 flex items-center justify-between px-2.5"><h3 class="text-[13px] font-bold">{title}</h3>{right}</div>}
    <div class="divide-y divide-black/[.07] rounded-[10px] bg-black/[.04]">{children}</div>
    {footer && <p class="mt-1.5 px-2.5 text-[11.5px] text-[#6e6e73]">{footer}</p>}
  </section>
);

const Line = ({ label, note, children }) => (
  <div class="flex min-h-[40px] items-center gap-3 px-2.5 py-2">
    <div class="min-w-0 flex-1"><div class="text-[13px]">{label}</div>{note && <div class="text-[11px] text-[#6e6e73]">{note}</div>}</div>
    {children}
  </div>
);

export function Segmented({ options, value, onChange, label }) {
  return (
    <div role="radiogroup" aria-label={label} class="inline-flex rounded-md bg-black/[.07] p-0.5 text-[12px]">
      {options.map(([v, l]) => (
        <button type="button" role="radio" aria-checked={v === value ? 'true' : 'false'} key={String(v)} onClick={() => onChange(v)}
          class={`cursor-pointer rounded-[5px] px-2.5 py-0.5 whitespace-nowrap ${v === value ? 'bg-[#5b7cf0] text-white shadow-sm' : ''}`}>{l}</button>
      ))}
    </div>
  );
}

const Btn = ({ children, onClick, primary }) => (
  <button type="button" onClick={onClick} class={`cursor-pointer rounded-md px-2.5 py-[3px] text-[12.5px] shadow-[0_0.5px_1.5px_rgba(0,0,0,.25)] ${primary ? 'bg-[#5b7cf0] text-white' : 'bg-white hover:bg-[#f4f4f6]'}`}>{children}</button>
);

function Threshold({ on, value, min, max, step, unit, onToggle, onValue, label }) {
  return (
    <Line label={label}>
      <Switch small on={on} onChange={onToggle} label={label} />
      <input type="range" min={min} max={max} step={step} value={value} disabled={!on} aria-label={`${label} value`} onInput={(e) => onValue(Number(e.currentTarget.value))} class="w-32 accent-[#5b7cf0] disabled:opacity-40" />
      <span class="w-11 text-right text-[12.5px] tabular-nums">{value}{unit}</span>
    </Line>
  );
}

function Header({ page }) {
  const p = PAGES[page];
  return (
    <div class="mb-5 flex flex-col items-center rounded-xl bg-black/[.04] px-6 py-5 text-center">
      <ModuleIcon color={p.tint} glyph={p.glyph} size={46} />
      <h2 class="mt-2.5 text-[19px] font-bold">{p.name}</h2>
      <p class="mt-0.5 text-[12.5px] text-[#6e6e73]">{p.about}</p>
    </div>
  );
}

// ---- Menu Bar Items editor ---------------------------------------------------------------------

function InstanceOptions({ inst, onChange, onReset, onClose }) {
  const graphic = ['graph', 'ring', 'bar', 'histogram'].includes(inst.style);
  return (
    <div role="dialog" aria-label={`${STYLE_NAME[inst.style]} options`} class="demo-pop absolute top-full left-0 z-40 mt-2 w-[300px] rounded-xl border border-black/10 bg-white p-3.5 text-left shadow-[0_12px_32px_rgba(0,0,0,.25)]">
      <div class="mb-2 flex items-center justify-between"><span class="text-[13px] font-bold">{STYLE_NAME[inst.style]}</span><button type="button" aria-label="Close options" onClick={onClose} class="cursor-pointer text-[#8e8e93]">✕</button></div>
      {graphic && <div class="flex items-center justify-between py-1.5 text-[12.5px]">Show value<Switch small on={inst.showValue} onChange={(v) => onChange({ showValue: v })} label="Show value" /></div>}
      {(inst.style === 'graph' || inst.style === 'histogram') && <div class="flex items-center justify-between py-1.5 text-[12.5px]">Graph width<Segmented label="Graph width" value={inst.width} onChange={(v) => onChange({ width: v })} options={[['narrow', 'Narrow'], ['regular', 'Regular'], ['wide', 'Wide']]} /></div>}
      {!graphic && <div class="flex items-center justify-between py-1.5 text-[12.5px]">Size<Segmented label="Size" value={inst.size} onChange={(v) => onChange({ size: v })} options={[['small', 'Small'], ['regular', 'Regular']]} /></div>}
      <div class="mt-2 text-right"><Btn onClick={onReset}>Reset</Btn></div>
    </div>
  );
}

function Preview({ inst, r }) {
  return <span class="inline-flex h-[30px] items-center rounded-md bg-black/[.07] px-2 text-[#1d1d1f]"><ItemFace inst={inst} r={r} /></span>;
}

function MenuBarItems({ module, app, set, s, onEditDropdown }) {
  const [optionsFor, setOptionsFor] = useState(null);
  const mine = app.instances.filter((i) => ITEMS[i.item]?.module === module);
  const ids = itemsOf(module);
  const add = (item, style) => set.instances((all) => {
    const at = all.map((i) => ITEMS[i.item]?.module).lastIndexOf(module);
    const inst = set.newInstance(item, style);
    return at < 0 ? [...all, inst] : [...all.slice(0, at + 1), inst, ...all.slice(at + 1)];
  });
  const remove = (uid) => set.instances((all) => all.filter((i) => i.uid !== uid));
  const patch = (uid, p) => set.instances((all) => all.map((i) => (i.uid === uid ? { ...i, ...p } : i)));
  return (
    <Group title="Menu Bar Items" right={<span class="flex gap-1.5"><Btn onClick={onEditDropdown}>Edit Dropdown</Btn></span>}
      footer="Click a style to add it. To remove an item, hover it and click ×. Click an item for its options.">
      <div class="px-2.5 py-2.5">
        <div class="mb-1 text-[11px] text-[#6e6e73]">Shown</div>
        <div class={`flex min-h-[48px] flex-wrap items-center gap-2 rounded-lg border px-2 py-2 ${mine.length ? 'border-black/10 bg-white/60' : 'border-dashed border-black/20'}`}>
          {!mine.length && <span class="w-full text-center text-[12px] text-[#6e6e73]">Click a style below to show it in the menu bar.</span>}
          {mine.map((inst) => (
            <span key={inst.uid} class="group relative">
              <button type="button" aria-label={`${ITEMS[inst.item].title}, ${STYLE_NAME[inst.style]}: options`} onClick={() => setOptionsFor(optionsFor === inst.uid ? null : inst.uid)} class="cursor-pointer"><Preview inst={inst} r={read(inst.item, s, app)} /></button>
              <button type="button" aria-label={`Remove ${ITEMS[inst.item].title} ${STYLE_NAME[inst.style]}`} onClick={() => remove(inst.uid)}
                class="absolute -top-1.5 -left-1.5 hidden size-4 cursor-pointer items-center justify-center rounded-full bg-[#6e6e73] text-[10px] leading-none text-white group-hover:flex focus:flex">×</button>
              {optionsFor === inst.uid && <InstanceOptions inst={inst} onChange={(p) => patch(inst.uid, p)} onReset={() => patch(inst.uid, { showValue: false, width: 'regular', size: 'regular' })} onClose={() => setOptionsFor(null)} />}
            </span>
          ))}
        </div>
        <div class="mt-3 mb-1 text-[11px] text-[#6e6e73]">Available</div>
        {ids.map((id) => (
          <div key={id} class="mb-2">
            {ids.length > 1 && <div class="mb-1 text-[11px] text-[#6e6e73]">{ITEMS[id].title}</div>}
            <div class="flex flex-wrap gap-x-2.5 gap-y-1.5">
              {ITEMS[id].styles.map((st) => {
                const shown = mine.some((i) => i.item === id && i.style === st);
                const inst = { uid: 'p', item: id, style: st, showValue: false, width: 'regular', size: 'regular' };
                return (
                  <button type="button" key={st} onClick={() => add(id, st)} aria-label={`Add ${ITEMS[id].title} as ${STYLE_NAME[st]}`} class="group flex cursor-pointer flex-col items-start gap-0.5">
                    <span class="rounded-md ring-[#5b7cf0] group-hover:ring-2"><Preview inst={inst} r={read(id, s, app)} /></span>
                    <span class="text-[10.5px] text-[#3a3a3c]">{shown && <span class="text-[#30a14e]">✓ </span>}{STYLE_NAME[st]}</span>
                  </button>
                );
              })}
            </div>
          </div>
        ))}
      </div>
    </Group>
  );
}

// ---- Edit Dropdown sheet --------------------------------------------------------------------------

function useDragList(list, setList) {
  const [from, setFrom] = useState(null);
  return (i) => ({
    draggable: true,
    onDragStart: (e) => { setFrom(i); e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', String(i)); },
    onDragOver: (e) => e.preventDefault(),
    onDrop: (e) => {
      e.preventDefault();
      if (from === null || from === i) return;
      const next = [...list];
      const [moved] = next.splice(from, 1);
      next.splice(i, 0, moved);
      setList(next);
      setFrom(null);
    },
  });
}

function EditDropdown({ dropdown, current, onSave, onClose }) {
  const [draft, setDraft] = useState(current);
  const drag = useDragList(draft, setDraft);
  const move = (i, d) => { const n = [...draft]; const j = i + d; if (j < 0 || j >= n.length) return; [n[i], n[j]] = [n[j], n[i]]; setDraft(n); };
  return (
    <div class="absolute inset-0 z-40 flex justify-center bg-black/10">
      <div role="dialog" aria-label={`${DROPDOWN_TITLE[dropdown]} Dropdown`} class="demo-pop mt-10 h-fit w-[400px] rounded-xl border border-black/15 bg-[#f6f6f8] p-5 shadow-[0_20px_50px_rgba(0,0,0,.3)]">
        <h3 class="text-[15px] font-bold">{DROPDOWN_TITLE[dropdown]} Dropdown</h3>
        <p class="mb-3 text-[12px] text-[#6e6e73]">Choose what the dropdown shows and in what order.</p>
        <div class="mb-1 text-[12px] font-semibold">Sections</div>
        <div class="divide-y divide-black/[.07] rounded-[10px] bg-black/[.04]">
          {draft.map(([id, name, on], i) => (
            <div key={id} {...drag(i)} class="flex items-center gap-2 px-2.5 py-1.5 text-[13px]">
              <input type="checkbox" checked={on} aria-label={`Show ${name}`} onChange={() => setDraft(draft.map((d, j) => (j === i ? [d[0], d[1], !d[2]] : d)))} class="accent-[#5b7cf0]" />
              <span class="flex-1">{name}</span>
              <button type="button" aria-label={`Move ${name} up`} onClick={() => move(i, -1)} class="cursor-pointer px-1 text-[#8e8e93] hover:text-[#1d1d1f]">↑</button>
              <button type="button" aria-label={`Move ${name} down`} onClick={() => move(i, 1)} class="cursor-pointer px-1 text-[#8e8e93] hover:text-[#1d1d1f]">↓</button>
              <span class="cursor-grab text-[#8e8e93]"><Glyph name="drag" size={13} /></span>
            </div>
          ))}
        </div>
        <p class="mt-1.5 text-[11px] text-[#6e6e73]">Drag sections to reorder them.</p>
        <div class="mt-4 flex justify-between">
          <Btn onClick={() => setDraft(SECTIONS[dropdown].map(([id, n]) => [id, n, true]))}>Reset</Btn>
          <span class="flex gap-2"><Btn onClick={onClose}>Cancel</Btn><Btn primary onClick={() => { onSave(draft); onClose(); }}>Save</Btn></span>
        </div>
      </div>
    </div>
  );
}

// ---- Pages ----------------------------------------------------------------------------------------

function GeneralPage({ app, set }) {
  const [confirmClear, setConfirmClear] = useState(false);
  const [checked, setChecked] = useState(false);
  const list = app.instances;
  const drag = useDragList(list, (n) => set.instances(() => n));
  return (
    <>
      <Group><Line label="Launch at login"><Switch on={app.launchAtLogin} onChange={(v) => set.app({ launchAtLogin: v })} label="Launch at login" /></Line></Group>
      <Group title="Menu Bar Order" footer="Drag an item to move it. Items of a module that is off are dimmed and keep their place.">
        {list.map((inst, i) => {
          const spacer = inst.item === 'spacer';
          const combined = inst.item === 'combined';
          const mod = spacer ? null : combined ? 'combined' : ITEMS[inst.item].module;
          const p = spacer ? null : PAGES[mod];
          const dim = mod && !app.modulesOn[mod];
          return (
            <div key={inst.uid} {...drag(i)} class="flex min-h-[36px] cursor-grab items-center gap-2 px-2.5 py-1.5 text-[13px]" style={{ opacity: dim ? 0.45 : 1 }}>
              {spacer ? <span class="w-5 text-center text-[#8e8e93]"><Glyph name="spacer" size={14} /></span> : <ModuleIcon color={p.tint} glyph={combined ? 'combined' : ITEMS[inst.item].glyph} size={20} />}
              <span>{spacer ? 'Spacer' : combined ? 'Combined' : ITEMS[inst.item].title}</span>
              <span class="text-[#86868b]">{spacer ? '' : combined ? `${app.combined.entries.length} readings` : STYLE_NAME[inst.style]}</span>
              {spacer && <button type="button" onClick={() => set.instances((all) => all.filter((x) => x.uid !== inst.uid))} class="cursor-pointer text-[11.5px] text-[#5b7cf0] hover:underline">Remove Spacer</button>}
              <span class="ml-auto text-[#8e8e93]"><Glyph name="drag" size={13} /></span>
            </div>
          );
        })}
        <Line label={<span class="text-[#6e6e73]">A blank gap between items.</span>}><Btn onClick={() => set.instances((all) => [...all, set.newInstance('spacer', 'value')])}>Add Spacer</Btn></Line>
      </Group>
      <Group>
        <Line label="Update frequency" note={`Every ${FREQS.map(([, s]) => `${s} s`).join(' · ')}`}><Segmented label="Update frequency" value={app.freq} onChange={(v) => set.app({ freq: v })} options={FREQS.map(([l, s]) => [s, l])} /></Line>
        <Line label="Pause monitoring" note="Readings stop until you resume."><Btn onClick={set.togglePause}>{app.paused ? 'Resume' : 'Pause'}</Btn></Line>
      </Group>
      <Group><Line label="Temperature unit"><Segmented label="Temperature unit" value={app.unit} onChange={(v) => set.app({ unit: v })} options={[['C', 'Celsius (°C)'], ['F', 'Fahrenheit (°F)']]} /></Line></Group>
      <Group>
        <Line label="Keep history" note="Stored only on this Mac, for up to 30 days."><Switch on={app.history.keep} onChange={(v) => set.app({ history: { ...app.history, keep: v } })} label="Keep history" /></Line>
        <Line label={confirmClear ? 'Clear all recorded history?' : 'Recorded history'} note={confirmClear ? "This can't be undone." : undefined}>
          {confirmClear ? <span class="flex gap-2"><Btn onClick={() => setConfirmClear(false)}>Cancel</Btn><Btn primary onClick={() => { set.app({ history: { ...app.history, cleared: true } }); setConfirmClear(false); }}>Clear</Btn></span> : <Btn onClick={() => setConfirmClear(true)}>Clear History…</Btn>}
        </Line>
      </Group>
      <Group title="Hotkeys" footer="Press a module's shortcut anywhere to open or close its dropdown. The others work anywhere too.">
        {[...MODULE_ORDER.map((m) => MODULES[m].name), 'Combined', 'Next Sound Output', 'Mic Mute'].map((n) => <Line key={n} label={n}><span class="text-[12.5px] text-[#86868b]">None</span></Line>)}
      </Group>
      <Group title="Updates">
        <Line label="Automatically check for updates"><Switch on={app.autoUpdate} onChange={(v) => set.app({ autoUpdate: v })} label="Automatically check for updates" /></Line>
        <Line label={checked ? `Gauge ${app.version} is the latest version.` : `Gauge ${app.version}`}><Btn onClick={() => setChecked(true)}>Check Now</Btn></Line>
      </Group>
    </>
  );
}

function ModuleOptions({ module, app, set }) {
  const o = app.opts;
  const opt = (patch) => set.opts(patch);
  const sw = (key, label, note) => <Line key={key} label={label} note={note}><Switch on={o[key]} onChange={(v) => opt({ [key]: v })} label={label} /></Line>;
  const procs = (key) => <Line label="Top processes"><Segmented label="Top processes" value={o[key]} onChange={(v) => opt({ [key]: v })} options={[[0, 'None'], [3, '3'], [5, '5'], [10, '10']]} /></Line>;
  switch (module) {
    case 'cpu': return (
      <Group title="Options" footer="Turn on a highlight and lower it below the current load to see the menu bar item turn red.">
        <Threshold label="Highlight in red above" on={o.cpuWarnOn} value={o.cpuWarn} min={5} max={100} step={5} unit="%" onToggle={(v) => opt({ cpuWarnOn: v })} onValue={(v) => opt({ cpuWarn: v })} />
        {sw('showCores', 'Show cores')}
        <Line label="Group cores as Performance and Efficiency"><Switch on={o.groupCores && o.showCores} onChange={(v) => o.showCores && opt({ groupCores: v })} label="Group cores" /></Line>
        {procs('topProcesses')}
      </Group>
    );
    case 'memory': return (
      <Group title="Options">
        {sw('memWarnOn', 'Highlight when memory pressure is high')}
        {sw('inactiveFree', 'Count inactive memory as free')}
        {procs('memTopProcesses')}
      </Group>
    );
    case 'sensors': return (
      <Group title="Options" footer="Groups that are off are left out of the Temperatures tile.">
        <Threshold label="Highlight in red above" on={o.tempWarnOn} value={o.tempWarn} min={40} max={105} step={1} unit="°C" onToggle={(v) => opt({ tempWarnOn: v })} onValue={(v) => opt({ tempWarn: v })} />
        {['CPU', 'SoC', 'Storage', 'Battery'].map((g) => <Line key={g} label={`Show ${g}`}><Switch on={o.sensorGroups[g] !== false} onChange={(v) => opt({ sensorGroups: { ...o.sensorGroups, [g]: v } })} label={`Show ${g}`} /></Line>)}
      </Group>
    );
    case 'network': return (
      <Group title="Options">
        {sw('showOffAdapters', "Show adapters that aren't connected")}
        {sw('showSSID', 'Show Wi-Fi network name')}
        {sw('bsdNames', 'Show BSD names')}
        <Line label="Graph"><Segmented label="Graph" value={o.netGraph} onChange={(v) => opt({ netGraph: v })} options={[['centred', 'Centred'], ['overlaid', 'Overlaid']]} /></Line>
      </Group>
    );
    case 'disk': return (
      <Group title="Options">
        <Threshold label="Highlight in red above" on={o.diskWarnOn} value={o.diskWarn} min={10} max={100} step={5} unit="%" onToggle={(v) => opt({ diskWarnOn: v })} onValue={(v) => opt({ diskWarn: v })} />
        {sw('purgeable', 'Count purgeable space as free')}
        {sw('showRemovable', 'Show removable disks')}
      </Group>
    );
    case 'battery': return (
      <Group title="Options">
        <Threshold label="Highlight in red below" on={o.batWarnOn} value={o.batWarn} min={5} max={50} step={5} unit="%" onToggle={(v) => opt({ batWarnOn: v })} onValue={(v) => opt({ batWarn: v })} />
        {sw('airpodsOne', 'AirPods as one item')}
      </Group>
    );
    case 'sound': return (
      <Group title="Options">
        {sw('lowerOnUnplug', 'Lower volume when headphones disconnect')}
        {sw('finerSteps', 'Finer volume key steps')}
        {sw('callsUnmute', 'Let call apps turn off Mic Mute')}
        {sw('hideSilent', "Hide apps that aren't playing")}
      </Group>
    );
    default: return null;
  }
}

function CombinedPage({ app, set, s }) {
  const c = app.combined;
  const candidates = ['cpu', 'memory', 'temperature', 'network', 'disk', 'battery', 'cpu.gpu', 'fans'];
  const toggleEntry = (id) => set.app({ combined: { ...c, entries: c.entries.includes(id) ? c.entries.filter((e) => e !== id) : [...c.entries, id] } });
  const dropdowns = ['cpu', 'memory', 'temperature', 'network', 'disk', 'battery', 'sound'];
  const toggleDd = (id) => set.app({ combined: { ...c, modules: c.modules.includes(id) ? c.modules.filter((e) => e !== id) : [...c.modules, id] } });
  return (
    <>
      <Group title="Preview">
        <div class="flex justify-end rounded-[10px] bg-[#2b3550] px-3 py-1.5 text-white">
          <span class="inline-flex items-center gap-1.5">{c.entries.map((id) => <ItemFace key={id} inst={{ item: id, style: 'value', size: 'regular' }} r={read(id, s, app)} />)}</span>
        </div>
      </Group>
      <Group title="In the Menu Bar">
        {candidates.map((id) => <Line key={id} label={ITEMS[id].title} note={STYLE_NAME.value}><Switch on={c.entries.includes(id)} onChange={() => toggleEntry(id)} label={`${ITEMS[id].title} in Combined`} /></Line>)}
      </Group>
      <Group title="In the Dropdown">
        {dropdowns.map((id) => <Line key={id} label={DROPDOWN_TITLE[id]}><Switch on={c.modules.includes(id)} onChange={() => toggleDd(id)} label={`${DROPDOWN_TITLE[id]} in the Combined dropdown`} /></Line>)}
      </Group>
    </>
  );
}

function SwitcherPage({ app, set, onTry }) {
  const sw = app.switcher;
  const put = (p) => set.app({ switcher: { ...sw, ...p } });
  const layouts = [
    ['previews', 'Window previews', 'One preview per window.', [26, 34, 26]],
    ['icons', 'Large icons', 'One icon per app, its windows above.', [14, 20, 14, 14]],
    ['list', 'Simple list', 'Icons and titles, no pictures. Needs no Screen Recording.', [10, 40, 10]],
  ];
  return (
    <>
      <Group title="Shortcuts" footer="In this demo, hold ⌥ and press Tab, because the browser keeps ⌘Tab for itself.">
        <Line label="Apps"><kbd class="rounded bg-white px-1.5 text-[12px] shadow-sm">⌘ ⇥</kbd></Line>
        <Line label="Windows of the front app"><kbd class="rounded bg-white px-1.5 text-[12px] shadow-sm">⌘ `</kbd></Line>
        <Line label="Replace macOS ⌘Tab and ⌘`"><Switch on={sw.replace} onChange={(v) => put({ replace: v })} label="Replace macOS ⌘Tab" /></Line>
        <Line label="Try it here" note={app.modulesOn.switcher ? 'Or hold ⌥ and press Tab.' : 'Turn on App Switcher in the sidebar first.'}><Btn primary onClick={onTry}>Open App Switcher</Btn></Line>
      </Group>
      <Group title="Layout">
        <div class="grid grid-cols-3 gap-2.5 p-2.5">
          {layouts.map(([id, name, note, bars]) => (
            <button type="button" key={id} aria-pressed={sw.layout === id ? 'true' : 'false'} onClick={() => put({ layout: id })}
              class={`cursor-pointer rounded-[10px] border p-2 text-left ${sw.layout === id ? 'border-[#5b7cf0] bg-[#5b7cf0]/10' : 'border-black/10 bg-white'}`}>
              <span class="mb-1.5 flex h-14 items-center justify-center gap-1.5 rounded-md bg-[#2a2a2c]">
                {bars.map((b, i) => <span key={i} class="rounded-[3px]" style={{ width: `${b}px`, height: id === 'list' && i === 1 ? '4px' : id === 'icons' ? `${b}px` : '22px', background: i === 1 ? '#5b7cf0' : '#8e8e93' }} />)}
              </span>
              <span class="block text-[12.5px] font-semibold">{name}</span>
              <span class="block text-[10.5px] leading-snug text-[#6e6e73]">{note}</span>
            </button>
          ))}
        </div>
      </Group>
      <Group title="Options">
        <Line label="Appearance delay" note="A quick tap switches back without showing the panel.">
          <input type="range" min="0" max="500" step="50" value={sw.delay} aria-label="Appearance delay" onInput={(e) => put({ delay: Number(e.currentTarget.value) })} class="w-32 accent-[#5b7cf0]" /><span class="w-14 text-right text-[12.5px] tabular-nums">{sw.delay} ms</span>
        </Line>
        <Line label="Preview size"><Segmented label="Preview size" value={sw.size} onChange={(v) => put({ size: v })} options={[[0.75, 'Small'], [1, 'Normal'], [1.25, 'Large']]} /></Line>
        <Line label="Show one entry per app" note="Groups an app's windows into one entry."><Switch on={sw.perApp} onChange={(v) => put({ perApp: v })} label="Show one entry per app" /></Line>
        <Line label="Instant selection" note="Moves the highlight without animation."><Switch on={sw.instant} onChange={(v) => put({ instant: v })} label="Instant selection" /></Line>
      </Group>
      <Group title="What's listed">
        <Line label="Minimized windows"><Switch on={sw.minimized} onChange={(v) => put({ minimized: v })} label="Minimized windows" /></Line>
        <Line label="Apps with no open window"><Switch on={sw.windowless} onChange={(v) => put({ windowless: v })} label="Apps with no open window" /></Line>
      </Group>
    </>
  );
}

function AboutPage({ app, onQuit }) {
  const [checked, setChecked] = useState(false);
  return (
    <div class="flex flex-col items-center pt-2 text-center">
      <div class="text-[13px] text-[#6e6e73]">Version {app.version}</div>
      <div class="mt-1 text-[12.5px]">MIT License</div>
      <a href="https://github.com/kevalgangani/gauge" target="_blank" rel="noopener" class="mt-1 text-[12.5px] text-[#5b7cf0] hover:underline">Source code on GitHub</a>
      <div class="mt-4"><Btn onClick={() => setChecked(true)}>Check for Updates</Btn></div>
      {checked && <p class="mt-2 text-[12px] text-[#6e6e73]">Gauge {app.version} is the latest version.</p>}
      <div class="mt-6"><Btn onClick={onQuit}>Quit Gauge</Btn></div>
      <p class="mt-1.5 text-[11.5px] text-[#6e6e73]">Quitting removes Gauge from the menu bar.</p>
    </div>
  );
}

// ---- Window -----------------------------------------------------------------------------------------

export function SettingsWindow({ app, set, s, page, onPage, onClose, onTrySwitcher, onQuit }) {
  const [editing, setEditing] = useState(null);
  const sidebar = [['general'], ['Modules', ...MODULE_ORDER, 'combined'], ['Tools', 'switcher'], ['Gauge', 'about']];
  const dropdownFor = { cpu: 'cpu', memory: 'memory', sensors: 'temperature', network: 'network', disk: 'disk', battery: 'battery', sound: 'sound' };
  return (
    <div role="dialog" aria-label="Gauge Settings" class="demo-pop absolute top-[110px] left-[250px] z-30 flex h-[560px] w-[780px] overflow-hidden rounded-xl border border-black/25 text-[#1d1d1f] shadow-[0_30px_80px_rgba(0,0,0,.5)]">
      <nav aria-label="Settings sections" class="flex w-[214px] flex-none flex-col overflow-y-auto bg-[#e6e6ea]/[.97] px-2.5 pt-3 pb-3">
        <div class="mb-4 flex gap-2 px-1.5">
          <button type="button" aria-label="Close Settings" onClick={onClose} class="size-3 cursor-pointer rounded-full bg-[#ff5f57]" />
          <span class="size-3 rounded-full bg-[#d0d0d4]" /><span class="size-3 rounded-full bg-[#d0d0d4]" />
        </div>
        {sidebar.map(([head, ...rest]) => {
          const keys = rest.length ? rest : [head];
          return (
            <div key={head} class="mb-2.5">
              {rest.length > 0 && <div class="px-2 pb-1 text-[11px] font-semibold text-[#6e6e73]">{head}</div>}
              {keys.map((k) => {
                const p = PAGES[k];
                const togglable = k in app.modulesOn;
                return (
                  <div key={k} class={`flex items-center gap-2 rounded-[7px] px-2 py-[5px] ${k === page ? 'bg-[#5b7cf0] text-white' : ''}`}>
                    <button type="button" onClick={() => onPage(k)} aria-current={k === page ? 'page' : undefined} class="flex flex-1 cursor-pointer items-center gap-2 text-left text-[13px]">
                      <ModuleIcon color={p.tint} glyph={p.glyph} size={20} /><span>{p.name}</span>
                    </button>
                    {togglable && <Switch small on={app.modulesOn[k]} onChange={(v) => set.module(k, v)} label={`${p.name} on`} />}
                  </div>
                );
              })}
            </div>
          );
        })}
      </nav>
      <div class="relative flex flex-1 flex-col bg-[#fbfbfc]">
        <div class="border-b border-black/[.08] px-5 py-3 text-[15px] font-semibold">{PAGES[page].name}</div>
        <div class="flex-1 overflow-y-auto px-5 pt-5 pb-2">
          <Header page={page} />
          {page === 'general' && <GeneralPage app={app} set={set} />}
          {MODULES[page] && (
            <>
              {!app.modulesOn[page] && <p class="mb-4 rounded-lg bg-[#fff4d6] px-3 py-2 text-[12.5px]">{MODULES[page].name} is off. Turn it on in the sidebar to show its items.</p>}
              <MenuBarItems module={page} app={app} set={set} s={s} onEditDropdown={() => setEditing(dropdownFor[page])} />
              <ModuleOptions module={page} app={app} set={set} />
            </>
          )}
          {page === 'combined' && <CombinedPage app={app} set={set} s={s} />}
          {page === 'switcher' && <SwitcherPage app={app} set={set} onTry={onTrySwitcher} />}
          {page === 'about' && <AboutPage app={app} onQuit={onQuit} />}
        </div>
        {editing && <EditDropdown dropdown={editing} current={app.sections[editing]} onSave={(list) => set.sections(editing, list)} onClose={() => setEditing(null)} />}
      </div>
    </div>
  );
}
