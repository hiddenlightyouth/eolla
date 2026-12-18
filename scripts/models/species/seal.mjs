// 물범 종족(EOLLA-263, 시안). 평소에는 앞지느러미를 짚고 상체를 세워 앉고, 움직일 때는 헤엄친다(docs/eolla-rules.md 7-2절).
// 귀와 목이 없다. 몸은 아래가 넓은 서양배 모양으로, 높이마다 둥근 사각 윤곽을 쌓고 꺾이는 곳을 반 칸으로 메운다.
// 층을 쌓아 만든 몸은 계단이나 케이크처럼 보여서 쓰지 않는다. 머리는 roundHead와 drawFace(얼굴 공식)를 쓴다.
// 얼굴 예외(5절 8번): 주둥이 덩어리 위에 작은 검은 코, 주둥이 옆에서 뻗는 가는 수염 둘씩, 입은 없다. 수염은 주둥이 앞면에 두지 않는다(이빨처럼 보임).
// 색 역할: 몸 body, 배 belly, 점 mark, 주둥이 snout, 코 nose, 수염 dark.
import { builder } from '../voxel.mjs'
import { roundHead } from '../shapes.mjs'
import { drawFace } from '../face.mjs'

// 단계마다 머리, 눈, 몸 윤곽(body, 높이마다 [반폭, 앞 끝, 뒤 끝]), 주둥이, 앞지느러미, 점 수.
// 아기는 머리가 몸보다 크고 몸은 짧은 콩, 꼬마는 머리 7에 몸 6, 어른은 몸이 머리보다 확실히 큰 서양배다.
// 고양이처럼 똑바로 앉은 느낌을 줄이려고 바닥 두 줄만 뒤로 길게 빼 낮은 꼬리 몸을 만든다(사용자 결정 "앞뒤로 길게", 2026-12-14).
// 위 줄까지 조금씩 늘리면 등에 계단이 생기므로 꺾이는 곳은 한 군데만 둔다. 꼬마와 어른은 앉은 키를 한 칸 낮췄다.
// 옆에서 볼 때 얇고 길게 둔다. 가슴 깊이를 줄이고 낮은 꼬리 몸을 뒤로 길게 빼며 뒷지느러미 끝을 든다. 두껍게 하면 강아지나 고양이 비율이 되어 물범 같지 않았다(사용자 의견, 2026-12-15).
// 몸 윗부분은 머리보다 한 칸쯤 좁게 둔다. 머리와 몸 폭이 같으면 가로로 두껍고 얼굴과 몸의 경계가 보이지 않았다(사용자 의견, 2026-12-14).
const STAGES = {
  baby: {
    H: { x: 3, y0: 5, y1: 10, z0: -1, z1: 4, r: 1.6, rb: 0.8 }, eye: { x: 1.2, y: 7.4 },
    body: [[2.2, 3, -8.5], [2.6, 4, -8], [2.6, 4, -4.5], [2.5, 4, -2.5], [2.4, 3, -2], [2.4, 3, -2]],
    snout: { w: 2.3, d: 1 }, nose: [0.8, 0.5], arm: { x: 2.4, top: 3, z: 1.6, r: 0.7 }, spots: 2,
  },
  little: {
    H: { x: 4, y0: 5, y1: 11, z0: -2, z1: 4, r: 1.6, rb: 0.8 }, eye: { x: 1.9, y: 7.9 },
    body: [[2.9, 3, -12], [3.3, 4, -11.5], [3.3, 4, -7], [3.2, 4, -4.5], [3.1, 4, -3], [3.1, 4, -2.5], [3.1, 4, -2.5]],
    snout: { w: 3, d: 1.2 }, nose: [0.9, 0.55], arm: { x: 3.4, top: 4.2, z: 2.2, r: 0.8 }, spots: 5,
  },
  grown: {
    H: { x: 5, y0: 9, y1: 15, z0: -1, z1: 5, r: 1.6, rb: 0.8 }, eye: { x: 2.4, y: 12.2 },
    body: [[3.6, 4, -16], [4, 5, -15.5], [4, 5, -10], [4, 5, -6.5], [3.9, 5, -4.5], [3.8, 5, -3.5], [3.8, 5, -3], [3.8, 5, -2.5], [3.8, 4, -2], [3.8, 4, -2], [3.8, 4, -2]],
    snout: { w: 3.5, d: 1.5 }, nose: [1, 0.62], arm: { x: 4.6, top: 6, z: 2.8, r: 0.9 }, spots: 12,
  },
}

