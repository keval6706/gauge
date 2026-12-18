// One menu bar item in any of Gauge's six styles. Used in the menu bar and in Settings' previews.
import { Glyph, linePath } from './ui.jsx';
import { ITEMS } from './items.js';

const GRAPH_W = { narrow: 24, regular: 34, wide: 50 };
const BARS = { narrow: 10, regular: 16, wide: 24 };

function Lines({ lines, size }) {
  return (
    <span class="flex flex-col leading-[1.05] tabular-nums" style={{ fontSize: `${size}px` }}>
      {lines.map((l) => <span key={l} class="whitespace-nowrap">{l}</span>)}
    </span>
  );
}

function Value({ r, small }) {
  if (r.lines) return <Lines lines={r.lines} size={9.5} />;
  return <span class="tabular-nums" style={{ fontSize: small ? '11px' : '13px' }}>{r.text}</span>;
}

export function ItemFace({ inst, r }) {
  const item = ITEMS[inst.item];
  const glyph = r.glyph ?? item.glyph;
  const sym = <Glyph name={glyph} size={15} width={1.7} />;
  const small = inst.size === 'small';

  if (r.dots) {
    return (
      <span class="inline-flex items-center gap-[3px]">{sym}
        <span class="flex flex-col gap-[2px]">{r.dots.map((on, i) => <span key={i} class="size-[6px] rounded-full border border-current" style={{ background: on ? 'currentColor' : 'transparent' }} />)}</span>
      </span>
    );
  }
  if (r.glyphOnly) return <span style={{ opacity: r.dim ? 0.45 : 1 }}>{sym}</span>;

  switch (inst.style) {
    case 'labelValue':
      return (
        <span class="flex flex-col items-start leading-[1.05]">
          <span class="text-[9px] font-medium">{item.caption}</span>
          {r.lines ? <Lines lines={r.lines} size={9} /> : <span class="text-[9px] font-semibold tabular-nums">{r.text}</span>}
        </span>
      );
    case 'graph': {
      const w = GRAPH_W[inst.width];
      const h = r.hist?.length ? r.hist.slice(-24) : [0, 0];
      return (
        <span class="inline-flex items-center gap-[3px]">
          <svg aria-hidden="true" viewBox={`0 0 ${w} 16`} width={w} height="16">
            <path d={`${linePath(h, w, 16, 100)} L${w} 16 L0 16 Z`} fill="currentColor" fill-opacity=".25" />
            <path d={linePath(h, w, 16, 100)} fill="none" stroke="currentColor" stroke-width="1.2" stroke-linejoin="round" />
          </svg>
          {inst.showValue && <Value r={r} small />}
        </span>
      );
    }
    case 'ring': {
      const c = 2 * Math.PI * 6.25;
      return (
        <span class="inline-flex items-center gap-[3px]">
          <svg aria-hidden="true" viewBox="0 0 16 16" width="15" height="15">
            <circle cx="8" cy="8" r="6.25" fill="none" stroke="currentColor" stroke-opacity=".3" stroke-width="2.5" />
            <circle cx="8" cy="8" r="6.25" fill="none" stroke="currentColor" stroke-width="2.5" stroke-dasharray={`${((Math.min(100, Math.max(0, r.pct)) / 100) * c).toFixed(2)} 50`} transform="rotate(-90 8 8)" stroke-linecap="round" />
          </svg>
          {inst.showValue && <Value r={r} small />}
        </span>
      );
    }
    case 'bar': {
      const levels = r.pair ?? [r.pct];
      return (
        <span class="inline-flex items-center gap-[3px]">
          {levels.map((p, i) => (
            <span key={i} class="flex items-end overflow-hidden rounded-[1.5px]" style={{ width: r.pair ? '3px' : '5px', height: '16px', background: 'color-mix(in srgb, currentColor 30%, transparent)' }}>
              <span class="w-full bg-current" style={{ height: `${Math.max(4, Math.min(100, p))}%` }} />
            </span>
          ))}
          {inst.showValue && <Value r={r} small />}
        </span>
      );
    }
    case 'histogram': {
      const n = BARS[inst.width];
      const h = (r.hist?.length ? r.hist : [0]).slice(-n);
      return (
        <span class="inline-flex items-center gap-[3px]">{sym}
          <span class="flex h-4 items-end gap-[.5px] rounded-[2.5px] border border-current/40 px-[1.5px] py-px" style={{ borderColor: 'color-mix(in srgb, currentColor 40%, transparent)' }}>
            {h.map((v, i) => <span key={i} class="w-[1.5px] bg-current" style={{ height: `${Math.max(1, Math.min(13, (v / 100) * 13))}px` }} />)}
          </span>
          {inst.showValue && <Value r={r} small />}
        </span>
      );
    }
    default:
      return <span class="inline-flex items-center gap-[2px]">{sym}<Value r={r} small={small} /></span>;
  }
}

export function Spacer({ inst }) {
  return <span aria-hidden="true" style={{ width: `${{ narrow: 8, regular: 16, wide: 24 }[inst.width]}px` }} />;
}
