// 갈매기(개발 중, 2026-12-26). 부산 바닷가에서 가장 흔한 괭이갈매기를 따랐다(docs/eolla-rules.md 7-7절).
// 대표 특징은 긴 날개 하나다. 접으면 검은 날개 끝이 꼬리 뒤로 길게 나와 겹치고, 펴면 좁고 긴 날개가 활처럼 휜다.
// 단계마다 모습이 뚜렷이 다르다. 아기는 갈색 점이 박힌 솜털 공이고, 꼬마는 날개가 얼룩덜룩한 갈색에 부리 끝이 검고, 어른이 되면 희고 깨끗해지며 부리 끝이 빨개진다(실제로 자라는 순서다).
// 목은 짧지만 세 마디(neckA, neckB, neckC)다. 놀라면 쑥 빼고 쉴 때는 어깨에 묻는다. 마디 끝을 둥글려 겹쳐 두어 어느 쪽으로 굽혀도 사이가 벌어지지 않는다.
// 색 역할: 등과 날개 body, 가슴과 배와 꼬리 belly, 머리와 목 back, 날개 끝과 꼬리 띠 mark, 날개 가장자리와 깃 끝의 흰 점 stripe, 솜털 점과 꼬마의 얼룩 streak, 부리 nose, 부리 끝 rim, 부리 띠 snout, 다리 toe.
import { builder } from '../voxel.mjs'
import { roundHead } from '../shapes.mjs'
import { drawFace } from '../face.mjs'

// 몸은 위에서 본 폭 plan(앞 끝 z = front부터 뒤로 한 칸씩 반폭)과 높이별 줄 rows([y, 폭에서 깎는 칸, 앞에서 깎는 칸, 뒤에서 깎는 칸])로 쌓는다. 면을 넓고 평평하게 둬야 작은 화면에서 지저분하지 않다.
// neck은 관절마다 [높이, 앞뒤, 굵기]이고 마지막 관절이 머리다. bill은 [폭, 높이, 길이], wing은 접은 날개의 높이별 [y, 앞 끝, 뒤 끝], tips는 꼬리 뒤로 나온 검은 깃 [y, 앞, 뒤, 폭]이다.
const STAGES = {
  baby: {
    front: 3, plan: [2, 3, 3, 3, 3, 3, 3, 2, 1], rows: [[2, 1, 1, 3], [3, 0, 0, 1], [4, 0, 0, 0], [5, 1, 1, 2]], seam: 4,
    neck: [[4, 0.65, 5], [4.8, 0.7, 4.9], [5.6, 0.75, 4.8], [6.4, 0.8, 4.7]],
    H: { x: 4, y0: 6, y1: 11, z0: -2, z1: 4, r: 2 }, eye: [1.95, 8.3], bill: [1.7, 1.2, 1.6],
    wing: [[5, 0, -1], [4, 1, -3], [3, 0, -2]], thick: 0.6,
    tail: { w: 1.8, l: 1.2, y: 4.4, z: -4.6 }, leg: { x: 1.5, z: -0.4, hip: 2.4, w: 0.75, foot: 0.7 },
    fly: { root: [2.9, 4.4, 0], arm: 1.8, chord: 1.9, hand: 1.7 },
  },
  little: {
    front: 4, plan: [2, 3, 4, 4, 4, 4, 4, 3, 3, 2, 1], rows: [[3, 2, 2, 5], [4, 0, 0, 2], [5, 0, 0, 1], [6, 0, 0, 1], [7, 1, 2, 3]], seam: 5,
    neck: [[6.2, 1.3, 5.7], [7.1, 1.4, 5.5], [8, 1.5, 5.3], [8.9, 1.6, 5.1]],
    H: { x: 4, y0: 9, y1: 15, z0: -1, z1: 5, r: 2 }, eye: [2, 11.6], bill: [1.9, 1.5, 2.4],
    wing: [[7, 0, -4], [6, 2, -7], [5, 2, -8], [4, 0, -5]], tips: [[6.6, -5, -9.4, 1.3]], thick: 0.8,
    tail: { w: 3, l: 2.8, y: 5.4, z: -5.6 }, leg: { x: 1.8, z: -0.5, hip: 3.4, w: 0.85, foot: 0.85 },
    fly: { root: [3.7, 6.6, 1], arm: 4, chord: 3.2, hand: 6 },
  },
  grown: {
    front: 6, plan: [2, 3, 4, 4, 4, 4, 4, 4, 4, 4, 3, 3, 2, 2, 1], rows: [[4, 2, 2, 7], [5, 1, 1, 4], [6, 0, 0, 2], [7, 0, 0, 1], [8, 0, 0, 1], [9, 1, 2, 4]], seam: 6,
    neck: [[8.4, 3.1, 6], [9.6, 3.15, 5.9], [10.8, 3.2, 5.8], [12, 3.3, 5.6]],
    H: { x: 4, y0: 12, y1: 17, z0: 0, z1: 6, r: 2 }, eye: [2, 14.4], bill: [2.1, 1.6, 3.2],
    wing: [[9, 1, -5], [8, 3, -9], [7, 3, -10], [6, 2, -8], [5, 0, -3]], tips: [[7.7, -7.5, -14.4, 1.7], [7, -8.5, -12.4, 1.4]], thick: 1,
    tail: { w: 4, l: 4.2, y: 6.9, z: -7.4 }, leg: { x: 1.9, z: -0.6, hip: 4.6, w: 0.95, foot: 1 },
    fly: { root: [4.3, 8.6, 1.6], arm: 5.6, chord: 3.9, hand: 9.4 },
  },
}

