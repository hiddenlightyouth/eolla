// 새 종족의 독수리(2026-12-25). 시크하고 도도한 새다. 꼿꼿이 서서 이마 깃 아래로 눈을 반쯤 내리깔고 본다(docs/eolla-rules.md 7-5절).
// 참새와 달리 다른 종족과 같은 크기다(어른 18.5칸, 꼬마 14.5칸, 아기 10.5칸). 대표 특징은 올백으로 빗어 넘긴 머리깃이고 단계마다 길어진다.
// 색 역할: 등과 날개 덮깃 body, 가슴과 바지 belly, 얼굴과 앞 목 깃과 꼬리 snout, 이마 깃과 정수리와 뒤통수 깃 back, 날개 깃 mark, 깃 줄 stripe, 부리 nose, 발 toe.
import { builder } from '../voxel.mjs'
import { drawFace } from '../face.mjs'
import { roundHead, spreadWing } from '../shapes.mjs'

// brow는 이마 깃이 눈을 덮는 [깊이, 안쪽으로 기운 각도]다. 깊이 0.55부터는 졸려 보였고, 기울기가 0이면 도도한 맛이 없었다.
// beak은 [폭, 높이, 앞으로 나온 길이, 갈고리 길이], crest는 뒤통수 깃 [x, 머리 윗면에서의 높이, 길이, 폭, 드는 각도], bib은 목 깃의 길이(가운데부터 바깥으로).
// body는 높이마다 [y, 반폭, 앞 끝, 뒤 끝, 모서리를 깎는 칸 수]다. 배에서 다리로 좁아지는 줄은 모서리를 깎지 않는다(깎으면 옆구리에 잔계단이 생겼다).
// wing은 높이마다 접은 날개의 [앞 z, 뒤 z, 바깥면 x]. bar는 깃 줄을 그을지. tail의 lift는 드는 각도(음수면 아래로 처진다). leg의 thigh는 깃털 바지의 크기다.
// nap은 잠 자세의 몸, drop은 머리가 내려오는 칸 수다. fly는 편 날개로 참새와 같은 뜻이다(bird.mjs).
export const EAGLE = {
  baby: {
    H: { x: 3, y0: 5, y1: 10, z0: -2, z1: 3, r: 1.6, rb: 1.2 }, eye: { x: 1.25, y: 7.6 }, brow: [0.3, 0.02],
    beak: { w: 1.2, h: 0.95, d: 1.1, hook: 0.35 }, crest: [], bib: [],
    body: [[1, 2, 1, -2, 0], [2, 3, 2, -3, 1], [3, 3, 3, -3, 1], [4, 3, 2, -3, 1], [5, 2, 1, -2, 1]],
    wing: { 4: [1, -1, 3.9], 3: [1, -3, 4.2], 2: [0, -3, 4] }, bar: 0,
    tail: { w: 2.2, l: 2.6, y: 2.4, z: -2.6, lift: -0.3 }, leg: { x: 1.4, z: 0.4, w: 0.8, foot: 0.95, thigh: 0 },
    nap: { drop: 1, body: [[0, 3, 2, -3], [1, 4, 3, -4, 2], [2, 4, 4, -4, 2], [3, 4, 3, -4, 2], [4, 3, 2, -3]] },
    fly: { root: [3, 4, 0], arm: 1.8, chord: 1.9, quill: [1.5, 1.7], fan: [[0.35, -0.5, 0.2, 1.9], [0.75, -0.35, 0.7, 2], [1, 0, 1.15, 1.9]] },
  },
  little: {
    H: { x: 4, y0: 9, y1: 14, z0: -3, z1: 3, r: 1.8, rb: 1.2 }, eye: { x: 2, y: 11.7 }, brow: [0.36, 0.04],
    beak: { w: 1.6, h: 1.25, d: 1.7, hook: 0.7 }, crest: [[0, -0.6, 2.2, 1.6, 0.12], [1.5, -1.1, 1.7, 1.4, 0.04]], bib: [1.5, 0.9, 1.2, 0.6],
    body: [[3, 3, 1, -3, 1], [4, 3, 2, -4, 0], [5, 4, 3, -4, 0], [6, 4, 4, -4], [7, 4, 4, -4], [8, 4, 4, -3], [9, 3, 2, -3, 1]],
    wing: { 8: [1, -2, 4.8], 7: [2, -3, 5.2], 6: [2, -4, 5.3], 5: [1, -4, 5.2], 4: [0, -5, 4.9], 3: [-1, -5, 4.4] }, bar: 1,
    tail: { w: 2.8, l: 4.6, y: 4, z: -3, lift: -0.42 }, leg: { x: 1.9, z: 0.4, w: 0.95, foot: 1.15, thigh: 0.8 },
    nap: { drop: 3, body: [[0, 4, 3, -4, 2], [1, 5, 4, -5, 2], [2, 5, 5, -5, 2], [3, 5, 5, -5, 2], [4, 5, 5, -5, 2], [5, 4, 4, -4], [6, 3, 2, -3]] },
    fly: { root: [4, 8, 0.4], arm: 3.8, chord: 3.2, quill: [2.8, 3.1, 3.3], fan: [[0.5, -1.2, 0.12, 3.6], [1.1, -1, 0.46, 4.1], [1.7, -0.6, 0.82, 4.4], [2.1, 0, 1.2, 4.2]] },
  },
  grown: {
    H: { x: 4, y0: 13, y1: 18, z0: -3, z1: 4, r: 1.8, rb: 1.2 }, eye: { x: 2.2, y: 15.8 }, brow: [0.42, 0.05],
    beak: { w: 1.9, h: 1.5, d: 2.3, hook: 1.1 }, crest: [[0, -0.9, 3.3, 1.8, 0.1], [1.7, -1.3, 2.6, 1.6, 0.04], [0.9, -2.6, 2, 1.7, -0.08]], bib: [2.6, 1.7, 2.2, 1.2, 1.6],
    body: [[4, 3, 1, -4, 1], [5, 4, 2, -5, 0], [6, 4, 3, -5, 0], [7, 4, 4, -5, 0], [8, 5, 5, -5], [9, 5, 5, -5], [10, 5, 5, -5], [11, 5, 5, -4], [12, 5, 5, -4], [13, 3, 3, -3, 1]],
    wing: { 12: [1, -3, 5.6], 11: [2, -4, 6.2], 10: [2, -5, 6.5], 9: [2, -5, 6.6], 8: [2, -5, 6.5], 7: [1, -6, 6.3], 6: [0, -6, 6], 5: [-1, -7, 5.5], 4: [-2, -7, 5] }, bar: 1,
    tail: { w: 3.6, l: 7, y: 5.2, z: -4.2, lift: -0.52 }, leg: { x: 2.3, z: 0.5, w: 1.1, foot: 1.45, thigh: 1 },
    nap: { drop: 5, body: [[0, 5, 4, -5, 2], [1, 6, 5, -6, 2], [2, 6, 6, -6, 2], [3, 6, 6, -6, 2], [4, 6, 6, -6, 2], [5, 6, 6, -6, 2], [6, 6, 5, -5, 2], [7, 5, 5, -4, 2], [8, 3, 3, -3]] },
    fly: { root: [5, 12, 0.6], arm: 5.6, chord: 4.8, quill: [4, 4.4, 4.7, 5], fan: [[0.6, -1.9, 0.08, 5.4], [1.3, -1.7, 0.36, 6.2], [1.9, -1.3, 0.64, 6.8], [2.4, -0.7, 0.92, 7], [2.8, 0.1, 1.22, 6.6]] },
  },
}