// 지느러미 판의 회전: 자기 축으로 끝을 lift만큼 든 뒤 ang만큼 돌린다. 앱은 오일러 각을 Rx Ry Rz 곱으로 받으므로 행렬에서 다시 푼다.
const Rx = (a) => [[1, 0, 0], [0, Math.cos(a), -Math.sin(a)], [0, Math.sin(a), Math.cos(a)]]
const Ry = (a) => [[Math.cos(a), 0, Math.sin(a)], [0, 1, 0], [-Math.sin(a), 0, Math.cos(a)]]
const mul = (A, B) => A.map((r) => [0, 1, 2].map((j) => r[0] * B[0][j] + r[1] * B[1][j] + r[2] * B[2][j]))
const fin = (ang, lift) => { const M = mul(Ry(ang), Rx(-lift)); return [Math.atan2(-M[1][2], M[2][2]), Math.asin(Math.max(-1, Math.min(1, M[0][2]))), Math.atan2(-M[0][1], M[0][0])] }

// 머리와 얼굴: 앉은 모델과 헤엄, 잠 모델이 같이 쓴다. 얼굴 앞면의 z를 돌려준다.
function face(b, stage, H, eye, K = KINDS.spotted) {
  const D = STAGES[stage]
  roundHead(b, H, () => 'body')
  // roundHead는 머리 아래 모서리를 메운 반 칸을 배 색으로 칠한다. 물범은 배를 칠하지 않아 옆에서 턱선에 밝은 줄이 보였고,
  // 바다코끼리는 배 색이 상아 색이라 볼에서 상아가 옆으로 삐져나온 것처럼 보였다(2026-12-17).
  for (const c of b.extras) if (c.part === 'head' && c.slot === 'belly') c.slot = 'body'
  // 얼굴 앞면의 위 모서리와 양옆을 반 칸 깎는다. 깎지 않으면 옆에서 볼 때 얼굴이 절벽처럼 서 있었다(거북 시안, 2026-12-13).
  for (const [k, c] of [...b.cells]) {
    if (c.z !== H.z1 || c.part !== 'head') continue
    const top = !b.cells.has(`${c.x},${c.y + 1},${c.z}`), side = Math.abs(c.x) === H.x
    if (!top && !side) continue
    b.cells.delete(k)
    if (top) b.half(c.x, c.y - 0.25, c.z - 0.25, [1, 0.5, 0.5], 'body', 'head')
    else b.half(Math.sign(c.x) * (H.x - 0.25), c.y, c.z - 0.25, [0.5, 1, 0.5], 'body', 'head')
  }
  for (let i = b.extras.length - 1; i >= 0; i--) { const c = b.extras[i]; if (c.part === 'head' && c.z > H.z1 - 0.5 && (Math.abs(c.x) > H.x - 0.5 || c.y > H.y1 - 0.5)) b.extras.splice(i, 1) }
  const front = H.z1 + 0.5
  drawFace(b, { eye, front })

  // 주둥이: 반 칸 블록 한 덩어리. 아래를 머리 바닥에 붙이고 위는 볼 아래 끝까지만 올린다. 칸을 쌓지 않는다.
  // 앞면을 반 칸 좁힌 판을 한 겹 더 붙여 모서리가 둥글게 넘어가 보이게 한다.
  const sy0 = H.y0 - 0.4, sy1 = eye.y - 1.45, sh = sy1 - sy0, sw = D.snout.w * (K.snoutW ?? 1), sd = D.snout.d * (K.snoutD ?? 1)
  b.half(0, sy0 + sh / 2, front + (sd - 0.3) / 2, [sw, sh, sd - 0.3], 'snout', 'head')
  b.half(0, sy0 + sh / 2 + 0.05, front + sd - 0.15, [sw - 0.45, sh - 0.4, 0.3], 'snout', 'head')
  // 코: 주둥이 앞면 위쪽 가운데. 윗변을 주둥이 윗면에 맞춘다.
  const [nw, nh] = D.nose
  b.half(0, sy1 - nh / 2 - 0.02, front + sd + 0.04, [nw, nh, 0.14], 'nose', 'head')
  // 바다코끼리: 주둥이 아래에서 아래로 뻗는 상아 둘(배 색 칸, 물범 몸은 배를 칠하지 않는다). 아기는 작은 이 두 개처럼, 어른은 길게 둔다(사용자 결정, 2026-12-16).
  if (K.tusks) {
    const tl = { baby: 0.9, little: 1.6, grown: 2.7 }[stage], tw = { baby: 0.45, little: 0.55, grown: 0.7 }[stage]
    // 잘 때는 턱이 바닥에 닿아 아래로 뻗은 상아가 바닥을 뚫었다. 앞으로 눕혀 바닥을 따라 뻗게 한다(2026-12-17).
    const lay = K.sleeping ? -1.25 : 0.12, top = sy0 + 0.15
    for (const s of [-1, 1]) b.half(s * sw * 0.22, top - Math.cos(lay) * tl / 2, front + sd * 0.7 - Math.sin(lay) * tl / 2, [tw, tl, tw], 'belly', 'head', [lay, 0, -s * 0.08])
  }
  // 수염: 주둥이 옆면에서 바깥으로 비스듬히 뻗는 가는 막대 둘씩. 위는 살짝 올라가고 아래는 살짝 처진다.
  // 어른은 수염이 확실히 길다. 꼬마와 어른을 가르는 표시다(사용자 결정, 2026-12-16).
  const wl = { baby: 1, little: 1.2, grown: 2.1 }[stage] * (K.whisker ?? 1)
  // 바다코끼리: 주둥이 앞을 좌우 두 볼록(콧수염 자리)으로 부풀리고, 긴 수염 대신 짧은 수염 점을 찍는다.
  if (K.tusks) {
    // 볼록은 두 겹(앞 겹은 반 칸 좁고 낮게)으로 둥글게 앞으로 부풀린다. 한 겹 판이면 얼굴에 붙인 스티커처럼 납작했다(사용자 의견, 2026-12-17).
    const pw = sw * 0.5, ph = sh * 0.95, pz = front + sd + 0.1, pd = { baby: 0.6, little: 0.8, grown: 1 }[stage]
    for (const s of [-1, 1]) {
      b.half(s * pw / 2, sy0 + ph / 2, pz, [pw, ph, pd], 'snout', 'head')
      b.half(s * pw / 2, sy0 + ph / 2, pz + pd / 2 + 0.2, [pw - 0.5, ph - 0.5, 0.4], 'snout', 'head')
      for (const [dx, dy] of [[0.25, 0.25], [0.6, 0.05], [0.4, -0.2], [0.75, -0.25]]) b.half(s * pw * dx * 1.1, sy0 + ph / 2 + dy * (ph - 0.5), pz + pd / 2 + 0.42, [0.18, 0.18, 0.06], 'dark', 'head')
    }
    return front
  }
  for (const s of [-1, 1]) for (const [dy, tilt] of [[0.3, 0.18], [-0.15, -0.12]]) {
    const y = sy0 + sh * 0.55 + dy * (sh / 2)
    b.half(s * (sw / 2 + wl / 2 - 0.1), y, front + sd * 0.55, [wl, 0.1, 0.1], 'dark', 'head', [0, -s * 0.35, s * tilt])
  }

  return front
}

