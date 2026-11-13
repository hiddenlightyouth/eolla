// 도마뱀 종족. 아기, 꼬마, 어른(볏도마뱀붙이, 목도리도마뱀 두 종) 앉은 모델을 정의한다.
// 2026-11-13에 다섯 종을 특색이 뚜렷한 두 종으로 줄였다(나머지 종의 기록은 lizard.family.json의 retired로 옮긴다).
// 머리는 가로로 넓고 낮게, 모서리를 둥글게 깎는다(사용자 결정 "크게 바꿔 보기", 얼굴이 커 보이지 않게 폭을 한 칸 줄임). 걷기와 잠 자세는 poses.mjs가 만든다.
// 얼굴은 face.mjs의 공통 공식을 쓴다. 대표 특징은 긴 꼬리이고, 어른이 되면 종마다 특징(속눈썹 볏, 목도리)이 커진다.
import { builder } from '../voxel.mjs'
import { leanZ, sideTail, tailLine, feet } from '../shapes.mjs'
import { drawFace } from '../face.mjs'

// 앉은 도마뱀: 큰 네모 머리, 아래가 넓은 몸통, 배 앞에 모은 팔, 앞으로 내민 뒷발, 옆으로 길게 깔린 꼬리.
function sit(o) {
  const b = builder()
  const H = o.head
  // 둥근 머리: 정면에서 본 네 모서리와 위 뒤 모서리를 반지름 r로 깎는다. 얼굴 앞면은 평평하게 둬서 눈과 볼이 딱 붙는다.
  const r = H.r ?? 2, rb = H.rb ?? 1.2
  const inHead = (x, y, z) => {
    // 위 모서리와 뒤 모서리는 반지름 r, 아래 모서리는 반지름 rb로 깎는다. 모서리마다 자기 반지름 안쪽 거리를 따로 잰다.
    // (아래 모서리 거리를 r 기준 dx로 재면 아래가 아닌 줄까지 양옆 한 줄이 깎여 머리가 좁아지고 볼이 삐져나왔다.)
    const dx = Math.max(0, Math.abs(x) - (H.x - r)), dxb = Math.max(0, Math.abs(x) - (H.x - rb))
    const dt = Math.max(0, y - (H.y1 - r)), db = Math.max(0, (H.y0 + rb) - y)
    const dz = Math.max(0, (H.z0 + r) - z)
    return dx * dx + dt * dt <= r * r + 0.3 && dxb * dxb + db * db <= rb * rb + 0.3 && dz * dz + dt * dt <= r * r + 0.3 && dz * dz + dx * dx <= r * r + 0.3
  }
  for (let x = -H.x; x <= H.x; x++)
    for (let y = H.y0; y <= H.y1; y++)
      for (let z = H.z0; z <= H.z1; z++) {
        if (!inHead(x, y, z)) continue
        const top = !inHead(x, y + 1, z)
        b.put(x, y, z, y === H.y0 && z > H.z0 + 1 ? 'belly' : x === 0 && top ? 'stripe' : 'body', 'head')
      }
  b.headTop = (x, z) => { let y = H.y1; while (y > H.y0 && !inHead(x, y, z)) y--; return y }
  // 계단처럼 깎인 모서리의 안쪽 꺾인 자리에 반 칸 블록을 채워 둥글게 이어지게 한다(정면과 옆면 모두).
  const has = (x, y, z) => x >= -H.x && x <= H.x && y >= H.y0 && y <= H.y1 && z >= H.z0 && z <= H.z1 && inHead(x, y, z)
  for (let x = -H.x; x <= H.x; x++)
    for (let y = H.y0; y <= H.y1; y++)
      for (let z = H.z0; z <= H.z1; z++) {
        if (has(x, y, z)) continue
        const sy = y > (H.y0 + H.y1) / 2 ? 1 : -1, sx = Math.sign(x), slot = y === H.y0 ? 'belly' : 'body'
        if (sx && has(x - sx, y, z) && has(x, y - sy, z)) b.half(x - sx * 0.25, y - sy * 0.25, z, [0.5, 0.5, 1], slot, 'head')
        else if (has(x, y, z + 1) && has(x, y - sy, z)) b.half(x, y - sy * 0.25, z + 0.25, [1, 0.5, 0.5], slot, 'head')
      }
  drawFace(b, { eye: o.eye, front: H.z1 + 0.5 })

  for (const [y0, y1, hw, z0, z1, bellyHalf] of o.torso)
    for (let y = y0; y <= y1; y++)
      for (let x = -hw; x <= hw; x++)
        for (let z = z0; z <= z1; z++) {
          if (Number(Math.abs(x) === hw) + Number(z === z0 || z === z1) >= 2 && y === y0 && y0 > 1) continue
          b.put(x, y, z, z === z1 && Math.abs(x) <= bellyHalf ? 'belly' : x === 0 && z === z0 ? 'stripe' : 'body')
        }

  // 배 앞에 모은 짧은 팔. 손끝은 밝은 배 색.
  const A = o.arm
  for (const s of [-1, 1]) {
    const part = s < 0 ? 'armL' : 'armR'
    for (let i = 0; i < A.len; i++) for (let dx = 0; dx < 2; dx++) b.put(s * (A.x + dx), A.top - i, A.z + Math.floor(i / 2), 'body', part)
    for (const dx of [-0.45, 0.45]) b.half(s * (A.x + 0.5) + dx, A.top - A.len, A.z + Math.floor((A.len - 1) / 2) + 1.1, [0.6, 0.6, 0.6], 'belly', part)
  }

  // 앞으로 내민 뒷발.
  for (const s of [-1, 1]) {
    for (let x = o.hip.x0; x <= o.hip.x1; x++)
      for (let y = 0; y <= 2; y++)
        for (let z = o.hip.z0; z <= o.hip.z1; z++) {
          if (y === 2 && (x === o.hip.x1 || z === o.hip.z0)) continue
          b.put(s * x, y, z, 'body')
        }
    feet(b, s * (o.hip.x1 - 0.5), o.hip.z1 + 1, s, true, 'body')
  }

  tailLine(b, sideTail(o.tailPts, o.tailSide ?? 1, { len: o.tailLen, maxY: H.y0 }), o.tailW[0], o.tailW[1], o.tailLinePaint)
  o.parts?.(b)

  if (o.lean) {
    const moved = new Map()
    for (const c of b.cells.values()) {
      if (c.part !== 'tail') c.z += Math.round(leanZ(o, c.y))
      moved.set(`${c.x},${c.y},${c.z}`, c)
    }
    b.cells.clear(); for (const [k, c] of moved) b.cells.set(k, c)
    for (const c of b.extras) if (c.part !== 'tail') c.z += Math.round(leanZ(o, c.y) * 2) / 2
  }
  return { b }
}

