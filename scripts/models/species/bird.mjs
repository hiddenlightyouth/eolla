// 새 종족. 바닥에 두 발로 서 있다가 걷거나 날아 움직인다(docs/eolla-rules.md 7-4절). 종마다 몸이 달라 만드는 함수도 따로 둔다. 독수리는 eagle.mjs에, 올빼미는 owl.mjs에 있다.
// 이 파일의 앞부분은 참새다(시안, 2026-12-22). 두 발을 모아 콩콩 뛰고 퍼덕이며 난다. 다른 종족과 달리 일부러 작게 만든다(어른 10.5칸, 꼬마 8.5칸, 아기 7.5칸). 다른 어른만큼 크게 만든 첫 시안은 작은 맛이 없었다(사용자 의견, 2026-12-22).
// 머리는 세 단계 모두 같은 크기이고 몸, 날개, 꼬리, 다리만 자란다. 둥근 몸에 부리와 다리를 아주 작게 둬야 작은 새로 읽힌다.
// 색 역할: 등과 날개 body, 가슴과 배 belly, 밤색 모자 back, 흰 뺨 snout, 뺨 점과 날개 끝과 꼬리 끝과 등 줄 mark, 날개 흰 줄 stripe, 부리 nose, 다리 toe.
import { builder } from '../voxel.mjs'
import { drawFace } from '../face.mjs'
import { eagle, EAGLE } from './eagle.mjs'
import { owl, OWL } from './owl.mjs'

