// 앉은 모델에서 다른 자세를 만든다. build.mjs가 종족 모델마다 부른다.
import { builder } from './voxel.mjs'
import { tailLine, roundTail, feet, paw } from './shapes.mjs'

// 원칙(인수인계): 자세가 바뀌어도 크기와 비율은 그대로다. 그래서 머리와 머리 장식은 앉은 모델의 블록을 그대로 옮기고,
// 몸통, 다리, 꼬리만 머리 크기에 비례해 새로 쌓는다. 종족과 종에 상관없이 같은 함수를 쓴다.

export const HEAD_PARTS = new Set(['head', 'cheek', 'frill', 'dewlap', 'beard'])

// 걷는 도마뱀 머리(walkPose): 앉은 머리에서 가운데 앞뒤 한 겹을 빼고, 위 뒤 모서리를 세 칸 계단으로 깎는다.
// 앉은 머리를 그대로 옮기면 비스듬히 걸을 때 몸 앞에 큰 상자가 얹힌 듯 보였다(2026-12-03, FB-16 사용자 점검).
// 높이는 깎지 않는다. 눈 위 한 줄을 빼 봤더니 눈이 머리 위에 붙어 보였다. 배율로 줄이면 머리 블록만 작아지고 걷기를 시작할 때 머리가 줄어든다.
// 머리 위 장식(게코 볏과 가시)은 깎인 만큼 내려 머리에 붙이고, 깎인 등 줄무늬는 남은 맨 윗칸에 다시 칠한다. 목도리는 그대로 둔다.
function trimWalkHead(cells) {
  const unit = (c) => c.part === 'head' && c.s.every((v) => v === 1)
  const zs = cells.filter(unit).map((c) => c.z)
  const mid = Math.round((Math.max(...zs) + Math.min(...zs)) / 2)
  cells = cells.flatMap((c) => (c.part === 'frill' ? [c] : unit(c) && c.z === mid ? [] : [{ ...c, z: c.z > mid ? c.z - 1 : c.z }]))
  const box = cells.filter(unit)
  const top = Math.max(...box.map((c) => c.y)), fz = Math.max(...box.map((c) => c.z)), bz = Math.min(...box.map((c) => c.z))
  const xs = box.map((c) => c.x), x0 = Math.min(...xs), x1 = Math.max(...xs)
  const cut = (c) => c.y - top >= -2 && c.z - bz <= 2 && (c.y - top + 3) + (3 - (c.z - bz)) >= 5
  const kept = box.filter((c) => !cut(c))
  const colTop = (list, x, z) => Math.max(-Infinity, ...list.filter((c) => c.x === x && c.z === z).map((c) => c.y))
  const stripe = new Set(box.filter((c) => cut(c) && c.slot === 'stripe' && c.z < fz - 1).map((c) => `${c.x},${c.z}`))
  return cells.flatMap((c) => {
    if (unit(c)) {
      if (cut(c)) return []
      return [stripe.has(`${c.x},${c.z}`) && c.y === colTop(kept, c.x, c.z) ? { ...c, slot: 'stripe' } : c]
    }
    if (c.part !== 'head' || c.slot === 'eye' || c.y < top - 0.5) return [c]
    const x = Math.max(x0, Math.min(x1, Math.round(c.x))), z = Math.max(bz, Math.min(fz, Math.round(c.z)))
    const drop = colTop(box, x, z) - colTop(kept, x, z)
    return [drop > 0 && Number.isFinite(drop) ? { ...c, y: c.y - drop } : c]
  })
}

export function partBounds(cells, part) {
  const list = cells.filter((c) => (c.part ?? 'body') === part)
  const lo = (k) => Math.min(...list.map((c) => [c.x, c.y, c.z][k] - c.s[k] / 2))
  const hi = (k) => Math.max(...list.map((c) => [c.x, c.y, c.z][k] + c.s[k] / 2))
  return { x0: lo(0), x1: hi(0), y0: lo(1), y1: hi(1), z0: lo(2), z1: hi(2) }
}

