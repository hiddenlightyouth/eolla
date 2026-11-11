// 제공된 단계별 시안의 모델 정의. import-pet-models.mjs에서 평가한다.
function builder() {
  const cells = new Map()
  const extras = []
  const key = (x, y, z) => `${x},${y},${z}`
  const put = (x, y, z, slot, part = 'body', force = false) => {
    const k = key(x, y, z)
    if (cells.has(k) && !force) return
    cells.set(k, { x, y, z, slot, part, s: [1, 1, 1] })
  }
  const half = (x, y, z, s, slot, part, rot) => extras.push({ x, y, z, slot, part, s, rot })
  const box = ([x0, x1], [y0, y1], [z0, z1], slotAt, part = 'body', o = {}) => {
    for (let x = x0; x <= x1; x++)
      for (let y = y0; y <= y1; y++)
        for (let z = z0; z <= z1; z++) {
          const ex = x === x0 || x === x1, ey = y === y0 || y === y1, ez = z === z0 || z === z1
          const ends = Number(ex) + Number(ey) + Number(ez)
          const slot = slotAt ? slotAt(x, y, z) : 'body'
          if (ends >= 2 && !(o.keepBottom && y === y0 && Number(ex) + Number(ez) < 2)) {
            const ox = x === x0 ? 0.25 : x === x1 ? -0.25 : 0
            const oy = y === y0 ? 0.25 : y === y1 ? -0.25 : 0
            const oz = z === z0 ? 0.25 : z === z1 ? -0.25 : 0
            half(x + ox, y + oy, z + oz, [ox ? 0.5 : 1, oy ? 0.5 : 1, oz ? 0.5 : 1], slot, part)
            continue
          }
          if (ends === 0 && !o.solid) continue
          put(x, y, z, slot, part)
        }
  }
  return { cells, extras, put, half, box }
}

function adultSit(o) {
  const b = builder()
  const H = o.head 
  const eyeRow = o.eye.y
  const face = (x, y, z) => {
    if (z !== H.z1) return null
    for (const s of [-1, 1]) {
      const ex0 = s < 0 ? -o.eye.x - o.eye.w + 1 : o.eye.x
      if (x >= ex0 && x < ex0 + o.eye.w && y >= eyeRow && y < eyeRow + o.eye.h) {
        const inner = s < 0 ? x === ex0 + o.eye.w - 1 : x === ex0
        return y === eyeRow + o.eye.h - 1 && !inner ? 'shine' : 'eye'
      }
    }
    return null
  }
  
  const eyeCells = []
  
  const headTop = o.crown ? H.y1 - 1 : H.y1
  if (o.crown) b.box([-(H.x - 2), H.x - 2], [H.y1 - 1, H.y1], [H.z0 + 2, H.z1 - 2], (x, y) => (x === 0 ? 'stripe' : 'body'), 'head')
  b.box([-H.x, H.x], [H.y0, headTop], [H.z0, H.z1], (x, y, z) => {
    const f = face(x, y, z)
    if (f) { eyeCells.push(key3(x, y, z)); return f }
    if (y === H.y0 && z > H.z0 + 1) return 'belly'
    return o.headPaint?.(x, y, z) ?? (x === 0 && (y === headTop || z === H.z0) ? 'stripe' : 'body')
  }, 'head')
  
  if (o.snout) {
    const S = o.snout
    b.box([-S.x, S.x], [S.y0, S.y1], [H.z1 - 1, H.z1 + S.len], (x, y, z) => (y === S.y0 && o.snoutBelly !== false ? 'belly' : o.snoutPaint?.(x, y, z) ?? 'body'), 'head', { solid: true })
    
    for (const s of [-1, 1]) b.put(s * (o.nostrilX ?? 1), S.y1, H.z1 + S.len, 'dark', 'head', true)
    
    if (o.smile) {
      const zf = H.z1 + S.len + 0.5, y = S.y0 + 0.75
      b.half(0, y, zf + 0.04, [2 * S.x - 2.2, 0.16, 0.08], 'mouth', 'head')
      for (const s of [-1, 1]) {
        b.half(s * (S.x - 1.05), y + 0.22, zf + 0.04, [0.16, 0.6, 0.08], 'mouth', 'head')
        b.half(s * (S.x + 0.54), y, zf - (S.len + 1) / 2, [0.08, 0.16, S.len + 0.4], 'mouth', 'head')
        b.half(s * (S.x + 0.54), y + 0.3, H.z1 - 0.75, [0.08, 0.6, 0.16], 'mouth', 'head')
      }
    }
  }
  
  for (const [y0, y1, hw, z0, z1, bellyHalf] of o.torso)
    for (let y = y0; y <= y1; y++)
      for (let x = -hw; x <= hw; x++)
        for (let z = z0; z <= z1; z++) {
          if (Number(Math.abs(x) === hw) + Number(z === z0 || z === z1) >= 2 && y === y0 && y0 > 1) continue
          b.put(x, y, z, z === z1 && Math.abs(x) <= bellyHalf ? 'belly' : o.bodyPaint?.(x, y, z, hw, z0, z1) ?? (x === 0 && z === z0 ? 'stripe' : 'body'))
        }
  
  const L = o.arm
  for (const s of [-1, 1]) {
    const part = s < 0 ? 'armL' : 'armR'
    if (L.hug) {
      
      const len = L.len ?? 5
      for (let i = 0; i < len; i++) for (let dx = 0; dx < 2; dx++) b.put(s * (L.x + dx), L.top - i, L.z + Math.floor(i / 2), 'body', part)
      for (const dx of [-0.45, 0.45]) b.half(s * (L.x + 0.5) + dx, L.top - len, L.z + Math.floor((len - 1) / 2) + 1.1, [0.6, 0.6, 0.6], 'belly', part)
      continue
    }
    for (let y = 1; y <= L.top; y++)
      for (let dx = 0; dx < L.w; dx++)
        for (let dz = 0; dz < L.w; dz++) b.put(s * (L.x + dx), y, L.z + dz, 'body', part)
    feet(b, s * (L.x + (L.w - 1) / 2), L.z + L.w, s, o.pads, part)
  }
  
  for (const s of [-1, 1]) {
    for (let x = o.hip.x0; x <= o.hip.x1; x++)
      for (let y = 0; y <= 2; y++)
        for (let z = o.hip.z0; z <= o.hip.z1; z++) {
          if (y === 2 && (x === o.hip.x1 || z === o.hip.z0)) continue
          b.put(s * x, y, z, 'body')
        }
    feet(b, s * (o.hip.x1 - 0.5), o.hip.z1 + 1, s, o.pads, 'body')
  }
  
  if (o.tailPts) tailLine(b, sideTail(o.tailPts, o.tailSide ?? 1), o.tailW[0], o.tailW[1], o.tailLinePaint)
  else o.tail.forEach(([x, y, z, w], i) => {
    for (let dx = 0; dx < w; dx++)
      for (let dy = 0; dy < w; dy++)
        for (let dz = 0; dz < w; dz++) b.put(x + dx, y + dy, z - dz, o.tailPaint?.(i, dy === w - 1) ?? (dy === w - 1 && i % 2 && dx === 0 ? 'stripe' : 'body'), 'tail')
  })
  o.parts?.(b)
  
  if (o.lean) {
    const moved = new Map()
    for (const c of b.cells.values()) {
      if (c.part !== 'tail') c.z += Math.round(leanZ(o, c.y))
      moved.set(`${c.x},${c.y},${c.z}`, c)
    }
    b.cells.clear(); for (const [k, c] of moved) b.cells.set(k, c)
    for (const c of b.extras) if (c.part !== 'tail') c.z += Math.round(leanZ(o, c.y) * 2) / 2
  }
  return { b, eyeCells }
}
function leanZ(o, y) { return o.lean ? Math.max(0, y - 2) * o.lean : 0 }
const key3 = (x, y, z) => `${x},${y},${z}`

