import fs from 'node:fs'
// 코끼리, 거북이 러프 (docs/eolla-rules.md 기준 검증용). 사용법: node scripts/friend-rough-draft.mjs out.json silhouette.json
function builder() {
  const cells = new Map(), extras = []
  const put = (x, y, z, c, force = false) => { const k = `${x},${y},${z}`; if (cells.has(k) && !force) return; cells.set(k, { p: [x, y, z], s: [1, 1, 1], c }) }
  const half = (x, y, z, s, c) => extras.push({ p: [x, y, z], s, c })
  const box = ([x0, x1], [y0, y1], [z0, z1], colorAt, o = {}) => {
    for (let x = x0; x <= x1; x++) for (let y = y0; y <= y1; y++) for (let z = z0; z <= z1; z++) {
      const ex = x === x0 || x === x1, ey = y === y0 || y === y1, ez = z === z0 || z === z1
      const ends = +ex + +ey + +ez, c = colorAt(x, y, z)
      if (ends >= 2) { const ox = x === x0 ? 0.25 : x === x1 ? -0.25 : 0, oy = y === y0 ? 0.25 : y === y1 ? -0.25 : 0, oz = z === z0 ? 0.25 : z === z1 ? -0.25 : 0; half(x + ox, y + oy, z + oz, [ox ? 0.5 : 1, oy ? 0.5 : 1, oz ? 0.5 : 1], c); continue }
      if (ends === 0 && !o.solid) continue
      put(x, y, z, c)
    }
  }
  return { cells, extras, put, half, box }
}
const mixHex = (a, b, t) => { const p = h => [16, 8, 0].map(s => (parseInt(h, 16) >> s) & 255); const x = p(a), y = p(b); return x.map((v, i) => Math.round(v + (y[i] - v) * t).toString(16).padStart(2, '0')).join('') }
function line(b, pts, w0, w1, colorAt) {
  let total = 0; const seg = []
  for (let i = 1; i < pts.length; i++) { const l = Math.hypot(...[0, 1, 2].map(k => pts[i][k] - pts[i - 1][k])); seg.push(l); total += l }
  for (let d = 0; d <= total; d += 0.35) {
    let r = d, i = 0; while (i < seg.length - 1 && r > seg[i]) { r -= seg[i]; i++ }
    const f = seg[i] ? Math.min(1, r / seg[i]) : 0, p = [0, 1, 2].map(k => pts[i][k] + (pts[i + 1][k] - pts[i][k]) * f), t = d / total
    const w = Math.max(1, Math.round(w0 + (w1 - w0) * t))
    for (let dx = 0; dx < w; dx++) for (let dy = 0; dy < w; dy++) for (let dz = 0; dz < w; dz++) b.put(Math.round(p[0] - (w - 1) / 2) + dx, Math.max(0, Math.round(p[1] - (w - 1) / 2)) + dy, Math.round(p[2] - (w - 1) / 2) + dz, colorAt(t, dy === w - 1))
  }
}
// 바닥을 따라 옆으로 나갔다가 솟아 안쪽으로 말리는 꼬리 길(도마뱀 sideTail과 같은 모양). L은 길이.
const sideTail = (root, L) => { const [x, y, z] = root, at = (a, u, bk) => [x + L * a, y + L * u, z - bk]; return [[x, y, z], at(0.25, 0, 1.2), at(0.5, 0, 2), at(0.6, 0.07, 2), at(0.67, 0.2, 1.6), at(0.68, 0.32, 1.2), at(0.63, 0.38, 1)] }


