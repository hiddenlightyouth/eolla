// 네 발로 앉는 포유류(고양이, 강아지)의 공용 몸. 종족 파일은 귀, 코, 무늬, 꼬리만 더한다(docs/eolla-rules.md 3절).
// 둥근 머리, 아래가 넓은 몸통, 가슴 앞에 가지런히 모은 앞다리(armL, armR), 옆으로 내민 뒷다리, 종족마다 다른 꼬리.
import { builder } from './voxel.mjs'
import { roundHead, paw } from './shapes.mjs'
import { drawFace } from './face.mjs'

// 단계별 몸. 머리 폭은 도마뱀과 같은 비율(아기 7, 꼬마 9, 어른 11칸)이라 나란히 놓아도 어색하지 않다.
// 꼬마는 머리가 큰 아이 비율, 어른은 몸통과 다리가 길어져 몸이 머리보다 큰 어른 비율이다(크기만 다르지 않게).
// 앉은 몸은 아래가 넓고 위로 좁아지는 물방울 모양이다(엉덩이가 옆으로 둥글게 퍼진다). 위아래로 곧은 기둥 몸은 뻣뻣해 보였다(사용자 의견 "비율", 2026-11-13).
export const SIZES = {
  baby: {
    head: { x: 3, y0: 5, y1: 10, z0: -2, z1: 3, r: 1, rb: 0.6 }, eye: { x: 1.25, y: 7.6 },
    torso: [[1, 2, 3, -2, 2, 2], [3, 4, 3, -2, 2, 2]], hip: { x0: 2, x1: 3, z0: -1, z1: 1 }, leg: { x: 1, top: 3 }, trait: 0.5,
  },
  // 꼬마는 몸을 한 칸 낮춰 머리가 큰 아이 비율로 둔다. 꼬마와 어른이 크기만 다르고 비율이 같아 자란 보람이 약했다(2026-11-22, 디자인 점검).
  little: {
    head: { x: 4, y0: 6, y1: 12, z0: -3, z1: 3, r: 1.4, rb: 0.6 }, eye: { x: 2, y: 8.9 },
    torso: [[1, 3, 4, -3, 2, 3], [4, 5, 3, -3, 2, 2]], hip: { x0: 2, x1: 5, z0: -2, z1: 1, h: 2 }, leg: { x: 2, top: 4 }, trait: 0.75,
  },
  grown: {
    head: { x: 5, y0: 9, y1: 16, z0: -3, z1: 4, r: 1.6, rb: 0.6 }, eye: { x: 2.5, y: 12.1 },
    torso: [[1, 4, 5, -3, 2, 3], [5, 6, 4, -3, 2, 2], [7, 8, 3, -2, 2, 2]], hip: { x0: 2, x1: 6, z0: -2, z1: 1, h: 3 }, leg: { x: 2, top: 7 }, trait: 1,
  },
}