// body는 높이마다 [y, 반폭, 앞 끝, 뒤 끝]. wing은 앞뒤 위치 z마다 [아래, 위, 바깥면 x]. cap은 얼굴 앞에서 모자가 시작하는 높이, peak는 모자 앞선이 두 눈 사이로 내려오는 깃 한 단의 높이다.
// nap은 잠 자세의 몸이다. 발을 배 밑에 감추고 깃털을 부풀려 앉은 몸보다 한 칸 넓고 낮다. drop은 머리가 내려오는 칸 수(다리 길이)다.
// fly는 편 날개다. root는 어깨 [x, y, z], arm은 어깨에서 손목까지의 길이, chord는 덮깃의 앞뒤 길이, quill은 팔에 달린 깃의 길이들(몸 쪽부터),
// fan은 손목에서 부채처럼 펼친 깃 [뿌리 x, 뿌리 z, 벌린 각도, 길이]다. 0이면 뒤로, 1.57이면 옆으로 뻗는다. quillWidth는 그 깃의 폭이다.
const STAGES = {
  baby: {
    H: { x: 3, y0: 3, y1: 7, z0: -2, z1: 3 }, eye: { x: 1.4, y: 4.45 }, cap: 6, peak: 0.3, beak: [1.25, 0.55, 0.55],
    body: [[1, 2, 1, -1], [2, 3, 2, -3], [3, 3, 2, -4], [4, 3, 1, -3]],
    wing: { 0: [2, 3, 4.2], '-1': [2, 3, 4.2], '-2': [2, 3, 3.9], '-3': [3, 3, 3] }, bar: null,
    tail: { w: 1.7, l: 3.4, tip: 0.45, y: 3, z: -2.2 }, leg: { x: 1.2, z: 0.2, w: 0.5, foot: 0.75 },
    nap: { drop: 1, body: [[0, 2, 3, -3], [1, 4, 4, -4], [2, 4, 3, -4], [3, 4, 2, -4], [4, 3, 1, -3]] },
    fly: { root: [2.9, 3.4, 0.2], arm: 1.5, chord: 1.5, quill: [1.3, 1.5], quillWidth: 0.85, fan: [[0.3, -0.5, 0.1, 1.6], [0.55, -0.45, 0.45, 1.8], [0.8, -0.25, 0.8, 1.85], [1, 0.05, 1.15, 1.7]] },
  },
  little: {
    H: { x: 3, y0: 4, y1: 8, z0: -2, z1: 3 }, eye: { x: 1.45, y: 5.45 }, cap: 7, peak: 0.36, beak: [1, 0.65, 0.75],
    body: [[1, 2, 1, -1], [2, 3, 2, -3], [3, 3, 3, -5], [4, 3, 2, -5], [5, 3, 1, -3]],
    wing: { 0: [2, 4, 4.7], '-1': [2, 4, 4.7], '-2': [2, 4, 4.7], '-3': [3, 4, 4.2], '-4': [3, 4, 3.5], '-5': [4, 4, 2.7] }, bar: -1,
    tail: { w: 2, l: 3.25, tip: 0.75, y: 3.8, z: -3.4 }, leg: { x: 1.4, z: 0.2, w: 0.5, foot: 0.85 },
    nap: { drop: 1, body: [[0, 3, 3, -3], [1, 4, 4, -5], [2, 4, 4, -5], [3, 4, 3, -5], [4, 4, 2, -4], [5, 3, 1, -3]] },
    fly: { root: [3.1, 4.3, 0.2], arm: 2.4, chord: 2, quill: [1.9, 2.2, 2.4], quillWidth: 0.98, fan: [[0.3, -0.85, 0.05, 2.45], [0.6, -0.8, 0.3, 2.75], [0.95, -0.65, 0.55, 3], [1.25, -0.45, 0.8, 3.1], [1.5, -0.15, 1.05, 3], [1.65, 0.15, 1.3, 2.7]] },
  },
  grown: {
    H: { x: 3, y0: 6, y1: 10, z0: -1, z1: 4 }, eye: { x: 1.5, y: 7.45 }, cap: 9, peak: 0.42, beak: [1.1, 0.7, 0.9],
    body: [[2, 2, 2, -2], [3, 4, 3, -4], [4, 4, 4, -6], [5, 4, 4, -7], [6, 4, 3, -6], [7, 3, 2, -3]],
    wing: { 1: [4, 5, 5.2], 0: [3, 6, 5.7], '-1': [3, 6, 5.7], '-2': [3, 6, 5.7], '-3': [3, 6, 5.3], '-4': [4, 6, 4.7], '-5': [4, 6, 4], '-6': [5, 6, 3.2] }, bar: -1,
    tail: { w: 2.4, l: 4.7, tip: 1.1, y: 5.2, z: -4.6 }, leg: { x: 1.6, z: 0.4, w: 0.55, foot: 1 },
    nap: { drop: 2, body: [[0, 3, 4, -4], [1, 5, 5, -5], [2, 5, 5, -6], [3, 5, 5, -7], [4, 5, 3, -6], [5, 4, 2, -5], [6, 3, 1, -3]] },
    fly: { root: [4, 6, 0.4], arm: 3.2, chord: 2.6, quill: [2.4, 2.7, 3], quillWidth: 1.14, fan: [[0.35, -1.25, 0.04, 3.05], [0.75, -1.2, 0.26, 3.4], [1.15, -1.05, 0.48, 3.75], [1.55, -0.8, 0.7, 4], [1.9, -0.5, 0.92, 4.1], [2.15, -0.1, 1.14, 3.95], [2.35, 0.3, 1.36, 3.5]] },
  },
}