// 앉은 모델의 꼬리 길(잡아따 도마뱀의 꼬리를 따름): 엉덩이에서 나와 바닥을 따라 옆으로 길게 깔렸다가 끝이 말려 올라간다.
// 예전에는 몸 옆을 돌아 앞까지 바닥으로 감쌌는데, 몸에 가려 짧아 보이고 흔들릴 때 몸과 겹쳐 깨져 보였다.
// 종마다 적어 둔 길(tailPts)의 뿌리와 길이만 가져와 길이에 비례해 새로 그린다. 긴 꼬리 종은 덜 늘려 화면 밖으로 나가지 않게 한다.
// side가 -1이면 왼쪽으로 뻗는다. 옆모습에 가깝게 돌려 세운 종(이구아나)은 오른쪽 꼬리가 몸에 가려서 왼쪽으로 낸다.
function sideTail(pts, side = 1) {
  let total = 0
  for (let i = 1; i < pts.length; i++) total += Math.hypot(...[0, 1, 2].map((k) => pts[i][k] - pts[i - 1][k]))
  const L = Math.min(24, 5 + total * 0.8)
  const [x0, y, z] = pts[0]
  const x = side * x0, L1 = L
  // 바닥으로 절반쯤 가서 벌린 뒷발 밖으로 나온 뒤에 솟는다. 끝은 안쪽으로 살짝 말린다.
  const at = (along, up, back) => [x + side * L1 * along, y + L1 * up, z - back]
  return [[x, y, z], at(0.25, 0, 1.2), at(0.5, 0, 2), at(0.6, 0.07, 2), at(0.67, 0.2, 1.6), at(0.68, 0.32, 1.2), at(0.63, 0.38, 1)]
}