// 네 발로 걷는 자세. 원본 볏도마뱀붙이 걷기 모델의 비율(머리 높이 10에 몸통 높이 5, 길이 11, 다리 3)을 따른다.
// 머리는 앞(+z)을 보고, 몸통은 머리 뒤로 눕고, 다리 넷(legFL, legFR, legBL, legBR)은 엉덩이와 어깨를 축으로 흔든다.
export function walkPose(sp, sit, hold = false) {
  const o = sp.o
  const sitCells = [...sit.b.cells.values(), ...sit.b.extras]
  // 머리 크기는 가운데 한 줄(x = 0)에 솟은 볏을 빼고 잰다. 이구아나처럼 등 볏이 머리 부위에 붙은 종에서 머리가 떠 보이지 않게 한다.
  // 털 구름(c.fluff, mammal.mjs)도 빼고 잰다.
  const H = partBounds(sitCells.filter((c) => Math.abs(c.x) > 0.5 && !c.fluff), 'head')
  const headH = H.y1 - H.y0, headW = H.x1 - H.x0
  let legH = o.shortLegs ? 1 : Math.max(2, Math.round(headH * 0.3))
  let bodyH = Math.max(3, Math.round(headH * 0.5))
  // 길이는 머리 높이 기준이다. 머리 깊이로 재면 주둥이가 긴 성체(이구아나, 코모도)의 몸통이 지나치게 길어진다.
  let bodyLen = Math.max(6, Math.round(headH * 1.1))
  let half = Math.max(2, Math.round(headW * 0.32))
  // 앉은 모델의 몸통(엉덩이와 발 위)이 더 크면 그 크기를 따른다. 성체는 앉은 몸통이 훨씬 커서,
  // 머리 비율로만 만들면 걸을 때 몸이 홀쭉해져 다른 동물처럼 보였다(사용자 의견, 2026-11-12).
  const torso = sitCells.filter((c) => (c.part ?? 'body') === 'body' && c.y > 2.6 && !c.fluff)
  if (torso.length) {
    const T = partBounds(torso, 'body')
    half = Math.max(half, Math.floor((T.x1 - T.x0 - 1) / 2))
    bodyH = Math.max(bodyH, Math.round((T.z1 - T.z0) * 0.65))
    bodyLen = Math.max(bodyLen, Math.round(T.y1 * 0.9))
  }
  // 네 발 포유류(고양이, 강아지)는 걸을 때도 앉았을 때의 귀여운 비율을 지킨다(docs/eolla-rules.md 3절).
  // 앉은 몸통 크기를 따르면 몸이 머리의 1.5배로 길고 납작해져 판자처럼 보였다(사용자 의견, 2026-11-14).
  // 몸통 길이는 단계별로 정하고, 높이를 두어 콩 모양으로 만든다. 긴 몸이 특징인 품종만 두 칸 더 길다.
  // 머리 길이쯤이던 몸통(6, 7, 9칸)은 비스듬히 걸을 때 세로로 길고 가로로 짧은 상자처럼 보여 길고 낮게 바꿨다(2026-12-01, EOLLA-212).
  const mammal = !!o.paws
  // 고양이와 강아지가 걸을 때(들림 제외)는 머리를 한 칸 들고, 아기와 꼬마는 다리를 한 칸 늘리고, 꼬리를 품종 꼬리(walkTail)로 바꾼다.
  // 머리가 가슴 높이에 묻히고 다리가 짧으며 꼬리가 기둥처럼 서 있어 기어가는 도마뱀처럼 보였다(FB-17).
  const tune = mammal && !hold
  if (mammal) {
    bodyLen = ({ baby: 9, little: 9, grown: 12 }[sp.stage] ?? 12) + (o.shortLegs || o.longBody ? 2 : 0)
    // 높이와 폭도 머리에 맞춘다. 앉은 몸통이 넓은 품종(웰시코기)은 그대로 따르면 머리보다 큰 상자가 됐다.
    // 꼬마는 한 칸 더 도톰하다. 큰 머리 밑에 얇게 깔려 보였다(2026-11-14). 아기는 세로로 길어 보여 어른과 같게 했다(2026-12-01).
    bodyH = Math.round(headH * 0.65) + (sp.stage === 'little' ? 1 : 0)
    // 폭은 머리 폭의 0.42배까지. 0.32배로 좁혀 봤더니 비스듬히(66도) 걷는 모습에서 몸이 얇은 판처럼 보였다(2026-11-16 사용자 의견).
    // 사다리 타듯 오를 때만 앱이 몸통을 좁힌다(PetScene climbing).
    half = Math.min(half, Math.round(headW * 0.42))
    // 어른은 다리를 한 칸 길게 해 몸이 바닥에 깔려 보이지 않게 한다(짧은 다리 품종은 그대로).
    if (sp.stage === 'grown' && !o.shortLegs) legH += 1
    if (tune && sp.stage !== 'grown' && !o.shortLegs) legH += 1
  }
  // 걷는 도마뱀(flat)은 몸을 머리 높이의 0.55배로 낮고 길게, 다리를 0.6배로 짧게 해 배가 바닥에 가깝다.
  // 고양이와 같은 높은 몸(0.7배)은 네 발 짐승처럼 보였고, 0.4배에 옆으로 벌린 다리는 머리만 커 보여 그 중간으로 정했다(2026-12-03, FB-16 사용자 점검).
  const flat = !mammal && !hold
  if (flat) {
    bodyH = Math.max(3, Math.round(headH * 0.55)); bodyLen = Math.max(bodyLen, Math.round(headH * 1.6))
    legH = Math.max(1, Math.round(legH * 0.6)); half = Math.max(half, Math.round(headW * 0.35))
  }
  // 들림 자세(hold): 걷기 몸을 세워 매달면 몸이 앉은 키의 1.5배로 늘어나 상자처럼 보였다(2026-11-22, 디자인 점검).
  // 들림 몸통은 걷기 몸이 아니라 머리 폭에서 정한다. 걷기 길이에 비율을 곱하던 때는 걷기를 다듬을 때마다
  // 들림이 따라 바뀌어, 0.4배 폭에서 몸통이 머리만큼 넓고 세로보다 가로가 긴 짧은 몸이 됐다(2026-12-03, FB-16).
  // 폭은 머리 폭의 0.3배(반폭)로 어깨선이 보이게, 길이는 그 폭의 1.2배로 늘 세로가 길게, 두께는 폭을 넘지 않게 한다.
  // 긴 몸이 특징인 품종(메인쿤, 웰시코기)만 한 칸 더 길다. 1.35배는 메인쿤과 어른이 늘어져 보였다.
  // 폭은 처진 귀(무늬 칸)를 뺀 머리 폭으로 잰다. 귀까지 재면 푸들 몸통이 상자처럼 넓었다(2026-12-03, FB-16).
  // 도마뱀도 같다. 걷기 몸의 0.7배와 반폭 0.4배로 두었더니 고양이처럼 몸통이 머리만큼 넓고 가로가 길었다(2026-12-03, FB-16).
  if (hold) {
    const skull = partBounds(sitCells.filter((c) => Math.abs(c.x) > 0.5 && !c.fluff && c.slot !== 'mark'), 'head')
    half = Math.max(2, Math.round((skull.x1 - skull.x0) * 0.3))
    bodyLen = Math.round((2 * half + 1) * 1.2) + (o.shortLegs || o.longBody ? 1 : 0)
    bodyH = Math.min(bodyH, 2 * half)
  }
  const y0 = legH, y1 = legH + bodyH - 1
  const z1 = 1, z0 = z1 - bodyLen + 1
  const b = builder()

  // 머리와 장식: 몸통 앞 끝 위로 올린다(원본처럼 머리 아래가 등보다 조금 낮다). 머리 뒤쪽이 몸통 앞부분과 겹쳐 목이 끊겨 보이지 않는다.
  // 포유류는 머리를 한 칸 낮춰 턱이 가슴 높이에 온다. 머리 바닥이 등 높이에 걸치면 몸 위에 얹힌 상자처럼 보였다(2026-11-14).
  // 걷는 도마뱀은 머리 바닥을 배와 등 사이 가운데쯤에 둔다. 낮은 몸 위에 얹으면 머리가 떠 보였다(2026-12-03, FB-16).
  const dy = flat ? Math.round((y1 + y0 - 1) / 2 - H.y0) : Math.round(y1 - 1 - H.y0) - (mammal ? 2 : 0) + (tune ? 1 : 0)
  // 포유류와 걷는 도마뱀은 머리를 한 칸 더 뒤로 놓아 몸통과 겹친다. 앞 끝에 걸쳐만 있으면 뒤에서 볼 때 목이 끊겨 보였다(2026-11-14).
  const dz = Math.round(z1 - 1 - H.z0) - (mammal || flat ? 1 : 0)
  const headCells = sitCells.filter((c) => HEAD_PARTS.has(c.part ?? 'body'))
  for (const c of flat ? trimWalkHead(headCells) : headCells) {
    // 들림은 턱 아래로 드리운 털 구름(갈기, 목털)을 뺀다. 바로 밑에서 몸통이 시작돼 가로줄만 남아 이나 웃는 입처럼 보였다(2026-12-03, FB-16).
    if (hold && mammal && c.fluff && c.y < H.y0) continue
    // 걸을 때는 갈기 아래 끝의 털끝(반 칸 블록)만 뺀다. 가슴 앞으로 막대 둘이 튀어나와 보였다(EOLLA-354).
    if (tune && c.fluff && c.s[2] !== 1 && c.y < H.y0) continue
    b.extras.push({ ...c, x: c.x, y: c.y + dy, z: c.z + dz, s: [...c.s] })
  }

  // 몸통: 배는 밝게, 등 가운데에 줄무늬.
  // 포유류는 어깨(앞쪽)를 머리 폭에 맞춰 넓혔다가 엉덩이로 갈수록 좁힌다. 머리가 몸보다 넓으면 뒤에서 볼 때 머리 아래가 선반처럼 튀어나와 잘려 보였다(2026-11-14).
  // 옆 모서리와 엉덩이 쪽 끝의 위 모서리를 깎아 둥글게 하고, 머리가 붙는 어깨 쪽 끝은 깎지 않는다.
  // 걷는 도마뱀도 같다(어깨, 모서리, 가슴, 목 비탈). 포유류에만 넣었더니 도마뱀은 머리가 몸 위에 얹힌 상자처럼 끊겨 보였다(2026-12-03, FB-16).
  const shoulder = mammal && !hold || flat ? Math.max(half, Math.min(half + 2, Math.round((H.x1 - H.x0) / 2 - 0.5))) : half
  const widthAt = (z) => {
    const t = (z - z0) / Math.max(1, z1 - z0)
    if (shoulder === half) return flat && t < 0.2 && half > 2 ? half - 1 : half
    return t >= 0.6 ? shoulder : t >= 0.35 ? Math.round((shoulder + half) / 2) : half
  }
  for (let z = z0; z <= z1; z++) {
    const w = widthAt(z)
    for (let x = -w; x <= w; x++)
      for (let y = y0; y <= y1; y++) {
        const side = Math.abs(x) === w, end = z === z0
        const tz = (z - z0) / Math.max(1, z1 - z0)
        // 걷는 도마뱀 등은 가운데가 솟고 엉덩이 쪽이 한 칸 낮다.
        if (flat && y === y1 && tz < 0.3 && bodyH >= 4) continue
        if ((mammal || flat) && (end && side || (y === y1 || y === y0) && side || y === y1 && end && Math.abs(x) >= w - 1 || bodyH >= 5 && y === y1 - 1 && end && Math.abs(x) >= w - 1)) continue
        // 품종 무늬(o.walkPaint, 종족 파일): 앉은 몸통의 줄무늬, 얼룩, 흰 엉덩이를 걷는 몸통에도 이어 칠한다. 포유류는 가슴 앞을 밝게 한다.
        // 들림 자세는 세웠을 때 배 전체가 큰 흰 판으로 보여, 가슴 쪽 세 줄만 밝게 칠한다.
        // 턱 바로 아래 한 줄은 몸색으로 남긴다. 밝은 주둥이와 가슴이 붙어 얼굴과 몸이 한 덩어리로 보였다(2026-11-22, 사용자 점검).
        const belly = y === y0 && (!hold || (z >= z1 - 3 && z <= z1 - 1))
        // 걷는 도마뱀은 배 옆 아랫줄을 밝게 하고, 등에 앉은 몸과 같은 무늬(가운데 점선, 양옆 점)를 놓는다. 무늬 없이 한 색 덩어리로 보였다.
        const lowSide = flat && side && tz >= 0.25 && y === y0 + 1
        const ridge = flat && tz < 0.3 ? y1 - 1 : y1
        const spine = flat && ((y === ridge && x === 0 && (z - z0) % 2 === 0) || (side && y === ridge - 1 && (z - z0) % 3 === 1) || (y === ridge && Math.abs(x) === w - 1 && (z - z0) % 3 === 2))
        const base = belly || lowSide ? 'belly' : spine ? 'stripe' : flat && x === 0 && y === y1 ? 'body' : x === 0 && y === y1 ? 'stripe' : (mammal || flat) && z === z1 && y < y1 - 1 && Math.abs(x) <= w - 2 ? 'belly' : 'body'
        b.put(x, y, z, (base === 'body' && o.walkPaint?.(x, y, z, { half: w, y0, y1, z0, z1, hold })) || base, 'body')
      }
  }

  // 목(포유류와 걷는 도마뱀): 머리 뒤통수에서 등으로 계단처럼 내려오는 비탈. 뒤통수 바로 뒤는 등보다 세 칸 높고, 뒤로 한 칸씩 낮아진다.
  // 등이 머리 높이의 3분의 1쯤이라 뒤에서 보면 뒤통수가 벽처럼 서서 잘려 보였다(2026-11-14 사용자 의견).
  if (mammal && !hold || flat) {
    const back = Math.round(H.z0 + dz)
    for (let i = 1; i <= 2; i++) {
      const z = back - i, w = widthAt(z) - 1
      if (z <= z0) break
      for (let x = -w; x <= w; x++) for (let y = y1 + 1; y <= y1 + 3 - i; y++) {
        // 비탈 위 바깥 모서리는 깎아 둥글게 한다.
        if (y === y1 + 3 - i && Math.abs(x) === w && w > 1) continue
        b.put(x, y, z, x === 0 && y === y1 + 3 - i ? 'stripe' : 'body', 'body')
      }
    }
  }

  // 다리 넷과 발. 앞다리는 몸통 앞쪽, 뒷다리는 뒤쪽 모서리에 둔다.
  // 들림은 앞다리를 한 칸 뒤(세우면 아래)에 둔다. 턱 옆에 붙으면 얼굴 윤곽을 가렸다.
  const front = hold ? z1 - 2 : z1 - 1
  const legs = { legFL: [-1, front], legFR: [1, front], legBL: [-1, z0 + 1], legBR: [1, z0 + 1] }
  // 걷는 도마뱀은 다리를 몸 옆면에 붙여 조금 벌린다. 몸 밑에 곧게 세우면 네 발 짐승처럼 보였다(2026-12-03, FB-16).
  for (const [part, [s, lz]] of Object.entries(legs)) {
    if (flat) {
      const w = widthAt(lz)
      for (let dzz = 0; dzz < 2; dzz++) for (let y = 0; y <= y0 + 1; y++) for (let x = w; x <= w + 1; x++) b.put(s * x, y, lz - 1 + dzz, 'body', part)
      feet(b, s * (w + 0.5), lz + 0.5, s, o.pads, part)
      continue
    }
    for (let y = 0; y < y0 + 1; y++) for (let dx = 0; dx < 2; dx++) for (let dzz = 0; dzz < 2; dzz++) b.put(s * (half - 1 + dx), y, lz - 1 + dzz, 'body', part)
    ;(o.paws ? paw : feet)(b, s * (half - 0.5), lz + 0.5, s, o.pads, part)
  }

  // 예전 꼬리. 들림 자세, 도마뱀, 품종 꼬리가 없는 종은 이 꼬리를 쓰고, 품종 꼬리는 이 꼬리의 뒤 끝을 넘지 않는다.
  const legacyTail = (b) => {
    // 꼬리(잡아따 도마뱀의 꼬리를 따름): 몸통 뒤로 뻗었다가 솟아올라 끝이 앞으로 살짝 말린다.
    // 예전에는 전갈 꼬리처럼 보일까 봐 끝을 꺾지 않았는데, 짧고 밋밋하다는 사용자 의견으로 2026-11-12에 바꿨다. 끝을 등 높이보다 조금만 앞으로 말아 전갈처럼 머리 위로 넘어오지 않게 한다.
    // 포유류 꼬리는 30%쯤 짧고 몸 가까이 선다. 꼬리가 뒤로 길게 뻗으면 걷는 몸 전체가 길쭉해 보였다(2026-11-14).
    const back = Math.min(bodyLen * 0.75, headH) * (mammal ? 0.55 : 1.15)
    // 포유류 꼬리 끝은 등 위로 세 칸까지만 솟는다. 머리 위로 솟으면 안테나처럼 보였고, 머리 아래 끝에 맞추면 몸 뒤에 숨었다(2026-11-22).
    const top = mammal ? y1 + 3 : y1 + 0.5
    const w = mammal ? [2, 2] : (o.tailW ?? [2, 1])
    // 품종 꼬리(tailKind): 'stub'은 엉덩이에 작은 털 뭉치만, 'puff'는 등 위 털 뭉치, 'fan'은 등에 얹은 넓은 부채, 'curl'은 등 위로 동그랗게 말리고, 'pom'은 짧게 서서 끝에 방울이 달린다.
    // 들린 웰시코기 엉덩이 털은 등 쪽에 붙인다. 걷기 자리에 두면 세웠을 때 다리 사이로 조각이 비어져 나왔다(EOLLA-354).
    if (o.tailKind === 'stub') for (const s of [-1, 1]) b.half(s * 1, hold ? y1 : y0 + 1.5, hold ? z0 + 1.2 : z0 - 0.5, [2, hold ? 1.2 : 2.2, hold ? 2.2 : 1.2], 'belly', 'tail')
    // 들린 누렁이, 흰둥이, 점박이, 포메라니안은 꼬리를 등에 붙여 몸 뒤로 숨긴다. 걷기 꼬리를 그대로 세우면 다리 사이로 찢어진 조각처럼 보였고,
    // 고양이처럼 옆으로 늘어뜨리면 짧은 꼬리가 뒷다리와 겹쳐 신발처럼 보였다(EOLLA-354).
    else if (hold && (o.tailKind === 'dog' || o.tailKind === 'fan')) tailLine(b, [[0, y1, z0 + 1], [0, y1 + 1, z0 + 2.5], [0, y1 + 1, z0 + 4]], 2, 2, (t) => (t > 0.75 ? 'belly' : 'body'))
    else if (o.tailKind === 'dog') {
      // 강아지 기본 꼬리: 엉덩이에서 뒤 위로 짧게 솟아 끝이 살짝 앞으로 휜다(고양이처럼 길게 S자로 솟지 않는다).
      const L = Math.max(3, Math.round(headH * 0.5))
      tailLine(b, [[0, y1 - 0.5, z0], [0, y1 + L * 0.5, z0 - L * 0.45], [0, y1 + L * 0.95, z0 - L * 0.5], [0, y1 + L * 1.1, z0 - L * 0.3]], 2, 2, (t) => (t > 0.75 ? 'belly' : 'body'))
    } else if (o.tailKind === 'puff') {
      // 비숑: 잘 때와 같은 둥근 솜뭉치. 블록 하나로 두니 네모난 상자를 얹은 것 같았다(EOLLA-354).
      // 뒤 끝이 몸통 뒤 끝을 넘지 않게 앞으로 당겨 둔다(바탕화면 크기를 걷는 몸 길이로 정한다).
      const r = { baby: 1.3, little: 1.5 }[sp.stage] ?? 1.75, y = y1 + 2, z = z0 + 2 // 중심을 칸에 맞춰야 고르게 둥글다
      roundTail(b, [[0, y, z], [0, y, z + 0.01]], () => r, () => 'mark')
    }
    else if (o.tailKind === 'fan') tailLine(b, [[0, y1 - 1, z0], [0, y1 + 1.5, z0 - 1], [0, y1 + 2.5, z0 + 1], [0, y1 + 2, z0 + 3]], 4, 4, (t) => (t > 0.5 ? 'stripe' : 'body'))
    else if (o.tailKind === 'curl') tailLine(b, [[0, y1 - 1, z0], [0, y1 + 1, z0 - 1], [0, y1 + 2.5, z0 + 0.5], [0, y1 + 2, z0 + 2.5], [0, y1 + 1, z0 + 3]], 2, 2, (t) => (t > 0.6 ? 'belly' : 'body'))
    else if (o.tailKind === 'pom') {
      tailLine(b, [[0, y1 - 1, z0], [0, y1 + 1, z0 - 1], [0, y1 + 3, z0 - 1.5]], 1, 1, () => 'body')
      b.half(0, y1 + 4, z0 - 1.6, [2.4, 2.4, 2.4], 'mark', 'tail')
    } else
    {
      // 도마뱀은 뒤로 낮게 끌고, 고양이는 엉덩이에서 비스듬히 올라 머리 아래 높이에서 끝만 살짝 만다(물음표 모양).
      // 들린 고양이와 도마뱀은 꼬리를 엉덩이에서 아래로 곧게 늘어뜨린다. 보는 쪽 옆구리로 비켜 걸어 몸과 다리에 가리지 않게 한다. 걷기 꼬리를 세우면 다리 사이 앞으로 나와 다리나 신발처럼 보였다(2026-12-03, FB-16).
      // 도마뱀 꼬리는 고양이보다 길게 늘어뜨린다(머리 높이만큼).
      const hang = Math.max(3, Math.round(headH * (mammal ? 0.6 : 1)))
      const path = hold
        ? [[1 - half, y1 - 1, z0], [-half, y1 - 0.5, z0 - hang * 0.5], [-half, y1, z0 - hang]]
        : mammal
        ? [[0, y0 + 1, z0], [0, y0 + 1.5, z0 - back * 0.45], [0, (y0 + top) / 2, z0 - back * 0.8], [0, top, z0 - back * 0.85], [0, top + 0.6, z0 - back * 0.6]]
        : [[0, y0 + 1, z0], [0, y0 + 0.8, z0 - back * 0.4], [0, y0 + 1.2, z0 - back * 0.75], [0, y0 + 2, z0 - back]]
      // 짧게 늘어뜨린 들림 꼬리는 끝 칸이 먼저 놓인 칸에 가려 치즈 고양이의 밝은 끝이 사라졌다. 마지막 한 칸 길이는 끝 색으로 칠한다(EOLLA-384).
      const tip = hold && o.tailTipPaint?.(1)
      tailLine(b, path, o.tailKind === 'bushy' ? 3 : w[0], o.tailKind === 'bushy' ? 2 : w[1], tip ? (t, top) => (t > 1 - 1 / hang ? tip : o.tailLinePaint(t, top)) : o.tailLinePaint)
    }
  }

  // 품종 꼬리(FB-17). 둥근 관 모양으로 만들고, 뒤 끝은 예전 꼬리의 뒤 끝을 넘지 않게 앞으로 당긴다.
  // 앱은 걷는 몸 길이로 카메라 배율을 정하므로(PetSceneController.viewScale), 꼬리가 뒤로 길어지면 앉은 모습까지 작아 보인다.
  const kind = o.walkTail ?? DOG_TAILS[o.tailKind]
  if (tune && kind) {
    const old = builder(), nb = builder()
    legacyTail(old)
    breedTail(nb, kind, sp.stage, { y1, z0, reach: Math.min(bodyLen * 0.75, headH) * 0.55, paint: o.tailLinePaint })
    // 앱은 칸 가운데(반 칸 블록 포함)로 길이를 측정한다. 온 칸을 정수만큼 당기고, 그래도 예전 끝보다 뒤에 남는 반 칸 블록은 뺀다.
    const rear = Math.min(...[...old.cells.values(), ...old.extras].map((c) => c.z))
    const pull = Math.max(0, Math.ceil(rear - Math.min(...[...nb.cells.values()].map((c) => c.z)) - 1e-6))
    for (const c of nb.cells.values()) b.put(c.x, c.y, c.z + pull, c.slot, c.part)
    for (const c of nb.extras) if (c.z + pull >= rear - 1e-6) b.extras.push({ ...c, z: c.z + pull })
  } else legacyTail(b)

  const legPivots = Object.fromEntries(Object.entries(legs).map(([part, [s, lz]]) => [part, flat ? [s * (widthAt(lz) + 0.5), y0 + 1, lz] : [s * (half - 0.5), y0, lz]]))
  const shift = (p) => [p[0], p[1] + dy, p[2] + dz]
  // 옆으로 늘어뜨린 들림 꼬리는 뿌리를 축으로 흔든다. 가운데 축이면 버둥거릴 때 뿌리가 엉덩이에서 떨어졌다.
  const hangs = hold && !['stub', 'dog', 'puff', 'fan', 'curl', 'pom'].includes(o.tailKind)
  return { b, legPivots, shift, tailPivot: hangs ? [1 - half, y1 - 1, z0] : [0, y0 + 1, z0] }
}