// 단계별 기본 몸. 꼬리 길이(tailLen)가 단계마다 자라 "자랐다"가 보인다(아기 약 50%, 꼬마 75%, 어른 100%).
const BABY = {
  head: { x: 3, y0: 5, y1: 10, z0: -2, z1: 3, r: 1, rb: 0.6 }, eye: { x: 1.25, y: 7.6 },
  torso: [[1, 2, 3, -2, 2, 2], [3, 4, 3, -2, 2, 2]],
  arm: { x: 2, z: 2, top: 4, len: 3 }, hip: { x0: 2, x1: 4, z0: -1, z1: 1 },
  tailPts: [[1, 1, -3]], tailW: [2, 1], tailLen: 13,
}
const LITTLE = {
  head: { x: 4, y0: 7, y1: 13, z0: -3, z1: 3, r: 1.4, rb: 0.6 }, eye: { x: 2, y: 9.9 },
  torso: [[1, 3, 4, -3, 2, 3], [4, 5, 4, -3, 2, 2], [6, 6, 3, -2, 2, 2]],
  arm: { x: 2, z: 2, top: 6, len: 4 }, hip: { x0: 2, x1: 5, z0: -2, z1: 1 },
  tailPts: [[1, 1, -4]], tailW: [2, 1], tailLen: 17,
}
const GROWN = {
  head: { x: 5, y0: 8, y1: 15, z0: -3, z1: 4, r: 1.6, rb: 0.6 }, eye: { x: 2.5, y: 11.1 },
  torso: [[1, 3, 4, -3, 2, 3], [4, 5, 3, -3, 2, 2], [6, 7, 3, -2, 2, 2]],
  arm: { x: 2, z: 2, top: 7, len: 4 }, hip: { x0: 2, x1: 5, z0: -1, z1: 2 },
  tailPts: [[1, 1, -4]], tailW: [2, 1], tailLen: 21,
}

// 어른 종 하나. 종마다 대표 특징을 크게 키운다(비율 상한 안에서).
const grown = (species, name, o = {}) => ({ id: `grown-${species}`, name, o: { ...GROWN, ...o } })

export const lizard = [
  { id: 'baby', name: '공통', o: BABY },
  { id: 'little', name: '공통', o: LITTLE },
  // 볏도마뱀붙이: 눈 위에서 시작해 머리 양쪽 위 모서리를 따라 뒤로 이어지는 속눈썹 볏. 등에도 작은 볏 두 줄.
  grown('gecko', '볏도마뱀붙이', {
    parts: (b) => {
      for (const s of [-1, 1]) {
        // 눈 위 속눈썹 볏: 얼굴 앞 위 모서리에서 바깥 위로 크게 솟는다(종을 알아보는 첫 특징).
        for (const [dx, dy, sz] of [[0, 0.8, 1.3], [1, 1.2, 1.6], [2, 0.85, 1.3]]) b.half(s * (2 + dx), b.headTop(2 + dx, 4) + dy, 4, [sz, sz, sz], 'stripe', 'head')
        // 머리 위 양쪽 모서리를 따라 뒤로 이어지는 가시 줄
        for (let z = 2, i = 0; z >= -3; z -= 1, i++) {
          const sz = Math.max(0.75, 1.15 - i * 0.08)
          b.half(s * 4.3, b.headTop(4, z) + 0.75, z, [sz, sz, sz], 'stripe', 'head')
        }
        for (let y = 3; y <= 7; y += 2) b.half(s * 1.5, y, (y > 5 ? -2 : -3) - 0.6, [0.6, 0.7, 0.6], 'stripe', 'body')
      }
    },
  }),
  // 목도리도마뱀: 머리 뒤로 크게 펼친 목도리가 정면에서도 머리를 둘러싼다. 가장 긴 꼬리.
  grown('frilled', '목도리도마뱀', {
    frillY: 11.5, tailLen: 23,
    tailLinePaint: (t, top) => (top && Math.floor(t * 9) % 2 ? 'stripe' : 'body'),
    parts: (b) => {
      const cy = 11.5, cz = -4, step = Math.PI / 9
      for (let x = -11; x <= 11; x++)
        for (let y = -6; y <= 11; y++) {
          const r = Math.hypot(x, y * 1.05)
          if (r > 9.6 || r < 3.2 || cy + y < 3) continue
          const a = Math.atan2(y, x)
          const rib = Math.abs(a - Math.round(a / step) * step) * r < 0.55
          b.put(x, Math.round(cy + y), cz, r > 8.7 ? 'stripe' : r < 6 ? 'belly' : rib ? 'stripe' : 'body', 'frill', true)
        }
    },
  }),
]

for (const sp of lizard) sp.make = sit
