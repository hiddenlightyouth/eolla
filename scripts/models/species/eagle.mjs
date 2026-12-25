// 새 종족의 독수리(2026-12-25). 시크하고 도도한 흰머리수리다. 꼿꼿이 서서 눈썹뼈 밑의 노란 눈으로 노려본다(docs/eolla-rules.md 7-5절).
// 첫 모양은 다른 종족처럼 네모난 큰 머리에 점 눈과 분홍 볼을 달았더니 너무 귀여웠다(사용자 의견, 2026-12-25). 그래서 공통 얼굴(face.mjs)을 쓰지 않고 얼굴을 여기서 따로 그린다.
// 키는 다른 종족과 비슷하다(어른 20.8칸, 꼬마 14.8칸, 아기 9.8칸). 머리는 세 단계 모두 같은 크기이고 몸, 날개, 꼬리, 다리가 자란다.
// 색 역할: 등과 날개 body, 배와 바지 belly, 머리와 목 갈기와 꼬리 snout과 back, 날개 끝 깃과 눈선과 발톱 mark, 깃 띠 stripe, 부리 nose, 발과 아래 부리 toe, 홍채 rim, 눈동자 eye.
// 칸은 한 축으로만 돌린다. 두 축을 함께 돌리면 앱과 Windows의 회전 순서가 달라 모양이 어긋난다. 꼬리 옆 깃만 각도가 작아 두 축을 쓴다.
import { builder } from '../voxel.mjs'