// 몸: 위에서 보면 앞은 둥글고 뒤는 꼬리 쪽으로 가늘어지는 물방울이다. 앞 가슴과 배만 밝게 칠한다.
// 꼬리 밑까지 밝게 칠하면 뒤에서 흰 줄이 층층이 보였다.
function torso(b, rows, H, streaks) {
  for (const [y, w, front, back] of rows) {
    const middle = Math.min(0, (front + back) / 2 + 0.5)
    for (let z = back; z <= front; z++) {
      const u = z >= middle ? (z - middle) / (front + 0.5 - middle) : (middle - z) / (middle - back + 0.5), e = z >= middle ? 2.6 : 1.9
      const reach = (w + 0.5) * (1 - u ** e) ** (1 / e)
      for (let x = -w; x <= w; x++) if (Math.abs(x) <= reach - 0.2) b.put(x, y, z, z >= (y - rows[0][0] > 2 ? 1 : 0) ? 'belly' : 'body', 'body')
    }
  }
  // 얼굴 앞 두 줄에 걸치는 몸은 판다. 두면 가슴이 얼굴 모서리 밖으로 비어져 나온다.
  for (const [k, c] of [...b.cells]) if (c.y >= H.y0 && c.z >= H.z1 - 1) b.cells.delete(k)
  // 잘 때는 턱 앞 가슴 깃털을 반 칸 올려 부리 밑까지 파묻는다.
  if (H.nap) for (const c of [...b.cells.values()]) if (c.y === H.y0 - 1 && c.z > H.z1) b.half(c.x, c.y + 0.75, c.z, [1, 0.5, 1], 'belly', 'body')
  // 배와 꽁무니가 한 칸씩 들어가는 자리 밑에 반 칸을 덧대 둥글게 한다. 날거나 들려 몸을 젖히면 밑면이 층층이 어두운 줄로 보였다.
  const has = (x, y, z) => b.cells.has(`${x},${y},${z}`)
  for (const c of [...b.cells.values()]) if (!H.nap && !has(c.x, c.y - 1, c.z)) {
    const sx = Math.sign(c.x), sz = c.z > 0 ? 1 : -1
    if (has(c.x, c.y - 1, c.z - sz)) b.half(c.x, c.y - 0.75, c.z - sz * 0.25, [1, 0.5, 0.5], c.slot, 'body')
    else if (sx && has(c.x - sx, c.y - 1, c.z)) b.half(c.x - sx * 0.25, c.y - 0.75, c.z, [0.5, 0.5, 1], c.slot, 'body')
  }
  // 목: 머리 속에 숨은 밝은 기둥. 부리를 들고 울거나 조를 때 턱과 가슴 사이로 머리 밑의 어두운 면이 드러나 입을 벌린 것처럼 보였다.
  // 뒤쪽은 등과 같은 색으로 더 높이 채운다. 날며 젖힌 몸에서 목을 빼거나 고개를 숙이면 뒤통수 밑이 벌어진다.
  if (!H.nap) {
    b.half(0, H.y0 + 0.3, (H.z0 + H.z1) / 2 + 0.7, [3.8, 1.8, H.z1 - H.z0 - 1.6], 'belly', 'body')
    b.half(0, H.y0 + 0.9, H.z0 + 1.1, [4.6, 3, 1.8], 'body', 'body')
  }
  // 등이 한 칸씩 낮아지는 자리에 반 칸을 덧대 등선을 매끈하게 한다.
  const above = (c, dz = 0) => b.cells.has(`${c.x},${c.y + 1},${c.z + dz}`)
  for (const c of [...b.cells.values()]) if (c.z < 0 && !above(c) && above(c, 1)) b.half(c.x, c.y + 0.75, c.z, [1, 0.5, 1], c.slot, 'body')
  // 등 줄무늬는 머리 바로 뒤에 짧은 두 줄만 둔다. 길고 많으면 뒤에서 볼 때 얼굴처럼 보였다. 아기는 두지 않는다.
  if (streaks) for (const c of b.cells.values()) if (c.slot === 'body' && !above(c) && Math.abs(c.x) === 1 && c.z < H.z0 && c.z > H.z0 - streaks) c.slot = 'mark'
}