// 푹 잘 때의 자세. 원본 볏도마뱀붙이 잠 모델(references/pet/geckoScene.ts)의 구성을 머리 크기에 비례해 따른다.
// 머리는 왼쪽에 바닥에 내려놓고, 오른쪽 뒤에 둥글게 만 몸 언덕, 턱 옆에 접은 앞발 둘,
// 꼬리는 몸 뒤에서 나와 오른쪽을 돌아 몸 앞을 낮게 감싸고 코끝에서 살짝 말려 올라가 C자로 닫힌다.
// 머리와 머리 장식은 앉은 모델의 블록을 그대로 옮긴다(크기 그대로). 몸 언덕에는 등 가운데 줄무늬만 둔다(무늬가 많으면 얼룩덜룩해 보임).
// 주둥이 폭의 절반(EOLLA-34). 머리를 바닥에 내려놓으면 턱 밑면이 얼굴 폭 전체에 걸친 하얀 줄로 드러나 입처럼 읽힌다.
// 가운데 주둥이는 품종 얼굴이라 남기고, 그 양옆만 몸 색으로 칠한다(curlPose). 전에는 머리의 밝은 칸을 모두 칠해 주둥이까지 사라졌다.
const MUZZLE_HALF = 1.5

export function sleepPose(sp, sit) {
  const o = sp.o
  if (o.paws) return curlPose(sp, sit) // 포유류(고양이, 강아지)는 옆으로 웅크린다
  const sitCells = [...sit.b.cells.values(), ...sit.b.extras]
  const H = partBounds(sitCells.filter((c) => Math.abs(c.x) > 0.5), 'head')
  // 원본 머리는 높이 9칸이다. 그 비율로 몸 언덕, 앞발, 꼬리를 키우고 줄인다.
  const k = (H.y1 - H.y0) / 9
  const r = (v) => Math.round(v * k)
  const b = builder()

  // 머리: 오른쪽 끝이 x = -1, 바닥 y = 0, 뒤통수가 z = 1에 오게 내려놓고, 그 모서리를 축으로 줄인다(고양이, 강아지와 같은 비율).
  // 바닥 아래로 내려가는 장식(턱 주름 끝 등)은 뺀다.
  const corner = [H.x1 + Math.round(-1 - H.x1), H.y0 + Math.round(-H.y0), H.z0 + Math.round(1 - H.z0)]
  const shift = (p) => [H.x1, H.y0, H.z0].map((v, i) => +(corner[i] + (p[i] - v) * SLEEP_HEAD).toFixed(3))
  for (const c of sitCells) {
    if (!HEAD_PARTS.has(c.part ?? 'body')) continue
    // 완전히 바닥 아래로 내려가는 장식만 뺀다. 아래 끝만 걸쳐도 빼면 머리 맨 아래 줄이 통째로 빠져 얼굴 밑에 틈(하얀 줄)이 생긴다.
    const [x, y, z] = shift([c.x, c.y, c.z]), size = c.s.map((v) => +(v * SLEEP_HEAD).toFixed(4))
    if (y + size[1] / 2 <= 0.01) continue
    // 바닥에 내려놓은 머리의 밝은 턱 아랫면은 얼굴 바로 밑에 하얀 줄로 보여 입처럼 읽힌다. 잘 때는 몸 색으로 칠한다.
    // 도마뱀 머리의 밝은 칸은 턱 밑면(목)뿐이라 모두 칠해도 얼굴 무늬가 사라지지 않는다. 주둥이 무늬가 있는 포유류는 curlPose가 따로 다룬다(EOLLA-34).
    const slot = c.part === 'head' && c.slot === 'belly' ? 'body' : c.slot
    b.extras.push({ ...c, slot, x, y, z, s: size })
  }

  // 몸 언덕: 가운데가 볼록한 타원 언덕. 옆 칸보다 낮은 곳에는 반 칸 블록을 얹어 계단이 둥글게 이어진다.
  // 등줄무늬는 뒤쪽 절반에만 둔다. 앞쪽까지 칠하면 볼과 몸 사이로 흰 점처럼 비친다.
  const cx = r(2), cz = r(-3), rx = 7 * k, rz = 6 * k, peak = 5.5 * k
  const top = (x, z) => {
    const d = Math.hypot((x - cx) / rx, (z - cz) / rz)
    return d > 1 ? -1 : Math.round(peak * Math.sqrt(1 - d * d))
  }
  for (let x = Math.floor(cx - rx); x <= Math.ceil(cx + rx); x++)
    for (let z = Math.floor(cz - rz); z <= Math.ceil(cz + rz); z++) {
      const t = top(x, z)
      if (t < 0) continue
      for (let y = 0; y <= t; y++) b.put(x, y, z, x === cx && z <= cz && y === t ? 'stripe' : 'body', 'body')
      if ([[1, 0], [-1, 0], [0, 1], [0, -1]].some(([ax, az]) => top(x + ax, z + az) > t)) b.half(x, t + 0.75, z, [1, 0.5, 1], 'body', 'body')
    }

  // 턱 옆에 접어 넣은 앞발 둘.
  const headLeft = shift([H.x0, 0, 0])[0], front = shift([0, 0, H.z1])[2], chin = Math.round(front - r(2.5))
  // 왼발은 머리 왼쪽 면에 바로 붙인다(떨어지면 따로 떠 보인다).
  // 꼬리 없는 품종(웰시코기)은 왼발을 가려 줄 꼬리가 없어 떨어져 보이므로 가운데 발만 둔다.
  for (const x0 of o.tailKind === 'stub' ? [0] : [Math.round(headLeft - 1.5), 0]) for (let x = x0; x <= x0 + 1; x++) for (const z of [chin, chin + 1]) b.put(x, 0, z, 'body', 'body')

  // 꼬리: 원본 경로를 비율대로 옮겨 끊김 없는 선으로 잇는다. 오른쪽과 뒤는 머리 높이 비율, 왼쪽(머리 쪽)은 머리 너비 비율,
  // 앞쪽은 머리 깊이 비율로 옮겨 꼬리가 늘 머리 앞을 지난다. 뿌리 3칸에서 끝 1칸까지 가늘어진다.
  const sx = (x) => x < 0 ? x * ((H.x1 - H.x0) * SLEEP_HEAD / 10) : x * k
  // 앞쪽은 꼬리가 얼굴 바로 앞에 붙어 지나가게 한다. 틈이 있으면 그 사이로 바닥 뒤가 비쳐 얼굴 밑에 하얀 줄(입처럼)이 보였다.
  const sz = (z) => z <= 0 ? z * k : z * ((front + 0.6) / 10)
  const path = [[6, -10], [9, -7], [10, -3], [9, 1], [7, 5], [3, 7.5], [-1, 9], [-5, 10], [-9, 10], [-12, 9.5]]
  const width = Math.max(2, Math.round(3 * k))
  // 꼬리 뒤쪽 절반만 줄무늬를 둔다. 얼굴 앞을 지나는 앞쪽에 밝은 줄이 있으면 입처럼 보인다.
  const stripes = o.tailLinePaint ?? ((t, top) => (top && Math.floor(t * 8) % 2 ? 'stripe' : 'body'))
  const tailPaint = (t, top) => (t < 0.45 ? stripes(t, top) : 'body')
  if (o.tailKind === 'stub') return { b, shift, tailPivot: [sx(6), 0, sz(-10)] } // 꼬리 없는 품종(웰시코기)
  tailLine(b, path.map(([x, z], i) => [sx(x), (width - 1) / 2 * (1 - i / (path.length - 1)), sz(z)]), width, 1, tailPaint, 'tail')
  // 꼬리 끝: 코 앞에서 위로 말려 올라간다.
  const [tipX, tipZ] = [Math.round(sx(-12)), Math.round(sz(9.5))]
  for (const [x, y, z] of [[tipX, 1, tipZ], [tipX, 2, tipZ], [tipX, 3, tipZ - 1]]) b.put(x, y, z, 'body', 'tail')

  // 턱 받침: 앱이 머리를 옆으로 0.22 기울여 오른쪽 턱이 들린다. 그 틈으로 바탕화면이 비쳐 하얀 이빨처럼 보였다(EOLLA-354).
  // 얼굴보다 조금 안쪽에 몸 색 칸을 턱 높이까지 채운다.
  const [middle, , face] = shift([0, 0, o.head.z1 + 0.5]), from = Math.round(middle)
  for (let x = from; x <= -1; x++) {
    const rise = 0.55 + (x - 0.5 - from) * Math.sin(0.22)
    if (rise > 0.5) b.half(x, (rise - 0.5) / 2, face - 1.7, [1, rise + 0.5, 2.6], 'body', 'body')
  }

  return { b, shift, tailPivot: [sx(6), 0, sz(-10)] }
}