// 앉은 모델: 앞지느러미로 바닥을 짚고 가슴을 세우고, 몸은 뒤로 낮고 길게 눕힌다(사용자 사진과 그림, 2026-12-16).
// 세로로 선 기둥 몸에 머리를 얹으면 팔다리 없는 유령(가오나시)처럼 보였다. 고양이, 강아지, 거북처럼 머리, 몸, 팔다리를 따로 보이게 한다.
// 몸은 타원체 셋(가슴, 배, 꼬리)을 합친 매끈한 덩어리다. 가슴은 머리 밑에서 받치고, 배는 바닥에 길게 깔리고, 꼬리 쪽은 가늘어지며 살짝 든다.
// k는 몸 크기, kx는 폭 배율이다. 아기는 폭을 덜 줄여 통통하게 둔다. 머리와 얼굴은 STAGES 그대로 쓰고 높이만 가슴에 맞춘다.
// len은 몸 길이 배율, bulk는 몸 높이 배율이다. 어른은 k만 키우면 옆에서 몸이 길고 납작해 어색했다(사용자 의견, 2026-12-16). 조금 짧고 두툼하게 둔다.
const SPHINX = { baby: { k: 0.55, kx: 0.7, len: 1, bulk: 1 }, little: { k: 0.75, kx: 0.84, len: 1, bulk: 1 }, grown: { k: 1, kx: 1.04, len: 0.86, bulk: 1.12 } }

// 물범 종(사용자 결정, 2026-12-16). 무료 둘(점박이물범, 하프물범), 유료 하나(바다코끼리)다.
// 몸과 색만 바꾸면 종끼리 똑같아 보였다(사용자 의견, 2026-12-16). 종마다 실루엣에서 보이는 특징을 둔다.
// 점박이물범은 앉은 자세에 점이 많다. 하프물범은 무늬 없는 깨끗한 몸으로 배를 깔고 일자로 엎드려 있고(lie), 머리가 크고 둥글며 주둥이는 볼록하고 넓다(좁고 길면 명함처럼 보였다, 2026-12-19).
// 실제 물범은 물개처럼 앉지 못하고 엎드려 지낸다(사용자 의견, 2026-12-16). 등 무늬, 털갈이, 솜털 시안은 어색해서 뺐다. 바다코끼리는 만두 몸, 큰 얼굴, 콧수염, 상아, 목 주름(folds), 큰 앞지느러미(flip).
// 같은 몸에 폭(kx), 높이(bulk), 길이(len), 주둥이 폭(snoutW) 배율과 점 수(spots)만 바꾼다. cluster는 어른 점을 크게, tusks는 상아다.
const KINDS = {
  spotted: { name: '점박이물범', quirk: 'wave', cluster: true, shade: true, tummy: true, spots: { baby: 5, little: 10, grown: 18 }, gap: 2.6 },
  harp: { name: '하프물범', quirk: 'banana', gait: 'lie', spots: { baby: 0, little: 0, grown: 0 }, lie: true, round: true, snoutW: 1.05, whisker: 0.7, len: 0.95, kx: 1.1, bulk: 1.1 },
  walrus: { name: '바다코끼리', quirk: 'proud', spots: { baby: 0, little: 0, grown: 0 }, kx: 1.4, bulk: 1.3, len: 0.8, snoutW: 1.75, tusks: true, headW: 1, sink: 1, folds: true, flip: 1.4, dome: true, snoutD: 1.35 },
}