// 머리: 반 칸 격자마다 윗면 높이를 반 칸 단위로 정해 둥근 돔을 만든다. 한 칸 격자로 두면 네모난 단이 층층이 쌓인 모자처럼 보였다.
// 밤색 모자는 정수리에서 뒤통수로 갈수록 내려온다. 뺨은 흰색이고 옆면에 검은 점이 있다. 참새를 다른 작은 새와 가르는 표시다.
function head(b, D, H, eye, cap) {
  // 가운데에서 옆으로 u, 뒤로 v만큼(0에서 1) 떨어진 곳이 정수리보다 낮아지는 높이. 앞은 이마가 서도록 덜 낮춘다.
  const middle = (H.z0 + H.z1) / 2, deep = H.z1 + 0.5 - middle
  const top = (x, z) => {
    const u = Math.abs(x) / (H.x + 0.5), v = Math.abs(z - middle) / (z > middle ? deep * 1.3 : deep)
    return H.y1 + 0.5 - Math.round(3 * (1 - Math.max(0, 1 - u ** 2.5 - v ** 2.5) ** 0.4) * 2) / 2
  }
  // 모자 끝. 뒤통수 두 줄에서만 한 칸씩 내려온다. 더 앞에서 내려오면 갈색이 뺨 점에 붙어 눈썹 달린 눈처럼 보였다.
  const capped = (y, z) => y >= cap - (z <= H.z0 ? 2 : z <= H.z0 + 1 ? 1 : 0)
  for (let x = -H.x; x <= H.x; x++) for (let z = H.z0; z <= H.z1; z++) {
    const edge = Math.abs(x) === H.x, tops = [-0.25, 0.25].map((dx) => [-0.25, 0.25].map((dz) => top(x + dx, z + dz)))
    for (let y = H.y0; y <= H.y1; y++) {
      if (y === H.y0 && (edge || z === H.z0) || edge && z === H.z0) continue
      // 잘 때 몸에 묻힌 뒤통수 아래는 뺀다. 앱이 잠든 머리를 옆으로 기울이면 날개 밖으로 비어져 나왔다.
      if (H.nap && y < H.y0 + (edge ? 3 : 2) && z < H.z1 - 2) continue
      const slot = capped(y, z) ? 'back' : 'snout'
      // 한 칸을 위아래 두 켜로 나누고, 켜마다 네 조각 가운데 돔 안에 드는 것만 놓는다.
      const fills = [-0.25, 0.25].map((dy) => tops.map((row) => row.map((t) => y + dy + 0.25 <= t + 0.01)))
      if (fills.flat(2).every(Boolean)) { b.put(x, y, z, slot, 'head'); continue }
      fills.forEach((fill, i) => {
        const at = y + (i ? 0.25 : -0.25)
        if (fill.flat().every(Boolean)) b.half(x, at, z, [1, 0.5, 1], slot, 'head')
        else if (fill[0][0] && fill[1][0] || fill[0][1] && fill[1][1]) {
          const near = fill[0][0] && fill[1][0] ? 0 : 1
          b.half(x, at, z + (near ? 0.25 : -0.25), [1, 0.5, 0.5], slot, 'head')
          for (const k of [0, 1]) if (fill[k][1 - near]) b.half(x + (k ? 0.25 : -0.25), at, z + (near ? -0.25 : 0.25), [0.5, 0.5, 0.5], slot, 'head')
        } else for (const k of [0, 1]) {
          if (fill[k][0] && fill[k][1]) b.half(x + (k ? 0.25 : -0.25), at, z, [0.5, 0.5, 1], slot, 'head')
          else for (const m of [0, 1]) if (fill[k][m]) b.half(x + (k ? 0.25 : -0.25), at, z + (m ? 0.25 : -0.25), [0.5, 0.5, 0.5], slot, 'head')
        }
      })
    }
  }
  // 볼: 흰 뺨을 반 칸 부풀린다. 얼굴 앞면보다 한 칸 뒤에서 시작한다. 가까우면 비스듬히 볼 때 반대쪽 볼이 흰 혹처럼 비어져 나왔다.
  for (const s of [-1, 1]) {
    b.half(s * (H.x + 0.75), H.y0 + 1.25, H.z1 - 2.25, [0.5, 1.5, 2.5], 'snout', 'head')
    // 뺨 점은 뒤에서 앞 아래로 비스듬히 휘는 쉼표다. 네모나 동그라미로 두면 옆에서 볼 때 눈이 하나 더 있는 것처럼 보였다.
    for (const [y, z, h, l] of [[0.72, 1.95, 0.4, 0.9], [1.1, 2.35, 0.5, 0.8], [1.5, 2.6, 0.4, 0.6]]) b.half(s * (H.x + 1.02), H.y0 + y, H.z1 - z, [0.08, h, l], 'mark', 'head')
  }
  const front = H.z1 + 0.5, [w, h, d] = D.beak, y = eye.y - 0.7
  drawFace(b, { eye, front })
  // 모자 앞선은 두 눈 사이로 두 단 뾰족하게 내려온다. 일자로 두면 깃털이 아니라 비니를 쓴 병아리처럼 보였다.
  // 아기는 얕게 둔다. 어른만큼 내리거나 눈 위까지 넓히면 찡그린 얼굴이 됐다.
  for (const [step, wide] of [[0.5, 1.3], [1.5, 0.65]]) b.half(0, cap - 0.5 - D.peak * step, front + 0.01, [wide, D.peak, 0.04], 'back', 'head')
  // 부리는 두 눈 사이 바로 아래에 두 단으로 작게 내민다. 어두운 부리는 강아지 코처럼 보여서 노란색이다.
  b.half(0, y, front + d * 0.3, [w, h, d * 0.6], 'nose', 'head')
  b.half(0, y - h * 0.1, front + d * 0.8, [w * 0.55, h * 0.6, d * 0.4], 'nose', 'head')
}