// 고양이와 강아지의 잠 체형(EOLLA-262). size는 같은 종족 기본 품종(치즈, 누렁이) 대비 크기, tall은 등 높이, long은 몸 길이, tail은 [굵기, 끝 굵기, 끝 각도],
// round는 굵고 둥근 꼬리의 [반지름, 끝 각도], ball은 꼬리 끝 방울 색, light는 꼬리에서 밝은 털이 시작하는 자리, head는 앉은 머리 대비 잠든 머리 크기다.
// 크기를 머리 높이로 재면 귀가 큰 품종(러시안블루, 메인쿤, 웰시코기)만 몸이 부풀어 단계와 체형으로 정한다.
// 몸 부피가 걷는 몸을 넘지 않는 가장 큰 크기로 둔다.
const SLEEP_SIZE = { cat: { baby: 0.85, little: 0.97, grown: 1.26 }, dog: { baby: 0.8, little: 0.98, grown: 1.18 } }
const SLEEP_BREEDS = {
  russianblue: { size: 1.02, head: 0.95, tall: 0.9, tail: [2, 1, -0.1] },
  persian: { size: 0.86, head: 0.86, tall: 1.12, round: [2.1, 0.3] },
  mainecoon: { size: 1.21, head: 0.96, round: [1.9, 0.15] },
  ragdoll: { size: 0.97, head: 0.88, round: [2.2, 0.3] },
  bichon: { size: 0.93, tall: 1.1, ball: 'mark' },
  chowchow: { size: 1.05, head: 0.96, tall: 1.05, round: [1.8, 0.4] },
  corgi: { head: 0.97, tall: 0.88, long: 1.08, butt: true, cheeks: true },
  poodle: { size: 0.94, head: 0.89, tall: 1.08, ball: 'mark', tail: [2, 1, 0.5] },
  pomeranian: { size: 0.97, head: 0.96, tall: 1.12, round: [1.8, 0.4], light: 0.5 },
  spotty: { patch: true },
}
// 잠든 머리 크기의 기본값. 웅크린 몸은 머리 뒤로 숨어 앉은 머리를 그대로 옮기면 머리만 커 보였다.
// 화면에서 머리가 차지하는 비중이 앉았을 때와 비슷하게 품종마다 맞춘다(SLEEP_BREEDS의 head).
const SLEEP_HEAD = 0.92
// 잠든 머리를 옆으로 눕히고 앞으로 숙이는 각도. 앱의 PetSceneController.curlTilt와 같아야 볼이 바닥에 닿는다.
const SLEEP_TILT = 0.28, SLEEP_PITCH = 0.13