// 몸: 높이마다 모서리를 깎은 네모를 쌓고, 한 칸씩 꺾이는 자리는 반 칸으로 메운다. 그 칸이 몸 안인지 알려 주는 함수를 돌려준다.
function torso(b, rows, slotOf) {
  const row = new Map(rows.map((r) => [r[0], r]))
  const has = (x, y, z) => {
    const r = row.get(y)
    if (!r) return false
    const [, w, front, back, cut = 1] = r, dx = w - Math.abs(x), dz = Math.min(front - z, z - back)
    return dx >= 0 && dz >= 0 && dx + dz >= cut
  }
  const near = (x, y, z) => [y - 1, y + 1].some((v) => has(x, v, z))
  for (const [y, w, front, back] of rows)
    for (let x = -w - 1; x <= w + 1; x++)
      for (let z = back - 1; z <= front + 1; z++) {
        const slot = slotOf(x, y, z)
        if (has(x, y, z)) { b.put(x, y, z, slot, 'body'); continue }
        const sx = Math.sign(x), sz = z > (front + back) / 2 ? 1 : -1
        const side = sx !== 0 && has(x - sx, y, z), face = has(x, y, z - sz)
        if (side && face && !near(x, y, z)) b.half(x - sx * 0.25, y, z - sz * 0.25, [0.5, 1, 0.5], slot, 'body')
        else if (side && face) continue
        else if (face && near(x, y, z)) { const up = has(x, y + 1, z) ? 1 : -1; b.half(x, y + up * 0.25, z - sz * 0.25, [1, 0.5, 0.5], slot, 'body') }
        else if (side && near(x, y, z)) { const up = has(x, y + 1, z) ? 1 : -1; b.half(x - sx * 0.25, y + up * 0.25, z, [0.5, 0.5, 1], slot, 'body') }
      }
  return has
}