// 편 날개: 날거나 파닥일 때만 보인다. 앱이 접은 날개(armL, armR)를 숨기고 바꿔 보인다. 어깨에서 손목까지(wingL, wingR)와 손목에서 꺾이는 끝(tipL, tipR) 두 마디다.
// 접은 날개 판을 그대로 옆으로 돌리면 팔에 낀 막대처럼 보여 새의 날갯짓으로 읽히지 않았다. 깃이 부채처럼 벌어져야 한다.
// 윗면은 갈색 덮깃과 진한 깃, 아랫면은 밝은 색이다. 위아래로 저을 때 두 면이 번갈아 보여 파닥이는 것이 또렷하다.
function spreadWing(b, F, s, pivots) {
  const [rx, ry, rz] = F.root, side = s < 0 ? 'L' : 'R', half = F.chord / 2
  // 뿌리 앞이 dx, dz인 판 한 장. 윗면과 아랫면을 다른 색으로 겹친다. 두께는 앞 가장자리가 가장 두껍다.
  const plate = (part, x, z, w, d, thick, top, under, turn = 0) => {
    b.half(s * x, ry + thick * 0.2, z, [w, thick * 0.6, d], top, part, [0, -s * turn, 0])
    b.half(s * x, ry - thick * 0.3, z, [w - 0.06, thick * 0.4, d - 0.06], under, part, [0, -s * turn, 0])
  }
  const front = rz + half
  plate('wing' + side, rx + F.arm / 2, front - F.chord * 0.22, F.arm + 0.5, F.chord * 0.44, 0.9, 'body', 'belly')
  plate('wing' + side, rx + F.arm / 2, front - F.chord * 0.7, F.arm + 0.4, F.chord * 0.6, 0.66, 'body', 'belly')
  // 옆 깃과 조금 겹친다. 폭을 딱 맞추면 깃 사이로 바탕이 점선처럼 비쳤다.
  F.quill.forEach((l, i) => {
    const w = F.arm / F.quill.length
    plate('wing' + side, rx + w * (i + 0.5), front - F.chord - l / 2 + 0.15, w + 0.12, l + 0.3, 0.42, 'mark', 'body')
  })
  // 날개 흰 줄. 덮깃과 진한 깃 사이를 지난다. 아기는 두지 않는다(접은 날개와 같다).
  const wrist = rx + F.arm
  if (F.quill.length > 2) b.half(s * (rx + F.arm / 2 + 0.2), ry + 0.12, front - F.chord + 0.05, [F.arm + 0.3, 0.5, 0.42], 'stripe', 'wing' + side)
  // 끝은 팔과 두께가 같다. 얇게 두면 손목에서 팔의 옆면이 드러나 날개를 가로지르는 흰 금처럼 보였다.
  const tw = F.fan.at(-1)[0] + 0.3
  plate('tip' + side, wrist + tw / 2, front - F.chord * 0.25, tw, F.chord * 0.42, 0.9, 'body', 'belly', -0.12)
  plate('tip' + side, wrist + tw * 0.42, front - F.chord * 0.72, tw * 0.84, F.chord * 0.62, 0.66, 'body', 'belly', -0.12)
  // 깃은 뿌리부터 서로 겹치고 끝만 갈라진다. 뿌리부터 벌어지면 날개가 아니라 손가락을 편 손처럼 보였다.
  F.fan.forEach(([x, z, a, l], i) => plate('tip' + side, wrist + x + Math.sin(a) * l / 2, rz + z - Math.cos(a) * l / 2, F.quillWidth, l, 0.42 + i * 0.02, 'mark', 'body', a))
  pivots['wing' + side] = [s * rx, ry, rz]
  pivots['tip' + side] = [s * wrist, ry, rz]
}

