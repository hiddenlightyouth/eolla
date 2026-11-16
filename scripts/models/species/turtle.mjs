// 바다거북 종족(대모거북). 사용자 개인 캐릭터라 일반 분양, 문 앞 알, 도감, 상점에는 나오지 않는다(turtle.family.json의 hidden). 디버그 창 관리자 칸에서만 고른다.
// 물에 사는 동물답게 쉴 때는 바닥에 엎드리고, 이동할 때는 바닥에서 떠올라 지느러미를 저으며 헤엄친다(앱 PetScene의 swim 걸음).
// 얼라 규칙(docs/eolla-rules.md)을 따른다: 큰 둥근 머리, 점 눈과 볼, 입 없음. 단계는 크기만 다르지 않고 비율부터 다르다.
// 머리는 평면 없이 둥근 달걀이고, 눈과 볼이 붙는 띠만 평평하며 이마와 턱은 45도로 넘어가 옆에서 볼 때 절벽처럼 잘리지 않는다.
// 색 역할: 피부 body, 배딱지 belly, 판 경계 stripe, 피부 점 mark, 등딱지 carapace, 등딱지 테 rim, 대모 무늬 streak, 이끼 moss와 moss2(어른만, 오래 산 표시).
import { builder } from '../voxel.mjs'

const STAGES = {
  // 아기는 머리가 등딱지만큼 크고 등딱지는 작고 동그란 무늬 없는 돔, 꼬마는 등딱지가 길어지며 무늬가 생기고, 어른은 등딱지가 머리보다 확실히 크고 뒤 가장자리가 톱니(대모거북 어른 표시)다.
  baby: { S: { rx: 4, rz: 4, h: 3 }, E: { rx: 4.0, ry: 3.5, rz: 3.7 }, cy: 4.3, eyeX: 1.15, band: [0.6, 1.2], round: 2.4, front: [4.6, 0.25, 1.6], back: [3.2, 0.7, 1.4], scutes: 'line' },
  little: { S: { rx: 5.5, rz: 6.5, h: 5 }, E: { rx: 4.5, ry: 3.9, rz: 4.1 }, cy: 4.8, eyeX: 1.6, band: [0.8, 1.4], round: 2.0, front: [6.5, 0.28, 1.9], back: [3.8, 0.75, 1.5], scutes: 'few' },
  grown: { S: { rx: 7.5, rz: 8.5, h: 6.5 }, E: { rx: 5.0, ry: 4.3, rz: 4.7 }, cy: 5.3, eyeX: 1.8, band: [0.9, 1.6], round: 1.6, front: [9, 0.3, 2.3], back: [4.8, 0.8, 1.7], scutes: 'all', moss: true, serrate: true },
}
const r = Math.round

