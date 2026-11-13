import fs from 'node:fs'
// 고양이, 강아지 확정 초안 (docs/eolla-rules.md 기준). 종족마다 다른 몸, 확정 얼굴. 사용법: FACE=final node scripts/friend-models-draft.mjs out.json
function builder() {
  const cells = new Map(), extras = []
  const put = (x, y, z, c, force = false) => { const k = `${x},${y},${z}`; if (cells.has(k) && !force) return; cells.set(k, { p: [x, y, z], s: [1, 1, 1], c }) }
  const half = (x, y, z, s, c) => extras.push({ p: [x, y, z], s, c })
  const box = ([x0, x1], [y0, y1], [z0, z1], colorAt, o = {}) => {
    for (let x = x0; x <= x1; x++) for (let y = y0; y <= y1; y++) for (let z = z0; z <= z1; z++) {
      const ex = x === x0 || x === x1, ey = y === y0 || y === y1, ez = z === z0 || z === z1
      const ends = +ex + +ey + +ez, c = colorAt(x, y, z)
      if (ends >= 2 && !(o.keepBottom && y === y0 && +ex + +ez < 2)) {
        const ox = x === x0 ? 0.25 : x === x1 ? -0.25 : 0, oy = y === y0 ? 0.25 : y === y1 ? -0.25 : 0, oz = z === z0 ? 0.25 : z === z1 ? -0.25 : 0
        half(x + ox, y + oy, z + oz, [ox ? 0.5 : 1, oy ? 0.5 : 1, oz ? 0.5 : 1], c); continue
      }
      if (ends === 0 && !o.solid) continue
      put(x, y, z, c)
    }
  }
  return { cells, extras, put, half, box }
}
const SIZES = {
  baby: { head: { x: 4, y0: 5, y1: 11, z0: -2, z1: 3 }, eye: { x: 1, y: 7, w: 2, h: 3 }, torso: [[1, 2, 3, -2, 2, 2], [3, 4, 3, -2, 2, 2]], hip: { x0: 2, x1: 4, z0: -1, z1: 1 }, leg: { x: 1, top: 3 } },
  little: { head: { x: 5, y0: 7, y1: 14, z0: -3, z1: 3 }, eye: { x: 2, y: 9, w: 2, h: 4 }, torso: [[1, 3, 4, -3, 2, 3], [4, 5, 4, -3, 2, 2], [6, 6, 3, -2, 2, 2]], hip: { x0: 2, x1: 5, z0: -2, z1: 1 }, leg: { x: 2, top: 5 } },
  grown: { head: { x: 5, y0: 9, y1: 16, z0: -3, z1: 3 }, eye: { x: 2, y: 11, w: 2, h: 4 }, torso: [[1, 4, 4, -3, 2, 3], [5, 7, 4, -3, 2, 2], [8, 8, 3, -2, 2, 2]], hip: { x0: 2, x1: 5, z0: -2, z1: 1 }, leg: { x: 2, top: 7 } },
}
const EYE = '17110E', SHINE = 'FFFFFF', CHEEK = 'F7A3AE'
// 얼굴 방식. orig는 지금 앱 얼굴(큰 네모 눈, 반짝임, 볼). 그 밖은 미니멀 눈(dot, sleepy, bean)을 얇은 조각으로 덧붙인다.
const FACE = process.env.FACE || 'orig'
const TRAIT = { baby: 0.5, little: 0.75, grown: 1 }
const mixHex = (a, b, t) => { const p = h => [16, 8, 0].map(s => (parseInt(h, 16) >> s) & 255); const x = p(a), y = p(b); return x.map((v, i) => Math.round(v + (y[i] - v) * t).toString(16).padStart(2, '0')).join('') }
function make(kind, coat, size) {
  const D = SIZES[size], H = D.head, E = D.eye, b = builder()
  const face = (x, y, z) => {
    if (z !== H.z1 || FACE !== 'orig') return null
    for (const s of [-1, 1]) {
      const ex0 = s < 0 ? -E.x - E.w + 1 : E.x
      if (x >= ex0 && x < ex0 + E.w && y >= E.y && y < E.y + E.h) { const inner = s < 0 ? x === ex0 + E.w - 1 : x === ex0; return y === E.y + E.h - 1 && !inner ? SHINE : EYE }
    }
    if (Math.abs(x) === E.x + E.w && y === E.y - 1) return CHEEK
    return null
  }
  const top = H.y1 - 1
  const headPaint = (x, y, z) => {
    const f = face(x, y, z); if (f) return f
    if (kind === 'cat') {
      // 얼굴 가운데 아래의 흰 주둥이 자리와 이마의 줄무늬 셋
      if (z === H.z1 && Math.abs(x) <= 1 && y <= E.y) return coat.belly
      if (coat.stripe && y >= top - 1 && z >= 0 && (x === 0 || Math.abs(x) === 2) && (y === top || z === H.z1)) return coat.stripe
      if (coat.stripe && Math.abs(x) === H.x && z === 0 && y >= E.y && y <= E.y + 1) return coat.stripe
    }
    if (kind === 'dog' && coat.blaze && z === H.z1 && x === 0 && y > E.y) return coat.belly
    if (y === H.y0 && z > H.z0 + 1) return coat.belly
    return coat.body
  }
  b.box([-(H.x - 2), H.x - 2], [H.y1 - 1, H.y1], [H.z0 + 2, H.z1 - 2], (x, y, z) => (kind === 'cat' && coat.stripe && (x === 0 || Math.abs(x) === 2) && z >= 0 ? coat.stripe : coat.body))
  b.box([-H.x, H.x], [H.y0, top], [H.z0, H.z1], headPaint)
  if (kind === 'dog') {
    // 짧고 통통한 주둥이, 까만 코, 작은 혀
    b.box([-2, 2], [H.y0, H.y0 + 1], [H.z1 - 1, H.z1 + 1], () => coat.belly, { solid: true })
    // 코는 주둥이 앞면 위쪽에 작게. 눈과 붙어 보이지 않게 눈보다 한 칸 아래에 둔다.
    b.half(0, H.y0 + 1.25, H.z1 + 1.56, [1.1, 0.7, 0.14], '2B1D18')
    if (FACE === 'orig') { b.half(0, H.y0 + 0.62, H.z1 + 1.56, [0.12, 0.55, 0.08], '5A4038'); b.half(0, H.y0 + 0.1, H.z1 + 1.56, [0.9, 0.7, 0.1], 'F58CA0') }
    // 축 늘어진 귀: 머리 옆에 붙어 아래로 처진다
    if (FACE === 'final') {
      // 귀: 머리 위 바깥 모서리에서 접혀 나와 눈높이까지 축 늘어진다. 아래 끝은 둥글다. 자랄수록 길어진다
      const low = Math.round(E.y + E.h - 1 - E.h * TRAIT[size])
      for (const s of [-1, 1]) {
        for (let z = -1; z <= 1; z++) { b.put(s * H.x, H.y1 + 1, z, coat.ear, true); b.put(s * (H.x + 1), H.y1 + 1, z, coat.ear, true) }
        for (let y = low + 1; y <= H.y1; y++) for (let z = -1; z <= 1; z++) b.put(s * (H.x + 1), y, z, coat.ear, true)
        b.half(s * (H.x + 1), low + 0.25, 0, [1, 0.5, 2], coat.ear)
      }
    } else for (const s of [-1, 1]) for (let y = H.y1 - 9; y <= H.y1 - 1; y++) for (let z = -1; z <= 1; z++) {
      const edge = (y === H.y1 - 9 && z !== 0) || (y === H.y1 - 1 && z === -1)
      if (edge) b.half(s * (H.x + 0.75), y, z, [0.5, 1, 1], coat.ear); else b.put(s * (H.x + 1), y, z, coat.ear)
    }
    if (FACE !== 'final') for (const s of [-1, 1]) for (let z = -1; z <= 1; z++) b.half(s * (H.x - 0.5), H.y1 - 0.25, z, [2, 0.5, 1], coat.ear)
  } else {
    // 작은 분홍 코와 ㅅ 모양 입, 양옆 수염 두 가닥씩
    if (FACE !== 'dot' && FACE !== 'sleepy') b.half(0, E.y - 0.3, H.z1 + 0.56, FACE === 'orig' ? [0.9, 0.6, 0.14] : [0.6, 0.4, 0.14], FACE === 'orig' ? 'F58CA0' : 'C98B86')
    if (FACE === 'orig') b.half(0, E.y - 0.95, H.z1 + 0.54, [0.12, 0.6, 0.08], '6A4A40')
    for (const s of [-1, 1]) {
      if (FACE === 'orig') b.half(s * 0.45, E.y - 1.3, H.z1 + 0.54, [0.9, 0.12, 0.08], '6A4A40')
      if (FACE !== 'final') for (const dy of [0.1, -0.7]) b.half(s * (H.x + 1.2), E.y - 1 + dy, H.z1 - 0.3, [2.0, 0.1, 0.1], 'FFFFFF')
      // 뾰족한 귀: 세 칸, 두 칸, 한 칸으로 줄어드는 세모. 안쪽은 분홍
      if (FACE === 'final') {
        // 귀: 머리 바깥 모서리에 낮고 넓게. 세 칸, 두 칸에 반 칸 둥근 끝. 앞면 가운데는 분홍
        for (const [row, x0, x1] of [[0, H.x - 2, H.x], [1, H.x - 1, H.x]]) for (let x = x0; x <= x1; x++) for (let z = 0; z <= 1; z++) b.put(s * x, H.y1 + 1 + row, z, z === 1 && x === H.x - 1 ? 'EFB3B0' : coat.body, true)
        if (TRAIT[size] >= 0.75) b.half(s * (H.x - 0.25), H.y1 + 2.75, 0.5, [0.5, 0.5, 2], coat.body)
        continue
      }
      const ear = [[H.x - 3, H.x - 1], [H.x - 2, H.x - 1], [H.x - 1, H.x - 1]]
      ear.forEach(([x0, x1], i) => { for (let x = x0; x <= x1; x++) for (let z = 0; z <= 1; z++) b.put(s * x, H.y1 + i, z, z === 1 && i < 2 && x === H.x - 2 ? 'F7B8BE' : coat.body, true) })
      b.half(s * (H.x - 1), H.y1 + 2.75, 0.5, [0.6, 0.5, 1.2], coat.stripe ?? coat.body)
    }
  }
  if (FACE !== 'orig') {
    const fz = H.z1 + 0.53, dark = mixHex(coat.body, '000000', 0.84)
    for (const s of [-1, 1]) {
      const cx = s * (E.x + (E.w - 1) / 2), cy = E.y + (E.h - 1) / 2 - 0.4
      if (FACE === 'dot' || FACE === 'bean' || FACE === 'final') b.half(cx, cy, fz, [1, 1.5, 0.06], dark)
      if (FACE === 'final') b.half(s * (E.x + E.w + 0.4), cy - 1.05, fz, [1.5, 0.7, 0.06], 'EC7A88')
      if (FACE === 'sleepy') { b.half(cx, cy - 0.2, fz, [1.2, 1, 0.06], dark); b.half(cx, cy + 0.35, fz + 0.01, [1.3, 0.25, 0.06], coat.body) }
      if (FACE === 'bean') b.half(s * (E.x + E.w + 0.4), cy - 1.1, fz, [0.9, 0.45, 0.06], mixHex(coat.body, 'E8A49A', 0.45))
    }
  }
  for (const [y0, y1, hw, z0, z1, bh] of D.torso) for (let y = y0; y <= y1; y++) for (let x = -hw; x <= hw; x++) for (let z = z0; z <= z1; z++) {
    if (+(Math.abs(x) === hw) + +(z === z0 || z === z1) >= 2 && y === y0 && y0 > 1) continue
    let c = z === z1 && Math.abs(x) <= bh ? coat.belly : coat.body
    if (kind === 'cat' && coat.stripe && c === coat.body && (z === z0 || Math.abs(x) === hw) && y % 2 === 0 && y > 1) c = coat.stripe
    if (kind === 'dog' && coat.patch && z <= z0 + 1 && x >= 1 && y >= y1 - 1) c = coat.patch
    b.put(x, y, z, c)
  }
  // 뒷다리와 발
  for (const s of [-1, 1]) {
    for (let x = D.hip.x0; x <= D.hip.x1; x++) for (let y = 0; y <= 2; y++) for (let z = D.hip.z0; z <= D.hip.z1; z++) { if (y === 2 && (x === D.hip.x1 || z === D.hip.z0)) continue; b.put(s * x, y, z, coat.body) }
    b.half(s * (D.hip.x1 - 0.5), 0, D.hip.z1 + 1, [2.4, 0.9, 1.8], coat.paw)
    for (const dx of [-0.75, 0, 0.75]) b.half(s * (D.hip.x1 - 0.5) + dx, 0.48, D.hip.z1 + 1.75, [0.1, 0.5, 0.5], coat.toe)
  }
  // 앞다리: 가슴 앞에 가지런히 모은 두 다리와 동그란 발
  const fz = D.torso[0][4] + 1
  for (const s of [-1, 1]) {
    for (let y = 1; y <= D.leg.top; y++) for (let dx = 0; dx < 2; dx++) b.put(s * (D.leg.x - 1 + dx + (D.leg.x === 1 ? 1 : 0)), y, fz, y <= 1 ? coat.paw : coat.body)
    const cx = s * (D.leg.x - 0.5 + (D.leg.x === 1 ? 1 : 0))
    b.half(cx, 0.1, fz + 0.5, [2.3, 1.0, 1.9], coat.paw)
    for (const dx of [-0.7, 0, 0.7]) b.half(cx + dx, 0.5, fz + 1.3, [0.1, 0.5, 0.5], coat.toe)
  }
  // 꼬리
  const line = (pts, w0, w1, colorAt) => {
    let total = 0; for (let i = 1; i < pts.length; i++) total += Math.hypot(...[0, 1, 2].map(k => pts[i][k] - pts[i - 1][k]))
    let run = 0
    for (let i = 1; i < pts.length; i++) {
      const a = pts[i - 1], q = pts[i], len = Math.hypot(...[0, 1, 2].map(k => q[k] - a[k]))
      for (let t = 0; t <= len; t += 0.5) {
        const f = (run + t) / total, w = f < 0.7 ? w0 : w1
        const p = [0, 1, 2].map(k => Math.round(a[k] + (q[k] - a[k]) * t / len))
        for (let dx = 0; dx < w; dx++) for (let dy = 0; dy < w; dy++) for (let dz = 0; dz < w; dz++) b.put(p[0] + dx, p[1] + dy, p[2] - dz, colorAt(f))
      }
      run += len
    }
  }
  const zb = D.torso[0][3], hw = D.torso[0][2]
  // 강아지 꼬리: 옆으로 나와 앞쪽으로 돌아 위로 동그랗게 말린다(뒤에 두면 몸에 가려 안 보인다)(고양이보다 짧고 굵다). 끝은 밝은 털.
  if (kind === 'dog') line([[1, 1, zb - 1], [hw, 1, zb - 2], [hw + 3, 1, zb], [hw + 3, 1, 1], [hw + 3, 3, 2], [hw + 2, 5, 2]], 2, 2, f => (f > 0.75 ? coat.belly : coat.body))
  else line([[1, 1, zb - 1], [hw, 1, zb - 2], [hw + 4, 1, zb], [hw + 6, 1, 1], [hw + 6, 3, 3], [hw + 6, 7, 4], [hw + 5, 10, 4], [hw + 3, 11, 4]], 2, 1, f => (f > 0.86 ? coat.tip ?? coat.body : coat.stripe && Math.floor(f * 9) % 2 ? coat.stripe : coat.body))
  return { id: `${kind}-${coat.id}-${size}`, cells: [...b.cells.values(), ...b.extras] }
}
const COATS = {
  dog: [
    { id: 'nureong', body: 'E9B872', belly: 'FBEFD6', ear: 'C98C48', paw: 'FBEFD6', toe: 'D9B98A', blaze: true },
    { id: 'white', body: 'FAF6EE', belly: 'FFFFFF', ear: 'EADFCB', paw: 'FFFFFF', toe: 'D8CDB8' },
    { id: 'spot', body: 'FAF6EE', belly: 'FFFFFF', ear: '6B4A3A', paw: 'FFFFFF', toe: 'D8CDB8', patch: '6B4A3A' },
  ],
  cat: [
    { id: 'cheese', body: 'F2A957', belly: 'FFF3E0', stripe: 'D8843A', paw: 'FFF3E0', toe: 'E0C6A6', tip: 'FFF3E0' },
    { id: 'mackerel', body: 'A7ADB5', belly: 'F4F5F7', stripe: '6F7680', paw: 'F4F5F7', toe: 'C9CDD3' },
    { id: 'tuxedo', body: '34363C', belly: 'FAFAFA', paw: 'FAFAFA', toe: 'CFCFD4', tip: 'FAFAFA' },
  ],
}
// 미니멀 시안은 같은 무늬를 차분한 흙빛으로 칠한다.
if (FACE !== 'orig') {
  Object.assign(COATS.dog[0], { body: 'CFAE86', belly: 'EFE6D9', ear: 'A98660', paw: 'EFE6D9', toe: 'CDBFA8' })
  Object.assign(COATS.cat[0], { body: 'D6A574', belly: 'EFE6D9', stripe: 'B4855A', paw: 'EFE6D9', toe: 'CDBFA8', tip: 'EFE6D9' })
}
const models = []
for (const kind of ['dog', 'cat']) for (const coat of (FACE === 'final' ? COATS[kind].slice(0, 1) : COATS[kind])) for (const size of ['baby', 'little', 'grown']) models.push(make(kind, coat, size))
fs.writeFileSync(process.argv[2], JSON.stringify(models))
console.log(models.map(m => `${m.id} ${m.cells.length}`).join('\n'))