// 앉은 포유류. o.headPaint, o.torsoPaint로 무늬를, o.parts(b, o)로 귀, 코, 꼬리를 더한다.
export function sitMammal(o) {
  const b = builder()
  const H = o.head
  roundHead(b, H, (x, y, z, top) => o.headPaint?.(x, y, z, top) ?? (y === H.y0 && z > H.z0 + 1 ? 'belly' : 'body'))
  drawFace(b, { eye: o.eye, front: H.z1 + 0.5 })

  // 어깨선: 앞다리 바깥 위쪽의 밝은 가슴 칸은 몸 색으로 둬 다리가 어깨에서 내려오게 한다. 다리 양옆이 밝으면 가슴에 붙인 막대로 보였다(사용자 의견, 2026-12-24).
  // 아래쪽 밝은 틈은 남겨야 다리 선이 또렷하다. 다리에 곱슬 털이 부푼 비숑과 푸들은 얼룩져 보여 뺀다(puffy).
  const legX = o.leg.x === 1 ? 1 : o.leg.x - 1
  const shoulder = (x, y) => !o.puffy && Math.abs(x) > legX + 1 && y >= o.leg.top - (o.trait >= 1 ? 3 : 1) && y <= o.leg.top + 1
  for (const [y0, y1, hw, z0, z1, bh] of o.torso)
    for (let y = y0; y <= y1; y++)
      for (let x = -hw; x <= hw; x++)
        for (let z = z0; z <= z1; z++) {
          if (Number(Math.abs(x) === hw) + Number(z === z0 || z === z1) >= 2 && y === y0 && y0 > 1) continue
          const base = z === z1 && Math.abs(x) <= bh ? 'belly' : 'body'
          b.put(x, y, z, base === 'body' ? o.torsoPaint?.(x, y, z, hw, z0, y1) ?? base : shoulder(x, y) ? 'body' : base)
        }

  // 옆으로 내민 뒷다리와 둥근 발
  for (const s of [-1, 1]) {
    for (let x = o.hip.x0; x <= o.hip.x1; x++)
      for (let y = 0; y <= (o.hip.h ?? 2); y++)
        for (let z = o.hip.z0; z <= o.hip.z1; z++) {
          // 둥근 엉덩이: 위 줄은 바깥과 뒤 모서리를 깎는다. 높은 엉덩이(어른)는 위 두 줄을 차례로 더 깎는다.
          const top = o.hip.h ?? 2
          if (y === top && (x >= o.hip.x1 - 1 || z === o.hip.z0)) continue
          if (y === top - 1 && top > 2 && x === o.hip.x1 && z === o.hip.z0) continue
          b.put(s * x, y, z, 'body')
        }
    paw(b, s * (o.hip.x1 - 0.5), o.hip.z1 + 0.8, s, false, 'body')
  }

  // 가슴 앞에 모은 앞다리(팔 부위라 맥북 치기와 쓰다듬기 동작이 그대로 움직인다)
  const fz = o.torso[0][4] + 1
  for (const s of [-1, 1]) {
    const part = s < 0 ? 'armL' : 'armR'
    for (let y = 1; y <= o.leg.top; y++) for (let dx = 0; dx < 2; dx++) {
      // 가슴 털이 없는 아기와 꼬마는 안쪽 윗칸을 비워 가슴이 V로 좁아진다. 다리 윗면이 가로로 잘리면 네모판을 붙인 것 같았다.
      if (dx === 0 && y === o.leg.top && o.trait < 1 && !o.puffy) continue
      b.put(s * (legX + dx), y, fz, 'body', part)
    }
    paw(b, s * (legX + 0.5), fz + 0.1, s, false, part)
  }

  // 어른의 가슴 털(턱받이): 턱 아래 가슴 앞에 밝은 털이 들쭉날쭉 덮인다. 꼬마와 어른이 크기만 다르지 않게 하는 어른 표시다.
  if (o.trait >= 1) {
    // bibGap: 주둥이가 나온 종족(강아지)은 가슴 털을 턱 아래 한 칸 띄워 시작한다. 붙이면 주둥이와 이어져 하얀 수염처럼 보였다(2026-11-22).
    const front = o.torso[0][4] + 0.5, top = H.y0 - 0.5 - (o.bibGap ?? 0)
    // 몸 색 위까지 넓게 덮고 아래 끝을 들쭉날쭉하게 해 밝은 가슴과 구분되는 털 뭉치로 보이게 한다.
    for (let x = -4; x <= 4; x++) {
      const drop = [2.4, 1.6, 2.8, 1.8, 3][Math.abs(x)] ?? 1.6
      // 가슴 앞으로 한 칸쯤 도드라지게 내밀어 옆에서 봐도 어른의 풍성한 가슴 털이 보이게 한다(2026-11-22, 디자인 점검).
      b.half(x, top - drop / 2, front + 1 - Math.abs(x) * 0.2, [1, drop + 0.4, 1.4], 'belly', 'body')
    }
  }
  // 긴 털(페르시안, 메인쿤, 포메라니안 등): 몸통 옆과 앞으로 털 뭉치가 삐죽 나와 몸이 둥글고 풍성해 보인다.
  if (o.fur === 'long') {
    for (const [y0, y1, hw, z0, z1] of o.torso)
      for (let y = y0; y <= y1; y += 2) for (const s of [-1, 1]) b.half(s * (hw + 0.45), y + 0.5, (z0 + z1) / 2, [0.9, 1.4, z1 - z0 - 0.5], 'body', 'body')
    for (let x = -3; x <= 3; x++) b.half(x, H.y0 - 0.7 - (Math.abs(x) % 2) * 0.6, o.torso[0][4] + 1.1, [1, 1.6, 0.8], 'belly', 'body')
  }
  o.parts?.(b, o)
  return { b }
}

