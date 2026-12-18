// "Try Gauge live": a Mac desktop with Gauge's menu bar, drawn in the browser.
// It follows the app: the same modules, items and six styles, each dropdown's tiles,
// History beside the graphs, every Settings page, Combined, Mic Mute and the App Switcher.
// The readings, processes, devices and windows are made up for the demo.
import { useEffect, useRef, useState } from 'preact/hooks';
import { initialSim, last, step } from './demo/sim.js';
import { ITEMS, MODULE_ORDER, initialInstances, newInstance, read } from './demo/items.js';
import { ItemFace, Spacer } from './demo/menubar.jsx';
import { APPS, CombinedBody, Dropdown, HistoryPopover, SECTIONS, SOUND_APPS, buildDropdown } from './demo/dropdowns.jsx';
import { SettingsWindow } from './demo/settings.jsx';
import { SwitcherPanel, buildEntries } from './demo/switcher.jsx';
import { Glyph } from './demo/ui.jsx';

const W = 1280;
const H = 820;
const WARN = '#ff453a';

function initialApp(version) {
  return {
    version, unit: 'C', freq: 2, paused: false, launchAtLogin: true, autoUpdate: true,
    history: { keep: true, cleared: false },
    modulesOn: { ...Object.fromEntries(MODULE_ORDER.map((m) => [m, true])), combined: false, switcher: false },
    instances: initialInstances(),
    combined: { entries: ['cpu', 'memory', 'temperature'], modules: ['cpu', 'memory', 'temperature'] },
    opts: {
      cpuWarnOn: false, cpuWarn: 90, loadWarnOn: false, showCores: true, groupCores: true, topProcesses: 5,
      memWarnOn: true, inactiveFree: false, memTopProcesses: 5,
      tempWarnOn: true, tempWarn: 95, sensorGroups: {},
      showOffAdapters: true, showSSID: false, bsdNames: false, netGraph: 'centred',
      diskWarnOn: false, diskWarn: 90, purgeable: true, showRemovable: true,
      batWarnOn: true, batWarn: 20, airpodsOne: true,
      lowerOnUnplug: false, finerSteps: false, callsUnmute: true, hideSilent: false,
    },
    sound: { volume: 38, muted: false, output: 'mbp', micLevel: 72, micMute: false, input: 'mbp', apps: SOUND_APPS, page: null },
    sections: Object.fromEntries(Object.entries(SECTIONS).map(([k, list]) => [k, list.map(([id, n]) => [id, n, true])])),
    switcher: { layout: 'previews', delay: 100, size: 1, perApp: false, instant: false, minimized: true, windowless: true, replace: true },
    session: { down: 1.31e6, up: 2.2e5 },
    frontApp: 'Finder',
    quit: false,
  };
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

export default function LiveDemo({ fallbackSrc, fallbackAlt, version = '1.6.2' }) {
  const frame = useRef(null);
  const scale = useScale(frame);
  const [sim, setSim] = useState(initialSim);
  const [app, setAppState] = useState(() => initialApp(version));
  const [open, setOpen] = useState({ dd: 'cpu', x: null, uid: null });
  const [settings, setSettings] = useState(null);
  const [touched, setTouched] = useState(false);
  const [hist, setHist] = useState(null);
  const [toast, setToast] = useState(null);
  const [hud, setHud] = useState(null);
  const [sw, setSw] = useState(null);
  const timers = useRef({});
  const itemRefs = useRef({});

  const setApp = (patch) => setAppState((a) => ({ ...a, ...(typeof patch === 'function' ? patch(a) : patch) }));
  const later = (name, fn, ms) => { clearTimeout(timers.current[name]); timers.current[name] = setTimeout(fn, ms); };
  const say = (msg) => { setToast(msg); later('toast', () => setToast(null), 2600); };

  // Readings move at the chosen update frequency, and stop while paused or after Quit.
  useEffect(() => {
    if (app.paused || app.quit) return undefined;
    const timer = setInterval(() => {
      setSim((s) => {
        const next = step(s);
        setAppState((a) => ({ ...a, session: { down: a.session.down + last(next.down) * a.freq, up: a.session.up + last(next.up) * a.freq } }));
        return next;
      });
    }, app.freq * 1000);
    return () => clearInterval(timer);
  }, [app.paused, app.freq, app.quit]);

  useEffect(() => () => Object.values(timers.current).forEach(clearTimeout), []);

  // The CPU dropdown starts open; point its arrow at the CPU item once the menu bar is laid out.
  useEffect(() => {
    const first = app.instances.find((i) => i.item === 'cpu');
    const el = first && itemRefs.current[first.uid];
    if (el && open.x === null) setOpen((o) => ({ ...o, uid: first.uid, x: el.offsetLeft + el.offsetWidth / 2 }));
  }, [scale]);

  const togglePause = () => setApp((a) => ({ paused: !a.paused }));
  const toggleMicMute = () => {
    setApp((a) => ({ sound: { ...a.sound, micMute: !a.sound.micMute } }));
    setHud(!app.sound.micMute ? 'on' : 'off');
    later('hud', () => setHud(null), 1550);
  };
  const act = {
    toast: say,
    togglePause,
    toggleMicMute,
    openSettings: (page) => { setSettings(page ?? 'general'); setOpen(null); setTouched(true); },
    setSound: (patch) => setApp((a) => ({ sound: { ...a.sound, ...patch } })),
    setSoundApp: (key, patch) => setApp((a) => ({ sound: { ...a.sound, apps: a.sound.apps.map((x) => (x.key === key ? { ...x, ...patch } : x)) } })),
  };
  const set = {
    app: setApp,
    opts: (patch) => setApp((a) => ({ opts: { ...a.opts, ...patch } })),
    instances: (fn) => setApp((a) => ({ instances: fn(a.instances) })),
    newInstance,
    sections: (key, list) => setApp((a) => ({ sections: { ...a.sections, [key]: list } })),
    togglePause,
    module: (k, on) => setApp((a) => {
      let instances = a.instances;
      if (k === 'combined' && on && !instances.some((i) => i.item === 'combined')) instances = [...instances, newInstance('combined', 'value')];
      return { modulesOn: { ...a.modulesOn, [k]: on }, instances };
    }),
  };

  // ---- App Switcher: hold ⌥ and press Tab; release ⌥ to switch. -----------------------------
  const entriesFor = (query) => buildEntries(app.switcher, app.frontApp, query);
  const commit = (state) => {
    const { list } = entriesFor(state.query);
    const pick = list[state.sel];
    if (pick) setApp({ frontApp: APPS[pick.app].name });
    setSw(null);
  };
  const openSwitcher = (viaKey) => {
    if (!app.modulesOn.switcher) { say('Turn on App Switcher in Settings to try it.'); return; }
    setSettings(null); setOpen(null); setTouched(true);
    const state = { shown: !viaKey || app.switcher.delay === 0, sel: 1, query: '', viaKey };
    setSw(state);
    if (viaKey && app.switcher.delay > 0) later('sw', () => setSw((s) => (s ? { ...s, shown: true } : s)), app.switcher.delay);
    frame.current?.focus();
  };

  useEffect(() => {
    const node = frame.current;
    if (!node) return undefined;
    const onKey = (e) => {
      if (sw) {
        const { list } = entriesFor(sw.query);
        const n = Math.max(1, list.length);
        const move = (d) => setSw({ ...sw, sel: (sw.sel + d + n) % n });
        if (e.key === 'Tab') { e.preventDefault(); move(e.shiftKey ? -1 : 1); return; }
        if (e.key === 'ArrowRight' || e.key === 'ArrowDown') { e.preventDefault(); move(1); return; }
        if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') { e.preventDefault(); move(-1); return; }
        if (e.key === 'Enter') { e.preventDefault(); commit(sw); return; }
        if (e.key === 'Escape') { e.preventDefault(); setSw(null); return; }
        if (e.key === 'Backspace') { e.preventDefault(); setSw({ ...sw, query: sw.query.slice(0, -1), sel: 0 }); return; }
        if (e.key.length === 1 && !e.metaKey && !e.ctrlKey) { e.preventDefault(); setSw({ ...sw, query: sw.query + e.key, sel: 0, shown: true }); return; }
        return;
      }
      if (e.altKey && e.key === 'Tab') { e.preventDefault(); openSwitcher(true); return; }
      if (e.key === 'Escape') { setOpen(null); setSettings(null); setHist(null); }
    };
    const onKeyUp = (e) => {
      if (sw?.viaKey && e.key === 'Alt') {
        clearTimeout(timers.current.sw);
        commit(sw);
      }
    };
    node.addEventListener('keydown', onKey);
    node.addEventListener('keyup', onKeyUp);
    return () => { node.removeEventListener('keydown', onKey); node.removeEventListener('keyup', onKeyUp); };
  }, [sw, app]);

  // ---- Menu bar ------------------------------------------------------------------------------
  const visible = app.quit ? [] : app.instances.filter((i) => {
    if (i.item === 'spacer') return true;
    if (i.item === 'combined') return app.modulesOn.combined;
    return app.modulesOn[ITEMS[i.item].module];
  });

  const clickItem = (inst, e) => {
    setTouched(true);
    setHist(null);
    const dd = inst.item === 'combined' ? 'combined' : ITEMS[inst.item].dropdown;
    const x = e.currentTarget.offsetLeft + e.currentTarget.offsetWidth / 2;
    setOpen(open?.uid === inst.uid ? null : { dd, x, uid: inst.uid });
    act.setSound({ page: null });
  };

  const sectionOrder = (key) => (app.sections[key] ?? []).filter(([, , on]) => on);
  let dropdown = null;
  let ddLeft = 0;
  if (open && !app.quit && (open.x !== null)) {
    ddLeft = Math.max(8, Math.min(W - 328, open.x - 160));
    const onHistory = (kind, top) => {
      if (kind) later('hist', () => setHist({ kind, top: 31 + top }), 300);
      else later('hist', () => setHist(null), 250);
    };
    if (open.dd === 'combined') {
      dropdown = (
        <Dropdown dd={{ title: 'Combined', commands: [] }} order={[]} anchorX={open.x} paused={app.paused} act={act} onHistory={onHistory}>
          <CombinedBody modules={app.combined.modules} s={sim} app={app} act={act} sectionsOrder={sectionOrder} onOpen={(key) => setOpen({ ...open, dd: key })} />
        </Dropdown>
      );
    } else {
      const dd = buildDropdown(open.dd, sim, app, act);
      dropdown = <Dropdown dd={dd} order={sectionOrder(open.dd)} anchorX={open.x} paused={app.paused} act={act} onHistory={onHistory} />;
    }
  }
  const histLeft = ddLeft - 468 >= 8 ? ddLeft - 468 : ddLeft + 328;
  const swEntries = sw ? entriesFor(sw.query) : null;

  return (
    <div ref={frame} tabIndex={-1} class="relative w-full outline-none" style={{ height: scale < 0.55 ? 'auto' : `${H * scale}px` }}>
      {scale < 0.55 ? (
        <figure class="m-0 text-center">
          <img src={fallbackSrc} alt={fallbackAlt} width="394" height="813" class="mx-auto h-auto w-[min(100%,320px)]" />
          <figcaption class="mt-3 text-sm text-muted">Open this page on a wider screen to try Gauge live.</figcaption>
        </figure>
      ) : (
        <div class="absolute top-0 left-0 origin-top-left overflow-hidden rounded-[18px] border border-[#2c323d] font-sans shadow-[0_40px_90px_-40px_rgba(0,0,0,.9)] select-none"
          style={{ width: `${W}px`, height: `${H}px`, transform: `scale(${scale})`, background: 'radial-gradient(130% 100% at 75% 0%,#5a76a8 0%,#33456b 40%,#1b2337 100%)' }}>
          {/* Menu bar */}
          <div class="absolute inset-x-0 top-0 z-30 flex h-7 items-center justify-between bg-[#121620]/45 pr-2.5 pl-4 text-white backdrop-blur-2xl">
            <div class="flex gap-[18px] text-[13px]"><span class="font-semibold">{app.frontApp}</span>{['File', 'Edit', 'View', 'Window', 'Help'].map((m) => <span key={m} class="opacity-85">{m}</span>)}</div>
            <div role="toolbar" aria-label="Gauge menu bar items" class="flex items-center">
              {visible.map((inst) => {
                if (inst.item === 'spacer') return <Spacer key={inst.uid} inst={inst} />;
                const isOpen = open?.uid === inst.uid;
                let face;
                let label;
                if (inst.item === 'combined') {
                  face = <span class="inline-flex items-center gap-1.5">{app.combined.entries.map((id) => { const r = read(id, sim, app); return <span key={id} style={{ color: r.warn ? WARN : undefined }}><ItemFace inst={{ item: id, style: 'value', size: 'regular' }} r={r} /></span>; })}</span>;
                  label = 'Combined';
                } else {
                  const r = read(inst.item, sim, app);
                  face = <span style={{ color: r.warn ? WARN : undefined }}><ItemFace inst={inst} r={r} /></span>;
                  label = `${ITEMS[inst.item].title} ${r.lines ? r.lines.join(' ') : r.text}${r.warn ? ', above its warning' : ''}`;
                }
                return (
                  <button type="button" key={inst.uid} ref={(el) => { itemRefs.current[inst.uid] = el; }} aria-label={label} aria-expanded={isOpen ? 'true' : 'false'} onClick={(e) => clickItem(inst, e)}
                    class="inline-flex h-[22px] cursor-pointer items-center rounded-[5px] px-[6px] text-[13px] whitespace-nowrap hover:bg-white/15"
                    style={{ background: isOpen ? 'rgba(255,255,255,.22)' : undefined, opacity: app.paused ? 0.4 : 1 }}>
                    {face}
                  </button>
                );
              })}
              <span class="pr-1 pl-2.5 text-[13px]">Thu 18 Dec  14:05</span>
            </div>
          </div>

          {dropdown && (
            <>
              <button type="button" aria-label="Close the dropdown" onClick={() => { setOpen(null); setHist(null); }} class="absolute inset-x-0 top-7 bottom-0 z-10 cursor-default" />
              {dropdown}
            </>
          )}
          {dropdown && hist && (
            <HistoryPopover kind={hist.kind} top={hist.top} left={histLeft} history={app.history}
              onEnter={() => clearTimeout(timers.current.hist)} onLeave={() => later('hist', () => setHist(null), 250)}
              onOpenSettings={() => { setHist(null); act.openSettings('general'); }} />
          )}

          {settings && (
            <SettingsWindow app={app} set={set} s={sim} page={settings} onPage={setSettings} onClose={() => setSettings(null)}
              onTrySwitcher={() => openSwitcher(false)}
              onQuit={() => { setSettings(null); setOpen(null); setApp({ quit: true }); }} />
          )}

          {sw && sw.shown && (
            <div class="absolute inset-0 z-40 flex items-center justify-center" onClick={(e) => { if (e.target === e.currentTarget) setSw(null); }}>
              <SwitcherPanel sw={app.switcher} entries={swEntries.list} total={swEntries.total} sel={Math.min(sw.sel, Math.max(0, swEntries.list.length - 1))} query={sw.query}
                onHover={(i) => setSw({ ...sw, sel: i })} onPick={(i) => commit({ ...sw, sel: i })} />
            </div>
          )}

          {hud && (
            <div role="status" class="demo-pop absolute bottom-[14%] left-1/2 z-50 flex min-h-[130px] min-w-[160px] -translate-x-1/2 flex-col items-center justify-center gap-2 rounded-[18px] bg-[#e9e9ee]/85 px-6 text-[#1d1d1f] shadow-xl backdrop-blur-xl">
              <Glyph name={hud === 'on' ? 'micOff' : 'mic'} size={44} width={1.8} />
              <span class="text-[14px] font-medium">{hud === 'on' ? 'Mic Mute On' : 'Mic Mute Off'}</span>
            </div>
          )}

          {app.quit && (
            <div class="absolute bottom-11 left-1/2 z-20 flex -translate-x-1/2 items-center gap-4 rounded-2xl border border-white/15 bg-[#0a0e16]/60 px-5 py-3.5 text-[15px] text-white backdrop-blur-xl">
              <span>Gauge quit, so its items left the menu bar.</span>
              <button type="button" onClick={() => setApp({ quit: false })} class="min-h-9 cursor-pointer rounded-lg bg-white px-3 py-2 text-[13px] font-semibold text-[#1d1d1f]">Open Gauge</button>
            </div>
          )}
          {!touched && !settings && !app.quit && (
            <div class="absolute bottom-11 left-1/2 z-20 flex -translate-x-1/2 items-center gap-4 rounded-2xl border border-white/15 bg-[#0a0e16]/60 px-5 py-3.5 text-[15px] text-white backdrop-blur-xl">
              <span>Click any reading in the menu bar, or change how it looks.</span>
              <button type="button" onClick={() => act.openSettings('cpu')} class="min-h-9 cursor-pointer rounded-lg bg-white px-3 py-2 text-[13px] font-semibold text-[#1d1d1f]">Open Settings</button>
            </div>
          )}
          {toast && <div role="status" class="demo-pop absolute bottom-6 left-1/2 z-50 -translate-x-1/2 rounded-full bg-[#0a0e16]/75 px-4 py-2 text-[13px] text-white backdrop-blur-xl">{toast}</div>}
        </div>
      )}
    </div>
  );
}
