// 올빼미(2026-12-25, docs/eolla-rules.md 7-6절). 새 종족의 종이고 bird.mjs의 KINDS가 부른다.
// 과장하는 특징은 얼굴을 감싸는 큰 얼굴판 하나다(docs/eolla-rules.md 4절). 귀깃은 두지 않는다. 귀깃이 있으면 부엉이로 읽힌다.
// 온몸이 동글동글하게 보이도록 머리와 몸과 날개를 모두 반 칸 단위로 깎는다(carve). 한 칸 계단으로 쌓은 첫 시안은 작은 몸에 세로 골이 져 나무토막 같았다.
// 색 역할: 머리와 몸 body, 배 belly, 접은 날개와 꼬리 back, 얼굴판 snout, 얼굴판 테두리 rim(아기는 back), 날개 끝과 꼬리 띠 mark, 어깨 흰 점 stripe, 배의 짧은 줄 streak, 부리 nose, 발 toe.
import { builder } from '../voxel.mjs'
import { drawFace } from '../face.mjs'

// 단계별 치수. 길이는 모두 칸이고 상자는 칸 가운데가 아니라 면의 자리로 적는다.
// H는 머리 상자다. r은 위와 옆 모서리, rb는 아래, back은 뒤통수, brow는 이마의 반지름이다. disc는 얼굴판 한쪽(눈 하나를 감싸는 둥근 판)의 가운데와 반지름이다.
// body는 아래에서 위로 [시작 높이, 반폭, 앞면 z, 뒷면 z, 모서리 반지름]이고 마지막 줄은 윗면 높이다.
// wing은 접은 날개를 위에서 아래로 [시작 높이, 앞 z, 뒤 z, 바깥면 x]로 적는다. 바깥면은 0.5의 배수여야 어깨 점이 면 위에 붙는다.
// tail은 폭, 길이, 뿌리 자리, 처진 각도다. streaks는 배의 짧은 줄 [x, y], spots는 어깨의 흰 점 [y, z]다. mottle은 정수리와 뒤통수 무늬 [x, z]다.
// nap은 잠 자세다. drop은 머리가 내려오는 칸 수, ahead는 머리를 앞으로 내미는 칸 수, foot은 뒤로 나온 발의 z다. 아기와 꼬마는 엎드려 턱을 바닥에 괴고, 어른은 선 채로 부풀려 잔다.
// fly는 편 날개다. root는 어깨, arm은 어깨에서 손목까지, chord는 앞뒤 폭, quills는 팔에 달린 깃 길이, fan은 손목에서 펼친 깃 [뿌리 x, 뿌리 z, 벌린 각도, 길이], w는 그 깃의 폭이다.
export const OWL = {
  baby: {
    H: { x: 4.5, y0: 2.5, y1: 10.5, z0: -3.5, z1: 3.5, r: 3.2, rb: 2, back: 3.2, brow: 1.8 }, eye: { x: 1.75, y: 5.9 }, disc: { x: 1.85, y: 5.85, rx: 2.05, ry: 2.2 }, beak: [0.9, 1.1, 0.7],
    body: [[0.5, 3.5, 3, -3.5, 1.5], [1, 4.5, 3.5, -4.5, 2], [2.5, 4, 2.5, -4, 2], [3.5, 3.5, 2, -3.5, 2], [4]],
    wing: [[4, 1, -1.5, 5], [3.5, 2, -2.5, 5], [3, 2.5, -3, 5.5], [2, 2, -3.5, 5.5], [1.5, 1, -4, 5.5], [1, -0.5, -4, 5]],
    tail: { w: 2, l: 2.2, y: 2.4, z: -3.8, lift: -0.8 }, leg: { x: 1.6, z: 1.1, foot: 0.9 }, streaks: [], spots: [], mottle: [],
    nap: {
      drop: 2.5, ahead: 2, body: [[0, 4.5, 1, -6.5, 2], [0.5, 5, 1, -7, 2.5], [2, 5, 1, -6.5, 2.5], [3, 4.5, 1, -6, 2.5], [4, 3.5, 0, -5, 2], [4.5]],
      wing: [[3, 0.5, -3, 5.5], [2.5, 1, -4, 5.5], [2, 1, -4.5, 6], [1, 0.5, -5, 6.5], [0.5, 0, -5.5, 6.5], [0, -0.5, -5, 6.5]],
      tail: { y: 2.4, z: -5.8, lift: -0.35 }, foot: -7.4,
    },
    fly: { root: [4, 3.6, 0], arm: 2, chord: 2.8, quills: [1.4, 1.6], fan: [[0.2, -0.5, 0.25, 1.9], [0.6, -0.3, 0.8, 2], [0.8, 0.2, 1.35, 1.8]], w: 1.1 },
  },
  little: {
    H: { x: 5, y0: 4.5, y1: 13, z0: -4, z1: 4, r: 3.6, rb: 2.2, back: 3.8, brow: 2 }, eye: { x: 2, y: 8.1 }, disc: { x: 2.1, y: 8.05, rx: 2.3, ry: 2.5 }, beak: [1, 1.25, 0.85],
    body: [[0.5, 4, 3, -4, 1.5], [1, 5, 4, -5, 2], [4.5, 4, 3, -4, 2], [5.5, 3.5, 2.5, -3.5, 2], [6]],
    wing: [[6, 1, -1.5, 5.5], [5.5, 2, -2.5, 5.5], [5, 2.5, -3.5, 6], [3.5, 2.5, -4.5, 6], [2.5, 1.5, -5, 6], [2, 0.5, -5, 6], [1.5, -1, -5, 5.5]],
    tail: { w: 2.6, l: 3.4, y: 3.4, z: -4.4, lift: -0.9 }, leg: { x: 2, z: 1.4, foot: 1.05 },
    streaks: [[0, 3.4], [-2, 3.4], [2, 3.4], [-1, 2.2], [1, 2.2]], spots: [[5.25, 1.25], [4.25, 0.25], [3.25, -0.75]], mottle: [[0, -1], [2, -1], [0, -4], [2, -4]],
    nap: {
      drop: 4.5, ahead: 2.5, body: [[0, 5, 1, -7.5, 2], [0.5, 5.5, 1, -8, 2.5], [2.5, 5.5, 1, -7.5, 2.5], [3.5, 5, 1, -7, 2.5], [4.5, 4.5, 0, -6, 2.5], [5, 3.5, 0, -5, 2], [5.5]],
      wing: [[4, 0.5, -3.5, 6], [3.5, 1, -4.5, 6], [3, 1.5, -5, 6.5], [2, 1, -6, 6.5], [1, 0.5, -6.5, 7], [0.5, 0, -7, 7], [0, -1, -6.5, 7]],
      tail: { y: 3, z: -7, lift: -0.4 }, foot: -8.4,
    },
    fly: { root: [4.5, 5.4, 0], arm: 3.2, chord: 4, quills: [2.2, 2.4, 2.6], fan: [[0.2, -1, 0.15, 3], [0.8, -0.8, 0.55, 3.3], [1.2, -0.3, 0.98, 3.4], [1.3, 0.4, 1.4, 3]], w: 1.35 },
  },
  grown: {
    H: { x: 5.5, y0: 7.5, y1: 16.5, z0: -4.5, z1: 4.5, r: 3.8, rb: 2.4, back: 4, brow: 2.2 }, eye: { x: 2.25, y: 11.4 }, disc: { x: 2.3, y: 11.35, rx: 2.6, ry: 2.75 }, beak: [1.2, 1.5, 1],
    body: [[0.5, 4.5, 4, -4.5, 1.5], [1, 5.5, 4.5, -5.5, 2], [2, 6, 5, -6, 2.5], [6.5, 5.5, 5, -5.5, 2.5], [7.5, 4.5, 3.5, -4.5, 2.5], [8.5, 4, 3, -4, 2.5], [9.5]],
    wing: [[9, 1, -2, 6], [8.5, 2.5, -3, 6.5], [8, 3, -4, 7], [7, 3.5, -4.5, 7], [5.5, 3.5, -5, 7], [4.5, 2.5, -5.5, 7], [3.5, 1.5, -6, 7], [3, 0, -6.5, 7], [2.5, -1, -6.5, 6.5], [2, -2.5, -6.5, 6.5], [1.5, -4, -6.5, 6]],
    tail: { w: 3.2, l: 5.2, y: 5, z: -5, lift: -1.05 }, leg: { x: 2.5, z: 1.8, foot: 1.3 },
    streaks: [[-1, 6.6], [1, 6.6], [-3, 6.6], [3, 6.6], [0, 5.2], [-2, 5.2], [2, 5.2], [-4, 5.2], [4, 5.2], [-1, 3.8], [1, 3.8], [-3, 3.8], [3, 3.8], [0, 2.5], [-2, 2.5], [2, 2.5]],
    spots: [[8.25, 1.75], [7.25, 0.75], [6.25, -0.25], [5.25, -1.25]], mottle: [[0, -1], [2, -1], [4, -2], [0, -4], [2, -4]],
    nap: {
      drop: 1.5, ahead: 0, body: [[0, 5.5, 4.5, -5.5, 2], [0.5, 6, 5, -6, 2.5], [1, 6.5, 5.5, -6.5, 2.5], [6, 6, 5, -6, 2.5], [6.5, 5.5, 4.5, -5.5, 2.5], [8]],
      wing: [[7.5, 1, -2, 6.5], [7, 2.5, -3, 7], [6.5, 3, -4, 7.5], [5.5, 3.5, -5, 7.5], [4, 3.5, -5.5, 7.5], [3, 2.5, -6, 7.5], [2, 1.5, -6.5, 7.5], [1.5, 0, -7, 7.5], [1, -1.5, -7, 7], [0.5, -3, -7, 6.5]],
      tail: { y: 3.4, z: -5.8, lift: -0.8 },
    },
    fly: { root: [5, 8.2, 0], arm: 4.6, chord: 5.4, quills: [3, 3.3, 3.5, 3.6], fan: [[0.2, -1.6, 0.1, 4.2], [0.9, -1.4, 0.4, 4.6], [1.5, -1, 0.72, 4.9], [1.9, -0.3, 1.04, 4.9], [2, 0.6, 1.38, 4.4]], w: 1.6 },
  },
}

