// 새 종족. 바닥에 두 발로 서 있다가 걷거나 날아 움직인다(docs/eolla-rules.md 7-4절). 종마다 몸이 달라 만드는 함수도 따로 둔다. 독수리는 eagle.mjs에 있다.
// 이 파일의 앞부분은 참새다(시안, 2026-12-22). 두 발을 모아 콩콩 뛰고 퍼덕이며 난다. 다른 종족과 달리 일부러 작게 만든다(어른 10.5칸, 꼬마 8.5칸, 아기 7.5칸). 다른 어른만큼 크게 만든 첫 시안은 작은 맛이 없었다(사용자 의견, 2026-12-22).
// 머리는 세 단계 모두 같은 크기이고 몸, 날개, 꼬리, 다리만 자란다. 둥근 몸에 부리와 다리를 아주 작게 둬야 작은 새로 읽힌다.
// 색 역할: 등과 날개 body, 가슴과 배 belly, 밤색 모자 back, 흰 뺨 snout, 뺨 점과 날개 끝과 꼬리 끝과 등 줄 mark, 날개 흰 줄 stripe, 부리 nose, 다리 toe.
import { builder } from '../voxel.mjs'
import { drawFace } from '../face.mjs'
import { spreadWing } from '../shapes.mjs'
import { eagle, EAGLE } from './eagle.mjs'

