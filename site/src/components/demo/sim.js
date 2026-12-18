// Made-up readings for the demo. They drift a little every second so the menu bar feels live.
const N = 60;

const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const wave = (n, base, amp, jitter = amp * 0.3) => Array.from({ length: n }, (_, i) => clamp(base + Math.sin(i / 4) * amp + (((i * 7) % 5) / 4 - 0.5) * jitter, 0, 1e9));
export const walk = (v, lo, hi, step) => clamp(v + (Math.random() - 0.5) * step, lo, hi);
const push = (a, v) => [...a.slice(1), v];
export const last = (a) => a[a.length - 1];

export function initialSim() {
  return {
    tick: 0,
    sys: wave(N, 4, 1.5, 1), user: wave(N, 6, 2, 1),
    gpu: wave(N, 11, 4), load1: wave(N, 2.1, 0.3), load5: wave(N, 2.5, 0.12), load15: wave(N, 2.8, 0.05),
    cores: [3, 2, 4, 2, 3, 6, 2, 3, 2, 2, 42, 38, 21, 17],
    pressure: wave(N, 57, 1.5, 0), memUsed: 28.6,
    pageIns: 39, pageOuts: 0,
    hottest: wave(N, 45, 1.2, 0), fans: [1820],
    down: wave(N, 2400, 1600, 0), up: wave(N, 320, 200, 0),
    read: wave(N, 18, 14, 0), write: wave(N, 6, 5, 0),
    charge: 87,
  };
}

export function step(s) {
  const sys = walk(last(s.sys), 1, 18, 3);
  const user = walk(last(s.user), 2, 40, 6);
  return {
    ...s,
    tick: s.tick + 1,
    sys: push(s.sys, sys), user: push(s.user, user),
    gpu: push(s.gpu, walk(last(s.gpu), 2, 60, 9)),
    load1: push(s.load1, walk(last(s.load1), 0.8, 6, 0.5)),
    load5: push(s.load5, walk(last(s.load5) * 0.9 + last(s.load1) * 0.1, 1.5, 4, 0.04)),
    load15: push(s.load15, walk(last(s.load15) * 0.97 + last(s.load1) * 0.03, 2, 3.5, 0.02)),
    cores: s.cores.map((v, i) => walk(v, 1, i > 9 ? 85 : 30, i > 9 ? 22 : 6)),
    pressure: push(s.pressure, walk(last(s.pressure), 48, 66, 2)),
    memUsed: walk(s.memUsed, 27.8, 29.4, 0.2),
    pageIns: Math.round(walk(s.pageIns, 0, 120, 40)),
    pageOuts: Math.round(walk(s.pageOuts, 0, 4, 2)),
    hottest: push(s.hottest, walk(last(s.hottest), 41, 58, 1.6)),
    fans: s.fans.map((v) => Math.round(walk(v, 1200, 2600, 90))),
    down: push(s.down, walk(last(s.down), 40, 9000, 2600)),
    up: push(s.up, walk(last(s.up), 10, 1400, 300)),
    read: push(s.read, walk(last(s.read), 0, 120, 30)),
    write: push(s.write, walk(last(s.write), 0, 60, 14)),
    charge: s.tick % 30 === 29 ? Math.min(100, s.charge + 1) : s.charge,
  };
}