function sparrow(stage, sleep = false) {
  const D = STAGES[stage], b = builder()
  const sink = sleep ? D.nap.drop : 0, floor = D.body[0][0], lower = sleep ? floor : 0, puff = sleep ? 0.7 : 0
  const H = { ...D.H, y0: D.H.y0 - sink, y1: D.H.y1 - sink, nap: sleep }, eye = { x: D.eye.x, y: D.eye.y - sink }
  torso(b, sleep ? D.nap.body : D.body, H, { baby: 0, little: 3, grown: 4 }[stage])
  // 몸 겉면의 x. 날개를 그 안쪽까지 채워 몸과 날개 사이에 틈이 보이지 않게 한다.
  const surface = (y, z) => Math.max(-1, ...[...b.cells.values()].filter((c) => c.y === y && c.z === z).map((c) => c.x))
  head(b, D, H, eye, D.cap - sink)
  const pivots = { body: [0, 0, 0], head: [0, H.y0, (H.z0 + H.z1) / 2] }

  // 날개: 바깥면이 평평한 판을 어깨에서 꼬리 뿌리로 모은다. 상자를 붙이면 등에 멘 짐처럼, 둥글게 쌓으면 자글자글하게 보였다.
  const zs = Object.keys(D.wing).map(Number).sort((p, q) => q - p)
  for (const s of [-1, 1]) {
    const part = s < 0 ? 'armL' : 'armR'
    for (const z of zs) {
      const [y0, y1, base] = D.wing[z].map((v, i) => i < 2 ? v - lower : v + puff)
      for (let y = y0; y <= y1; y++) {
        const out = base - (y1 - y0 > 1 && (y === y0 || y === y1) ? 0.5 : 0), skin = surface(y, z)
        const inner = Math.min(out - 0.6, skin < 0 ? out - 1.4 : skin + 0.4)
        // 날개 끝과 아래 가장자리는 진하게, 가운데에 흰 줄 하나를 세운다. 아기는 날개가 작아 끝만 칠한다(가장자리까지 칠하면 바둑판처럼 보였다).
        const dark = stage === 'baby' ? z <= zs[0] - 2 : z <= zs[0] - Math.round(zs.length * 0.72) || (y === y0 && z <= zs[0] - 2)
        b.half(s * (inner + out) / 2, y, z, [out - inner, 1, 1], dark ? 'mark' : 'body', part)
        if (D.bar === z && y > y0) b.half(s * (out + 0.02), y, z, [0.06, 1, 0.5], 'stripe', part)
      }
    }
    const [, top, out] = D.wing[zs[1]]
    pivots[part] = [s * (out + puff - 0.5), top - lower, zs[0]]
    if (!sleep) spreadWing(b, D.fly, s, pivots)
  }

  // 꼬리: 등선을 이어 살짝만 든 납작한 판. 끝이 진하게 둘로 갈라진다. 더 세우면 굴뚝새처럼 보이고, 앞에서 머리 뒤로 귀처럼 솟았다. 잘 때는 내린다.
  const T = D.tail, lift = sleep ? 0.2 : 0.3, ty = T.y - lower, at = (d) => [ty + Math.sin(lift) * d, T.z - Math.cos(lift) * d]
  b.half(0, ...at((T.l - T.tip * 0.7) / 2), [T.w, 0.6, T.l - T.tip * 0.7], 'body', 'tail', [lift, 0, 0])
  for (const s of [-1, 1]) b.half(s * T.w * 0.27, ...at(T.l - T.tip / 2), [T.w * 0.46, 0.56, T.tip], 'mark', 'tail', [lift, 0, 0])
  pivots.tail = [0, ty, T.z]

  // 다리: 가는 막대에 앞 발가락 셋, 뒤 발가락 하나. 앉은 모델도 다리 부위를 나눠, 쪼아 먹을 때 발을 바닥에 붙인 채 몸만 숙인다. 잘 때는 배 밑에 감춘다.
  const L = D.leg, hip = floor + 0.4
  if (!sleep) for (const s of [-1, 1]) {
    const part = s < 0 ? 'legBL' : 'legBR'
    b.half(s * L.x, hip / 2, L.z, [L.w, hip, L.w], 'toe', part)
    for (const a of [-0.5, 0, 0.5]) b.half(s * L.x + Math.sin(a) * 0.55 * L.foot, 0.14, L.z + Math.cos(a) * 0.55 * L.foot, [0.34, 0.28, 1.1 * L.foot], 'toe', part, [0, a, 0])
    b.half(s * L.x, 0.14, L.z - 0.45 * L.foot, [0.32, 0.28, 0.6 * L.foot], 'toe', part)
    pivots[part] = [s * L.x, hip, L.z]
  }
  return { b, pivots }
}