// pose 'sleep'은 같은 몸으로 가슴을 내려 배를 깔고 턱을 바닥에 댄 잠 자세다. 따로 그린 엎드린 몸은 평소 몸과 비율이 달라 다른 동물처럼 보였다(사용자 의견, 2026-12-16).
function seal(stage, pose = 'sit', kind = 'spotted') {
  const sleep = pose === 'sleep', K = KINDS[kind], lie = K.lie && !sleep
  const D = STAGES[stage], { k } = SPHINX[stage], b = builder()
  const kx = SPHINX[stage].kx * (K.kx ?? 1), len = SPHINX[stage].len * (K.len ?? 1), bulk = SPHINX[stage].bulk * (K.bulk ?? 1)
  // 가슴 폭은 종 배율의 반만 넓힌다. 가슴이 머리보다 넓으면 머리 아래 옆선을 덮어 볼이 머리 밖으로 나온다(바다코끼리 아기).
  const cx = SPHINX[stage].kx * (1 + ((K.kx ?? 1) - 1) * 0.5)
  const blobs = [
    lie ? { c: [0, 3 * k * bulk, 1.4 * k], r: [4.7 * cx, 3.3 * k * bulk, 3.8 * k] } : sleep ? { c: [0, 2.6 * k * bulk, 1.4 * k], r: [4.7 * cx, 2.9 * k * bulk, 3.8 * k] } : { c: [0, 4.6 * k, 1.6 * k], r: [4.7 * cx, 4.9 * k, 3.8 * k] },
    { c: [0, 2.5 * k * bulk, -4 * k * len], r: [4.5 * kx, 3 * k * bulk, 6.6 * k * len] },
    { c: [0, 1.7 * k * bulk, -10 * k * len], r: [2.3 * kx, 1.5 * k * bulk, 3.2 * k * len] },
  ]
  // 둥근 상자 모양(지수 3)이다. 타원체(지수 2)는 한 칸 단위로 쌓으면 옆면이 잘게 계단져 네모 블록이 자글자글 남았다(사용자 의견, 2026-12-16).
  // 고양이와 거북처럼 면은 평평하게, 모서리만 둥글게 둔다.
  const field = (x, y, z) => Math.min(...blobs.map(({ c, r }) => Math.abs((x - c[0]) / r[0]) ** 3 + Math.abs((y - c[1]) / r[1]) ** 3 + Math.abs((z - c[2]) / r[2]) ** 3))
  const inside = (x, y, z) => y >= 0 && field(x, y + 0.5, z) <= 1
  const X = Math.ceil(5 * kx) + 1, Z0 = Math.floor(-15 * k * len), Z1 = Math.ceil(6 * k), Y1 = Math.ceil(11 * k)
  for (let y = 0; y <= Y1; y++) for (let x = -X; x <= X; x++) for (let z = Z0; z <= Z1; z++) if (inside(x, y, z)) b.put(x, y, z, 'body', 'body')
  // 층마다 한 칸짜리 돌기는 지우고 한 칸짜리 홈은 메운다. 남겨 두면 윤곽에 네모 블록이 튀어나와 보였다.
  for (let y = 0; y <= Y1; y++) for (let pass = 0; pass < 2; pass++) for (let x = -X; x <= X; x++) for (let z = Z0; z <= Z1; z++) {
    const key = `${x},${y},${z}`, n = [[1, 0], [-1, 0], [0, 1], [0, -1]].filter(([dx, dz]) => b.cells.has(`${x + dx},${y},${z + dz}`)).length
    if (b.cells.has(key) && n <= 1) b.cells.delete(key)
    else if (!b.cells.has(key) && n >= 3 && (y === 0 || b.cells.has(`${x},${y - 1},${z}`))) b.put(x, y, z, 'body', 'body')
  }
  // 윗면이 한 칸씩 꺾이는 자리를 반 칸으로 메운다. 칸만 쌓으면 둥근 몸이 계단처럼 보였다. 옆면까지 메우면 겉이 자글자글했다.
  for (const c of [...b.cells.values()]) {
    if (!b.cells.has(`${c.x},${c.y + 1},${c.z}`) && field(c.x, c.y + 1.25, c.z) <= 1.12) b.half(c.x, c.y + 0.75, c.z, [1, 0.5, 1], 'body', 'body')
  }

  // 머리: 가슴 꼭대기에 두 칸 묻어 목이 따로 보이지 않게 한다. 앞뒤는 가슴 가운데에 맞춘다.
  // 잘 때는 머리를 가슴 앞으로 내밀어 턱을 바닥 가까이 댄다.
  const top = blobs[0].c[1] + blobs[0].r[1]
  // 엎드린 하프물범은 머리를 가슴 앞에 두고 턱을 바닥에서 조금 들어 앞을 본다.
  const dy = (sleep ? Math.round(1 + 0.6 * k) : lie ? Math.round(1.6 + 1.1 * k) : Math.round(top - 2)) - D.H.y0
  const dz = Math.round(blobs[0].c[2] + (sleep || lie ? blobs[0].r[2] * 0.45 : 0) - (D.H.z0 + D.H.z1) / 2)
  // 바다코끼리는 머리를 한 칸 넓히고 한 칸 더 묻어 목 없이 몸에 얹힌 큰 얼굴로 보이게 한다.
  const hw = K.headW ?? 0, sk = K.sink ?? 0
  // 하프물범은 머리 폭을 넓히지 않고 위로 한 칸만 키워 둥근 공처럼 둔다. 폭을 넓히면 얼굴이 납작하고 몸에 비해 컸다(사용자 의견, 2026-12-16).
  const ht = K.round ? { baby: 0, little: 1, grown: 1 }[stage] : K.dome ? 1 : 0
  // 바다코끼리는 머리 윗면을 둥근 지붕처럼 깎는다. 네모 상자 머리에 얼굴 앞면만 있으면 납작해 보였다(사용자 의견, 2026-12-17).
  const H = { ...D.H, ...(K.round ? { r: 2.8, rb: 1.5 } : K.dome ? { r: { baby: 1.8, little: 2.3, grown: 2.8 }[stage] } : {}), x: D.H.x + hw, y0: D.H.y0 + dy - sk, y1: D.H.y1 + dy - sk + ht, z0: D.H.z0 + dz, z1: D.H.z1 + dz }
  face(b, stage, H, { x: D.eye.x + hw * 0.5, y: D.eye.y + dy - sk + ht * 0.35 }, sleep ? { ...K, sleeping: true } : K)
  // 점박이물범은 정수리와 머리 옆에도 작은 점을 둔다. 등에만 점이 있으면 가장 오래 보는 앉은 정면에서 점이 하나도 안 보였다.
  // 얼굴 앞면(눈, 볼, 주둥이)과 가슴에는 두지 않는다(EOLLA-342 물범 퀄 시안).
  if (K.cluster) {
    const spots = { baby: [[-1, 0, -1]], little: [[-2, 0, -1], [2, 0, -2]], grown: [[-3, 0, -1], [2, 0, -2], [0, 0, -3], [4, -2, 0]] }[stage]
    for (const [sx, sy, sz] of spots) {
      const x = sx, z = (H.z0 + H.z1) / 2 + sz
      const cands = [...b.cells.values()].filter((c) => c.part === 'head' && c.slot === 'body' && c.x === x && c.z === Math.round(z) && c.z < H.z1 - 0.5)
      const c = sy < 0 ? cands.filter((c) => Math.abs(c.x) === H.x).sort((p, q) => q.y - p.y)[1] : cands.sort((p, q) => q.y - p.y)[0]
      if (c) c.slot = 'mark'
    }
  }

  // 배는 칠하지 않는다. 세로로 길면 드레스 앞판이나 가오나시 몸처럼, 작은 아기에서는 십자 모양으로 깨져 보였다. 실제 점박이물범과 마메고마도 한 색이다.

  // 점: 등과 옆구리 윗면 겉 칸 몇 개, 서로 3칸 넘게 띄운다. 가슴 앞면과 얼굴에는 두지 않는다.
  // 점박이물범은 옆구리 앞쪽(앞을 보지 않는 옆면)에도 둔다. 등에만 있으면 앉은 정면에서 점이 안 보였다(EOLLA-342 물범 퀄 시안).
  const sideOut = (c) => c.x !== 0 && !b.cells.has(`${c.x + Math.sign(c.x)},${c.y},${c.z}`) && b.cells.has(`${c.x},${c.y},${c.z + 1}`)
  const outer = [...b.cells.values()].filter((c) => c.part === 'body' && c.slot === 'body' && c.y >= 1 && ((c.z < blobs[0].c[2] - 1 && (!b.cells.has(`${c.x},${c.y + 1},${c.z}`) || (K.cluster && c.y >= 2 && sideOut(c)))) || (K.cluster && c.y >= 2 && c.y < H.y0 - 1 && sideOut(c))))
  const hash = (c) => (((c.x * 73856093) ^ (c.y * 19349663) ^ (c.z * 83492791)) >>> 0) % 997
  const picked = []
  for (const c of outer.sort((p, q) => hash(p) - hash(q))) {
    if (picked.length >= (K.spots?.[stage] ?? D.spots)) break
    if (picked.some((p) => Math.hypot(p.x - c.x, p.y - c.y, p.z - c.z) < (K.gap ?? 3.2))) continue
    picked.push(c)
  }
  // 어른의 점은 이웃 한 칸까지 칠해 크고 진하게 한다. 실제 점박이물범도 자라며 무늬가 또렷해진다(사용자 결정, 2026-12-16).
  if (stage === 'grown' && K.cluster) for (const c of [...picked]) for (const [dx, dz] of [[1, 0], [0, -1]]) { const n = b.cells.get(`${c.x + dx},${c.y},${c.z + dz}`); if (n && n.slot === 'body' && !b.cells.has(`${n.x},${n.y + 1},${n.z}`)) picked.push(n) }
  for (const c of picked) c.slot = 'mark'
  // 등 그림자 색(back): 위를 향한 등과 꼬리 몸 겉면을 몸보다 살짝 진하게 칠한다. 실제 물범처럼 등이 진하고 아래가 밝아져 둥근 몸이 입체로 읽힌다.
  // 가슴 앞판을 칠하던 배 색(드레스 앞판처럼 보여 뺐다)과 달리 정면 가슴은 그대로 둔다. 흰 하프물범이 흰 바탕에서 윤곽이 사라지던 것도 막는다(EOLLA-342 물범 퀄 시안).
  const backY = blobs[1].c[1] + blobs[1].r[1] * 0.35
  for (const c of [...b.cells.values(), ...b.extras]) {
    if (!K.shade || c.part !== 'body' || c.slot !== 'body') continue
    const x = Math.round(c.x), y = Math.round(c.y), z = Math.round(c.z)
    // 위를 향한 등(가슴 뒤)과, 앞을 보지 않는 옆구리. 정면 가슴은 밝게 남아 배처럼 읽힌다.
    const upBack = c.z <= blobs[0].c[2] - 1.5 && c.y >= backY && !b.cells.has(`${x},${y + 1},${z}`)
    const side = c.y >= 1 && x !== 0 && !b.cells.has(`${x + Math.sign(x)},${y},${z}`) && b.cells.has(`${x},${y},${z + 1}`)
    if (upBack || side) c.slot = 'back'
  }
  // 점박이물범 아랫배: 가슴 아래쪽에만 둥글고 짧은 밝은 배(belly)를 둔다. 예전 세로로 긴 배는 드레스 앞판처럼 보여 뺐다.
  // 가슴 높이의 절반쯤까지만 올리고 폭도 가슴의 절반으로 둬서 인형 같은 둥근 배로 읽히게 한다. 가슴 위쪽 양옆에는 작은 점을 둬
  // 앉은 정면에서도 점박이로 읽히게 한다(EOLLA-342 물범 퀄 시안, 2026-12-19).
  if (K.tummy) {
    const bw = blobs[0].r[0] * 0.5, by = blobs[0].c[1] * 0.5, bh = blobs[0].c[1] * 0.62
    const fronts = [...b.cells.values()].filter((c) => c.part === 'body' && c.y >= 0 && !b.cells.has(`${c.x},${c.y},${c.z + 1}`) && c.z > blobs[0].c[2])
    for (const c of fronts) if ((c.x / bw) ** 2 + ((c.y - by) / bh) ** 2 <= 1) c.slot = 'belly'
    if (K.cluster) {
      const pts = { baby: [[-1.6, 0.72]], little: [[-2.2, 0.7], [2.4, 0.82]], grown: [[-2.6, 0.7], [2.8, 0.8], [-3.2, 0.9], [1.9, 0.62]] }[stage]
      const topY = H.y0 - 0.5
      for (const [px, py] of pts) {
        const want = Math.round(topY * py)
        const c = fronts.filter((c) => c.slot !== 'belly' && c.x === Math.round(px * kx) && c.y === want)[0]
        if (c) c.slot = 'mark'
      }
    }
  }
  // 바다코끼리 목 주름: 머리 바로 아래 가슴 겉 칸 두 줄을 진하게 칠한다.
  // 주름은 가운데가 한 칸 처진 곡선으로 둔다(군데군데 끊으면 얼룩처럼 지저분했다). 반듯한 가로띠는 주름보다 허리띠처럼 보였다(EOLLA-342 물범 퀄 시안 2단계).
  // 앞판에서만 칠하면 모서리에서 끊겨 턱받이 무늬처럼 보여, 실제 주름처럼 옆구리까지 감는다(2026-12-19).
  const foldW = Math.max(1, ...[...b.cells.values()].filter((c) => c.part === 'body' && c.y === H.y0 - 1).map((c) => Math.abs(c.x)))
  if (K.folds) for (const c of b.cells.values()) {
    const sag = Math.max(0, Math.round(1 - (c.x / foldW) ** 2))
    if (c.part !== 'body' || c.slot !== 'body' || (c.y !== H.y0 - 1 - sag && c.y !== H.y0 - 3 - sag) || c.z < blobs[0].c[2] - 5) continue
    if (!b.cells.has(`${c.x},${c.y},${c.z + 1}`) || !b.cells.has(`${c.x + 1},${c.y},${c.z}`) || !b.cells.has(`${c.x - 1},${c.y},${c.z}`)) c.slot = 'mark'
  }

  // 앞지느러미: 어깨에서 바깥 아래로 뻗어 바닥을 짚는 팔(기둥)과, 바닥에 바깥 앞으로 벌린 손(판)이다.
  // 가슴과 한 칸쯤 떨어져 보여야 팔로 읽힌다. 몸에 반쯤 묻은 팔은 윤곽이 한 장으로 붙어 보였다(사용자 의견, 2026-12-16).
  const sh = [3.9 * kx, 4.2 * k, 2.6 * k], foot = [5.6 * kx, 0, 3.8 * k], armLen = Math.hypot(foot[0] - sh[0], sh[1], foot[2] - sh[2])
  const tiltZ = Math.atan2(foot[0] - sh[0], sh[1]), tiltX = Math.atan2(foot[2] - sh[2], sh[1])
  const pivots = { body: [0, 0, 0], head: [0, H.y0, (H.z0 + H.z1) / 2] }
  // 잘 때 앞지느러미는 가슴 옆 바닥에 바깥 앞으로 납작하게 펼친다. 옆구리에 붙이면 몸에 묻혀 팔이 없어 보였다(사용자 의견, 2026-12-16).
  if (sleep || lie) for (const s of [-1, 1]) {
    // 깨어 엎드렸을 때 지느러미는 두껍게 두고 앞으로 조금 내민다. 옆으로 짧게 숨기면 정면에서 팔이 안 보였다(사용자 의견, 2026-12-16).
    const ang = lie ? 1.0 : 1, len = lie ? 3.4 * k + 1.2 : 3.4 * k + 1, dir = [s * Math.sin(ang), 0, Math.cos(ang)]
    // 깨어 엎드렸을 때는 가슴 옆 앞쪽에서 바깥 앞으로 뻗어 정면에서도 얼굴 양옆 아래에 보이게 한다.
    const root = [s * (blobs[0].r[0] - (lie ? 0.6 : 1)), lie ? 0.45 : 0.35, blobs[0].c[2] + (lie ? 1.2 : 0.4) * k]
    const at = (d) => root.map((p, i) => p + dir[i] * d)
    // 깨어 엎드렸을 때 지느러미는 무늬 색(몸보다 조금 진한 색)으로 칠한다. 흰 몸과 같은 색이면 몸에 묻혔다.
    const part = lie ? (s < 0 ? 'armL' : 'armR') : 'body'
    b.half(...at(len * 0.4), [(lie ? 2.2 : 1.8) * kx + 0.5, lie ? 1.1 : 0.7, len * 0.8], lie ? 'mark' : 'body', part, [0, s * ang, 0])
    b.half(...at(len * 0.88), [1.7 * kx + 0.5, 0.62, len * 0.26], 'mark', part, [0, s * ang, 0])
    // 엎드린 앞지느러미 끝 위에 발톱 셋. 실제 하프물범도 발톱이 뚜렷하고, 흰 지느러미가 바탕에 묻히지 않는다(2026-12-19).
    if (lie) {
      const ca = s * ang, ax = [Math.cos(ca), 0, -Math.sin(ca)], w = 1.7 * kx + 0.5, tip = at(len * 0.97)
      for (const t of [-0.3, 0, 0.3]) b.half(tip[0] + ax[0] * t * w, tip[1] + 0.33, tip[2] + ax[2] * t * w, [0.3, 0.12, 0.36], 'dark', part, [0, ca, 0])
    }
    if (lie) pivots[part] = root
  }
  for (const s of sleep || lie ? [] : [-1, 1]) {
    const part = s < 0 ? 'armL' : 'armR', fp = K.flip ?? 1
    b.half(s * (sh[0] + foot[0]) / 2, sh[1] / 2 + 0.2, (sh[2] + foot[2]) / 2, [1.5 * kx + 0.2, armLen, 1.3 * k + 0.3], 'body', part, [tiltX, 0, s * tiltZ])
    b.half(s * (foot[0] + 0.3), 0.22, foot[2] + 0.7 * k, [(2 * kx + 0.3) * fp, 0.44, 2.4 * k * fp], 'body', part, [0, s * 0.45, 0])
    b.half(s * (foot[0] + 0.3 + Math.sin(0.45) * 1.1 * k * fp), 0.2, foot[2] + 0.7 * k + Math.cos(0.45) * 1.1 * k * fp, [(1.9 * kx + 0.3) * fp, 0.42, 0.6], 'mark', part, [0, s * 0.45, 0])
    // 발톱: 바닥을 짚은 손 끝 위에 작은 진한 점 셋. 판 하나뿐이던 지느러미가 종이나 막대처럼 보여 손으로 읽히게 한다(EOLLA-342 물범 퀄 시안 2단계).
    const tip = [s * (foot[0] + 0.3 + Math.sin(0.45) * 1.1 * k * fp), 0.2, foot[2] + 0.7 * k + Math.cos(0.45) * 1.1 * k * fp], tw = (1.9 * kx + 0.3) * fp
    const ca = s * 0.45, ax = [Math.cos(ca), 0, -Math.sin(ca)], az = [Math.sin(ca), 0, Math.cos(ca)]
    // 바다코끼리 앞지느러미 발톱은 아주 작게 퇴화해 거의 안 보여서 두지 않는다(2026-12-19).
    if (!K.tusks) for (const t of [-0.3, 0, 0.3]) b.half(tip[0] + ax[0] * t * tw + az[0] * 0.12, 0.45, tip[2] + ax[2] * t * tw + az[2] * 0.12, [0.3, 0.12, 0.36], 'dark', part, [0, ca, 0])
    pivots[part] = [s * sh[0], sh[1], sh[2]]
  }

  // 뒷지느러미: 꼬리 끝에서 V자로 벌린 부채 둘. 끝을 들어 사용자 그림처럼 꼬리가 살짝 올라간 모습이다.
  const tz = blobs[2].c[2] - blobs[2].r[2] + 1, ty = blobs[2].c[1], fl = 3.2 * k + 0.6, ang = 0.65, lift = sleep ? 0.08 : lie ? 0.16 : 0.28
  for (const s of [-1, 1]) {
    const r = fin(Math.PI - s * ang, lift), v = [s * Math.sin(ang) * Math.cos(lift), Math.sin(lift), -Math.cos(ang) * Math.cos(lift)]
    const at = (d) => [s * 0.4 + v[0] * d, ty + v[1] * d, tz + v[2] * d]
    b.half(...at(fl * 0.42), [fl * 0.75, 0.45, fl * 0.84], 'body', 'tail', r)
    b.half(...at(fl * 0.88), [fl * 0.95, 0.42, fl * 0.3], 'mark', 'tail', r)
  }
  pivots.tail = [0, ty, tz]
  return { b, pivots }
}