function tailLine(b, pts, w0, w1, paintAt, part = 'tail') {
  const seg = []
  let total = 0
  for (let i = 1; i < pts.length; i++) {
    const l = Math.hypot(...[0, 1, 2].map((k) => pts[i][k] - pts[i - 1][k]))
    seg.push(l)
    total += l
  }
  for (let d = 0; d <= total; d += 0.35) {
    let r = d, i = 0
    while (i < seg.length - 1 && r > seg[i]) { r -= seg[i]; i++ }
    const f = seg[i] ? Math.min(1, r / seg[i]) : 0
    const p = [0, 1, 2].map((k) => pts[i][k] + (pts[i + 1][k] - pts[i][k]) * f)
    const t = d / total
    const w = Math.max(1, Math.round(w0 + (w1 - w0) * t))
    const x0 = Math.round(p[0] - (w - 1) / 2), y0 = Math.max(0, Math.round(p[1] - (w - 1) / 2)), z0 = Math.round(p[2] - (w - 1) / 2)
    for (let dx = 0; dx < w; dx++)
      for (let dy = 0; dy < w; dy++)
        for (let dz = 0; dz < w; dz++) b.put(x0 + dx, y0 + dy, z0 + dz, paintAt ? paintAt(t, dy === w - 1) : dy === w - 1 && Math.floor(t * 8) % 2 ? 'stripe' : 'body', part)
  }
}

function eyesOn(b, face, cx, gap, y, w, h, part = 'head') {
  for (const s of [-1, 1]) {
    const x0 = s < 0 ? cx - gap - w + 1 : cx + gap
    for (let dx = 0; dx < w; dx++)
      for (let dy = 0; dy < h; dy++) {
        const x = x0 + dx
        const inner = s < 0 ? dx === w - 1 : dx === 0
        b.put(x, y + dy, face, dy === h - 1 && !inner ? 'shine' : 'eye', part, true)
      }
  }
}

function quad(o) {
  const b = builder()
  const T = o.torso
  
  const H = o.head
  eyesOn(b, H.z1, 0, o.eye.gap, o.eye.y, o.eye.w, o.eye.h)
  b.box([-H.x, H.x], [H.y0, H.y1], [H.z0, H.z1], (x, y, z) => (y === H.y0 ? 'belly' : x === 0 && y === H.y1 ? 'stripe' : 'body'), 'head')
  const S = o.snout
  b.box([-S.x, S.x], [S.y0, S.y1], [H.z1, H.z1 + S.len], (x, y) => (y === S.y0 ? 'belly' : 'body'), 'head', { solid: true })
  for (const s of [-1, 1]) b.put(s * 1, S.y1, H.z1 + S.len, 'dark', 'head', true)
  if (o.neck) b.box([-o.neck.x, o.neck.x], [o.neck.y0, o.neck.y1], [T.z1 - 1, H.z0 + 1], (x, y) => (y === o.neck.y0 ? 'belly' : 'body'), 'body', { solid: true })
  
  b.box([-T.x, T.x], [T.y0, T.y1], [T.z0, T.z1], (x, y, z) => (y === T.y0 ? 'belly' : o.bodyPaint?.(x, y, z) ?? (x === 0 && y === T.y1 ? 'stripe' : 'body')), 'body', { solid: true })
  
  for (const [lz, front] of [[o.legs.front, true], [o.legs.hind, false]])
    for (const s of [-1, 1]) {
      const w = o.legs.w
      
      for (let y = 0; y <= o.legs.top; y++)
        for (let dx = 0; dx < w; dx++)
          for (let dz = 0; dz < w; dz++) {
            const upper = y > o.legs.knee
            const lp = front && o.wave === s ? (s < 0 ? 'armL' : 'armR') : 'body'
            b.put(s * (T.x - 1 + dx + (upper ? 0 : o.legs.splay)), y, lz + dz, 'body', upper && y > o.legs.top - 1 ? 'body' : lp)
            if (y === o.legs.knee || y === o.legs.knee + 1) b.put(s * (T.x - 1 + dx + o.legs.splay * (y === o.legs.knee ? 0 : 1)), y, lz + dz, 'body', lp)
          }
      feet(b, s * (T.x + o.legs.splay + (w - 1) / 2), lz + w, s, false, front && o.wave === s ? (s < 0 ? 'armL' : 'armR') : 'body')
    }
  tailLine(b, o.tail, o.tailW[0], o.tailW[1], o.tailPaint)
  o.parts?.(b)
  return { b }
}

function stand(o) {
  const b = builder()
  const H = o.head
  eyesOn(b, H.z1, 0, o.eye.gap, o.eye.y, o.eye.w, o.eye.h)
  b.box([-H.x, H.x], [H.y0, H.y1], [H.z0, H.z1], (x, y, z) => (y === H.y0 ? 'belly' : x === 0 && y === H.y1 ? 'stripe' : 'body'), 'head')
  const S = o.snout
  b.box([-S.x, S.x], [S.y0, S.y1], [H.z1, H.z1 + S.len], (x, y) => (y === S.y0 ? 'belly' : 'body'), 'head', { solid: true })
  for (const [y0, y1, hw, z0, z1, bellyHalf] of o.torso)
    for (let y = y0; y <= y1; y++)
      for (let x = -hw; x <= hw; x++)
        for (let z = z0; z <= z1; z++) {
          if (Number(Math.abs(x) === hw) + Number(z === z0 || z === z1) >= 2) continue
          b.put(x, y, z, z === z1 && Math.abs(x) <= bellyHalf ? 'belly' : x === 0 && z === z0 ? 'stripe' : 'body')
        }
  
  for (const s of [-1, 1]) {
    for (let y = 0; y <= o.legTop; y++) for (let dx = 0; dx < 2; dx++) for (let dz = 0; dz < 2; dz++) b.put(s * (o.legX + dx), y, -1 + dz, 'body')
    feet(b, s * (o.legX + 0.5), 1, s, false, 'body')
  }
  
  for (const s of [-1, 1]) for (const [dx, y, z] of [[0, 13, 1], [0, 12, 2], [0, 11, 3], [0, 10, 4], [1, 10, 4]]) b.put(s * (o.armX + dx), y, z, 'body', s < 0 ? 'armL' : 'armR')
  tailLine(b, o.tail, o.tailW[0], o.tailW[1])
  o.parts?.(b)
  return { b }
}