// 다 자라지 않은 갈매기의 색. 털색과 상관없이 아기는 회갈색 솜털에 점이 있고, 꼬마는 갈색 날개에 분홍 부리다.
const DOWN = { body: 'BFB19C', belly: 'EDE5D6', back: 'DDD1BD', streak: '7C6B58', nose: 'E2A48F', rim: '5A4C42', snout: '5A4C42', toe: 'DDA08D', mark: 'A6957F' }
const YOUNG = { body: 'A89886', belly: 'EEE7DB', back: 'E6DDCE', streak: '85735F', nose: 'EBA78F', rim: '6B564B', snout: '6B564B', toe: 'E2A08C', mark: '51463D' }

function make(stage) {
  const D = STAGES[stage], b = builder(), pivots = { body: [0, 0, 0] }
  const grown = stage === 'grown', baby = stage === 'baby', back = D.front - D.plan.length + 1

  // 몸: 가슴이 둥글게 나오고 꼬리 쪽으로 길게 가늘어지는 배 모양. 등만 어둡고 가슴과 배는 희다.
  const width = (z) => D.plan[D.front - z] ?? 0
  const has = (x, y, z) => {
    const row = D.rows.find((r) => r[0] === y)
    return !!row && z <= D.front - row[2] && z >= back + row[3] && Math.abs(x) <= width(z) - row[1]
  }
  const paint = (x, y, z) => (y > D.seam && z < D.front - 2 ? (baby && (x * 2 + z * 3 + y + 40) % 5 === 0 ? 'streak' : 'body') : 'belly')
  const [y0, y1] = [D.rows[0][0], D.rows.at(-1)[0]]
  for (let x = -8; x <= 8; x++) for (let y = y0 - 1; y <= y1 + 1; y++) for (let z = back - 1; z <= D.front + 1; z++) {
    if (has(x, y, z)) {
      if (!(has(x - 1, y, z) && has(x + 1, y, z) && has(x, y - 1, z) && has(x, y + 1, z) && has(x, y, z - 1) && has(x, y, z + 1))) b.put(x, y, z, paint(x, y, z), 'body')
      continue
    }
    // 계단의 안쪽 꺾인 자리를 반 칸 블록으로 채워 둥글게 잇는다(roundHead와 같다).
    const sy = y > (y0 + y1) / 2 ? 1 : -1, sx = Math.sign(x), sz = z > 0 ? 1 : -1
    if (sx && has(x - sx, y, z) && has(x, y - sy, z)) b.half(x - sx * 0.25, y - sy * 0.25, z, [0.5, 0.5, 1], paint(x, y, z), 'body')
    else if (has(x, y, z - sz) && has(x, y - sy, z)) b.half(x, y - sy * 0.25, z - sz * 0.25, [1, 0.5, 0.5], paint(x, y, z), 'body')
    else if (sx && has(x - sx, y, z) && has(x, y, z - sz)) b.half(x - sx * 0.25, y, z - sz * 0.25, [0.5, 1, 0.5], paint(x, y, z), 'body')
  }

  // 목: 세 마디. 마디마다 모서리를 깎은 기둥이고 양 끝은 조금 가늘게 더 뻗어 이웃 마디 속에 겹친다.
  // 밑동은 가슴 앞면(폭 5칸)보다 좁고 0.4칸 안쪽에 있다. 더 굵으면 목을 숙일 때 앞 모서리가 둥근 가슴 밖으로 이빨처럼 나왔다.
  const J = D.neck
  for (let i = 0; i < 3; i++) {
    const [ya, za, wa] = J[i], [yb, zb, wb] = J[i + 1], part = 'neck' + 'ABC'[i], w = (wa + wb) / 2, h = yb - ya, y = (ya + yb) / 2, z = (za + zb) / 2
    b.half(0, y, z, [w, h, w - 1], 'back', part)
    b.half(0, y, z, [w - 1, h, w], 'back', part)
    b.half(0, y, z, [w - 1, h + 1.2, w - 1], 'back', part)
    b.half(0, y, z, [w - 2, h + 2.2, w - 2], 'back', part)
    pivots[part] = [0, ya, za]
  }

  // 머리: 앞면이 평평한 둥근 상자. 눈과 볼이 앞면에 붙는다. 아기의 점은 정수리와 뒤통수에만 둔다.
  const H = D.H, front = H.z1 + 0.5
  const dots = baby ? [[-2, 11, -1], [-1, 11, -1], [1, 11, 0], [2, 11, 0], [-1, 11, 2], [0, 11, 2], [3, 10, -1], [3, 9, -1], [-4, 9, 0], [-4, 9, -1], [4, 8, 1], [4, 8, 0], [-2, 9, -2], [-1, 9, -2], [1, 8, -2], [2, 8, -2], [-3, 7, -1], [-3, 10, 1]] : []
  roundHead(b, H, (x, y, z) => (dots.some(([a, c, d]) => a === x && c === y && d === z) ? 'streak' : 'back'))
  for (const c of b.extras) if (c.part === 'head') c.slot = 'back'
  pivots.head = [0, J[3][0], J[3][1]]
  const [ex, ey] = D.eye
  drawFace(b, { eye: { x: ex, y: ey }, front })

  // 부리: 곧고 도톰하며 끝이 아래로 살짝 굽는다. 어른은 검은 띠를 두르고 끝이 빨갛다.
  // 아랫부리(jaw)는 따로 나눠 외칠 때와 먹을 때 벌린다. 다물면 윗부리 밑에 얇게 보이고, 벌리면 분홍 입속이 드러난다.
  const [w, h, l] = D.bill, by = ey - 0.35 - h / 2, seam = by - h * 0.14
  // 끝은 폭보다 높이가 길어 아랫부리까지 덮는 갈고리다. 띠를 끝보다 굵게 두르거나 끝을 납작하게 하면 앞에서 빨간 입을 벌린 것처럼 보였다.
  b.half(0, seam + h * 0.31, front + l * 0.24, [w, h * 0.62, l * 0.48], 'nose', 'head')
  b.half(0, seam + h * 0.29, front + l * 0.6, [w * 0.74, h * 0.58, l * 0.26], 'nose', 'head')
  if (!baby) b.half(0, seam + h * 0.14, front + l * 0.77, [w * 0.4, h * 0.4, l * 0.1], 'snout', 'head')
  b.half(0, seam + h * 0.06, front + l * 0.9, [w * 0.4, h * 0.62, l * 0.18], baby ? 'nose' : 'rim', 'head')
  b.half(0, seam - h * 0.17, front + l * 0.21, [w * 0.88, h * 0.34, l * 0.42], 'nose', 'jaw')
  b.half(0, seam - h * 0.14, front + l * 0.58, [w * 0.6, h * 0.28, l * 0.36], 'nose', 'jaw')
  b.half(0, seam - 0.03, front + l * 0.38, [w * 0.54, 0.14, l * 0.7], 'tongue', 'jaw')
  pivots.jaw = [0, seam, front]

  // 접은 날개: 몸 옆면을 덮는 판. 뒤로 갈수록 좁아져 꼬리 위에서 모인다. 아래 가장자리에 흰 테가 있고, 검은 끝은 꼬리보다 길게 나온다.
  const wingTop = D.wing[0][0], covers = (y, z) => D.wing.some((r) => r[0] === y && z <= r[1] && z >= r[2])
  for (const s of [-1, 1]) {
    const part = s < 0 ? 'armL' : 'armR'
    for (const [y, za, zb] of D.wing) for (let z = za; z >= zb; z--) {
      const inset = D.rows.find((r) => r[0] === y)?.[1] ?? 0, flat = Math.max(width(z), 1) - inset + 0.5
      const out = flat + (z === za || z === zb || y === wingTop ? D.thick * 0.55 : D.thick), inner = Math.max(0.05, flat - 1)
      // 꼬마는 깃마다 얼룩이 있다. 줄마다 엇갈려 비늘처럼 보인다.
      const scaly = baby ? (z + y * 2) % 4 === 0 : stage === 'little' && (z + y * 2) % 3 === 1
      b.half(s * (inner + out) / 2, y, z, [out - inner, 1, 1], scaly ? 'streak' : 'body', part)
      if (!baby && z <= D.wing.at(-1)[1] && !covers(y - 1, z)) b.half(s * (inner + out) / 2, y - 0.7, z, [out - inner, 0.4, 1], 'stripe', part)
    }
    for (const [i, [y, za, zb, wide]] of (D.tips ?? []).entries()) {
      // 양쪽 끝이 겹쳐 보이도록 오른쪽을 조금 높게 둔다.
      const up = s > 0 ? 0.12 : 0, long = za - zb
      b.half(s * (wide * 0.62), y + up, (za + zb) / 2, [wide, 0.7, long], 'mark', part)
      if (grown) b.half(s * (wide * 0.62), y + up + 0.02, zb + 0.35 + i * 0.3, [wide + 0.06, 0.74, 0.5], 'stripe', part)
    }
    const top = D.wing[1]
    pivots[part] = [s * (width(top[1] - 1) + 0.6), top[0], top[1] - 1]
    spread(b, D.fly, s, pivots, stage)
  }

  // 꼬리: 짧고 넓은 부채. 흰 꼬리에 검은 띠를 두르고 끝이 희다.
  const T = D.tail, lift = 0.12, at = (d, up = 0) => [T.y + Math.sin(lift) * d + Math.cos(lift) * up, T.z - Math.cos(lift) * d + Math.sin(lift) * up]
  if (baby) b.half(0, ...at(T.l * 0.5), [T.w, 0.9, T.l], 'body', 'tail', [lift, 0, 0])
  else {
    b.half(0, ...at(T.l * 0.3), [T.w * 0.84, 0.9, T.l * 0.6], 'belly', 'tail', [lift, 0, 0])
    b.half(0, ...at(T.l * 0.75), [T.w, 0.86, T.l * 0.3], 'mark', 'tail', [lift, 0, 0])
    b.half(0, ...at(T.l * 0.95), [T.w, 0.8, T.l * 0.1], 'stripe', 'tail', [lift, 0, 0])
  }
  pivots.tail = [0, T.y, T.z]

  // 다리: 가늘고 긴 정강이(legBL, legBR)와 물갈퀴 발(footL, footR). 발가락 셋 사이를 얇은 막으로 잇는다.
  // 발을 따로 나눠, 걸을 때 디딘 발은 바닥에 납작하게 붙고 뒤로 뗀 발은 발끝을 늘어뜨린다.
  const L = D.leg, F = L.foot, sole = 0.44
  for (const s of [-1, 1]) {
    const side = s < 0 ? 'L' : 'R', leg = 'legB' + side, part = 'foot' + side, x = s * L.x
    b.half(x, (L.hip + 0.2) / 2, L.z, [L.w, L.hip - 0.2, L.w], 'toe', leg)
    for (const a of [-0.44, 0, 0.44]) b.half(x + Math.sin(a) * 1.35 * F, 0.22, L.z + 0.2 + Math.cos(a) * 1.35 * F, [0.62 * F, sole, 2.7 * F], 'toe', part, [0, a, 0])
    for (const a of [-0.22, 0.22]) b.half(x + Math.sin(a) * 1.3 * F, 0.16, L.z + 0.2 + Math.cos(a) * 1.3 * F, [0.9 * F, 0.3, 2 * F], 'toe', part, [0, a, 0])
    pivots[leg] = [x, L.hip, L.z]
    pivots[part] = [x, sole, L.z]
  }
  return { b, pivots }
}