export function eagle(stage, sleep = false) {
  const D = EAGLE[stage], b = builder()
  const sink = sleep ? D.nap.drop : 0, floor = D.body[0][0], puff = sleep ? 0.7 : 0, lower = sleep ? floor : 0
  const H = { ...D.H, y0: D.H.y0 - sink, y1: D.H.y1 - sink }, eye = { x: D.eye.x, y: D.eye.y - sink }
  const rows = sleep ? D.nap.body : D.body
  // 머리와 목 깃 사이의 어깨 윗면은 머리 색으로 칠한다. 몸색이면 고개를 돌릴 때마다 목에 갈색 줄이 비쳤다.
  const chest = H.y0 - 1, hood = (x, y) => y >= H.y0 || y === chest && Math.abs(x) < D.bib.length - 0.4
  const has = torso(b, rows, (x, y, z) => hood(x, y) && (y > chest || z > H.z1 - 1 || z < H.z0 + 1) ? (z > 0 ? 'snout' : 'back') : z >= 1 ? 'belly' : 'body')
  const pivots = { body: [0, 0, 0], head: [0, H.y0, (H.z0 + H.z1) / 2] }

  // 목 깃: 머리 색 깃이 옷깃처럼 가슴과 등 위로 덮인다. 가운데가 길고 끝이 들쭉날쭉하다. 아기는 아직 없다.
  D.bib.forEach((l, i) => {
    for (const x of i ? [-i, i] : [0]) for (const s of [1, -1]) {
      let z = s * 12
      while (Math.abs(z) > 0 && !has(x, chest, z)) z -= s
      if (has(x - Math.sign(x), chest, z + s)) z += s * 0.5
      const long = s > 0 ? l : l * 0.8
      b.half(x, chest + 0.5 - long / 2, z + s * 0.7, [1, long, 0.4], s > 0 ? 'snout' : 'back', 'body')
    }
  })

  // 머리: 이마에서 뒤통수로 갈수록 정수리 색이 내려온다. 수평으로 자르면 옆얼굴에 네모난 판을 붙인 것처럼 보였다.
  const crown = eye.y + 0.7, tone = (y, z) => y > crown - Math.max(0, H.z1 - 1 - z) * 0.65 ? 'back' : 'snout'
  roundHead(b, H, (x, y, z) => tone(y, z))
  for (const c of b.extras) if (c.part === 'head') c.slot = tone(c.y, c.z)
  const front = H.z1 + 0.5
  drawFace(b, { eye, front })
  // 이마 깃: 눈 위로 처마처럼 반 칸 나와 눈 윗부분을 덮는다. 눈썹을 그리지 않고 눈을 가리기만 해서 도도한 눈매를 만든다.
  const line = eye.y + 0.75 - D.brow[0], half = H.x + 0.5
  for (const s of [-1, 1]) b.half(s * half / 2, line + 0.5, front + 0.25, [half, 1, 0.5], 'back', 'head', [0, 0, s * D.brow[1]])
  for (let x = -H.x; x <= H.x; x++) {
    const top = b.headTop(x, H.z1), low = line + 0.7
    if (top - low > 0.2) b.half(x, (low + top) / 2, front + 0.25, [1, top - low, 0.5], 'back', 'head')
  }
  // 부리: 세 단으로 좁아지며 숙이고, 끝에 갈고리가 아래로 떨어진다. 참새 부리처럼 짧게 두면 병아리로 읽혔다.
  const { w, h, d, hook } = D.beak, y = eye.y - 0.55
  b.half(0, y, front + d * 0.2, [w, h, d * 0.4], 'nose', 'head')
  b.half(0, y - h * 0.08, front + d * 0.55, [w * 0.82, h * 0.92, d * 0.3], 'nose', 'head')
  b.half(0, y - h * 0.24, front + d * 0.85, [w * 0.64, h * 0.92, d * 0.3], 'nose', 'head')
  b.half(0, y - h * 0.6 - hook * 0.5, front + d * 0.86, [w * 0.44, hook + 0.2, d * 0.24], 'nose', 'head')
  // 뒤통수 깃: 뒤로 빗어 넘긴 깃 몇 가닥. 위로 세우면 왕관이나 닭 볏처럼 보였다.
  for (const [x, dy, l, wide, up] of D.crest) for (const s of x ? [-1, 1] : [1])
    b.half(s * x, H.y1 + dy + Math.sin(up) * l / 2, H.z0 + 0.3 - Math.cos(up) * l / 2, [wide, 0.9, l], 'back', 'head', [up, 0, 0])

  // 접은 날개: 어깨에서 꼬리 쪽으로 흘러내리는 망토. 아래로 갈수록 깃이 진해지고 그 사이에 밝은 깃 줄이 지난다.
  const surface = (y, z) => { let x = 12; while (x >= 0 && !has(x, y, z)) x--; return x }
  const ys = Object.keys(D.wing).map(Number).sort((p, q) => q - p), first = D.wing[ys[0]][0]
  const size = (ys[0] - ys.at(-1)) * 0.8 + (first - D.wing[ys.at(-1)][1]) * 0.55
  for (const s of [-1, 1]) {
    const part = s < 0 ? 'armL' : 'armR'
    for (const y0 of ys) {
      const [zf, zb, base] = D.wing[y0], y = y0 - lower
      if (y < 0) continue
      for (let z = zf; z >= zb; z--) {
        const out = base + puff - Math.max(0, -2 - z) * 0.3 - (z === zf || z === zb ? 0.5 : 0)
        const skin = surface(y, z), inner = Math.min(out - 0.6, skin < 0 ? out - 1.6 : skin + 0.4)
        const along = ((ys[0] - y0) * 0.8 + (first - z) * 0.55) / size
        const x = s * (inner + out) / 2, dark = along > 0.6
        if (D.bar && !dark && along > 0.51) {
          b.half(x, y + 0.25, z, [out - inner, 0.5, 1], 'body', part)
          b.half(x + s * 0.03, y - 0.25, z, [out - inner + 0.06, 0.5, 1], 'stripe', part)
        } else b.half(x, y, z, [out - inner, 1, 1], dark ? 'mark' : 'body', part)
      }
    }
    pivots[part] = [s * (D.wing[ys[1]][2] + puff - 0.5), ys[0] - lower, first]
    if (!sleep) spreadWing(b, D.fly, s, pivots)
  }

  // 꼬리: 살짝 벌어진 깃 셋을 아래로 내린다. 참새처럼 들면 촐랑거려 보였다. 잘 때는 바닥에 눕힌다.
  const T = D.tail, ty = T.y - lower, lift = sleep ? -0.1 : T.lift
  for (const [dx, l, out] of [[0, 1, 0], [-0.26, 0.9, -0.1], [0.26, 0.9, 0.1]]) {
    const n = T.l * l
    b.half(dx * T.w + Math.sin(out) * n / 2, ty + Math.sin(lift) * n / 2, T.z - Math.cos(lift) * n / 2, [T.w * 0.42, dx ? 0.76 : 0.9, n], 'snout', 'tail', [lift, -out, 0])
  }
  pivots.tail = [0, ty, T.z]

  // 다리: 깃털 바지 아래로 굵은 노란 발목과 앞 발가락 셋, 뒤 발가락 하나. 잘 때는 배 밑에 감춘다.
  const L = D.leg, hip = floor + 0.9
  if (!sleep) for (const s of [-1, 1]) {
    const part = s < 0 ? 'legBL' : 'legBR'
    b.half(s * L.x, hip / 2, L.z, [L.w, hip, L.w], 'toe', part)
    if (L.thigh) {
      const t = L.thigh
      b.half(s * L.x, floor - 0.3, L.z - 0.2, [2.6 * t, 2.4 * t, 3 * t], 'belly', part)
      b.half(s * L.x, floor - 1.6 * t, L.z - 0.1, [1.9 * t, 0.8 * t, 2.1 * t], 'belly', part)
    }
    for (const a of [-0.5, 0, 0.5]) b.half(s * L.x + Math.sin(a) * 0.7 * L.foot, 0.26, L.z + Math.cos(a) * 0.7 * L.foot, [0.5 * L.foot, 0.52, 1.3 * L.foot], 'toe', part, [0, a, 0])
    b.half(s * L.x, 0.24, L.z - 0.55 * L.foot, [0.48 * L.foot, 0.48, 0.8 * L.foot], 'toe', part)
    pivots[part] = [s * L.x, hip, L.z]
  }
  return { b, pivots }
}