// 어떤 모양(inside)이든 겉을 반 칸 단위로 깎아 쌓는다. 한 칸이 다 차면 한 칸 블록 하나, 모서리에 걸린 칸은 남은 반 칸들을 될수록 큰 블록으로 묶는다.
// 겉에서 보이지 않는 속 칸은 만들지 않는다. 몸통만 속까지 채운다(solid). 앱이 앉기와 잠을 이을 때 꽉 찬 속 상자에 다른 몸통을 숨기는데(PetSceneController.coreBox), 비어 있으면 몸이 납작하게 접혔다 펴진다.
// paint는 칸의 색 역할을 정한다.
const near = [-0.25, 0.25], spans = [[-0.25], [0.25], near]
const blocks = spans.flatMap((i) => spans.flatMap((j) => spans.map((k) => [i, j, k]))).sort((p, q) => q[0].length * q[1].length * q[2].length - p[0].length * p[1].length * p[2].length)
function carve(b, [x0, x1], [y0, y1], [z0, z1], inside, paint, part, solid = false) {
  const full = (x, y, z) => near.every((i) => near.every((j) => near.every((k) => inside(x + i, y + j, z + k))))
  for (let x = x0; x <= x1; x++) for (let y = y0; y <= y1; y++) for (let z = z0; z <= z1; z++) {
    if (full(x, y, z)) {
      const buried = !solid && full(x - 1, y, z) && full(x + 1, y, z) && full(x, y - 1, z) && full(x, y + 1, z) && full(x, y, z - 1) && full(x, y, z + 1)
      if (!buried) b.put(x, y, z, paint(x, y, z), part)
      continue
    }
    const left = new Set()
    for (const i of near) for (const j of near) for (const k of near) if (inside(x + i, y + j, z + k)) left.add(`${i},${j},${k}`)
    for (const axes of blocks) {
      const list = axes[0].flatMap((i) => axes[1].flatMap((j) => axes[2].map((k) => `${i},${j},${k}`)))
      if (!list.every((v) => left.has(v))) continue
      list.forEach((v) => left.delete(v))
      const [mx, my, mz] = axes.map((v) => v.length > 1 ? 0 : v[0])
      b.half(x + mx, y + my, z + mz, axes.map((v) => v.length / 2), paint(x + mx, y + my, z + mz), part)
    }
  }
}