function feet(b, x, z, s, pads, part) {
  b.half(x, 0, z - 0.2, [2.2, 0.8, 1.2], 'body', part)
  for (const [dx, dz] of [[-1.25, -0.1], [-0.65, 0.35], [0, 0.55], [0.65, 0.35], [1.25, -0.1]]) {
    b.half(x + dx, 0, z + 0.5 + dz, [0.45, 0.7, 1.1], 'body', part)
    b.half(x + dx * 1.15, 0.05, z + 1.15 + dz, pads ? [0.62, 0.5, 0.5] : [0.4, 0.4, 0.45], pads ? 'belly' : 'stripe', part)
  }
}

function eggModel(o) {
  const b = builder()
  const HW = [2, 3, 4, 4, 5, 5, 5, 5, 4, 4, 3, 2, 1]
  const CAP = 7
  const inside = (x, y, z) => y >= 0 && y < HW.length && Math.abs(x) <= HW[y] && Math.abs(z) <= HW[y] && !(Math.abs(x) === HW[y] && Math.abs(z) === HW[y])
  const spot = (x, y, z) => ((x * 73856093) ^ (y * 19349663) ^ (z * 83492791)) >>> 0
  for (let y = 0; y < HW.length; y++)
    for (let x = -HW[y]; x <= HW[y]; x++)
      for (let z = -HW[y]; z <= HW[y]; z++) {
        if (!inside(x, y, z)) continue
        if ([[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]].every(([dx, dy, dz]) => inside(x + dx, y + dy, z + dz))) continue
        b.put(x, y, z, y > 0 && spot(x, y, z) % 10 === 0 ? 'body' : 'belly', y >= CAP ? 'cap' : 'body')
      }
  
  for (let y = 1; y < HW.length; y++) {
    const lo = HW[y - 1], hi = HW[y]
    if (hi < lo) for (let k = -hi; k <= hi; k++) for (const [x, z] of [[k, lo], [k, -lo], [lo, k], [-lo, k]]) if (inside(x, y - 1, z)) b.half(x, y - 0.25, z, [1, 0.5, 1], 'belly', y - 1 >= CAP ? 'cap' : 'body')
    if (hi > lo) for (let k = -lo; k <= lo; k++) for (const [x, z] of [[k, hi], [k, -hi], [hi, k], [-hi, k]]) if (inside(x, y, z)) b.half(x, y - 0.75, z, [1, 0.5, 1], 'belly', 'body')
  }
  
  const F = 5.54
  const zig = [[-4, 6.7], [-3, 7.2], [-2, 6.6], [-1, 7.2], [0, 6.6], [1, 7.2], [2, 6.6], [3, 7.2], [4, 6.7]]
  for (let i = 0; i < zig.length - 1; i++) {
    const [x0, y0] = zig[i], [x1, y1] = zig[i + 1], len = Math.hypot(x1 - x0, y1 - y0)
    b.half((x0 + x1) / 2, (y0 + y1) / 2, F, [len + 0.1, 0.16, 0.08], 'mouth', 'crack', [0, 0, Math.atan2(y1 - y0, x1 - x0)])
  }
  for (const sd of [-1, 1]) for (let i = 0; i < zig.length - 1; i++) {
    const [z0, y0] = zig[i], [z1, y1] = zig[i + 1], len = Math.hypot(z1 - z0, y1 - y0)
    b.half(sd * F, (y0 + y1) / 2, -(z0 + z1) / 2, [0.08, 0.16, len + 0.1], 'mouth', 'crack2', [-Math.atan2(y1 - y0, -(z1 - z0)) * -1, 0, 0])
  }
  b.half(1.3, 6.1, F, [0.9, 0.16, 0.08], 'mouth', 'crack2', [0, 0, -1.1])
  
  b.half(0, CAP - 0.45, 0, [9, 0.1, 9], 'mouth', 'peek')
  for (const sd of [-1, 1]) { b.half(sd * 1.5, CAP + 0.5, 2.4, [1.4, 2.1, 0.3], 'eye', 'peek'); b.half(sd * 1.5 + sd * 0.35, CAP + 1.15, 2.58, [0.5, 0.5, 0.1], 'shine', 'peek') }
  return { b }
}

