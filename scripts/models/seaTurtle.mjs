// 바다거북의 공용 몸. 대모거북에서 확정한 머리, 목, 얼굴, 구멍, 쉬기, 헤엄, 잠 자세를 모든 거북 종이 같이 쓴다(2026-12-15).
// 종 파일(species/turtle.mjs)은 등딱지 윤곽과 높이, 등딱지 위 꾸밈, 지느러미 모양, 헤엄칠 때 펼치는 정도만 정한다. 색은 turtle.family.json에 있다.
// 고양이, 강아지가 mammal.mjs 위에서 귀, 털, 꼬리만 바꾸는 것과 같은 틀이다. 귀여움은 공용 몸이 지키고 종은 차이만 만든다.
// 얼라 규칙(docs/eolla-rules.md)을 따른다: 큰 둥근 머리, 점 눈과 볼, 입 없음. 단계는 크기만 다르지 않고 비율부터 다르다.
// 머리는 고양이, 강아지와 같은 둥근 상자(shapes.mjs roundHead)에 얼굴 공식(face.mjs drawFace)이다. 거북답게 키보다 폭과 길이가 크다.
// 예전 달걀 머리는 이마와 턱을 비스듬히 깎고 틈을 반 칸으로 메워, 입과 코 자리에 블록이 튀어나와 보였다(사용자 의견, 2026-12-13).
// 색 역할: 피부 body, 배딱지 belly, 판 경계 stripe, 피부 점 mark, 등딱지 carapace, 등딱지 테 rim. 종 꾸밈이 다른 색 역할을 더 쓸 수 있다.
import { builder } from './voxel.mjs'
import { roundHead } from './shapes.mjs'
import { drawFace } from './face.mjs'
import { buddyPath } from './buddy.mjs'

// 머리는 모든 종이 같다. 새 종의 머리를 대모거북보다 작게 줄이면 얼굴이 몸에 묻혔다(2026-12-15). 종이 머리를 바꿔야 하면 키우기만 한다.
const HEADS = {
  baby: { x: 3, y0: 2, y1: 7, d: 6, r: 1.8, rb: 0.8, neck: 0, taper: 0, eye: { x: 1.1, y: 4.9 } },
  little: { x: 3, y0: 2, y1: 7, d: 6, r: 2, rb: 0.8, neck: 1, taper: 1, eye: { x: 1.15, y: 5.0 } },
  grown: { x: 4, y0: 2, y1: 7, d: 6, r: 2.2, rb: 0.9, neck: 1, taper: 1, eye: { x: 1.5, y: 4.7 } },
}
const r = Math.round