// body는 높이마다 [y, 반폭, 앞 끝, 뒤 끝]. wing은 앞뒤 위치 z마다 [아래, 위, 바깥면 x]. cap은 얼굴 앞에서 모자가 시작하는 높이, peak는 모자 앞선이 두 눈 사이로 내려오는 깃 한 단의 높이다.
// nap은 잠 자세의 몸이다. 발을 배 밑에 감추고 깃털을 부풀려 앉은 몸보다 한 칸 넓고 낮다. drop은 머리가 내려오는 칸 수(다리 길이)다.
// fly는 편 날개다. root는 어깨 [x, y, z], arm은 어깨에서 손목까지의 길이, chord는 덮깃의 앞뒤 길이, quill은 팔에 달린 깃의 길이들(몸 쪽부터),
// fan은 손목에서 부채처럼 펼친 깃 [뿌리 x, 뿌리 z, 벌린 각도, 길이]다. 0이면 뒤로, 1.57이면 옆으로 뻗는다.
const STAGES = {
  baby: {
    H: { x: 3, y0: 3, y1: 7, z0: -2, z1: 3 }, eye: { x: 1.4, y: 4.45 }, cap: 6, peak: 0.3, beak: [1.25, 0.55, 0.55], spot: 0.8,
    body: [[1, 2, 1, -1], [2, 3, 2, -3], [3, 3, 2, -4], [4, 3, 1, -3]],
    wing: { 0: [2, 3, 4.2], '-1': [2, 3, 4.2], '-2': [2, 3, 3.9], '-3': [3, 3, 3] }, bar: null,
    tail: { w: 1.7, l: 3.4, tip: 0.45, y: 3, z: -2.2 }, leg: { x: 1.2, z: 0.2, w: 0.5, foot: 0.75 },
    nap: { drop: 1, body: [[0, 2, 3, -3], [1, 4, 4, -4], [2, 4, 3, -4], [3, 4, 2, -4], [4, 3, 1, -3]] },
    fly: { root: [2.9, 3.4, 0.2], arm: 1.5, chord: 1.5, quill: [1.3, 1.5], fan: [[0.35, -0.5, 0.2, 1.7], [0.75, -0.35, 0.7, 1.8], [1, 0, 1.15, 1.7]] },
  },
  little: {
    H: { x: 3, y0: 4, y1: 8, z0: -2, z1: 3 }, eye: { x: 1.45, y: 5.45 }, cap: 7, peak: 0.36, beak: [1, 0.65, 0.75], spot: 1,
    body: [[1, 2, 1, -1], [2, 3, 2, -3], [3, 3, 3, -5], [4, 3, 2, -5], [5, 3, 1, -3]],
    wing: { 0: [2, 4, 4.7], '-1': [2, 4, 4.7], '-2': [2, 4, 4.7], '-3': [3, 4, 4.2], '-4': [3, 4, 3.5], '-5': [4, 4, 2.7] }, bar: -1,
    tail: { w: 2, l: 3.25, tip: 0.75, y: 3.8, z: -3.4 }, leg: { x: 1.4, z: 0.2, w: 0.5, foot: 0.85 },
    nap: { drop: 1, body: [[0, 3, 3, -3], [1, 4, 4, -5], [2, 4, 4, -5], [3, 4, 3, -5], [4, 4, 2, -4], [5, 3, 1, -3]] },
    fly: { root: [3.1, 4.3, 0.2], arm: 2.4, chord: 2, quill: [1.9, 2.2, 2.4], fan: [[0.4, -0.8, 0.12, 2.6], [0.9, -0.7, 0.5, 2.9], [1.3, -0.4, 0.88, 3.1], [1.6, 0.05, 1.25, 2.9]] },
  },
  grown: {
    H: { x: 3, y0: 6, y1: 10, z0: -1, z1: 4 }, eye: { x: 1.5, y: 7.45 }, cap: 9, peak: 0.42, beak: [1.1, 0.7, 0.9], spot: 1.2,
    body: [[2, 2, 2, -2], [3, 4, 3, -4], [4, 4, 4, -6], [5, 4, 4, -7], [6, 4, 3, -6], [7, 3, 2, -3]],
    wing: { 1: [4, 5, 5.2], 0: [3, 6, 5.7], '-1': [3, 6, 5.7], '-2': [3, 6, 5.7], '-3': [3, 6, 5.3], '-4': [4, 6, 4.7], '-5': [4, 6, 4], '-6': [5, 6, 3.2] }, bar: -1,
    tail: { w: 2.4, l: 4.7, tip: 1.1, y: 5.2, z: -4.6 }, leg: { x: 1.6, z: 0.4, w: 0.55, foot: 1 },
    nap: { drop: 2, body: [[0, 3, 4, -4], [1, 5, 5, -5], [2, 5, 5, -6], [3, 5, 5, -7], [4, 5, 3, -6], [5, 4, 2, -5], [6, 3, 1, -3]] },
    fly: { root: [4, 6, 0.4], arm: 3.2, chord: 2.6, quill: [2.4, 2.7, 3], fan: [[0.5, -1.2, 0.1, 3.2], [1.1, -1.1, 0.42, 3.7], [1.6, -0.8, 0.74, 4], [2, -0.35, 1.05, 4.1], [2.3, 0.25, 1.35, 3.6]] },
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
  // 등이 한 칸씩 낮아지는 자리에 반 칸을 덧대 등선을 매끈하게 한다.
  const above = (c, dz = 0) => b.cells.has(`${c.x},${c.y + 1},${c.z + dz}`)
  for (const c of [...b.cells.values()]) if (c.z < 0 && !above(c) && above(c, 1)) b.half(c.x, c.y + 0.75, c.z, [1, 0.5, 1], c.slot, 'body')
  // 등 줄무늬는 머리 바로 뒤에 짧은 두 줄만 둔다. 길고 많으면 뒤에서 볼 때 얼굴처럼 보였다. 아기는 두지 않는다.
  if (streaks) for (const c of b.cells.values()) if (c.slot === 'body' && !above(c) && Math.abs(c.x) === 1 && c.z < H.z0 && c.z > H.z0 - streaks) c.slot = 'mark'
}

// 머리: 칸마다 윗면 높이를 반 칸 단위로 정해 둥근 돔을 만든다. 머리가 작아서 roundHead의 한 칸 계단은 층층이 쌓은 모자처럼 보였다.
// 밤색 모자는 정수리에서 뒤통수로 갈수록 내려온다. 뺨은 흰색이고 옆면에 검은 점이 있다. 참새를 다른 작은 새와 가르는 표시다.
function head(b, D, H, eye, cap) {
  const drop = [0, 0, 0.5, 1.5], capped = (y, z) => y >= cap - Math.max(0, H.z1 - 1 - z) * 0.6
  for (let x = -H.x; x <= H.x; x++) for (let z = H.z0; z <= H.z1; z++) {
    const side = Math.sign(x) * 0.25, edge = Math.abs(x) === H.x, fall = z === H.z1 || z === H.z0 + 1 ? 0.5 : z === H.z0 ? 1.5 : 0
    const top = H.y1 + 0.5 - Math.round(Math.hypot(drop[Math.abs(x)], fall) * 2) / 2
    for (let y = H.y0; y <= H.y1; y++) {
      if (y === H.y0 && (edge || z === H.z0)) continue
      // 잘 때 몸에 묻힌 뒤통수 아래는 뺀다. 앱이 잠든 머리를 옆으로 기울이면 날개 밖으로 비어져 나왔다.
      if (H.nap && y < H.y0 + (edge ? 3 : 2) && z < H.z1 - 2) continue
      const slot = capped(y, z) ? 'back' : 'snout', over = y + 0.5 - top
      if (edge && y === H.y1 - 2) {
        // 모자와 뺨이 만나는 옆 모서리. 위쪽 반 칸을 안으로 깎아 한 곡선으로 이어지게 한다.
        b.half(x, y - 0.25, z, [1, 0.5, 1], slot, 'head')
        b.half(x - side, y + 0.25, z, [0.5, 0.5, 1], slot, 'head')
      } else if (over <= 0) b.put(x, y, z, slot, 'head')
      else if (over <= 0.5) edge ? b.half(x - side, y - 0.25, z, [0.5, 0.5, 1], slot, 'head') : b.half(x, y - 0.25, z, [1, 0.5, 1], slot, 'head')
    }
  }
  // 볼: 흰 뺨을 반 칸 부풀리고 위 줄은 반 칸만 올려 둥글게 한다. 뺨 점은 이 면 위에 얇게 붙인다.
  for (const s of [-1, 1]) {
    for (let z = H.z1 - 3; z <= H.z1 - 1; z++) {
      if (!capped(H.y0 + 1, z)) b.half(s * (H.x + 0.75), H.y0 + 1, z, [0.5, 1, 1], 'snout', 'head')
      if (!capped(H.y0 + 2, z)) b.half(s * (H.x + 0.75), H.y0 + 1.75, z, [0.5, 0.5, 1], 'snout', 'head')
    }
    // 뺨 점은 눈보다 조금 낮은 쉼표 모양이다. 눈과 같은 높이에 네모로 두면 옆에서 볼 때 눈이 하나 더 있는 것처럼 보였다.
    b.half(s * (H.x + 1.02), H.y0 + 1.1, H.z1 - 1.9, [0.08, D.spot * 0.6, D.spot * 1.2], 'mark', 'head')
    b.half(s * (H.x + 1.02), H.y0 + 0.75, H.z1 - 2.15, [0.08, D.spot * 0.4, D.spot * 0.7], 'mark', 'head')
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
// gait는 움직임의 갈래다(PetScene). 참새 hop은 콩콩 뛰고, 독수리 strut은 두 발을 번갈아 느긋하게 내딛는다.
// lid는 참새의 눈꺼풀 색이다. 얼굴이 흰색이라 다른 종족처럼 몸색으로 덮으면 눈에 갈색 안대를 쓴 것처럼 보인다. 독수리는 얼굴과 눈꺼풀을 eagle.mjs에서 스스로 그린다.
// quirk는 버릇 동작이다. 참새는 깃털을 부풀려 부르르 털고, 독수리는 흥 하고 고개를 돌렸다가 곁눈으로 슬쩍 본다.
const KINDS = {
  sparrow: { name: '참새', quirk: 'puff', gait: 'hop', lid: 'snout', make: sparrow, stages: STAGES },
  eagle: { name: '독수리', quirk: 'hmph', gait: 'strut', make: eagle, stages: EAGLE },
}
export const bird = Object.entries(KINDS).flatMap(([kind, { name, quirk, gait, lid, make, stages }]) => ['baby', 'little', 'grown'].map((stage) => {
  const id = `bird-${stage}-${kind}`, sit = make(stage)
  return {
    id, name, stage, quirk, gait, lid,
    make: () => ({ b: sit.b }), o: { head: { y0: stages[stage].H.y0, z0: 0, z1: 0 } },
    custom: { pivots: sit.pivots, poses: [{ id: id + '-walk', yaw: 1.15, pose: sit }, { id: id + '-sleep', yaw: 0.5, pose: make(stage, true) }] },
  }
}))
