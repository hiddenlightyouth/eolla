// 도마뱀 종족. 아기, 꼬마, 어른(볏도마뱀붙이, 목도리도마뱀 두 종) 앉은 모델을 정의한다.
// 2026-11-13에 다섯 종을 특색이 뚜렷한 두 종으로 줄였다(나머지 종의 기록은 lizard.family.json의 retired로 옮긴다).
// 머리는 가로로 넓고 낮게, 모서리를 둥글게 깎는다(사용자 결정 "크게 바꿔 보기", 얼굴이 커 보이지 않게 폭을 한 칸 줄임). 걷기와 잠 자세는 poses.mjs가 만든다.
// 얼굴은 face.mjs의 공통 공식을 쓴다. 대표 특징은 긴 꼬리이고, 어른이 되면 종마다 특징(속눈썹 볏, 목도리)이 커진다.
import { builder } from '../voxel.mjs'
import { leanZ, sideTail, tailLine, feet, roundHead } from '../shapes.mjs'
import { drawFace } from '../face.mjs'

// 앉은 도마뱀: 큰 네모 머리, 아래가 넓은 몸통, 배 앞에 모은 팔, 앞으로 내민 뒷발, 옆으로 길게 깔린 꼬리.
function sit(o) {
  const b = builder()
  const H = o.head
  roundHead(b, H, (x, y, z, top) => (y === H.y0 && z > H.z0 + 1 ? 'belly' : x === 0 && top ? 'stripe' : 'body'))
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
// 꼬마는 몸을 한 칸 낮춰 머리가 큰 아이 비율로 둔다(고양이, 강아지와 같이, 2026-11-22).
const LITTLE = {
  head: { x: 4, y0: 6, y1: 12, z0: -3, z1: 3, r: 1.4, rb: 0.6 }, eye: { x: 2, y: 8.9 },
  torso: [[1, 3, 4, -3, 2, 3], [4, 5, 4, -3, 2, 2]],
  arm: { x: 2, z: 2, top: 5, len: 4 }, hip: { x0: 2, x1: 5, z0: -2, z1: 1 },
  tailPts: [[1, 1, -4]], tailW: [3, 1], tailLen: 15,
}
// 어른은 몸통과 팔이 두 칸 길어져 몸이 머리보다 크다(꼬마는 머리가 큰 아이 비율). 크기만 다르지 않게 하는 어른 비율이다.
const GROWN = {
  head: { x: 5, y0: 10, y1: 17, z0: -3, z1: 4, r: 1.6, rb: 0.6 }, eye: { x: 2.5, y: 13.1 },
  torso: [[1, 4, 4, -3, 2, 3], [5, 7, 3, -3, 2, 2], [8, 9, 3, -2, 2, 2]],
  arm: { x: 2, z: 2, top: 9, len: 5 }, hip: { x0: 2, x1: 5, z0: -1, z1: 2 },
  tailPts: [[1, 1, -4]], tailW: [3, 1], tailLen: 21,
}

// 어른 종 하나. 종마다 대표 특징을 크게 키운다(비율 상한 안에서).
// sheds: 들고 세게 흔들면 꼬리가 떨어지는 종족(도마뱀만). 다른 종족은 꼬리가 떨어지지 않는다.
const grown = (species, name, o = {}) => ({ id: `grown-${species}`, name, stage: 'grown', sheds: true, o: { ...GROWN, ...o } })

export const lizard = [
  { id: 'baby', name: '공통', stage: 'baby', sheds: true, o: BABY },
  { id: 'little', name: '공통', stage: 'little', sheds: true, o: LITTLE },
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
    frillY: 13.5, tailLen: 23,
    tailLinePaint: (t, top) => (top && Math.floor(t * 9) % 2 ? 'stripe' : 'body'),
    parts: (b) => {
      const cy = 13.5, cz = -4, step = Math.PI / 9
      for (let x = -11; x <= 11; x++)
        for (let y = -6; y <= 11; y++) {
          const r = Math.hypot(x, y * 1.05)
          // 가운데는 머리 뒤에 가려 비운다. 위쪽 절반은 반가워 목도리를 펼칠 때 머리 위로 구멍이 보여 채운다(EOLLA-354).
          if (r > 9.6 || (r < 3.2 && y <= 0) || cy + y < 3) continue
          const a = Math.atan2(y, x)
          const rib = Math.abs(a - Math.round(a / step) * step) * r < 0.55
          b.put(x, Math.round(cy + y), cz, r > 8.7 ? 'stripe' : r < 6 ? 'belly' : rib ? 'stripe' : 'body', 'frill', true)
        }
    },
  }),
]

for (const sp of lizard) sp.make = sit