// beak과 crest는 부리와 머리깃의 길이 비율이다(어른이 1). body는 높이마다 [y, 반폭, 앞 끝, 뒤 끝, 모서리를 깎는 칸 수]다.
// ruff는 목 갈기의 층이다(아래층부터). y는 깃이 시작하는 높이, zf와 zb와 x는 앞면, 뒷면, 옆면의 자리, flare는 끝이 벌어지는 각도다. front는 앞 깃의 길이를 가운데부터 바깥으로 적고, side와 back은 옆과 뒤 깃의 길이다.
// scale은 가슴 비늘을 붙이는 [낮은 높이, 높은 높이, 반폭]이다. wing은 접은 날개의 어깨 자리(at), 크기(k), 한 줄의 깃 수(n)다.
// tail은 뿌리의 y와 z, 길이 l, 폭 w, 양옆에 겹치는 깃 수 n이다. leg는 다리의 x와 z, 엉덩이 높이 hip, 크기 k다.
// nap은 잘 때 몸 전체를 낮추는 칸 수다. fly는 편 날개의 어깨(root), 크기(k), 팔의 깃 수(arm), 손가락처럼 갈라진 끝 깃 수(fingers)다.
export const EAGLE = {
  baby: {
    H: { x: 3, y0: 5, y1: 9, z0: -3, z1: 3 }, beak: 0.8, crest: 0.62,
    body: [[2, 2, 1, -2, 0], [3, 3, 2, -3, 1], [4, 3, 3, -3, 1]],
    ruff: [{ y: 5.7, zf: 3.6, zb: -3.3, x: 3.5, flare: 0.3, front: [2, 1.8, 1.5, 1.1], side: 1.2, back: 1.5 }],
    scale: 0, wing: { at: [3, 4.6, 0.3], k: 0.46, n: 4 }, tail: { y: 3, z: -2.6, l: 3, w: 1.7, n: 1 },
    leg: { x: 1.6, z: 0.4, hip: 2, k: 0.74 }, nap: 1,
    fly: { root: [3, 4.6, 0.2], k: 0.4, arm: 3, fingers: 4 },
  },
  little: {
    H: { x: 3, y0: 10, y1: 14, z0: -3, z1: 3 }, beak: 0.92, crest: 0.84,
    body: [[3, 2, 0, -3, 0], [4, 3, 1, -4, 0], [5, 3, 2, -4, 0], [6, 4, 3, -4, 0], [7, 4, 3, -4, 0], [8, 4, 3, -3, 1], [9, 3, 3, -3, 1]],
    ruff: [
      { y: 9.5, zf: 3.9, zb: -4.1, x: 3.9, flare: 0.17, front: [3.8, 3.2, 2.5, 1.9, 1.3], side: 1.5, back: 2 },
      { y: 10.9, zf: 3.5, zb: -3.15, x: 3.55, flare: 0.32, front: [2.5, 2.3, 2, 1.6], side: 1.8, back: 2.1 },
    ],
    scale: [5, 8, 3], wing: { at: [4.1, 8.7, 0.1], k: 0.72, n: 5 }, tail: { y: 4, z: -3.4, l: 5.4, w: 2.7, n: 2 },
    leg: { x: 2.1, z: 0.3, hip: 3.2, k: 0.84 }, nap: 2,
    fly: { root: [4, 8.2, 0.4], k: 0.68, arm: 4, fingers: 6 },
  },
  grown: {
    H: { x: 3, y0: 16, y1: 20, z0: -3, z1: 3 }, beak: 1, crest: 1,
    body: [[5, 1, 0, -4, 0], [6, 2, 1, -5, 0], [7, 3, 2, -5, 0], [8, 3, 3, -5, 0], [9, 4, 4, -5, 0], [10, 5, 4, -5, 0], [11, 5, 4, -5, 0], [12, 5, 4, -4, 0], [13, 5, 4, -3, 1], [14, 4, 3, -3, 1], [15, 3, 3, -3]],
    ruff: [
      { y: 14.2, zf: 4.45, zb: -4.35, x: 4.5, flare: 0.17, front: [5.7, 4.8, 4, 3.1, 2.3, 1.6], side: 2, back: 2.6 },
      { y: 15.6, zf: 4, zb: -3.75, x: 4, flare: 0.27, front: [3.6, 3.2, 2.8, 2.3, 1.8], side: 2.5, back: 2.8 },
      { y: 17, zf: 3.5, zb: -3.1, x: 3.55, flare: 0.33, front: [2.6, 2.5, 2.3, 2], side: 2.3, back: 2.6 },
    ],
    scale: [6, 13, 4], wing: { at: [5, 12.6, 0], k: 1, n: 6 }, tail: { y: 5.6, z: -4.2, l: 8, w: 3.6, n: 2 },
    leg: { x: 2.7, z: 0.4, hip: 5, k: 1 }, nap: 3,
    fly: { root: [5, 12.2, 0.6], k: 1, arm: 5, fingers: 7 },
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

// 머리와 얼굴: 정수리는 납작하고 얼굴은 부리 쪽으로 좁아지는 쐐기다. 둥글고 큰 머리는 귀엽게 보였다.
function head(b, D, H) {
  const T = H.y1, F = H.z1
  const inside = (ax, y, z) => ax <= (z >= F ? 1 : z >= F - 1 ? 2 : H.x) && !(y === T && (ax >= H.x || z >= F - 1))
  for (let y = H.y0; y <= T; y++) for (let x = -H.x; x <= H.x; x++) for (let z = H.z0; z <= F; z++) if (inside(Math.abs(x), y, z)) b.put(x, y, z, 'snout', 'head')
  // 이마는 눈썹뼈까지 비스듬한 판 하나로 잇는다. 칸으로 쌓으면 계단이 져 모자챙처럼 보였다.
  b.half(0, T - 0.77, F - 0.98, [3.9, 1, 3.3], 'snout', 'head', [0.49, 0, 0])
  for (const s of [-1, 1]) for (let z = H.z0; z <= F - 2; z++) b.half(s * (H.x - 0.25), T - 0.25, z, [0.5, 0.5, 1], 'snout', 'head')

  // 눈은 부리에서 관자놀이로 이어지는 비스듬한 면에 박혀 있다. u는 면을 따라 바깥으로, v는 면 밖으로 나온 거리다.
  const yaw = 0.72, ey = T - 2.05
  const plane = (s, u, y, v, size, slot, part = 'head') => {
    const cx = 2.28 + Math.cos(yaw) * u + Math.sin(yaw) * v, cz = F - 0.72 - Math.sin(yaw) * u + Math.cos(yaw) * v
    b.half(s * cx, y, cz, size, slot, part, [0, s * yaw, 0])
  }
  for (const s of [-1, 1]) {
    plane(s, 0, T - 2.75, 0, [3.3, 2.9, 0.9], 'back')
    // 노란 눈과 검은 눈동자. 눈동자를 부리 쪽에 붙여야 앞을 노려본다.
    plane(s, 0.02, ey - 0.02, 0.5, [1.7, 1.1, 0.16], 'rim')
    plane(s, -0.2, ey - 0.02, 0.58, [0.8, 1.0, 0.16], 'eye')
    // 눈 위의 검은 선과 눈썹뼈. 부리 쪽으로 내려오게 기울여 매서운 눈매를 만든다. 선은 눈 뒤로 조금 빠져나간다.
    b.half(s * 2.05, ey + 0.52, F + 0.12, [2.7, 0.42, 1.5], 'mark', 'head', [0, 0, s * 0.27])
    b.half(s * 1.98, ey + 1.0, F - 0.02, [3.15, 0.85, 2.1], 'snout', 'head', [0, 0, s * 0.27])
    b.half(s * 3.3, ey + 1.32, F - 2.3, [0.8, 0.8, 3.2], 'snout', 'head', [0.12, 0, 0])
    // 감은 눈과 반쯤 감은 눈. 눈이 비스듬한 면에 있어 face.mjs의 눈꺼풀이 맞지 않으므로 여기서 그린다.
    plane(s, 0.02, ey - 0.02, 0.6, [1.86, 1.24, 0.2], 'back', 'eyesClosed')
    plane(s, 0.02, ey - 0.26, 0.72, [1.95, 0.26, 0.06], 'mark', 'eyesClosed')
    plane(s, 0.02, ey + 0.28, 0.6, [1.86, 0.62, 0.2], 'back', 'eyesDroop')
  }

  // 부리: 이마에서 이어진 능선을 따라 다섯 조각을 조금씩 더 숙여 갈고리로 만든다. 조각마다 [숙이는 각도, 길이, 폭, 높이]다.
  const k = D.beak
  let y = ey + 0.62, z = F + 0.3
  for (const [a, l, w, h] of [[0.1, 1.2, 2.1, 1.9], [0.42, 0.95, 1.86, 1.75], [0.86, 0.85, 1.5, 1.5], [1.28, 0.8, 1.12, 1.15], [1.6, 0.7, 0.66, 0.74]]) {
    const L = l * k, W = w * (0.5 + 0.5 * k), T = h * (0.5 + 0.5 * k)
    b.half(0, y - Math.sin(a) * L / 2 - Math.cos(a) * T / 2, z + Math.cos(a) * L / 2 - Math.sin(a) * T / 2, [W, T, L + 0.2], 'nose', 'head', [a, 0, 0])
    y -= Math.sin(a) * L
    z += Math.cos(a) * L
  }
  // 아래 부리. 갈고리 밑에 숨듯이 짧게 둔다.
  b.half(0, ey - 1.4, F + 0.3 + 0.95 * k, [1.45, 0.62, 1.9 * k], 'toe', 'head')

  // 뒤로 빗어 넘긴 머리깃: 정수리에서 곧게 뒤로 뻗고 목덜미로 갈수록 아래로 눕는다. 깃마다 [x, 정수리에서의 높이, z, 길이, 폭, 드는 각도]다.
  const c = D.crest
  for (const [x, dy, dz, l, w, up] of [
    [0, 0.16, 1.9, 6.4, 1.5, 0.05], [1.35, 0.08, 1.5, 5.9, 1.35, 0.03], [2.65, -0.62, 1.1, 5.2, 1.15, 0],
    [0.8, -0.9, -2, 3.2, 1.6, -0.3], [2.4, -1.6, -1.6, 3, 1.4, -0.36],
    [0, -1.9, -2.5, 2.9, 1.6, -0.6], [1.6, -2.3, -2.4, 2.7, 1.5, -0.66],
    [0.8, -3.1, -2.7, 2.5, 1.6, -0.92], [2.5, -3, -2.2, 2.5, 1.4, -0.88]])
    for (const s of x ? [-1, 1] : [1]) {
      // 짧은 깃(아기, 꼬마)도 시작하는 자리는 같고 끝만 짧다.
      const L = dz > 0 ? dz + 3 + (l - dz - 3) * c : l * c
      const at = (d) => [s * x, T + dy + Math.sin(up) * d, dz - Math.cos(up) * d]
      b.half(...at(L / 2), [w, 0.85, L], 'back', 'head', [up, 0, 0])
      b.half(...at(L + 0.3), [w * 0.55, 0.6, 0.8], 'back', 'head', [up, 0, 0])
    }
  // 볼깃: 옆얼굴의 네모난 면을 뒤로 눕는 깃으로 가른다.
  for (const s of [-1, 1]) for (const [dy, dz, l, up] of [[-1.7, 0.9, 3.6, -0.16], [-2.8, 0.7, 3.4, -0.3], [-3.8, 0.3, 2.9, -0.42]]) {
    const at = (d) => [s * 3.6, T + dy + Math.sin(up) * d, dz - Math.cos(up) * d], L = l * (0.6 + 0.4 * c)
    b.half(...at(L / 2), [0.4, 0.95, L], 'back', 'head', [up, 0, 0])
    b.half(...at(L + 0.25), [0.36, 0.55, 0.7], 'back', 'head', [up, 0, 0])
  }
}

// 목 갈기: 층마다 뾰족한 깃을 두르고 위층이 끝을 벌려 아래층을 덮는다. 맨 아래층은 가운데가 길어 가슴에 V자가 생긴다. 깃 한 줄만 두르면 옷깃처럼 보였다.
function ruff(b, layers, low) {
  layers.forEach((R, k) => {
    const n = R.front.length - 1, y = R.y - low, w = 1.04 + k * 0.04
    // axis는 0이면 앞뒤(x축), 2면 옆(z축)으로 끝이 벌어진다.
    const feather = (x, z, l, wide, turn, axis, i) => {
      const slot = (Math.abs(i) + k) % 2 ? 'back' : 'snout'
      const at = (d) => axis ? [x + Math.sin(turn) * d, y - Math.cos(turn) * d, z] : [x, y - Math.cos(turn) * d, z - Math.sin(turn) * d]
      const size = (w, h) => axis ? [0.7, h, w] : [w, h, 0.7], r = axis ? [0, 0, turn] : [turn, 0, 0]
      b.half(...at(l / 2), size(wide, l), slot, 'body', r)
      b.half(...at(l + 0.27), size(wide * 0.56, 0.6), slot, 'body', r)
    }
    for (let i = -n; i <= n; i++) {
      const bow = Math.abs(i) >= n ? 0.7 : Math.abs(i) === n - 1 ? 0.25 : 0, odd = i % 2 ? 0.12 : 0
      feather(i, R.zf - bow + odd, R.front[Math.abs(i)], w, -R.flare, 0, i)
      feather(i, R.zb + bow - odd, R.back * (Math.abs(i) % 2 ? 1 : 0.84), w, R.flare, 0, i)
    }
    for (const s of [-1, 1]) for (let z = Math.ceil(R.zb + 0.5); z <= R.zf - 0.7; z++) feather(s * (R.x + (z % 2 ? 0.12 : 0)), z, R.side * (z % 2 ? 1.15 : 0.9), w, s * R.flare, 2, z)
    // 층 윗면을 메운다. 고개를 돌리거나 숙여도 목 속이 비어 보이지 않는다.
    b.half(0, y - 0.35, (R.zf + R.zb) / 2, [R.x * 2 - 0.1, 0.66, R.zf - R.zb - 0.1], 'snout', 'body')
  })
}

// 접은 날개: 어깨 덮개 아래로 덮깃, 둘째날개깃, 첫째날개깃이 겹겹이 내려온다. 깃마다 끝이 뾰족하고 그 앞에 밝은 띠가 하나 있다.
function folded(b, D, s, low, pivots) {
  const { at: [X, Y0, Z], k, n } = D.wing, Y = Y0 - low, part = s < 0 ? 'armL' : 'armR', t = 0.45 + 0.3 * k, gap = 5.75 * k / (n - 1), w = gap + 0.15
  const blade = (x, y, z, a, l, wide, thick, slot, band) => {
    const at = (d) => [s * x, y - Math.cos(a) * d, z - Math.sin(a) * d]
    // 바닥을 뚫지 않게 끝을 자른다(잠 자세).
    const L = Math.min(l, (y - 0.9) / Math.cos(a))
    b.half(...at(L / 2), [thick, L, wide], slot, part, [a, 0, 0])
    if (band) b.half(...at(L + 0.12), [thick + 0.04, 0.34, wide], band, part, [a, 0, 0])
    b.half(...at(L + (band ? 0.5 : 0.3)), [thick * 0.9, 0.7, wide * 0.58], slot, part, [a, 0, 0])
  }
  for (let i = 0; i < n; i++) {
    const u = i * 5 / (n - 1), odd = i % 2 ? 0.1 : 0
    blade(X - 0.9 + u * 0.12, Y - (3.2 + u * 0.5) * k, Z - u * 0.8 * k, 0.6 + u * 0.05, (9.4 - u * 0.5) * k, Math.max(0.9, gap * 0.7 + 0.45), 0.6, 'mark')
    blade(X + 0.1 + odd, Y - (2.4 + u * 0.2) * k, Z + (2.2 - u * 1.15) * k, 0.36 + u * 0.05, 5 * k, w, t, 'body', 'stripe')
    blade(X + 0.35 + 0.7 * k + odd, Y - (0.6 + u * 0.1) * k, Z + (3 - u * 1.15) * k, 0.2 + u * 0.05, 2.9 * k, w, t, 'body', 'stripe')
  }
  // 어깨: 바깥으로 기운 덮개 두 장을 갑옷처럼 얹는다. 칸을 쌓으면 어깨에 계단이 졌다.
  const f = 0.5 + 0.5 * k
  b.half(s * (X + 0.95 * f), Y + 1.35 * k, Z + 0.1, [2.5 * f, 0.9, 4.4 * k + 0.4], 'body', part, [0, 0, -s * 0.5])
  b.half(s * (X + 1.35 * f), Y + 0.55 * k, Z + 0.1, [2.1 * f, 1.5 * f, 6 * k + 0.4], 'body', part, [0, 0, -s * 0.22])
  b.half(s * (X + 1.1 * f), Y - 0.5 * k, Z + 0.1, [2.2 * f, 1.6 * f, 7.2 * k], 'body', part)
  b.half(s * (X - 0.1), Y - 2.8 * k, Z - 0.4 * k, [1.2, 4.6 * k, 5.6 * k], 'body', part)
  pivots[part] = [s * (X + 1), Y, Z + 2 * k]
}

// 편 날개: 어깨에서 손목까지(wing)와 손목에서 꺾이는 끝(tip) 두 마디다. 덮깃 두 줄, 진한 날개깃, 손가락처럼 갈라진 끝 깃이 겹친다.
function spread(b, D, s, pivots) {
  const { root: [rx, ry, rz], k, arm, fingers } = D.fly, side = s < 0 ? 'L' : 'R'
  // a가 0이면 뒤로, 1.57이면 옆으로 뻗는다. h는 층의 높이다.
  const quill = (part, x, z, a, l, w, h, t, top, under, band) => {
    const at = (d) => [s * (x + Math.sin(a) * d), z - Math.cos(a) * d], r = [0, -s * a, 0]
    const box = (d, y, size, slot) => { const [px, pz] = at(d); b.half(px, ry + y, pz, size, slot, part, r) }
    box(l / 2, h + t * 0.2, [w, t * 0.6, l], top)
    box(l / 2, h - t * 0.3, [w - 0.06, t * 0.4, l - 0.06], under)
    if (band) box(l + 0.14, h + t * 0.05, [w, t * 0.9, 0.34], band)
    box(l + (band ? 0.62 : 0.4), h + 0.02, [w * 0.56, t * 0.8, 0.9], top)
  }
  const bone = (part, x, z, a, l, w, t) => {
    const cx = x + Math.sin(a) * l / 2, cz = z - Math.cos(a) * l / 2
    b.half(s * cx, ry + 0.1, cz, [w, t, l], 'body', part, [0, -s * a, 0])
  }
  const wing = 'wing' + side, tip = 'tip' + side, lean = 1.77, len = 6.4 * k
  // 팔: 손목이 앞으로 나오게 비스듬히 뻗는다.
  const reach = (d) => [rx + Math.sin(lean) * d, rz + 1.4 * k - Math.cos(lean) * d]
  bone(wing, rx - 0.5, rz + 1.2 * k, lean, len + 0.9, 1.9 * k, 0.6 + 0.5 * k)
  for (let i = 0; i < arm; i++) {
    const u = (i + 0.5) / arm, [x, z] = reach(len * u), w = len / arm + 0.14, a = 0.04 + u * 0.1, odd = i % 2 ? 0.06 : 0
    quill(wing, x, z - 0.4 * k, a, 2.2 * k, w, 0.14 + odd, 0.62, 'body', 'belly', 'stripe')
    quill(wing, x, z - 2 * k, a, 2.2 * k, w, odd, 0.52, 'body', 'belly', 'stripe')
    quill(wing, x, z - 3.4 * k, a, (3.6 + u) * k, w * 0.96, -0.14 + odd, 0.4, 'mark', 'body')
    quill(wing, x, z - 1.2 * k, a, 2.9 * k, w, -0.42 - odd, 0.3, 'body', 'belly', 'stripe')
  }
  // 손: 끝 깃은 부채처럼 벌어지고 끝이 손가락처럼 갈라진다.
  const [wx, wz] = reach(len)
  bone(tip, wx - 0.3, wz, 1.42, 4 * k, 1.6 * k, 0.5 + 0.45 * k)
  const n = Math.max(3, fingers - 2)
  for (let i = 0; i < n; i++) {
    const u = i / (n - 1), a = 0.16 + u * 1.1
    quill(tip, wx + u * 2.7 * k, wz - (0.5 - u * 0.1) * k, a, (2.5 - u * 0.3) * k, 1.5 * k + 0.15, 0.1 + (i % 2) * 0.06, 0.5, 'body', 'belly', 'stripe')
    quill(tip, wx + u * 2.7 * k, wz - (0.5 - u * 0.1) * k, a, (2.1 - u * 0.3) * k, 1.5 * k + 0.15, -0.42 - (i % 2) * 0.06, 0.3, 'body', 'belly', 'stripe')
  }
  for (let i = 0; i < fingers; i++) {
    const u = i / (fingers - 1), a = 0.1 + u * 1.32, l = (6.2 + Math.sin(u * 2.5) * 2.2) * k, x = wx + 0.2 + u * 3 * k, z = wz - (1 - u * 0.75) * k
    const at = (d) => [s * (x + Math.sin(a) * d), z - Math.cos(a) * d], y = ry - 0.12 + (i % 2) * 0.07, r = [0, -s * a, 0]
    const box = (d, w, len, h, t, slot) => { const [px, pz] = at(d); b.half(px, y + h, pz, [w, t, len], slot, tip, r) }
    const w = 0.55 + 0.75 * k
    box(l * 0.32, w, l * 0.64, 0.08, 0.26, 'mark')
    box(l * 0.32, w - 0.06, l * 0.62, -0.12, 0.16, 'body')
    box(l * 0.78, w * 0.7, l * 0.36, 0, 0.34, 'mark')
    box(l * 1.0, w * 0.4, l * 0.14, 0, 0.28, 'mark')
  }
  pivots[wing] = [s * rx, ry, rz]
  pivots[tip] = [s * wx, ry, wz]
}

export function eagle(stage, sleep = false) {
  const D = EAGLE[stage], b = builder(), low = sleep ? D.nap : 0
  const H = { ...D.H, y0: D.H.y0 - low, y1: D.H.y1 - low }
  const pivots = { body: [0, 0, 0], head: [0, H.y0, 0] }
  const rows = D.body.map(([y, ...r]) => [y - low, ...r])
  const has = torso(b, rows, (x, y, z) => z >= 1 ? 'belly' : 'body')
  head(b, D, H)
  ruff(b, D.ruff, low)

  // 가슴에 한 단 진한 깃 끝을 엇갈려 얹어 비늘 갑옷처럼 보이게 하고, 등에는 밝은 깃 끝을 가늘게 둔다. 아기는 두지 않는다.
  if (D.scale) {
    const [y0, y1, w] = D.scale, front = (x, y) => { let z = 12; while (z > -6 && !has(x, y, z)) z--; return z }
    for (let y = y0 - low; y <= y1 - low; y++) for (let x = -w; x <= w; x++) {
      const z = front(x, y)
      if ((x + y + low) % 2 || z < 0 || Math.abs(x) >= rows.find((r) => r[0] === y)[1]) continue
      b.half(x, y - 0.1, z + 0.56, [0.9, 0.5, 0.2], 'body', 'body')
      b.half(x, y - 0.45, z + 0.56, [0.45, 0.35, 0.2], 'body', 'body')
      const back = rows.find((r) => r[0] === y)[3]
      b.half(x, y - 0.36, back - 0.56, [0.8, 0.28, 0.2], 'stripe', 'body')
    }
  }

  for (const s of [-1, 1]) {
    folded(b, D, s, low, pivots)
    if (!sleep) spread(b, D, s, pivots)
  }

  // 꼬리: 흰 깃을 부채처럼 겹쳐 아래로 뻗는다. 잘 때는 짧게 둔다(길면 등 뒤로 판이 뻗어 보였다).
  const T = D.tail, ty = T.y - low, long = T.l * (sleep ? 0.62 : 1), lift = -Math.min(0.72, Math.asin(Math.min(1, (ty - 0.5) / long)))
  const fans = [[0, 1, 0], [-0.3, 0.95, -0.1], [0.3, 0.95, 0.1], [-0.58, 0.86, -0.2], [0.58, 0.86, 0.2]].slice(0, 1 + T.n * 2)
  for (const [dx, l, out] of fans) {
    const n = long * l
    b.half(dx * T.w + Math.sin(out) * n / 2, ty + Math.sin(lift) * n / 2, T.z - Math.cos(lift) * n / 2, [0.7 + T.w * 0.2, dx ? 0.6 : 0.75, n], dx ? 'back' : 'snout', 'tail', [lift, -out, 0])
  }
  pivots.tail = [0, ty, T.z]

  // 다리: 아래로 좁아지는 깃털 바지, 굵은 발목, 긴 발가락, 검은 발톱. 잘 때는 낮춘 몸 밑으로 발톱만 나온다.
  const L = D.leg, k = L.k
  for (const s of [-1, 1]) {
    const part = sleep ? 'body' : s < 0 ? 'legBL' : 'legBR', x = s * L.x, z = L.z, y = (v) => L.hip + (v - 5) * k - low
    const pants = [[6.6, 2.7, 2, 4.2, -0.4], [5.2, 3, 1.6, 4, -0.3], [4, 2.6, 1, 3.3, -0.2], [3.3, 2, 0.8, 2.5, -0.2]]
    for (const [v, w, h, d, dz] of pants) if (y(v) - h * k / 2 > -0.15) b.half(x, y(v), z + dz * k, [w * k, h * k, d * k], 'belly', part)
    if (!sleep) {
      for (const [dx, dy, dz] of [[-0.95, 0.35, 1.28], [0, 0, 1.45], [0.95, 0.35, 1.28]]) b.half(x + dx * k, y(3.4 + dy), z + dz * k, [0.75 * k, 1.5 * k, 0.5 * k], 'body', part)
      const ankle = y(3.2)
      b.half(x, ankle / 2 + 0.1, z, [1.25 * k, ankle + 0.2, 1.25 * k], 'toe', part)
    }
    const f = 0.35 + 0.65 * k, foot = sleep ? 0.9 * k : 0
    for (const a of [-0.55, 0, 0.55]) {
      const dx = Math.sin(a), dz = Math.cos(a), toe = (d, w, h, l, slot) => b.half(x + dx * d * f, h / 2, z + foot + dz * d * f, [w * f, h, l * f], slot, part, [0, a, 0])
      toe(1.3, 0.75, 0.84 * f, 1.9, 'toe')
      toe(2.45, 0.46, 0.68 * f, 0.9, 'mark')
      toe(2.95, 0.36, 0.34 * f, 0.5, 'mark')
    }
    if (!sleep) {
      b.half(x, 0.4 * f, z - 1.2 * f, [0.76 * f, 0.8 * f, 1.3 * f], 'toe', part)
      b.half(x, 0.3 * f, z - 2.05 * f, [0.44 * f, 0.56 * f, 0.7 * f], 'mark', part)
      pivots[part] = [x, L.hip, z]
    }
  }
  return { b, pivots }
}