// 모서리에서 안쪽으로 r만큼 들어온 선을 넘은 정도(0에서 1). 두 축의 값을 제곱해 더하면 둥근 모서리가 된다.
const over = (v, edge, r) => Math.max(0, v - (edge - r)) / r

// 편 날개: 날거나 파닥일 때만 보인다(bird.mjs의 spreadWing과 같은 부위 이름을 쓴다). 참새보다 넓고 끝이 둥글며, 깃마다 진한 색과 밝은 띠가 번갈아 있다.
// 아랫면은 밝은 배 색이라 저을 때 위아래가 번갈아 보인다. 아기는 솜털이라 띠가 없다.
function spread(b, F, s, baby, pivots) {
  const [rx, ry, rz] = F.root, side = s < 0 ? 'L' : 'R', top = baby ? 'body' : 'back'
  // 판 한 장. 윗면과 아랫면을 다른 색으로 겹친다.
  const plate = (part, x, z, w, d, thick, up, under, turn = 0) => {
    b.half(s * x, ry + thick * 0.2, z, [w, thick * 0.6, d], up, part, [0, -s * turn, 0])
    b.half(s * x, ry - thick * 0.3, z, [w - 0.06, thick * 0.4, d - 0.06], under, part, [0, -s * turn, 0])
  }
  // 깃 한 장. 뿌리에서 끝으로 [시작, 끝, 윗면, 아랫면, 폭]을 잇고 끝은 좁혀 둥글게 보이게 한다.
  const bands = baby ? [[0, 0.7, top, 'belly', 1], [0.7, 1, 'back', 'streak', 0.75]]
    : [[0, 0.42, top, 'belly', 1], [0.42, 0.56, 'stripe', 'streak', 1], [0.56, 0.84, top, 'belly', 1], [0.84, 1, 'mark', 'streak', 0.7]]
  const quill = (part, x, z, a, l, w, thick) => {
    for (const [p, q, up, under, k] of bands) plate(part, x + Math.sin(a) * (p + q) / 2 * l, z - Math.cos(a) * (p + q) / 2 * l, w * k, (q - p) * l, thick, up, under, a)
  }
  const front = rz + F.chord * 0.42, wrist = rx + F.arm, reach = F.fan.at(-1)[0] + F.w * 0.6
  plate('wing' + side, rx + F.arm / 2, front - F.chord * 0.16, F.arm + 0.6, F.chord * 0.32, 1, top, 'belly')
  plate('wing' + side, rx + F.arm / 2, front - F.chord * 0.48, F.arm + 0.5, F.chord * 0.36, 0.74, top, 'belly')
  F.quills.forEach((l, i) => {
    const w = F.arm / F.quills.length
    quill('wing' + side, rx + w * (i + 0.5), front - F.chord * 0.6, 0, l, w * 1.02, 0.44 + (i % 2) * 0.05)
  })
  plate('tip' + side, wrist + reach / 2, front - F.chord * 0.18, reach, F.chord * 0.3, 0.86, top, 'belly', -0.1)
  plate('tip' + side, wrist + reach * 0.42, front - F.chord * 0.48, reach * 0.84, F.chord * 0.36, 0.64, top, 'belly', -0.1)
  F.fan.forEach(([x, z, a, l], i) => quill('tip' + side, wrist + x, rz + z, a, l, F.w, 0.38 + i * 0.03))
  pivots['wing' + side] = [s * rx, ry, rz]
  pivots['tip' + side] = [s * wrist, ry, rz]
}