// K: 종 정의. K.stages[stage]의 S(등딱지 rx, rz, h, taper), front, back(지느러미 길이, 각도, 폭)와 종 꾸밈 값,
// K.shell(D, ctx)(등딱지 윗면 surface와 덧붙임 decorate), K.finWidth(t)(지느러미 폭 모양), K.swim(헤엄칠 때 앞 지느러미 길이 배율, 각도).
// pose: 'rest'(쉬기, 앞 지느러미가 팔 armL/armR), 'swim'(헤엄, 지느러미 넷이 다리 legFL..legBR, 앞 지느러미를 더 펼친다), 'sleep'(머리, 목, 지느러미, 꼬리를 모두 등딱지 안에 넣는다)
function seaTurtle(K, stage, pose) {
  const D = K.stages[stage], b = builder()
  // 육지 거북(K.land)은 다리만큼 몸이 떠 있다(D.lift). 잘 때는 다리를 넣고 바닥에 내려앉는다.
  const land = !!K.land, L = land && pose !== 'sleep' ? D.lift : 0
  const S = { ...D.S, y0: 2 + L }
  const [pa, pb] = K.dome ?? [2.6, 0.6]

  // 등딱지: 눈물 모양 둥근 돔. taper가 있으면 뒤로 갈수록 좁아진다.
  const widthAt = (z) => S.rx * (z < 0 && S.taper ? 1 + z / (S.rz * S.taper) : 1)
  const inShell = (x, z) => Math.hypot(x / (widthAt(z) + 0.5), z / (S.rz + 0.5)) <= 1
  const tops = new Map()
  const shell = K.shell(D, { S, stage, widthAt, inShell, tops })
  for (let x = -Math.ceil(S.rx); x <= Math.ceil(S.rx); x++) for (let z = -Math.ceil(S.rz); z <= Math.ceil(S.rz); z++) {
    if (!inShell(x, z)) continue
    const d = Math.hypot(x / (widthAt(z) + 0.5), z / (S.rz + 0.5))
    // 둥근 돔(지수가 클수록 가장자리가 둥글게 내려간다). 납작한 전처럼 보이지 않게 한다.
    // 꼭대기는 내림으로 잡아 한 칸만 뾰족하게 솟지 않게 한다.
    // 높이를 반 칸 단위로 쌓는다: 꼭대기 칸 위에 남는 높이가 반 칸 이상이면 반 칸 블록을 하나 더 얹는다.
    // 한 칸 단위로만 쌓으면 둥근 언덕이 큰 계단으로 보였다(사용자 의견, 2026-12-13). 윤곽(언덕 모양)은 예전 그대로다.
    // 윗면이 넓고 완만한 낮은 돔(지수 2.6, 0.6). 반구에 가까우면 이글루처럼 보였다(사용자 의견, 2026-12-13).
    // 가장자리(테)는 한 색으로 둔다. 테까지 잘게 나누고 무늬를 흩뿌리면 벽돌 쌓은 이글루처럼 보였다(2026-12-13). 테 안쪽 윗면은 종 꾸밈(surface)이 정한다.
    const edge = d > 0.86
    const { lift, paint } = edge ? { lift: 0, paint: K.edge ?? 'rim' } : shell.surface(x, z)
    const hc = S.h * Math.pow(Math.max(0, 1 - d ** pa), pb) + 0.25 + lift
    const top = S.y0 + Math.floor(hc), half = hc - Math.floor(hc) >= 0.5
    tops.set(`${x},${z}`, top + (half ? 0.5 : 0))
    for (let y = S.y0; y <= top; y++) b.put(x, y, z, y !== top && !edge ? 'carapace' : (half && y === top && !edge ? 'carapace' : paint), 'body')
    if (half) b.half(x, top + 0.75, z, [1, 0.5, 1], paint, 'body')
  }
  for (let x = -Math.floor(S.rx) + 1; x <= Math.floor(S.rx) - 1; x++) for (let z = -Math.floor(S.rz) + 1; z <= Math.floor(S.rz) - 1; z++) if (inShell(x, z) && Math.hypot(x / S.rx, z / S.rz) <= 0.92) b.put(x, S.y0 - 1, z, 'belly', 'body')
  shell.decorate(b)

  // 머리: 둥근 상자를 앞으로 빼서 등딱지와 머리 사이에 목이 보이게 한다(거북으로 읽히는 첫째 표시).
  // 위에서 보면 앞이 좁아지는 쐐기다: 얼굴 줄은 양옆을 한 칸씩 반 칸 비탈로 깎는다. 앞면이 넓은 상자 그대로면 옆에서 절벽처럼 보였다(사용자 의견, 2026-12-13).
  const HV = K.head ? K.head(HEADS[stage], stage) : HEADS[stage]
  const z0 = r(S.rz) - 2 + HV.neck, H = { x: HV.x, y0: HV.y0, y1: HV.y1, z0, z1: z0 + HV.d - 1, r: HV.r, rb: HV.rb }
  const C = { y: (H.y0 + H.y1) / 2, z: (H.z0 + H.z1) / 2 }
  // 잘 때는 머리, 목, 지느러미를 모두 등딱지 안에 넣는다(사용자 의견, 2026-12-14). 처마 밑 어두운 구멍만 남는다.
  // 전에는 고양이처럼 머리를 당겨 내려놓았는데, 아기는 등딱지가 작아 테가 얼굴을 뚫고 나오고 턱 밑 구멍이 입처럼 보였다.
  const hidden = pose === 'sleep', hz = 0, hy = L
  const hb = builder()
  roundHead(hb, H, () => 'body')
  if (HV.taper) for (const [k, c] of [...hb.cells]) if (c.z === H.z1 && Math.abs(c.x) === H.x) {
    hb.cells.delete(k)
    hb.half(Math.sign(c.x) * (H.x - 0.25), c.y, c.z - 0.25, [0.5, 1, 0.5], 'body', 'head')
  }
  // 옆에서 본 머리를 앞이 둥근 달걀 꼴로 만든다. 앞뒤가 짧고 앞면이 수직 벽이면 옆에서 세워 둔 판자처럼 보였다(사용자 의견, 2026-12-14).
  // 머리 앞뒤는 길게 두되 늘어난 만큼 등딱지 쪽으로 넣어 머리 끝 자리는 그대로다(거북목이 다시 생기지 않게).
  // 앞면 맨 위 줄을 덜어 내고, 그 뒤 줄의 꼭대기를 반 칸 낮추고, 턱 앞 아래 모서리를 반 칸 깎는다. 턱은 몸색 그대로다(밝은 턱 줄은 입처럼 보였다).
  for (const [k, c] of [...hb.cells]) if (c.z === H.z1 && c.y === H.y1) hb.cells.delete(k)
  hb.extras.splice(0, hb.extras.length, ...hb.extras.filter((c) => !(c.z > H.z1 - 0.5 && c.y > H.y1 - 0.5)))
  for (const [k, c] of [...hb.cells]) if (c.z === H.z1 - 1 && c.y === H.y1) {
    hb.cells.delete(k)
    hb.half(c.x, c.y - 0.25, c.z, [1, 0.5, 1], 'body', 'head')
  }
  for (const [k, c] of [...hb.cells]) if (c.z === H.z1 && c.y === H.y0) {
    hb.cells.delete(k)
    hb.half(c.x, c.y + 0.25, c.z - 0.25, [1, 0.5, 0.5], 'body', 'head')
  }
  hb.extras.splice(0, hb.extras.length, ...hb.extras.filter((c) => !(c.z > H.z1 - 0.5 && c.y < H.y0 + 0.5 && c.s[2] === 1)))
  // 앞 위 모서리도 반 칸 비탈로 깎아 이마가 앞으로 둥글게 넘어가게 한다(옆에서 볼 때 상자 모서리가 서 있지 않게).
  for (const [k, c] of [...hb.cells]) if (c.z === H.z1 && !hb.cells.has(`${c.x},${c.y + 1},${c.z}`) && c.y >= H.y1 - 1) {
    hb.cells.delete(k)
    hb.half(c.x, c.y - 0.25, c.z - 0.25, [1, 0.5, 0.5], 'body', 'head')
  }
  if (HV.taper) hb.extras.splice(0, hb.extras.length, ...hb.extras.filter((c) => !(c.z > H.z1 - 0.5 && Math.abs(c.x) > H.x - 0.5 && c.s[1] < 1)))
  // 종이 머리 모양을 더 바꿀 때(늑대거북의 쐐기 머리와 눈썹 턱). 얼굴 공식은 그대로 그 위에 그린다.
  if (K.headMod) K.headMod(hb, H, HV, stage)
  drawFace(hb, { eye: HV.eye, front: H.z1 + 0.5 })
  // 코: 눈 아래 끝 바로 밑, 두 눈 사이 틈에 진한 올리브 점 둘(사용자 요청, 2026-12-14). 콧등이나 코 덩어리 블록은 붙인 부품처럼 보여 쓰지 않는다.
  {
    // 가로가 조금 넓은 점 둘을 거의 붙여 작은 코 하나로 읽히게 한다. 세로로 길면 작은 눈처럼, 넓게 벌리면 입처럼 보였다(2026-12-14 비교).
    const k = { baby: 0.78, little: 0.88, grown: 1 }[stage]
    for (const sx of [-1, 1]) hb.half(sx * 0.26 * k, HV.eye.y - 0.8, H.z1 + 0.53, [0.34 * k, 0.28 * k, 0.06], 'nose', 'head')
  }
  if (!hidden) {
    for (const c of hb.cells.values()) if (c.y + hy >= 2) b.put(c.x, c.y + hy, c.z + hz, c.slot, c.part)
    // 턱 밑 모서리를 메우는 반 칸은 밝은 색(belly)으로 오는데, 턱 밑 밝은 줄은 입처럼 보여 몸색으로 칠한다.
    for (const c of hb.extras) if (c.y + hy >= 1.75) b.half(c.x, c.y + hy, c.z + hz, c.s, c.slot === 'belly' ? 'body' : c.slot, c.part)
  } else b.put(0, S.y0, r(S.rz) - 3, 'dark', 'head', true) // 숨은 머리: 등딱지 속 한 칸(머리 축만 남긴다)
  // 예전에는 턱 앞에 반 칸 덩어리를 붙였는데, 턱 밑 가로줄이 다문 입처럼 보여 뺐다(2026-12-13).
  // 목: 머리보다 조금 좁고 굵다. 등딱지 처마 바로 밑에서 나와 머리 뒤통수 쪽으로 반 칸씩 올라가는 비탈이다(몸 부위라 고개를 돌려도 움직이지 않는다).
  // 목이 머리 아래쪽의 낮은 막대이면 옆에서 머리가 등 위에 얹힌 상자처럼 보였다(사용자 의견, 2026-12-14).
  const nw = H.x - 1, nz0 = r(S.rz) - 3, nz1 = H.z0 + 1, eave = S.y0 + 1.5, nape = H.y0 + 2 + hy
  if (!hidden) for (let z = nz0; z <= nz1; z++) {
    const t = Math.max(0, Math.min(1, (z - (nz1 - HV.neck - 1)) / (HV.neck + 1))), top = eave + (nape - eave) * t
    for (let x = -nw; x <= nw; x++) {
      const w = Math.abs(x) === nw ? top - 1 : top
      for (let y = S.y0; y <= Math.floor(w); y++) b.put(x, y, z, 'mark', 'body')
      if (w - Math.floor(w) >= 0.5) b.half(x, Math.floor(w) + 0.75, z, [1, 0.5, 1], 'mark', 'body')
    }
  }

  // 지느러미: 뿌리에서 바깥 뒤로 비스듬히 뻗는다. 폭 모양은 종이 정한다(K.finWidth). 너무 가는 끝은 그리지 않는다.
  const flipper = (s, root, [len, angle, width], part) => {
    const ax = Math.cos(angle), az = -Math.sin(angle)
    for (let x = 0; x <= len + 2; x++) for (let z = -len - 2; z <= len; z++) {
      const t = (x * ax + z * az) / len, lat = Math.abs(-x * az + z * ax)
      if (t < 0 || t > 1) continue
      const hw = width * K.finWidth(t)
      if (lat > hw || hw < 0.5) continue
      const cx = s * (root[0] + x), cz = root[1] + z
      b.put(cx, 2, cz, stage !== 'baby' && (r(cx) + cz) % 4 === 0 ? 'mark' : 'body', part)
      if (t < 0.25) b.put(cx, 3, cz, 'body', part)
    }
  }
  // 뒤 지느러미 뿌리는 등딱지 가장자리에 둔다. 안쪽에 두면 아기와 꼬마는 등딱지에 묻혀 뒷다리가 없는 것처럼 보였다(사용자 의견, 2026-11-14).
  // 등딱지는 뒤로 갈수록 좁아지므로 그 자리의 폭(widthAt)에 맞춰야 지느러미가 떨어져 떠 보이지 않는다.
  const bz = -r(S.rz * 0.55)
  const fr = [r(S.rx) - 1, r(S.rz * 0.5)], br = [Math.floor(widthAt(bz)) - 1, bz]
  // 육지 거북의 다리: 등딱지 테 밑에서 바닥까지 내려오는 굵고 짧은 기둥(코끼리 다리). 바깥 면이 등딱지 옆선에 걸쳐 정면에서도 보인다.
  // 발끝에는 밝은 발톱 둘. 다리 위쪽은 구멍 줄까지 올라가 등딱지와 이어져 보인다.
  const legW = land ? D.leg : 0
  const legAt = (z) => [Math.max(1, Math.floor(widthAt(z) + 0.5) - legW + 1), z]
  const lf = legAt(r(S.rz * 0.45)), lb = legAt(-r(S.rz * 0.45))
  const leg = (s, [x0, z0], part, back) => {
    const zs = z0 - Math.floor(legW / 2)
    for (let i = 0; i < legW; i++) for (let j = 0; j < legW; j++) for (let y = 1; y <= S.y0; y++) {
      const corner = legW > 2 && (i === 0 || i === legW - 1) && (j === 0 || j === legW - 1)
      if (corner && y < S.y0 - 1) continue
      b.put(s * (x0 + i), y, zs + j, D.scales && !back && i === legW - 1 && (y + j) % 2 === 0 ? 'mark' : 'body', part, true)
    }
    if (!back) for (const t of legW > 2 ? [0, 1, 2] : [0, 1]) b.half(s * (x0 + t + (legW > 2 ? 0 : 0)), 1, zs + legW - 0.25, [0.6, 0.5, 0.5], 'toe', part)
  }
  const front = pose === 'swim' ? [D.front[0] * K.swim[0], K.swim[1], D.front[2]] : D.front, back = D.back
  // 팔다리와 목이 나오는 구멍: 등딱지 테의 위 한 줄은 처마로 남기고, 그 아래 줄을 파낸다.
  // 파낸 바깥 칸은 비우고 바로 안쪽 칸을 어두운 피부(dark)로 칠해, 위는 테, 아래는 배딱지가 액자처럼 둘러싼 구멍으로 읽히게 한다.
  // 지느러미와 목은 그 어두운 구멍 가운데에서 나온다. 테를 피부색으로만 메운 시안은 테가 얇아 보일 뿐 구멍으로 읽히지 않았다(사용자 의견, 2026-12-13).
  // 잘 때 목 구멍은 팔 구멍만 한 크기로 줄여 남긴다. 머리 폭 그대로 두면 앞 가운데에 가로로 긴 틈이 다문 입처럼 보였고(2026-12-14),
  // 아예 막으면 머리가 들어간 자리가 없어 보였다(사용자 의견, 2026-12-17).
  const armHole = land ? legW * 0.8 + 0.4 : stage === 'baby' ? 1.6 : 2.2
  const neckHole = [0, S.rz, hidden ? armHole : nw + 1.2]
  const holes = land
    ? [[lf[0] + legW / 2, lf[1], legW * 0.8 + 0.4], [lb[0] + legW / 2, lb[1], legW * 0.8 + 0.4], neckHole]
    : [[fr[0] + 0.5, fr[1] + 0.5, stage === 'baby' ? 1.6 : 2.2], [br[0] + 0.5, br[1] + 0.5, stage === 'baby' ? 1.3 : 1.8], neckHole]
  const rim = (x, z) => inShell(x, z) && [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dz]) => !inShell(x + dx, z + dz))
  for (const [k, top] of tops) {
    const [x, z] = k.split(',').map(Number)
    if (!rim(x, z) || !holes.some(([hx, hzz, rad]) => Math.hypot(hx ? Math.abs(x) - hx : x, z - hzz) < rad)) continue
    const rows = Math.max(1, Math.min(2, Math.floor(top) - S.y0))
    const [ix, iz] = [[Math.sign(x), 0], [0, Math.sign(z)]].reduce((a, [dx, dz]) => (!inShell(x + dx, z + dz) ? [x - dx, z - dz] : a), [x, z])
    for (let y = S.y0; y < S.y0 + rows; y++) {
      b.cells.delete(`${x},${y},${z}`)
      if (!rim(ix, iz)) b.put(ix, y, iz, 'dark', 'body', true)
    }
  }
  if (!hidden && land) for (const s of [-1, 1]) {
    leg(s, lf, pose === 'rest' ? (s < 0 ? 'armL' : 'armR') : s < 0 ? 'legFL' : 'legFR', false)
    leg(s, lb, pose === 'rest' ? 'body' : s < 0 ? 'legBL' : 'legBR', true)
  }
  if (!hidden && !land) for (const s of [-1, 1]) {
    flipper(s, fr, front, pose === 'rest' ? (s < 0 ? 'armL' : 'armR') : pose === 'swim' ? (s < 0 ? 'legFL' : 'legFR') : 'body')
    flipper(s, br, back, pose === 'swim' ? (s < 0 ? 'legBL' : 'legBR') : 'body')
  }
  const tz = -Math.ceil(S.rz) - 1
  // 잘 때는 꼬리도 등딱지 안에 넣는다. 꼬리 축은 남겨야 해서 등딱지 안쪽 칸 하나만 꼬리 부위로 둔다.
  if (hidden) b.put(0, S.y0 + 1, tz + 4, 'body', 'tail', true)
  else if (K.tail) K.tail(b, { tz, S, D, stage })
  else { b.put(0, S.y0, tz, 'body', 'tail'); b.half(0, S.y0, tz - 1, [1, 0.7, 1], 'body', 'tail') }
  if (K.extra) K.extra(b, { S, D, stage, tops, inShell, hidden })

  const pivots = {
    body: [0, 0, 0], head: [0, 2 + hy, C.z + hz], tail: [0, S.y0, tz],
    ...(K.extra ? K.extraPivots?.(S, stage) ?? {} : {}),
    ...(land && pose === 'rest' ? { armL: [-(lf[0] + legW / 2), S.y0, lf[1]], armR: [lf[0] + legW / 2, S.y0, lf[1]] } : {}),
    ...(land && pose === 'walk' ? { legFL: [-(lf[0] + legW / 2), S.y0, lf[1]], legFR: [lf[0] + legW / 2, S.y0, lf[1]], legBL: [-(lb[0] + legW / 2), S.y0, lb[1]], legBR: [lb[0] + legW / 2, S.y0, lb[1]] } : {}),
    ...(!land && pose === 'rest' ? { armL: [-(fr[0] + 0.5), 2.5, fr[1] + 0.5], armR: [fr[0] + 0.5, 2.5, fr[1] + 0.5] } : {}),
    ...(!land && pose === 'swim' ? { legFL: [-(fr[0] + 0.5), 2.5, fr[1] + 0.5], legFR: [fr[0] + 0.5, 2.5, fr[1] + 0.5], legBL: [-(br[0] + 0.5), 2.5, br[1] + 0.5], legBR: [br[0] + 0.5, 2.5, br[1] + 0.5] } : {}),
  }
  // 등 위 친구(새, 물고기)가 다닐 길. 길을 고르며 친구 칸을 길의 첫 자리로 옮긴다(buddy.mjs).
  const buddy = K.buddy && !hidden ? buddyPath(b, K.buddy) : null
  return { b, pivots, ...(buddy ? { buddy } : {}) }
}

// build.mjs가 쓰는 항목. 종마다 단계 셋을 만든다. custom이 있으면 공용 걷기와 잠 자세(poses.mjs) 대신 이 자세들을 쓴다.
export function seaTurtleModels(kinds) {
  return kinds.flatMap((K) => ['baby', 'little', 'grown'].map((stage) => {
    const id = `turtle-${stage}-${K.id}`
    const rest = seaTurtle(K, stage, 'rest')
    return {
      id, name: K.name, stage, ...(K.quirk === null ? {} : { quirk: K.quirk ?? 'bubble' }), ...(K.land ? {} : { gait: 'swim' }),
      make: () => ({ b: rest.b }), o: { head: { y0: 2, z0: 0, z1: 0 } },
      custom: {
        pivots: rest.pivots, buddy: rest.buddy,
        poses: [['-walk', K.land ? 'walk' : 'swim', 1.15], ['-sleep', 'sleep', 0.5]].map(([suffix, pose, yaw]) => ({ id: id + suffix, yaw, pose: seaTurtle(K, stage, pose) })),
      },
    }
  }))
}