// 종족마다 다른 몸: 실제 동물 자세에 가깝게. 얼굴은 D, 머리는 몸틀과 같은 네모.
function face(b, H, E, coat, fz) {
  const dark = mixHex(coat.body, '000000', 0.84)
  for (const s of [-1, 1]) { const cx = s * (E.x + (E.w - 1) / 2), cy = E.y + (E.h - 1) / 2 - 0.4; b.half(cx, cy, fz, [1, 1.5, 0.06], dark); b.half(s * (E.x + E.w + 0.4), cy - 1.05, fz, [1.5, 0.7, 0.06], 'EC7A88') }
}
function elephant(stage, coat) {
  const b = builder(), k = { baby: 0.75, little: 0.875, grown: 1 }[stage], tr = { baby: 0.5, little: 0.75, grown: 1 }[stage]
  const L = Math.round(5 * k), W = Math.round(3 * k), legH = Math.round(3 * k)
  // 네 기둥 다리 위의 둥근 몸통(가로로 길다)
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) b.box([sx * (W - 1) - 1, sx * (W - 1) + 1].sort((a, c) => a - c), [0, legH], [sz * (L - 2) - 1, sz * (L - 2) + 1].sort((a, c) => a - c), () => coat.body, { solid: true })
  b.box([-W - 1, W + 1], [legH, legH + Math.round(5 * k)], [-L, L], (x, y, z) => (y === legH ? coat.belly : coat.body), { solid: true })
  // 머리는 몸 앞 위
  const hs = Math.round(4 * k), hy0 = legH + Math.round(2 * k), H = { x: hs, y0: hy0, y1: hy0 + 2 * hs, z0: L - 1, z1: L + 2 * hs - 2 }
  b.box([-H.x, H.x], [H.y0, H.y1], [H.z0, H.z1], () => coat.body)
  const E = { x: 1, y: H.y0 + Math.round(hs * 0.9), w: 2, h: 3 }
  face(b, H, E, coat, H.z1 + 0.53)
  const ew = Math.max(2, Math.min(H.x, Math.round(5 * tr)))
  for (const s of [-1, 1]) for (let dx = 1; dx <= ew; dx++) { const cut = dx >= ew - 1 && ew > 2 ? dx - (ew - 2) : 0; for (let y = H.y0 - 2 + cut; y <= H.y1 + 2 - cut; y++) b.put(s * (H.x + dx), y, H.z0 + 1, dx === 1 || dx === ew ? coat.body : 'D8B9B4') }
  // 긴 코: 얼굴 앞에서 바닥까지 늘어졌다가 끝이 앞으로 말린다
  const ty = Math.round(E.y - 1)
  for (let y = ty; y >= 1; y--) for (const x of [-1, 0]) b.put(x, y, H.z1 + 1 + (y < ty - 3 ? 1 : 0), coat.body)
  for (const x of [-1, 0]) { b.put(x, 0, H.z1 + 3, coat.body); b.put(x, 1, H.z1 + 4, coat.body) }
  return { id: `nat-elephant-${stage}`, cells: [...b.cells.values(), ...b.extras] }
}
function turtle(stage, coat) {
  const b = builder(), k = { baby: 0.75, little: 0.875, grown: 1 }[stage]
  const R = Math.round(6 * k), Hh = Math.round(4 * k)
  // 바닥에 엎드린 납작한 몸과 둥근 등딱지, 네 발이 옆으로 나온다
  b.box([-R + 1, R - 1], [0, 1], [-R + 1, R - 1], () => coat.belly, { solid: true })
  for (let y = 2; y <= 2 + Hh; y++) { const r = R - Math.round((y - 2) * 1.1); b.box([-r, r], [y, y], [-r, r], (x, yy, z) => (Math.abs(x) === r || Math.abs(z) === r ? coat.rim : (x + z) % 3 === 0 ? coat.mark : coat.shell), { solid: true }) }
  for (const sx of [-1, 1]) for (const sz of [-1, 1]) b.box([sx * R - 1, sx * R + 1].sort((a, c) => a - c), [0, 1], [sz * (R - 3) - 1, sz * (R - 3) + 1].sort((a, c) => a - c), () => coat.body, { solid: true })
  // 머리는 앞으로 쑥 나온다
  const hs = Math.round(3 * k), H = { x: hs, y0: 1, y1: 1 + 2 * hs, z0: R - 1, z1: R + 2 * hs }
  b.box([-H.x, H.x], [H.y0, H.y1], [H.z0, H.z1], () => coat.body)
  face(b, H, { x: 1, y: H.y0 + Math.round(hs * 0.9), w: 1, h: 2 }, coat, H.z1 + 0.53)
  return { id: `nat-turtle-${stage}`, cells: [...b.cells.values(), ...b.extras] }
}
const C = { elephant: { body: 'A9ABB5', belly: 'D6D7DC', mark: '7E808A', paw: 'D6D7DC' }, turtle: { body: 'A9B47F', belly: 'E3DDBE', paw: 'E3DDBE', shell: '9C7E54', mark: '7E6440', rim: 'C9B184' } }
const out = ['baby', 'little', 'grown'].flatMap(st => [elephant(st, C.elephant), turtle(st, C.turtle)])
fs.writeFileSync(process.argv[2], JSON.stringify(out))
fs.writeFileSync(process.argv[3], JSON.stringify(out.map(m => ({ id: m.id, cells: m.cells.map(c => ({ ...c, c: '2F2F33' })) }))))