function teen(x, actOf) {
  const { id, name, desc, ...o } = x
  const base = {
    head: { x: 5, y0: 8, y1: 16, z0: -3, z1: 4 }, crown: true, eye: { x: 2, y: 10, w: 2, h: 4 }, pads: true,
    torso: [[1, 3, 4, -3, 2, 3], [4, 5, 3, -3, 2, 2], [6, 7, 3, -2, 2, 2]],
    arm: { x: 2, w: 2, z: 2, top: 7, hug: true, len: 4 }, hip: { x0: 2, x1: 5, z0: -1, z1: 2 },
    tailPts: [[1, 1, -4], [6, 1, -5], [8, 1, -2], [8, 1, 2.5], [6, 1, 5], [3.5, 1, 5.5]], tailW: [2, 1],
  }
  return { id, stage: '청소년', name, desc, o: { ...base, ...o }, actOf }
}
const SPECIES = [
  {
    id: 'egg', stage: '알', name: '공통', make: eggModel,
    desc: '처음 켜면 알로 시작해요. 가끔 흔들리고, 금이 가다가 30분 뒤에 부화해요.',
    pivots: { cap: [0, 7, 0] },
    o: { head: { x: 0, y0: 3, y1: 3, z0: 0, z1: 0 } },
    act: {
      dur: 1.4,
      run: (p, k, g, c) => { const a = (c.eggState ?? 0) + 1; g.body.rotation.z = Math.sin(p * 11) * 0.07 * a * k },
      rest: (g) => { g.body.rotation.z = 0 },
    },
  },
  {
    id: 'baby', stage: '아기', name: '공통',
    desc: '가장 작고 동글동글해요. 큰 머리에 가까이 붙은 큰 눈, 짧은 팔다리와 꼬리. 뒤뚱거려요.',
    o: {
      head: { x: 4, y0: 5, y1: 11, z0: -2, z1: 3 }, crown: true, eye: { x: 1, y: 7, w: 2, h: 3 }, pads: true,
      torso: [[1, 2, 3, -2, 2, 2], [3, 4, 3, -2, 2, 2]],
      arm: { x: 2, w: 2, z: 2, top: 4, hug: true, len: 3 }, hip: { x0: 2, x1: 4, z0: -1, z1: 1 },
      tailPts: [[1, 1, -3], [4, 1, -3.5], [5.5, 1, -1], [5, 1, 2], [3, 1, 3.5]], tailW: [2, 1],
    },
    act: { dur: 1.6, run: (p, k, g) => { g.body.rotation.z = Math.sin(p * 7) * 0.12 * k; g.body.position.y = Math.abs(Math.sin(p * 7)) * 0.5 * k } , rest: (g) => { g.body.rotation.z = 0; g.body.position.y = 0 } },
  },
  {
    id: 'child', stage: '어린이', name: '공통',
    desc: '아기와 청소년 사이. 6개월부터 몸 톤만 종에 따라 살짝 달라져요.',
    o: {
      head: { x: 5, y0: 7, y1: 14, z0: -3, z1: 3 }, crown: true, eye: { x: 2, y: 9, w: 2, h: 4 }, pads: true,
      torso: [[1, 3, 4, -3, 2, 3], [4, 5, 4, -3, 2, 2], [6, 6, 3, -2, 2, 2]],
      arm: { x: 2, w: 2, z: 2, top: 6, hug: true, len: 4 }, hip: { x0: 2, x1: 5, z0: -2, z1: 1 },
      tailPts: [[1, 1, -4], [5, 1, -4.5], [7, 1, -1.5], [7, 1, 2], [5, 1, 4], [3, 1, 4.5]], tailW: [2, 1],
    },
    act: { dur: 1.8, run: (p, k, g) => { g.head.rotation.z += 0.25 * k; g.tail.rotation.y += Math.sin(p * 12) * 0.14 * k } },
  },
  teen({ id: 'teen-gecko', name: '볏도마뱀붙이', desc: '지금 도마뱀이에요.' }, 'gecko'),
  teen({
    id: 'teen-iguana', name: '그린 이구아나', tone: { s: 1.08, l: 0.01 },
    desc: '정수리의 작은 볏과 등의 낮은 톱니, 뺨 비늘이 처음 보여요.',
    tailLinePaint: (t) => (Math.floor(t * 8) % 2 ? 'stripe' : 'body'),
    parts: (b) => {
      for (const [z, h] of [[2, 1], [0, 2], [-2, 1]]) for (let k = 1; k <= h; k++) b.put(0, 16 + k, z, k === h ? 'stripe' : 'body', 'head', true)
      for (let y = 2; y <= 7; y += 2) b.put(0, y, (y > 5 ? -2 : -3) - 1, 'stripe', 'body', true)
      for (const s of [-1, 1]) { for (const [dy, dz] of [[0, 0], [1, 0], [0, 1], [1, 1]]) b.put(s * 5, 11 + dy, -1 + dz, 'stripe', 'head', true) }
    },
  }, 'iguana'),
  teen({
    id: 'teen-bearded', name: '턱수염도마뱀', tone: { s: 0.85, l: 0.04 },
    desc: '턱이 옆으로 조금 넓어지고, 턱 모서리에 가시가 둘씩 나요.',
    parts: (b) => {
      for (const s of [-1, 1]) {
        for (let y = 8; y <= 9; y++) for (let z = -2; z <= 1; z++) b.put(s * 6, y, z, y === 8 ? 'belly' : 'body', 'head')
        for (const z of [-1, 1]) b.half(s * 6.75, 8.5, z, [0.7, 0.6, 0.6], 'stripe', 'beard')
      }
    },
  }, 'bearded'),
  teen({
    id: 'teen-komodo', name: '코모도왕도마뱀', tone: { s: 0.7, l: -0.05 },
    desc: '회색빛이 돌고 주둥이가 조금 나와요. 눈꺼풀이 살짝 내려와요.',
    snout: { x: 3, y0: 8, y1: 10, len: 1 }, smile: true,
    arm: { x: 3, w: 2, z: 2, top: 6 }, tailW: [3, 1],
    parts: (b) => { for (const s of [-1, 1]) b.half(s * 3, 13.6, 4.6, [2.1, 0.5, 0.3], 'body', 'head') },
  }, 'komodo'),
  teen({
    id: 'teen-frilled', name: '목도리도마뱀',
    desc: '목에 작은 목도리가 접혀 있어요. 꼬리가 길어지기 시작해요.',
    frillY: 12,
    tailPts: [[1, 1, -4], [6, 1, -6], [10, 1, -4], [11, 1, 1], [9, 1, 5], [5, 1, 6.5], [2, 1, 6.5]],
    parts: (b) => {
      const cy = 12, cz = -4, step = Math.PI / 6
      for (let x = -7; x <= 7; x++)
        for (let y = -2; y <= 6; y++) {
          const r = Math.hypot(x, y)
          if (r > 6.4 || r < 3.5) continue
          const a = Math.atan2(y, x)
          const rib = Math.abs(a - Math.round(a / step) * step) * r < 0.5
          b.put(x, cy + y, cz, r > 5.6 ? 'stripe' : rib ? 'stripe' : 'body', 'frill', true)
        }
      b.half(0, 9, 4.55, [3, 1, 0.1], 'mouth', 'mouth')
    },
  }, 'frilled'),
  {
    id: 'gecko', name: '볏도마뱀붙이',
    desc: '큰 눈, 속눈썹 볏, 웃는 입. 고개를 갸웃해요.',
    o: {
      head: { x: 6, y0: 13, y1: 22, z0: -3, z1: 5 }, snout: { x: 4, y0: 13, y1: 15, len: 1 },
      eye: { x: 3, y: 16, w: 2, h: 5 }, pads: true, smile: true,
      torso: [[1, 4, 5, -4, 3, 4], [5, 8, 5, -4, 3, 3], [9, 11, 4, -3, 3, 3], [12, 13, 4, -2, 3, 2]],
      arm: { x: 3, w: 2, z: 3, top: 12, hug: true }, hip: { x0: 3, x1: 7, z0: -2, z1: 2 },
      tailPts: [[1, 1, -5], [7, 1, -6], [10, 1, -3], [10, 1, 2.5], [8, 1, 6], [4.5, 1, 7.5]], tailW: [3, 1],
      parts: (b) => {
        
        for (const s of [-1, 1]) {
          for (let i = 0; i < 7; i++) b.put(s * 6, 22 - Math.floor(i / 3), 5 - i, i % 2 ? 'stripe' : 'body', 'head', true)
          for (let i = 0; i < 4; i++) b.put(s * 6 + s, 22 - i, 4 - i * 2, 'stripe', 'head')
          
          for (let y = 3; y <= 13; y += 2) b.half(s * 2, y, (y > 11 ? -2 : y > 8 ? -3 : -4) - 0.65, [0.5, 0.6, 0.5], 'stripe', 'body')
        }
      },
      bodyPaint: (x, y, z, hw, z0) => (x === 0 && z === z0 ? 'stripe' : 'body'),
    },
    act: { dur: 1.8, run: (p, k, g, c) => { g.head.rotation.z += 0.3 * k; g.tail.rotation.y += Math.sin(p * 12) * 0.14 * k } },
  },
  {
    id: 'iguana', name: '그린 이구아나',
    desc: '높은 등 볏과 턱 주름. 고개를 까딱해요.',
    o: {
      head: { x: 5, y0: 14, y1: 22, z0: -3, z1: 4 }, crown: true, snout: { x: 3, y0: 14, y1: 16, len: 3 },
      eye: { x: 2, y: 17, w: 2, h: 4 }, smile: true, snoutBelly: false, tone: { s: 1.08, l: 0.01 }, lean: 0.25,
      torso: [[1, 4, 5, -4, 3, 4], [5, 8, 5, -4, 3, 3], [9, 11, 4, -3, 3, 3], [12, 13, 4, -3, 3, 2]],
      arm: { x: 3, w: 2, z: 3, top: 10 }, hip: { x0: 3, x1: 7, z0: -2, z1: 2 },
      tailPts: [[1, 1, -5], [8, 1, -7], [11, 1, -3], [11, 1, 3], [8, 1, 7], [3, 1, 8.5], [-2, 1, 8.5]], tailW: [3, 1], tailSide: -1,
      tailLinePaint: (t) => (Math.floor(t * 10) % 2 ? 'stripe' : 'body'),
      parts: (b) => {
        
        for (const [z, h] of [[3, 1], [2, 2], [1, 1], [0, 3], [-1, 2], [-2, 3]]) for (let k = 1; k <= h; k++) b.put(0, 22 + k, z, k === h ? 'stripe' : 'body', 'head', true)
        for (let y = 3; y <= 21; y++) {
          const z = y > 13 ? -3 : y > 8 ? -3 : -4
          const h = (y % 2 ? 1 : 2) + (y > 11 ? 1 : 0)
          for (let k = 1; k <= h; k++) b.put(0, y, z - k, k === h ? 'stripe' : 'body', y > 13 ? 'head' : 'body', true)
        }
        
        for (let y = 9; y <= 13; y++) { const zEnd = 4 + Math.min(4, y - 9); for (let z = 4; z <= zEnd; z++) b.put(0, y, z, z === zEnd ? 'stripe' : 'belly', 'dewlap', true) }
        for (const [y, z] of [[10, 5.6], [11, 6.6], [12, 7.6]]) b.half(0, y - 0.25, z, [0.5, 0.5, 0.5], 'stripe', 'dewlap')
        
        for (const s of [-1, 1]) {
          for (let dy = -1; dy <= 1; dy++) for (let dz = -1; dz <= 1; dz++) if (dy || dz) b.put(s * 5, 16 + dy, -1 + dz, 'stripe', 'head', true)
          b.half(s * 5.55, 16, -1, [0.6, 0.9, 0.9], 'belly', 'head')
        }
      },
    },
    yaw: 0.75,
    act: { dur: 2.2, run: (p, k, g, c) => { g.head.position.y = c.base.headY - Math.abs(Math.sin(Math.min(p, 1.6) * Math.PI * 1.9)) * 0.9 * k; g.dewlap.scale.set(1, 1 + 0.35 * k, 1 + 0.55 * k) } },
  },
  {
    id: 'bearded', name: '턱수염도마뱀',
    desc: '세모 얼굴과 가시 수염. 손을 흔들고 수염을 부풀려요.',
    o: {
      head: { x: 6, y0: 12, y1: 19, z0: -3, z1: 4 }, snout: { x: 5, y0: 12, y1: 14, len: 1 }, nostrilX: 2,
      eye: { x: 3, y: 15, w: 2, h: 4 }, smile: true, tone: { s: 0.85, l: 0.04 }, lean: 0.3,
      torso: [[1, 4, 6, -4, 3, 5], [5, 8, 6, -4, 3, 4], [9, 11, 5, -3, 3, 3]],
      arm: { x: 4, w: 2, z: 3, top: 9 }, hip: { x0: 4, x1: 9, z0: -3, z1: 2 },
      tailPts: [[2, 1, -5], [8, 1, -6], [11, 1, -2.5], [11, 1, 2.5], [8.5, 1, 5.5], [6, 1, 6.5]], tailW: [3, 1],
      tailLinePaint: (t, top) => (top && Math.floor(t * 6) % 2 ? 'stripe' : 'body'),
      parts: (b) => {
        for (const s of [-1, 1]) {
          
          for (let y = 12; y <= 14; y++) for (let z = -2; z <= 2; z++) b.put(s * 7, y, z, y === 12 ? 'belly' : 'body', 'head')
          
          for (const [y, z] of [[12, -2], [13, 0], [12, 2], [14, -1], [14, 1]]) b.half(s * 7.75, y, z, [0.7, 0.6, 0.6], 'stripe', 'beard')
          b.half(s * 4.5, 11.2, 4.2, [0.8, 0.9, 0.8], 'stripe', 'beard')
          b.half(s * 6.2, 11.3, 2.5, [0.8, 0.9, 0.8], 'stripe', 'beard')
          
          for (const z of [-2, 0]) b.half(s * 5, 19.35, z, [0.6, 0.6, 0.6], 'stripe', 'head')
          for (const z of [-2, 0]) b.half(s * 6.6, 17, z, [0.6, 0.6, 0.6], 'stripe', 'head')
          
          for (const z of [-3, -1, 1]) b.half(s * 6.75, 6, z, [0.7, 0.6, 0.6], 'stripe', 'body')
        }
      },
    },
    act: {
      dur: 2.6,
      run: (p, k, g, c) => {
        if (c.actN % 2 === 0) {
          g.armL.rotation.x = -1.35 * k
          g.armL.rotation.z = -(0.25 + 0.3 * Math.sin(p * 9)) * k
        } else {
          
          for (const m of g.beard.children) {
            m.userData.s ??= m.scale.clone()
            m.scale.copy(m.userData.s).multiplyScalar(1 + 0.7 * k)
            m.material = k > 0.5 ? c.mats.dark : c.mats.stripe
          }
          g.head.rotation.x -= 0.18 * k
        }
      },
    },
  },
  {
    id: 'komodo', name: '코모도왕도마뱀',
    desc: '회색빛 묵직한 몸, 느긋한 눈. 킁킁 냄새를 맡아요.',
    o: {
      head: { x: 6, y0: 13, y1: 21, z0: -3, z1: 4 }, crown: true, snout: { x: 4, y0: 13, y1: 16, len: 3 }, nostrilX: 2,
      eye: { x: 3, y: 17, w: 2, h: 3 }, smile: true, tone: { s: 0.7, l: -0.05 }, lean: 0.3,
      torso: [[1, 4, 6, -4, 3, 5], [5, 8, 6, -4, 3, 4], [9, 11, 5, -3, 3, 3], [12, 12, 5, -3, 3, 3]],
      arm: { x: 4, w: 3, z: 3, top: 10 }, hip: { x0: 5, x1: 9, z0: -2, z1: 2 },
      tailPts: [[1, 1.5, -5], [8, 1.5, -7], [12, 1, -3], [12, 1, 3], [9, 1, 7], [5, 1, 8]], tailW: [4, 1],
      tailLinePaint: (t, top) => (top && Math.floor(t * 8) % 2 ? 'stripe' : 'body'),
      bodyPaint: (x, y, z, hw, z0) => (z === z0 && y % 4 === 2 ? 'stripe' : x === 0 && z === z0 ? 'stripe' : 'body'),
      parts: (b) => {
        
        for (const s of [-1, 1]) b.half(s * 3.5, 19.6, 4.6, [2.1, 0.5, 0.3], 'body', 'head')
        
        for (let x = -3; x <= 3; x++) b.half(x, 11.5, 3.55, [1, 0.18, 0.1], 'mouth', 'body')
      },
    },
    act: { dur: 2.6, run: (p, k, g) => { g.head.rotation.x += 0.28 * k; g.head.rotation.y += Math.sin(p * 6) * 0.22 * k; g.tail.rotation.y += Math.sin(p * 3) * 0.12 * k } },
  },
  {
    id: 'frilled', name: '목도리도마뱀',
    desc: '접어 둔 목도리. 놀라면 확 펼치고 입을 벌려요.',
    o: {
      head: { x: 5, y0: 14, y1: 21, z0: -2, z1: 4 }, crown: true, snout: { x: 3, y0: 14, y1: 16, len: 2 }, frillY: 17.5, lean: 0.2,
      eye: { x: 2, y: 17, w: 2, h: 3 },
      torso: [[1, 4, 4, -3, 2, 3], [5, 8, 3, -3, 2, 2], [9, 13, 3, -2, 2, 2]],
      arm: { x: 3, w: 1, z: 3, top: 10 }, hip: { x0: 2, x1: 6, z0: -2, z1: 1 },
      tailPts: [[1, 1, -4], [7, 1, -7], [12, 1, -4], [13, 1, 2], [10, 1, 7], [4, 1, 8.5], [-1, 1, 8]], tailW: [2, 1],
      tailLinePaint: (t, top) => (top && Math.floor(t * 9) % 2 ? 'stripe' : 'body'),
      parts: (b) => {
        
        const cy = 17.5, cz = -3
        const step = Math.PI / 7
        for (let x = -9; x <= 9; x++)
          for (let y = -3; y <= 7; y++) {
            const r = Math.hypot(x, y)
            if (r > 8.4 || r < 4.5) continue
            const a = Math.atan2(y, x)
            const rib = Math.abs(a - Math.round(a / step) * step) * r < 0.55
            b.put(x, cy + y, cz, r > 7.6 ? 'stripe' : r < 5.6 ? 'belly' : rib ? 'stripe' : 'body', 'frill', true)
            b.put(x, cy + y, cz - 1, 'body', 'frill', true)
          }
        for (let a = -step * 2; a <= Math.PI + step * 2 + 1e-6; a += step) if (Math.sin(a) * 8.9 > -2.6) b.half(Math.cos(a) * 8.9, cy + Math.sin(a) * 8.9, cz, [0.75, 0.75, 0.6], 'stripe', 'frill')
        
        b.half(0, 14.95, 6.55, [3.6, 1.1, 0.1], 'mouth', 'mouth')
      },
    },
    act: {
      dur: 2.2,
      run: (p, k, g) => {
        const pop = k * (1 + 0.12 * Math.sin(Math.min(p, 0.6) * Math.PI / 0.6))
        const sc = 0.8 + 0.36 * pop
        g.frill.scale.set(sc, sc, 1)
        g.frill.rotation.x = -0.75 * (1 - k)
        g.mouth.visible = k > 0.4
        g.body.position.y = Math.max(0, Math.sin(Math.min(p, 0.5) * Math.PI / 0.5)) * 0.8
        g.head.rotation.x -= 0.12 * k
      },
      rest: (g) => { g.frill.scale.set(0.8, 0.8, 1); g.frill.rotation.x = -0.75; g.mouth.visible = false; g.body.position.y = 0 },
    },
  },
]

for (const sp of SPECIES) if (sp.actOf) sp.act = SPECIES.find((a) => a.id === sp.actOf).act

{ const f = SPECIES.find((x) => x.id === 'teen-frilled'); const base = f.act
  f.act = { ...base, rest: (g) => { base.rest(g); g.frill.scale.set(0.95, 0.95, 1); g.frill.rotation.x = -0.35 } } }