// 포유류(고양이, 강아지)의 잠: 볼을 바닥에 대고 옆으로 웅크린다(2026-12-22, EOLLA-262).
// 전에는 몸을 도넛처럼 말고 앞발 둘을 턱 밑에 모았다. 위에서 보면 등이 구불구불했고, 얼굴은 바닥에서 잘린 것처럼 보였다.
// 머리와 머리 장식은 앉은 모델의 블록을 조금 줄여 옮긴다. 몸은 머리 뒤의 등과 오른쪽 앞의 허벅지가 이어지는 한 덩이다.
function curlPose(sp, sit) {
  const o = sp.o, b = builder()
  const [kin, stage, breed] = sp.id.split('-'), dog = kin === 'dog'
  const F = SLEEP_BREEDS[breed] ?? {}, k = SLEEP_SIZE[kin][stage] * (F.size ?? 1), hs = F.head ?? SLEEP_HEAD
  const wide = 0.86 * (F.long ?? 1), tall = 0.9 * (F.tall ?? 1)
  const T = SLEEP_TILT, PT = SLEEP_PITCH
  const cells = [...sit.b.cells.values(), ...sit.b.extras]
  const H = partBounds(cells.filter((c) => Math.abs(c.x) > 0.5 && !c.fluff), 'head')
  const headW = (H.x1 - H.x0) * hs, headMid = (H.x0 + H.x1) / 2
  const mid = Math.round(-3.7 * k), back = Math.round(-1.5 * k), rear = H.z0 + Math.round(back - H.z0)
  // 머리 옆선. 머리를 왼쪽으로 1.2칸 빼서 몸이 덜 숨게 한다.
  const left = mid - headW / 2 - 1.2, right = left + headW
  // 얼굴 면(주둥이 제외). flat은 앉은 모델의 자리, face는 줄인 뒤의 자리다.
  const flat = Math.max(...cells.filter((c) => (c.part ?? 'body') === 'head' && c.slot === 'body' && !c.fluff && c.y > (H.y0 + H.y1) / 2).map((c) => c.z + c.s[2] / 2))
  const face = rear + (flat - H.z0) * hs
  const lift = (face - rear) * Math.sin(PT) - 0.5 // 기울이고 숙인 머리의 왼쪽 볼이 바닥에 닿는 높이
  // 머리는 왼쪽 아래 뒤끝(left, lift, rear)을 축으로 줄인다. 앱도 이 축으로 기울인다.
  const small = (x, y, z) => [left + (x - H.x0) * hs, lift + (y - H.y0) * hs, rear + (z - H.z0) * hs]

  // 몸: 앉은 몸처럼 윗면이 넓고 모서리만 층층이 깎인 덩이(lump)를 겹친다.
  // 허벅지(hc)는 등보다 한두 칸 낮은 둥근 덩이라 뒷다리를 앞으로 당긴 모습이 보인다. 앞끝은 얼굴보다 앞, 뒤끝은 등과 겹친다.
  const zf = face + 2.6 * k, zr = -k
  const hc = [mid + 8.9 * k * wide - 0.3, (zf + zr) / 2], hr = [4.9 * k * wide, (zf - zr) / 2]
  const round = (v) => (v < 1 ? (1 - v ** 2.6) ** (1 / 2.6) : 0)
  const lump = (x, z, c, r, h) => h * round(Math.hypot((x - c[0]) / r[0], (z - c[1]) / r[1]))
  // 접힌 앞다리와 가슴: 볼 밑에 한 칸 깔려 기운 머리를 받친다. 발은 내밀지 않는다.
  const chest = (x, z) => (lump(x, z, [left + 5 * k, face - 5.5 * k], [4.6 * k, 4.6 * k], 3.2) >= 0.75 || (x > left + 2 && x < hc[0] && z > back && z < face - 2) ? 1 : 0)
  // 어깨: 등에서 왼쪽 볼 밑으로 둥글게 내려온다. 없으면 머리가 몸 밖으로 튀어나와 보인다.
  const shoulder = (x, z) => lump(x, z, [left + 4.1 * k, back + 3 * k * wide], [3.6 * k * wide, 4.8 * k * wide], 3.6 * k * tall)
  const thigh = (x, z) => lump(x, z, hc, hr, 6 * k * tall)
  // 등은 얇게 두고 목 쪽으로 갈수록 낮춘다. 머리에 가려 안 보이는 살을 던 만큼 몸을 길게 키웠다.
  const nape = (x) => 1 - 0.45 * Math.min(1, Math.max(0, (right - x) / headW))
  const spine = (x, z) => lump(x, z, [mid + 4.3 * k * wide, back + 0.4 * k - 1.7 * k * wide], [7.8 * k * wide, 3.6 * k * wide], 6 * k * tall * nape(x))
  // 등 윗면은 머리 옆에서 엉덩이까지 낮아지기만 한다. 허벅지가 솟으면 혹처럼 보였다.
  const slope = (x) => (5.9 - 1.8 * Math.min(1, Math.max(0, (x - right) / (hc[0] + hr[0] - right)))) * k * tall
  // 받침은 머리보다 안쪽에 둔다. 비스듬히 보이는 만큼 등 뒤쪽은 더 안으로 넣어야 귀 옆으로 삐져나오지 않는다.
  const tucked = (x, z) => { const a = left + 3 - x + 0.55 * Math.max(0, back - z), c = z - (face - 1.5); return a > 0 || (x < right && c > 0) || (x < left + 5 && a + c > -2) }
  const solid = (x, z) => (tucked(x, z) ? 0 : Math.round(Math.min(slope(x), Math.max(chest(x, z), shoulder(x, z), thigh(x, z), spine(x, z)))))
  // 기운 턱 밑에 들어가는 몸의 높이. 허벅지가 오른쪽 볼 밑을 받친다.
  const under = (x, z) => Math.max(0, Math.floor(Math.max(0, x - 0.5 - left) * Math.tan(T) + Math.max(0, face - 1 - z) * Math.tan(PT) + 1.01))
  const height = (x, z) => (x < right - 0.5 && z > face - 3 ? Math.min(solid(x, z), under(x, z)) : solid(x, z))
  const near = [[1, 0], [-1, 0], [0, 1], [0, -1]]
  const ext = Math.ceil(11 * k), tops = new Map()
  for (let x = -ext; x <= ext; x++) for (let z = -ext; z <= ext; z++) {
    let h = height(x, z)
    if (x < right - 0.5 && z > back - 0.5) h = Math.min(h, under(x, z))
    if (!h) continue
    // 혼자 솟거나 꺼진 칸을 이웃 높이에 맞춘다.
    const n = near.map(([c, d]) => height(x + c, z + d)).sort((p, q) => p - q)
    if (h > n[3]) h = n[3]
    if (h < n[1] && n[1] === n[3]) h = n[1]
    if (h) tops.set(`${x},${z}`, h)
  }
  const topAt = (x, z) => tops.get(`${x},${z}`) ?? 0
  // 같은 층에서 이웃이 하나뿐인 칸은 돌기로 보여 한 층 내린다. 다듬을 것이 없을 때까지 되풀이한다.
  for (let more = true; more;) {
    more = false
    for (const [key, h] of [...tops]) {
      const [x, z] = key.split(',').map(Number)
      if (near.filter(([c, d]) => topAt(x + c, z + d) >= h).length >= 2) continue
      more = true
      if (h > 1) tops.set(key, h - 1); else tops.delete(key)
    }
  }
  // 등과 허벅지 위에 작은 조각(8칸 미만)만 한 층 솟으면 혹처럼 보인다. 그 층을 깎는다.
  for (const [key, h] of [...tops]) {
    if (h < 3 || tops.get(key) !== h) continue
    const patch = new Set([key]), todo = [key]
    while (todo.length) {
      const [x, z] = todo.pop().split(',').map(Number)
      for (const [c, d] of near) { const q = `${x + c},${z + d}`; if (!patch.has(q) && (tops.get(q) ?? 0) >= h) { patch.add(q); todo.push(q) } }
    }
    if (patch.size < 8) for (const q of patch) tops.set(q, h - 1)
  }
  // 목: 기울어 들린 머리와 등 사이의 틈을 메운다. 앞에서는 머리에 가려 안 보인다.
  for (let x = Math.round(left + 3 * k); x < right - 1; x++) for (let z = back + 2; z < back + 5; z++) {
    const h = topAt(x, z), y0 = h - 0.5
    const top = 0.5 + (x - 0.5 - left) * Math.tan(T) + Math.max(0, face - z - 0.5) * Math.tan(PT) + 0.1
    if (h && top - y0 > 0.1 && top - y0 < 3) b.half(x, (y0 + top) / 2, z, [1, top - y0, 1], 'body', 'body')
  }
  // 점박이는 허벅지 앞과 엉덩이 위에 얼룩 하나씩, 웰시코기는 엉덩이 끝에 둥글게 밝은 털을 둔다. 모두 앞에서 보이는 자리다.
  const within = (x, z, cx, cz, r) => Math.hypot(x - cx, z - cz) <= r
  const mark = (x, y, z, h) => {
    const side = z > hc[1] && Math.abs(x - Math.round(hc[0] - 0.6 * k)) < 1.9 * k && y >= 2 && y < 2 + Math.round(3.2 * k)
    if (F.patch && (side || (y >= h - 2 && within(x, z, hc[0] + 2.2 * k, hc[1] - 2.4 * k, 2.4 * k)))) return 'mark'
    if (F.butt && x > hc[0] + hr[0] * (0.1 + 0.2 * y)) return 'belly'
    return 'body'
  }
  // 줄무늬가 있는 품종(걷는 몸통의 walkPaint)은 등에서 허벅지 앞까지 이어지는 한 칸 띠를 둔다. 볼 옆 골짜기는 비운다. 한 칸만 칠해지면 구멍처럼 보였다.
  const striped = !dog && [0, 1, 2, 3, 4, 5, 6].some((z) => o.walkPaint?.(0, 5, z, { half: 3, y0: 0, y1: 6, z0: -1, z1: 9 }) === 'stripe')
  // 꼬마 치즈와 고등어는 띠가 등에서 꺼진 자리에 놓여 앞 두 칸만 얼룩처럼 보였다. 한 칸 왼쪽으로 옮긴다.
  const phase = stage === 'little' && !F.round ? 2 : 0
  for (const [key, h] of tops) {
    const [x, z] = key.split(',').map(Number)
    const band = striped && (x + 30) % 3 === phase && (x > right + 1.5 || z < back)
    for (let y = 0; y < h; y++) b.put(x, y, z, band && y >= 2 ? 'stripe' : mark(x, y, z, h), 'body')
  }

  // 뒷발 자리: 허벅지에서 나와 얼굴 옆 바닥에 놓인다. 발목은 허벅지 안에서 시작한다.
  const fe = hc[0] - 1.6
  const fz = face - 2.2, fd = 2.2 * k + 2.2, fh = 1.7, toe = 0.9
  // 앱이 기울이고 숙인 뒤의 자리. 머리 피벗(left, lift, rear)을 축으로 돈다.
  const leaned = (x, y, z) => {
    const X = x - left, Y = y - lift, Z = z - rear, up = X * Math.sin(T) + Y * Math.cos(T)
    return [left + X * Math.cos(T) - Y * Math.sin(T), lift + up * Math.cos(PT) - Z * Math.sin(PT), rear + up * Math.sin(PT) + Z * Math.cos(PT)]
  }
  // 발가락은 밝은 주둥이의 오른쪽 끝에서 한 칸 가까이 뗀다. 붙으면 한 덩어리로 보인다.
  const muzzle = cells.filter((c) => (c.part ?? 'body') === 'head' && c.slot === 'belly' && !c.fluff && c.z > flat - 1.1 && (F.cheeks || Math.abs(c.x - headMid) < 3))
    .map((c) => leaned(...small(c.x + c.s[0] / 2, c.y - c.s[1] / 2, c.z + c.s[2] / 2))).filter((p) => p[1] < fh + 0.6).map((p) => p[0])
  const fx = Math.min(fe - 2.6, Math.max(left + 1.3 / Math.tan(T), mid - 0.5 * k, ...muzzle.map((x) => x + 0.9)))
  for (const c of cells) {
    if (!HEAD_PARTS.has(c.part ?? 'body')) continue
    const [x, y, z] = small(c.x, c.y, c.z), s = c.s.map((v) => v * hs), low = c.y - c.s[1] / 2 - H.y0
    if (low < -0.05 && c.z > flat - 2.2) continue // 턱 밑으로 내려온 앞쪽 털. 주둥이 밑에 혀처럼 매달려 보였다.
    // 갈기와 볼털: 기울인 뒤 바닥이나 받침 밑으로 내려가는 뭉치는 뺀다. 턱 밑에 따로 떨어진 블록처럼 보였다.
    if (c.fluff || low < -0.05 || Math.abs(c.x - headMid) > (H.x1 - H.x0) / 2) {
      if (leaned(x - s[0] / 2, y - s[1] / 2, z + s[2] / 2)[1] < (c.z > flat - 1.2 ? 0.25 : -0.52)) continue
      if (x < left && leaned(x, y - s[1] / 2, z)[1] < 0.5) continue // 왼쪽 볼에 눌린 뭉치
    }
    // 몸에 묻힌 처진 귀 끝. 머리와 몸 사이로 점처럼 비쳤다.
    if (dog && !c.fluff && c.slot !== 'body' && x > right - 0.6 * hs) {
      const [ex, ey, ez] = leaned(x, y, z)
      if (ey + 1 < topAt(Math.round(ex) + 1, Math.round(ez) + 1)) continue
    }
    // 뒷발을 뚫고 내려오는 털 뭉치도 뺀다. 갈기가 있는 품종만 해당한다.
    if ((c.fluff || low < 0.5) && c.slot !== 'nose' && [-1, 0, 1].some((sx) => [-1, 0, 1].some((sz) => {
      const [px, py, pz] = leaned(x + sx * s[0] / 2, y - s[1] / 2, z + sz * s[2] / 2)
      return py < fh - 0.6 && px > fx && px < fe && pz > fz && pz < fz + fd
    }))) continue
    // 턱 밑의 밝은 칸은 입처럼 보여 몸 색으로 칠하고, 가운데 주둥이와 앞으로 나온 강아지 주둥이는 품종 얼굴이라 남긴다(EOLLA-34).
    // 비숑은 얼굴이 모두 흰색이라 턱 앞면을 통째로 칠한다.
    const light = c.part === 'head' && c.slot === 'belly'
    // 웰시코기는 볼까지 흰 얼굴이라 앞면은 칠하지 않는다. 칠하면 흰 볼이 볼 위 얇은 띠만 남았다(EOLLA-354).
    const chin = low < 1.9 && Math.abs(c.x - headMid) > MUZZLE_HALF && !(dog && c.z + c.s[2] / 2 > flat + 0.6) && !(F.cheeks && c.z + c.s[2] / 2 > flat - 0.1)
    const [px, py, pz] = [x, y, z].map((v) => +v.toFixed(3))
    b.extras.push({ ...c, slot: light && (chin || (breed === 'bichon' && c.z > flat - 1.1)) ? 'body' : c.slot, x: px, y: py, z: pz, s: s.map((v) => +v.toFixed(4)) })
  }
  b.half((fx + toe + fe) / 2, fh / 2 - 0.5, fz + fd / 2, [fe - fx - toe, fh, fd], 'body', 'body')
  const tw = (2.2 * k - 0.3) / 3
  for (const t of [-1, 0, 1]) b.half(fx + toe / 2 - (t ? 0 : 0.12), fh / 2 - 0.55, fz + 2.2 + 1.1 * k + t * (tw + 0.15), [toe + (t ? 0 : 0.24), fh - 0.1, tw], 'belly', 'body')

  // 꼬리: 엉덩이 바깥 바닥을 따라 돌아 앞에서 멈춘다. 각도 0은 앞(+z)이다.
  const ring = (a, out, y) => [hc[0] + (hr[0] + out) * Math.sin(a), y, hc[1] + (hr[1] + out) * Math.cos(a)]
  const grow = { baby: 0.72, little: 0.85, grown: 1 }[stage]
  const ball = (a, r) => { const [x, , z] = ring(a, r * 0.75, 0); roundTail(b, [[x, r - 0.5, z], [x + 0.01, r - 0.5, z]], () => r, () => F.ball) }
  if (F.round) {
    // 굵은 꼬리를 네모 단면으로 이으면 벽돌처럼 보여 걷는 꼬리처럼 둥글게 만든다.
    const r = F.round[0] * grow, pts = [2.3, 1.7, 1.1, F.round[1]].map((a, i) => ring(a, i ? r * 0.7 : -0.5, r - 0.5))
    const paint = F.light ? (t) => (t > F.light ? 'belly' : 'body')
      : dog ? (t) => (t > 0.88 ? 'belly' : 'body')
      : breed === 'mainecoon' ? (t, up, s) => (t > 0.93 || (t > 0.12 && s % 3.2 < 0.9) ? 'stripe' : 'body')
      : (t) => o.tailLinePaint?.(t) ?? 'body'
    roundTail(b, pts, (t) => r * (t < 0.2 ? 0.8 + t : t > 0.85 ? 1 - (t - 0.85) * 1.6 : 1), paint)
  } else if (breed === 'bichon') ball(0.95, 1.7 * grow) // 엉덩이에 붙은 솜뭉치
  else if (o.tailKind !== 'stub') {
    const [w0, w1, end] = F.tail ?? (dog ? [3, 2, 0.15] : [2, 2, 0.3]), out = dog ? (w0 - 1) / 2 + 0.1 : 0.7
    const pts = Array.from({ length: 15 }, (_, i) => {
      const g = Math.min(1, 0.7 + i * 0.06), p = ring(2.4 + (end - 2.4) * i / 14, out, 0.5)
      return [hc[0] + (p[0] - hc[0]) * g, 0.49, hc[1] + (p[2] - hc[1]) * g]
    })
    // 끝 색 바로 앞에 밝은 띠가 한 줄 끼면 끊겨 보여 몸 색으로 둔다.
    const paint = F.ball ? () => 'body'
      : dog ? (t) => (t > 0.92 ? 'belly' : 'body')
      : (t) => (t > 0.86 && t < 0.9 && o.tailTipPaint?.(t) === 'belly' ? 'body' : o.tailLinePaint?.(t) ?? 'body')
    tailLine(b, pts, stage === 'baby' ? Math.min(2, w0) : w0, w1, paint, 'tail')
    if (F.ball) ball(end, 1.6 * grow) // 푸들: 끝에 둥근 방울
  }
  return { b, shift: () => [left, lift, rear].map((v) => +v.toFixed(3)), tailPivot: [hc[0], 0.5, hc[1] - hr[1]] }
}