// 움직일 때 모델: 앉은 모델 그대로 앞지느러미만 다리 부위(legFL, legFR)로 바꾼다. 앱이 바닥에서 가슴을 들썩이며 앞지느러미로 끌어 기어가게 한다.
// 떠서 헤엄치면 다리 없는 몸이 떠다녀 유령처럼 보였다(사용자 의견, 2026-12-16). 땅의 물범은 배를 대고 출렁이며 기어간다.
function crawl(stage, kind) {
  const { b, pivots } = seal(stage, 'sit', kind)
  const rename = { armL: 'legFL', armR: 'legFR' }
  for (const c of [...b.cells.values(), ...b.extras]) if (rename[c.part]) c.part = rename[c.part]
  return { b, pivots: { body: pivots.body, head: pivots.head, tail: pivots.tail, legFL: pivots.armL, legFR: pivots.armR } }
}

// build.mjs가 쓰는 항목. 종마다 쉴 때는 앉은 모델, 움직일 때는 기어가기 모델(-walk), 잘 때는 엎드린 모델(-sleep)로 바뀐다.
export const sealSpecies = Object.keys(KINDS).flatMap((kind) => ['baby', 'little', 'grown'].map((stage) => {
  const id = `seal-${stage}-${kind}`
  const sit = seal(stage, 'sit', kind)
  return {
    id, name: KINDS[kind].name, stage, gait: KINDS[kind].gait ?? 'undulate', quirk: KINDS[kind].quirk,
    make: () => ({ b: sit.b }), o: { head: { y0: STAGES[stage].H.y0, z0: 0, z1: 0 } },
    custom: { pivots: sit.pivots, poses: [{ id: id + '-walk', yaw: 1.15, pose: crawl(stage, kind) }, { id: id + '-sleep', yaw: 0.5, pose: seal(stage, 'sleep', kind) }] },
  }
}))
export { sealSpecies as seal }