// 털 구름(포메라니안, 페르시안, 비숑, 푸들). 머리를 감싸는 둥근 털 덩어리로, 품종 실루엣을 한눈에 바꾼다.
// 얼굴 앞면은 털 밖으로 나와 있다. o.top이면 머리 위까지 덮어(비숑, 푸들) 머리 전체가 공이 되고, 아니면 귀가 위로 보이게 머리 윗면 아래까지만 감싼다.
// o.grow는 머리보다 얼마나 큰지(칸, 어른 기준), o.alt가 있으면 칸을 엇갈려 칠해 곱슬 질감을 낸다. o.tip은 둘레 털끝 색.
export function cloud(b, H, t, o = {}) {
  const k = t >= 1 ? 1 : t >= 0.75 ? 0.7 : 0.45
  const g = o.grow ?? 2.4, gy = o.growY ?? g
  const ex = H.x + g * k, ey = (H.y1 - H.y0) / 2 + gy * k, ez = (H.z1 - H.z0) / 2 + (o.growZ ?? 0.6) * k
  const cy = (H.y0 + H.y1) / 2 + (o.lift ?? -0.35 * gy) * k, cz = (H.z0 + H.z1) / 2 - 0.8
  const slot = o.slot ?? 'body', chest = o.chest ?? 'belly', tip = o.tip ?? slot
  const yTop = o.top ? Infinity : H.y1 - 1
  for (let x = -Math.ceil(ex); x <= Math.ceil(ex); x++)
    for (let y = Math.floor(cy - ey); y <= Math.ceil(cy + ey); y++)
      for (let z = Math.floor(cz - ez); z <= H.z1; z++) {
        const d = (x / ex) ** 2 + ((y - cy) / ey) ** 2 + ((z - cz) / ez) ** 2
        if (d > 1 || y > yTop || y < 1) continue
        const curl = o.alt && (x + y + z) % 2 ? o.alt : slot
        const k = `${x},${y},${z}`, fresh = !b.cells.has(k)
        b.put(x, y, z, y < H.y0 && z >= cz ? chest : d > 0.82 && !o.alt ? tip : curl, 'head')
        // 털 표시: 다른 자세(poses.mjs)가 머리 크기를 잴 때 털은 빼고 잰다(털까지 재면 걷는 몸이 지나치게 길어진다).
        if (fresh) b.cells.get(k).fluff = true
      }
  // 둘레에 삐죽 나온 털끝(옆, 정면 가장자리)
  // 털끝은 여덟 군데만 낸다. 열두 군데면 가장자리가 들쭉날쭉해 작은 크기에서 지글거렸다(2026-11-22, 디자인 점검).
  for (let a = Math.PI / 8; o.tufts !== false && a < Math.PI * 2; a += Math.PI / 4) {
    const y = cy + Math.sin(a) * (ey + 0.2), low = Math.sin(a) < -0.3
    if (y > yTop || y < 1) continue
    b.half(Math.cos(a) * (ex + 0.25), y, cz + 0.5, [1.2, 1.2, 2.4], low ? chest : tip, 'head')
    b.extras[b.extras.length - 1].fluff = true
    const fx = Math.cos(a) * (H.x + 0.9), fy = (H.y0 + H.y1) / 2 + Math.sin(a) * ((H.y1 - H.y0) / 2 + 0.9)
    // 턱 밑 털끝은 밝은 가슴 털 앞에 놓이므로 늘 배 색이다. 갈기 색(chest)을 따르던 차우차우는 턱 밑에 갈색 네모 둘이 보였다(EOLLA-382).
    if (fy < Math.min(yTop, H.y1 + 3) - 0.5 && !o.top) { b.half(fx, fy, H.z1 + 0.3, [1.1, 1.1, 0.6], fy < H.y0 ? 'belly' : low ? chest : tip, 'head'); b.extras[b.extras.length - 1].fluff = true }
  }
}