// 걷는 꼬리의 모양(FB-17). 길이는 reach(예전 꼬리가 뒤로 뻗던 거리)의 배수, 높이는 등 위 칸, 말림은 끝이 등 쪽으로 돌아오는 정도다.
// r은 뿌리에서 끝까지의 반지름 [t, r] 목록이다. 아기와 꼬마는 반지름과 높이를 줄인다.
// 강아지 꼬리 가운데 털 뭉치(puff)와 꼬리 없음(stub)은 예전 그대로 둔다.
export const DOG_TAILS = {
  // 누렁이, 흰둥이, 점박이: 엉덩이에서 위로 짧게 솟아 끝이 앞으로 살짝 휜 낫 모양, 끝은 밝다.
  dog: { reach: 0.55, rise: 4.2, curl: 0.9, r: [[0, 1.6], [1, 1.25]], paint: (t) => (t > 0.8 ? 'belly' : 'body') },
  // 차우차우: 등 위로 동그랗게 말려 붙은 꼬리.
  curl: { reach: 0.35, rise: 3.4, curl: 2.2, r: [[0, 1.6], [1, 1.4]], paint: (t) => (t > 0.65 ? 'belly' : 'body') },
  // 푸들: 가는 줄기 끝에 둥근 방울.
  pom: { reach: 0.3, rise: 3.6, curl: 0.3, r: [[0, 1.1], [0.62, 1.1], [0.7, 1.9], [0.88, 2.2], [1, 1.6]], paint: (t) => (t > 0.66 ? 'mark' : 'body') },
  // 포메라니안: 엉덩이에서 높이 솟아 등 위로 넘어오는 털 깃. 가운데가 부풀고 윗면과 끝이 밝다. 등에 납작하게 얹으면 몸통과 한 덩어리로 보여 꼬리가 안 보였다.
  fan: { reach: 0.4, rise: 6.2, curl: 2.4, r: [[0, 1.8], [0.45, 2.7], [0.8, 2.5], [1, 1.6]], paint: (t, up) => (t > 0.75 || (t > 0.3 && up > 0.6) ? 'belly' : 'body') },
}