// build.mjs가 쓰는 항목. 쉴 때와 움직일 때(-walk)는 같은 몸이고 바라보는 각도만 다르다. 잘 때는 부푼 모델(-sleep)로 바뀐다.
// 움직일 때 참새는 0.9로 네발짐승(1.15)보다 얼굴 쪽으로 더 돌려 둔다. 1.15에서는 얼굴이 좁고 그늘져, 흰 옆머리와 뺨 점이 외눈 얼굴처럼 보였다. 올빼미도 얼굴판이 보이도록 0.9로 덜 돌린다.
// gait는 움직임의 갈래다(PetScene). 참새 hop은 콩콩 뛰고, 독수리 strut은 두 발을 번갈아 느긋하게 내딛고, 올빼미 toddle은 뒤뚱뒤뚱 걷는다.
// quirk는 버릇 동작이다. 참새는 깃털을 부풀려 부르르 털고, 독수리는 흥 하고 고개를 돌렸다가 곁눈으로 슬쩍 보고, 올빼미는 고개만 휙 돌려 뒤를 돌아본다.
const KINDS = {
  sparrow: { name: '참새', quirk: 'puff', gait: 'hop', yaw: 0.9, make: sparrow, stages: STAGES },
  eagle: { name: '독수리', quirk: 'hmph', gait: 'strut', yaw: 1.15, make: eagle, stages: EAGLE },
  owl: { name: '올빼미', quirk: 'swivel', gait: 'toddle', yaw: 0.9, make: owl, stages: OWL },
}
export const bird = Object.entries(KINDS).flatMap(([kind, { name, quirk, gait, yaw, make, stages }]) => ['baby', 'little', 'grown'].map((stage) => {
  const id = `bird-${stage}-${kind}`, sit = make(stage)
  return {
    id, name, stage, quirk, gait,
    make: () => ({ b: sit.b }), o: { head: { y0: stages[stage].H.y0, z0: 0, z1: 0 } },
    custom: { pivots: sit.pivots, poses: [{ id: id + '-walk', yaw, pose: sit }, { id: id + '-sleep', yaw: 0.5, pose: make(stage, true) }] },
  }
}))