// pose: 'rest'(쉬기, 앞 지느러미가 팔 armL/armR), 'swim'(헤엄, 지느러미 넷이 다리 legFL..legBR, 앞 지느러미를 더 펼친다), 'sleep'(머리와 지느러미를 당긴다)
function turtle(stage, pose) {
  const D = STAGES[stage], b = builder()
  const S = { ...D.S, y0: 2 }

  // 등딱지: 눈물 모양 둥근 돔. 어른은 가운데 판 다섯, 양옆 판 넷씩, 가장자리 판. 꼬마는 가운데 셋, 양옆 둘. 아기는 가운데 줄만.
  const widthAt = (z) => S.rx * (z < 0 && stage !== 'baby' ? 1 + z / (S.rz * 2.2) : 1)
  const inShell = (x, z) => Math.hypot(x / (widthAt(z) + 0.5), z / (S.rz + 0.5)) <= 1
  const nv = D.scutes === 'all' ? 5 : 3, nc = D.scutes === 'all' ? 4 : 2
  const scuteOf = (x, z) => {
    const u = x / (widthAt(z) + 0.5), v = (z + S.rz) / (2 * S.rz + 1)
    if (D.scutes !== 'line' && Math.hypot(u, z / (S.rz + 0.5)) > 0.86) return 'm' + Math.floor((Math.atan2(z, x) + Math.PI) / (Math.PI / 7))
    if (Math.abs(u) < 0.26) return 'v' + Math.min(nv - 1, Math.floor(v * nv))
    return 'c' + Math.sign(u) + Math.min(nc - 1, Math.floor(v * nc))
  }
  const border = (x, z) => D.scutes === 'line' ? Math.abs(x) === 1 && Math.abs(z) < S.rz - 1 : [[1, 0], [0, 1]].some(([dx, dz]) => inShell(x + dx, z + dz) && scuteOf(x + dx, z + dz) !== scuteOf(x, z))
  // 대모 무늬: 판 안에 진갈색 물결 줄(아기는 없음)
  // 대모 무늬: 가운데 판에만 은은한 진갈색 물결 줄(아기는 없음). 등딱지 전체에 깔면 위장 무늬처럼 어수선했다(사용자 의견, 2026-11-14).
  const streak = (x, z) => stage !== 'baby' && scuteOf(x, z)[0] === 'v' && ((x + 2 * z) % 5 === 0)
  const tops = new Map()
  for (let x = -Math.ceil(S.rx); x <= Math.ceil(S.rx); x++) for (let z = -Math.ceil(S.rz); z <= Math.ceil(S.rz); z++) {
    if (!inShell(x, z)) continue
    const d = Math.hypot(x / (widthAt(z) + 0.5), z / (S.rz + 0.5))
    // 둥근 돔(지수가 클수록 가장자리가 둥글게 내려간다). 납작한 전처럼 보이지 않게 한다.
    // 꼭대기는 내림으로 잡아 한 칸만 뾰족하게 솟지 않게 한다.
    const top = S.y0 + Math.floor(S.h * Math.pow(Math.max(0, 1 - d * d), 0.75) + 0.25)
    const edge = d > 0.86
    tops.set(`${x},${z}`, top)
    for (let y = S.y0; y <= top; y++) b.put(x, y, z, y !== top && !edge ? 'carapace' : border(x, z) ? 'stripe' : edge ? 'rim' : streak(x, z) ? 'streak' : 'carapace', 'body')
  }
  for (let x = -Math.floor(S.rx) + 1; x <= Math.floor(S.rx) - 1; x++) for (let z = -Math.floor(S.rz) + 1; z <= Math.floor(S.rz) - 1; z++) if (inShell(x, z) && Math.hypot(x / S.rx, z / S.rz) <= 0.92) b.put(x, S.y0 - 1, z, 'belly', 'body')
  // 어른 표시: 등딱지 뒤 가장자리가 톱니 모양(실제 대모거북). 뒤쪽 테에 한 칸 건너 작은 뾰족 끝을 단다.
  if (D.serrate) for (const [k, top] of tops) {
    const [x, z] = k.split(',').map(Number)
    if (z > -2 || inShell(x, z - 1) || ((x % 2) + 2) % 2 !== 0) continue
    b.half(x, S.y0 + 0.25, z - 0.6, [0.9, 0.5, 0.7], 'rim', 'body')
  }
  // 이끼(어른): 등딱지 윗면 군데군데 낮은 이끼 덩어리, 몇 군데는 짧은 이끼 털. 오래 산 거북이 표시(사용자 요청, 2026-11-14).
  if (D.moss) {
    // 등 뒤쪽에 작은 이끼 다발 셋만 둔다(많으면 지저분해 보였다).
    const centers = [[-2, -4], [2, -5], [0, -2]]
    for (const [k, top] of tops) {
      const [x, z] = k.split(',').map(Number)
      const near = Math.min(...centers.map(([cx, cz]) => Math.hypot(x - cx, z - cz)))
      const size = ((x * 7 + z * 13) % 5 + 5) % 5
      if (near >= 1.1 + size * 0.1) continue
      b.half(x, top + 0.6, z, [1, 0.2, 1], (x + z) % 3 === 0 ? 'moss2' : 'moss', 'body')
      if (near < 0.8 && (x + 2 * z) % 3 === 0) b.half(x + 0.15, top + 0.95, z - 0.1, [0.4, 0.5, 0.4], 'moss2', 'body')
    }
  }

  // 머리
  const E = D.E, C = { y: D.cy, z: S.rz + 1.6 }
  // 눈은 얼굴 가운데보다 조금 위(이마가 넓게 비고 눈이 턱 근처에 있으면 처져 보였다).
  const eyeY0 = C.y + 1.0, front0 = C.z + E.rz
  const frontAt = (x, y) => {
    const top = eyeY0 + D.band[0], low = eyeY0 - D.band[1]
    let f = front0
    // 이마는 완만하게 넘어간다(가파르면 계단 층이 져 울퉁불퉁했다).
    if (y > top) f -= 0.7 * (y - top) + 0.12 * (y - top) ** 2
    if (y < low) f -= 1.0 * (low - y)
    // 눈과 볼이 있는 띠는 옆으로도 평평하게 두고 그 바깥만 둥글게 넘긴다. 가운데가 앞으로 나와 있으면 눈 안쪽 절반이 가려져
    // 눈이 괄호처럼 얇게 보이고 가운데에 코 덩어리가 솟아 보였다(2026-11-14 사용자 의견).
    const flat = y >= low - 0.5 && y <= top + 0.5 ? D.eyeX + 1 : 0
    const ax = Math.max(0, Math.abs(x) - flat)
    return f - D.round * (ax / E.rx) ** 2
  }
  // 머리 바닥은 y = 2에서 평평하게 자른다(맨 아래 한 줄이 가운데만 남으면 혀처럼 보였다).
  const inHead = (x, y, z) => y >= 2 && (x / E.rx) ** 2 + ((y - C.y) / E.ry) ** 2 <= 1 && z <= frontAt(x, y) && (z >= C.z || ((z - C.z) / E.rz) ** 2 + (x / E.rx) ** 2 + ((y - C.y) / E.ry) ** 2 <= 1)
  const X = Math.ceil(E.rx) + 1, Y1 = Math.ceil(C.y + E.ry) + 1, Z0 = Math.floor(C.z - E.rz) - 1, Z1 = Math.ceil(front0) + 1
  // 잘 때는 머리를 등딱지 쪽으로 두 칸 당기고 한 칸 낮춘다.
  const hz = pose === 'sleep' ? -2 : 0, hy = pose === 'sleep' ? -1 : 0
  const headPut = (x, y, z, slot) => b.put(x, y + hy, z + hz, slot, 'head')
  const headHalf = (x, y, z, s, slot, part = 'head') => b.half(x, y + hy, z + hz, s, slot, part)
  for (let x = -X; x <= X; x++) for (let y = 2; y <= Y1; y++) for (let z = Z0; z <= Z1; z++) {
    if (!inHead(x, y, z)) continue
    if (pose === 'sleep' && y + hy < 2) continue
    const spot = stage !== 'baby' && y >= C.y + 2.5 && z < C.z + 2 && (x * 7 + y * 3 + z * 5) % 11 === 0
    headPut(x, y, z, spot ? 'mark' : 'body')
  }
  // 얼굴 비탈의 계단 안쪽 모서리를 반 칸 블록으로 메운다(얼굴 쪽만, 눈 띠는 피한다).
  for (let x = -X; x <= X; x++) for (let y = 3; y <= Y1; y++) for (let z = Z0; z <= Z1; z++) {
    if (z <= C.z || inHead(x, y, z) || !inHead(x, y, z - 1) || !inHead(x, y - 1, z) || (y > eyeY0 - 2.5 && y < eyeY0 + 2)) continue
    headHalf(x, y - 0.25, z - 0.25, [1, 0.5, 0.5], 'body')
  }
  const faceZ = (x, y) => { const cx = r(x), cy = r(y); let z = Z1; while (z > Z0 && !inHead(cx, cy, z)) z--; return z + 0.5 }
  for (const s of [-1, 1]) {
    headHalf(s * D.eyeX, eyeY0, faceZ(s * D.eyeX, eyeY0) + 0.03, [1, 1.5, 0.06], 'eye')
    const cx = s * (D.eyeX + 1), cy = eyeY0 - 1.05
    headHalf(cx, cy, faceZ(cx, cy) + 0.03, [1.5, 0.7, 0.06], 'cheek', 'cheek')
  }
  if (stage !== 'baby') for (let x = -1; x <= 1; x++) headHalf(x, C.y - 1.6, faceZ(x, C.y - 1.6) + 0.25, [1, 1, 0.5], 'body')
  // 목: 굵고 짧게 등딱지 아래로 들어간다(몸 부위라 고개를 돌려도 움직이지 않는다).
  const nw = Math.max(2, r(E.rx * 0.6))
  for (let x = -nw; x <= nw; x++) for (let y = 2; y <= r(C.y - 0.3) + hy; y++) for (let z = r(S.rz) - 3; z <= r(S.rz) - 1 + hz; z++) b.put(x, y, z, 'body', 'body')

  // 지느러미: 노 모양. 뿌리에서 바깥 뒤로 비스듬히 뻗고, 가운데가 넓고 끝이 가늘다. 너무 가는 끝은 그리지 않는다.
  const flipper = (s, root, [len, angle, width], part) => {
    const ax = Math.cos(angle), az = -Math.sin(angle)
    for (let x = 0; x <= len + 2; x++) for (let z = -len - 2; z <= len; z++) {
      const t = (x * ax + z * az) / len, lat = Math.abs(-x * az + z * ax)
      if (t < 0 || t > 1) continue
      const hw = width * Math.pow(Math.sin(Math.PI * Math.min(1, t * 1.15 + 0.08)), 0.7)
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
  const front = pose === 'swim' ? [D.front[0], 0.12, D.front[2]] : pose === 'sleep' ? [D.front[0] * 0.6, 0.9, D.front[2] * 0.8] : D.front
  const back = pose === 'sleep' ? [D.back[0] * 0.7, 1.1, D.back[2]] : D.back
  for (const s of [-1, 1]) {
    flipper(s, fr, front, pose === 'rest' ? (s < 0 ? 'armL' : 'armR') : pose === 'swim' ? (s < 0 ? 'legFL' : 'legFR') : 'body')
    flipper(s, br, back, pose === 'swim' ? (s < 0 ? 'legBL' : 'legBR') : 'body')
  }
  const tz = -Math.ceil(S.rz) - 1
  b.put(0, 2, tz, 'body', 'tail'); b.half(0, 2, tz - 1, [1, 0.7, 1], 'body', 'tail')

  const pivots = {
    body: [0, 0, 0], head: [0, 2 + hy, C.z + hz], tail: [0, 2, tz],
    ...(pose === 'rest' ? { armL: [-(fr[0] + 0.5), 2.5, fr[1] + 0.5], armR: [fr[0] + 0.5, 2.5, fr[1] + 0.5] } : {}),
    ...(pose === 'swim' ? { legFL: [-(fr[0] + 0.5), 2.5, fr[1] + 0.5], legFR: [fr[0] + 0.5, 2.5, fr[1] + 0.5], legBL: [-(br[0] + 0.5), 2.5, br[1] + 0.5], legBR: [br[0] + 0.5, 2.5, br[1] + 0.5] } : {}),
  }
  return { b, pivots }
}

// build.mjs가 쓰는 항목. custom이 있으면 공용 걷기와 잠 자세(poses.mjs) 대신 이 자세들을 쓴다.
export const turtle_ = ['baby', 'little', 'grown'].map((stage) => {
  const id = `turtle-${stage}-hawksbill`
  const rest = turtle(stage, 'rest')
  return {
    id, name: '대모거북', stage, quirk: 'bubble', gait: 'swim',
    make: () => ({ b: rest.b }), o: { head: { y0: 2, z0: 0, z1: 0 } },
    custom: {
      pivots: rest.pivots,
      poses: [['-walk', 'swim', 1.15], ['-sleep', 'sleep', 0.5]].map(([suffix, pose, yaw]) => ({ id: id + suffix, yaw, pose: turtle(stage, pose) })),
    },
  }
})
export { turtle_ as turtle }