function breedTail(b, T, stage, { y1, z0, reach, paint }) {
  const k = stage === 'baby' ? 0.7 : stage === 'little' ? 0.85 : 1
  const R = reach * T.reach, Hh = T.rise * (stage === 'grown' ? 1 : stage === 'little' ? 0.88 : 0.75)
  const c = T.curl
  // 엉덩이 윗부분에서 나와 뒤 위로 오르고, 끝은 말림만큼 등 쪽으로 돌아온다.
  const ctrl = [
    [0, y1 - 1, z0 + 0.5],
    [0, y1 + Hh * 0.15, z0 - R * 0.55],
    [0, y1 + Hh * 0.55, z0 - R * 0.95],
    [0, y1 + Hh * 0.88, z0 - R * (0.95 - 0.25 * c)],
    [0, y1 + Hh, z0 - R * (0.95 - 0.6 * c)],
  ]
  const radius = (t) => {
    const r = T.r
    let i = 0
    while (i < r.length - 2 && t > r[i + 1][0]) i++
    const [t0, r0] = r[i], [t1, r1] = r[i + 1]
    return Math.max(0.95, (r0 + (r1 - r0) * Math.min(1, Math.max(0, (t - t0) / Math.max(1e-6, t1 - t0)))) * k)
  }
  roundTail(b, ctrl, radius, T.paint ?? paint)
}