// 편 날개: 어깨에서 손목까지(wingL, wingR)와 손목에서 꺾이는 끝(tipL, tipR) 두 마디. 날거나 바람을 탈 때만 보이고 앱이 접은 날개와 바꿔 보인다.
// 좁고 길며 끝이 뾰족하다. 윗면은 회색, 아랫면은 희고, 뒤 가장자리에 흰 테를 두르고 끝은 검다. 손가락처럼 갈라진 깃은 두지 않는다. 갈라지면 기러기나 독수리처럼 보인다.
function spread(b, F, s, pivots, stage) {
  const [rx, ry, rz] = F.root, side = s < 0 ? 'L' : 'R', wrist = rx + F.arm, C = F.chord, lead = rz + C * 0.42, young = stage === 'little'
  // x는 바깥으로, z는 앞으로의 자리, turn은 끝이 뒤로 젖혀진 각도다.
  const plate = (part, x, z, w, d, thick, top, under, turn = 0) => {
    b.half(s * x, ry + thick * 0.2, z, [w, thick * 0.6, d], top, part, [0, s * turn, 0])
    b.half(s * x, ry - thick * 0.3, z, [w - 0.06, thick * 0.4, d - 0.06], under, part, [0, s * turn, 0])
  }
  const arm = 'wing' + side, tip = 'tip' + side
  plate(arm, rx + F.arm / 2 - 0.3, lead - C * 0.21, F.arm + 1, C * 0.42, 0.95, 'body', 'belly')
  plate(arm, rx + F.arm / 2 - 0.3, lead - C * 0.6, F.arm + 0.8, C * 0.42, 0.7, young ? 'streak' : 'body', 'belly')
  if (stage === 'baby') {
    plate(tip, wrist + F.hand / 2 - 0.2, lead - C * 0.36, F.hand, C * 0.6, 0.7, 'body', 'belly', 0.1)
  } else {
    plate(arm, rx + F.arm / 2, lead - C * 0.92, F.arm + 0.4, C * 0.26, 0.5, 'stripe', 'stripe')
    // 손목 밖: 갈수록 좁아지고 조금씩 뒤로 젖혀지는 네 토막. 바깥 두 토막이 검고, 끝에 흰 점이 하나 있다.
    const A = F.hand
    const seg = [[0.15, 0.03, 0.36, 0.78, 0.08, 'body', 'belly'], [0.42, 0.12, 0.34, 0.62, 0.16, 'body', 'belly'], [0.68, 0.26, 0.32, 0.46, 0.26, 'mark', 'mark'], [0.9, 0.42, 0.24, 0.3, 0.34, 'mark', 'mark']]
    seg.forEach(([u, drop, long, deep, turn, top, under], i) => plate(tip, wrist + A * u, lead - C * (drop + deep / 2), A * long, C * deep, 0.8 - i * 0.12, top, under, turn))
    plate(tip, wrist + A * 0.26, lead - C * 0.92, A * 0.5, C * 0.2, 0.42, 'stripe', 'stripe', 0.12)
    plate(tip, wrist + A * 0.93, lead - C * 0.6, A * 0.08, C * 0.32, 0.52, 'stripe', 'stripe', 0.34)
  }
  pivots[arm] = [s * rx, ry, rz]
  pivots[tip] = [s * wrist, ry, rz]
}

// build.mjs가 쓰는 항목. 쉴 때, 움직일 때(-walk), 잘 때(-sleep) 모두 같은 몸이고 자세는 앱이 만든다(PetGull).
export const seagull = ['baby', 'little', 'grown'].map((stage) => {
  const id = `bird-${stage}-seagull`, sit = make(stage)
  return {
    id, name: '갈매기', stage, quirk: 'longcall', gait: 'strut', lid: 'back',
    make: () => ({ b: sit.b }), o: { head: { y0: sit.pivots.head[1], z0: 0, z1: 0 } },
    ...(stage === 'baby' ? { coat: DOWN } : stage === 'little' ? { coat: YOUNG } : {}),
    custom: { pivots: sit.pivots, poses: [{ id: id + '-walk', yaw: 1.15, pose: sit }, { id: id + '-sleep', yaw: 0.5, pose: sit }] },
  }
})