// 단계 하나, 품종 하나의 모델 항목. 모델 이름은 "<종족>-<단계>-<품종>"이고, 털색(coat)과 단계(stage)를 모델에 담는다.
export function mammalEntry(kind, stage, breed, extra) {
  const size = shapeSize(SIZES[stage], breed.shape ?? {})
  const fz = size.torso[0][4] + 1
  return {
    id: `${kind}-${stage}-${breed.id}`, name: breed.name, stage, coat: breed.coat, quirk: breed.quirk ?? (kind === 'cat' ? 'knead' : 'wag'),
    make: sitMammal,
    o: { ...size, puffy: ['pom', 'teddy'].includes(breed.shape?.fur) || breed.shape?.paws === 'pom', arm: { x: size.leg.x === 1 ? 1 : size.leg.x - 1, w: 2, z: fz, top: size.leg.top }, paws: true, ...extra(size, breed) },
  }
}

// 품종 모양에 맞춰 몸 치수를 바꾼다. legs 'short'는 다리와 몸통이 낮아진다(웰시코기).
export function shapeSize(base, shape) {
  const size = JSON.parse(JSON.stringify(base))
  // dims: 품종 전용 머리와 몸 치수(어른 기준 칸 수 차이). 꼬마는 그대로, 아기는 절반만 적용한다.
  //   headX 머리 반폭, eyeX 눈 간격(반폭, 비숑은 눈이 가운데로 모인다. 아기와 꼬마는 눈이 커서 다 모으면 두 눈과 코가 붙어 보여 꼬마는 반, 아기는 모으지 않는다), headY 머리 높이(위로), headZ 머리 깊이(뒤로), hw 몸통 반폭, leg 다리와 몸 높이, depth 몸통 깊이(뒤로)
  if (shape.dims) {
    const d = shape.dims, f = size.trait >= 0.75 ? 1 : 0.5, n = (v) => Math.round((v ?? 0) * f)
    const lift = n(d.leg)
    size.head.x += n(d.headX); size.head.y1 += n(d.headY) + lift; size.head.y0 += lift; size.head.z0 -= n(d.headZ)
    size.eye.y += lift; size.eye.x += n(d.headX) * (d.headX < 0 ? 0.75 : 0.5) + (d.eyeX ?? 0) * (size.trait >= 1 ? 1 : size.trait >= 0.75 ? 0.5 : 0)
    if (lift) {
      // 다리가 길면 몸통 위쪽 줄을 늘린다.
      const last = size.torso.length - 1
      size.torso = size.torso.map((r, i) => (i === last ? [r[0] + lift, r[1] + lift, ...r.slice(2)] : i === last - 1 ? [r[0], r[1] + lift, ...r.slice(2)] : r))
      size.leg.top += lift
    }
    size.torso = size.torso.map(([y0, y1, hw, z0, ...rest]) => [y0, y1, Math.max(2, hw + n(d.hw)), z0 - n(d.depth), ...rest])
    size.hip.x1 = Math.max(size.hip.x0 + 1, size.hip.x1 + n(d.hw)); size.hip.z0 -= n(d.depth)
  }
  // 납작한 얼굴(페르시안): 머리가 옆으로 넓고 위아래로 낮아 동그랗게 보인다.
  if (shape.face === 'flat') { size.head.x += 1; size.head.y1 -= 1; size.eye.x += 0.25; size.eye.y -= 0.4 }
  if (shape.legs === 'short') {
    const n = size.trait >= 1 ? 3 : size.trait >= 0.75 ? 2 : 1
    const top = size.torso[size.torso.length - 1][1], f = (top - n) / top
    let prev = 0
    size.torso = size.torso.map(([, y1, ...rest]) => { const y0 = prev + 1; prev = Math.max(y0, Math.round(y1 * f)); return [y0, prev, ...rest] })
    size.head.y0 -= n; size.head.y1 -= n; size.eye.y -= n; size.leg.top = Math.max(1, size.leg.top - n)
    // 걷기 자세에서도 다리가 짧다(shortLegs).
    // 앉은 뒷다리(엉덩이 상자)가 머리보다 옆으로 튀어나와 부담스러웠다(EOLLA-343). 몸통은 넓히지 않고 엉덩이는 한 칸 좁힌다.
    size.hip.x1 = Math.max(size.hip.x0 + 1, size.hip.x1 - 1)
    size.shortLegs = true
  }
  return size
}