export function owl(stage, sleep = false) {
  const D = OWL[stage], b = builder(), baby = stage === 'baby'
  const N = sleep ? D.nap : null, sink = N?.drop ?? 0, ahead = N?.ahead ?? 0
  const H = { ...D.H, y0: D.H.y0 - sink, y1: D.H.y1 - sink, z0: D.H.z0 + ahead, z1: D.H.z1 + ahead }
  const eye = { x: D.eye.x, y: D.eye.y - sink }, Q = { ...D.disc, y: D.disc.y - sink }

  // 몸: 높이마다 모서리가 둥근 네모다. 앞 가슴과 배만 밝다. 밝은 부분의 위쪽 두 모서리는 둥글게 좁힌다. 어깨까지 밝으면 턱 옆에 흰 선이 가늘게 비쳤다.
  // 머리에 가려지는 목은 몸통보다 가늘게 깎는다. 굵으면 걷거나 고개를 돌릴 때 어깨가 얼굴판을 뚫고 나왔다. 목 앞은 가슴과 같은 색이라 날면서 고개를 들어도 가슴이 이어져 보인다.
  const rows = N?.body ?? D.body
  const rowAt = (y) => { const r = rows.findLast((r) => y >= r[0]); return r?.length > 1 ? r : null }
  const inBody = (x, y, z) => {
    const r = rowAt(y); if (!r) return false
    const [, w, f, k, c] = r
    if (Math.abs(x) > w || z > f || z < k) return false
    return over(Math.abs(x), w, c) ** 2 + Math.max(over(z, f, c), over(-z, -k, c)) ** 2 <= 1
  }
  const bib = (x, y, z) => z > (ahead ? 3 : 1.6) && Math.abs(x) < (y > H.y0 ? 2.6 : rowAt(y)?.[1] - Math.max(0, y - (H.y0 - 1.5)) * 1.6)
  carve(b, [-8, 8], [0, 12], [-9, 8], inBody, (x, y, z) => bib(x, y, z) ? 'belly' : 'body', 'body', true)
  // 배의 짧은 세로 줄. 엇갈려 놓는다. 어른은 네 줄, 꼬마는 두 줄이고 아기는 없다. 턱을 괴고 엎드려 자면 배가 가려져 그리지 않는다.
  if (!ahead) for (const [x, y] of D.streaks) { const r = rowAt(y - sink * 0.7); if (r) b.half(x, y - sink * 0.7, r[2] + 0.02, [0.5, 0.9, 0.06], 'streak', 'body') }

  // 머리: 공에 가까운 상자. 앞면은 평평하게 둬 얼굴판이 딱 붙는다. 정수리 무늬는 가운데보다 뒤에만 둔다. 앞까지 두면 정면에서 귀깃처럼 솟아 보였다.
  const inHead = (x, y, z) => {
    if (Math.abs(x) > H.x || y > H.y1 || y < H.y0 || z < H.z0 || z > H.z1) return false
    const wide = Math.abs(x), up = over(y, H.y1, H.r), down = over(-y, -H.y0, H.rb)
    return over(wide, H.x, H.r) ** 2 + up ** 2 + over(-z, -H.z0, H.back) ** 2 <= 1.02
      && over(wide, H.x, H.rb) ** 2 + down ** 2 + over(-z, -H.z0, H.rb) ** 2 <= 1.02
      && over(z, H.z1, H.brow) ** 2 + over(y, H.y1, H.brow) ** 2 <= 1
      && over(wide, H.x, 0.75) ** 2 + over(z, H.z1, 0.75) ** 2 <= 1
  }
  const mottled = (x, y, z) => y > (H.y0 + H.y1) / 2 + 1 && D.mottle.some(([mx, mz]) => Math.abs(Math.abs(x) - mx) < 0.5 && z - ahead <= mz + 0.5 && z - ahead > mz - 1.5)
  carve(b, [-7, 7], [Math.floor(H.y0) - 1, Math.ceil(H.y1) + 1], [-7, 9], inHead, (x, y, z) => mottled(x, y, z) ? 'back' : 'body', 'head')

  // 얼굴판: 눈마다 둥근 판 하나씩, 아래에서 이어져 하트 모양이 된다. 테두리는 얼굴보다 조금 더 튀어나온다.
  // 두 판을 끝까지 나누면 부리 밑 홈이 벌린 입처럼 보였고, 정수리까지 진하게 칠하면 모자를 쓴 다른 새처럼 보였다. 아기 테두리는 솜털이라 한 단계 옅다.
  const lobe = (x, y, grow) => {
    const dx = Math.abs(x) - Q.x, inner = dx < 0 && y < Q.y ? dx * 0.25 : dx
    return (inner / (Q.rx + grow)) ** 2 + ((y - Q.y) / (Q.ry + grow)) ** 2 <= 1
  }
  // 반 칸 줄마다 이어진 칸을 판 하나로 묶는다. 뒤는 머리 속으로 0.5칸 묻는다.
  const relief = (slot, depth, test) => {
    for (let y = Math.floor(Q.y - 5); y < Q.y + 5; y += 0.5) {
      let start = null
      for (let x = -7; x <= 7; x += 0.5) {
        const on = test(x + 0.25, y + 0.25)
        if (on && start === null) start = x
        if (!on && start !== null) { b.half((start + x) / 2, y + 0.25, H.z1 + depth / 2 - 0.25, [x - start, 0.5, depth + 0.5], slot, 'head'); start = null }
      }
    }
  }
  relief(baby ? 'back' : 'rim', 0.4, (x, y) => lobe(x, y, 0.5) && !lobe(x, y, 0))
  relief('snout', 0.25, (x, y) => lobe(x, y, 0))
  // 얼굴은 공용 공식 그대로 얼굴판 위에 그린다. 부리는 두 눈 사이 바로 아래에 두 단으로 작게 숙인다. 어두운 부리는 강아지 코처럼 보여 노란색이다.
  const face = H.z1 + 0.25, [w, h, d] = D.beak, by = eye.y - 0.75
  drawFace(b, { eye, front: face })
  b.half(0, by, face + d * 0.3, [w, h * 0.55, d * 0.6], 'nose', 'head')
  b.half(0, by - h * 0.4, face + d * 0.35, [w * 0.6, h * 0.5, d * 0.7], 'nose', 'head')
  // 아기 정수리의 솜털 한 가닥. 자라면 없어진다.
  if (baby) for (const [x, y, z, s, r] of [[0, 0.4, -0.2, [0.6, 1, 0.6], [-0.3, 0, 0]], [0, 1.1, -0.6, [0.5, 0.8, 0.5], [-0.9, 0, 0]], [0.6, 0.25, 0.1, [0.5, 0.8, 0.5], [0, 0, -0.6]], [-0.6, 0.25, 0.1, [0.5, 0.8, 0.5], [0, 0, 0.6]]]) {
    b.half(x, H.y1 + y, ahead + z, s, 'body', 'head', r)
  }

  // 머리 축은 공의 한가운데다. 목이 아니라 여기서 돌아야 뒤를 돌아보거나 크게 갸웃해도 머리가 어깨에 얹힌 채 돈다.
  const pivots = { body: [0, 0, 0], head: [0, (H.y0 + H.y1) / 2, (H.z0 + H.z1) / 2] }

  // 접은 날개: 몸 옆에 붙은 둥근 물방울. 앞 아래 끝만 진하고 어깨에 흰 점이 비스듬히 내려간다. 아기는 몸과 같은 색의 짧은 날개다.
  const W = N?.wing ?? D.wing, hi = W[0][0], base = baby ? 'body' : 'back', span = hi - W.at(-1)[0]
  const wingAt = (y) => y < hi + 0.5 ? W.find((r) => y >= r[0]) : null
  const skin = (r, z) => r[3] - (r[1] - z < 0.5 || z - r[2] < 1 ? 0.5 : 0)
  for (const s of [-1, 1]) {
    const part = s < 0 ? 'armL' : 'armR'
    const inWing = (x, y, z) => { const r = wingAt(y); return !!r && z < r[1] && z > r[2] && s * x < skin(r, z) && s * x > r[3] - 1.7 }
    const dark = (y, z) => !baby && (ahead ? z < W[0][2] - 1 && y < 2.6 : (hi - y) / span * 0.62 + (3.5 - z) / 10 * 0.62 > (stage === 'grown' ? 0.86 : 0.82))
    carve(b, s < 0 ? [-9, -2] : [2, 9], [0, 12], [-9, 6], inWing, (x, y, z) => dark(y, z) ? 'mark' : base, part)
    for (const [y0, z] of D.spots) { const y = y0 - (ahead ? 2 : sink), r = wingAt(y); if (r) b.half(s * (skin(r, z) + 0.02), y, z, [0.06, 0.6, 0.9], 'stripe', part) }
    pivots[part] = [s * (W[2][3] - 0.75), hi, 0]
    if (!sleep) spread(b, D.fly, s, baby, pivots)
  }

  // 꼬리: 깃 세 장을 겹쳐 아래로 내린다. 진한 띠가 어른은 두 줄, 꼬마는 한 줄이고 아기는 없다.
  const T = { ...D.tail, ...N?.tail }
  for (const [dx, len, fan] of [[0, 1, 0], [-0.3, 0.9, -0.1], [0.3, 0.9, 0.1]]) {
    const l = T.l * len, thick = dx ? 0.7 : 0.8, at = (t) => [dx * T.w + Math.sin(fan) * l * t, T.y + Math.sin(T.lift) * l * t, T.z - Math.cos(T.lift) * l * t]
    b.half(...at(0.5), [T.w * 0.42, thick, l], base, 'tail', [T.lift, -fan, 0])
    for (const t of { baby: [], little: [0.75], grown: [0.55, 0.8] }[stage]) b.half(...at(t), [T.w * 0.42 + 0.04, thick + 0.04, 0.5], 'mark', 'tail', [T.lift, -fan, 0])
  }
  pivots.tail = [0, T.y, T.z]

  // 발: 깃털에 덮인 짧은 다리와 앞 발가락 셋. 발톱은 그리지 않는다. 엎드려 잘 때는 발바닥이 뒤로 나오고, 서서 자는 어른은 배 밑에 감춘다.
  const L = D.leg
  if (!sleep || N.foot) for (const s of [-1, 1]) {
    const part = s < 0 ? 'legBL' : 'legBR'
    if (sleep) for (const x of [-0.6, 0, 0.6]) b.half(s * L.x + x * L.foot, 0.5, N.foot - 0.4, [0.55 * L.foot, 0.6, 1.4 * L.foot], 'toe', part)
    else {
      for (const a of [-0.45, 0, 0.45]) b.half(s * L.x + Math.sin(a) * L.foot, 0.3, L.z + 1 + Math.cos(a) * L.foot, [0.62 * L.foot, 0.6, 1.5 * L.foot], 'toe', part, [0, a, 0])
      b.half(s * L.x, 0.3, L.z, [1.9 * L.foot, 0.6, 1.9 * L.foot], 'toe', part)
      b.half(s * L.x, 0.9, L.z, [2 * L.foot, 0.6, 2 * L.foot], 'belly', part)
    }
    pivots[part] = sleep ? [s * L.x, 0.6, N.foot] : [s * L.x, 1.2, L.z]
  }
  return { b, pivots }
}
