import * as THREE from 'three'
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js'
import type { PetMood } from './types'

// 잡아따 도마뱀 펫을 three.js로 그려요. 블록을 쌓은 도마뱀이고, 자세마다 모양을 따로 쌓아 둬요(네 발, 앉기, 자기).
// 몸 색은 고른 테마의 메인 컬러를 따라가요(setColor). 펫을 켰을 때만 이 파일과 three.js를 받아요.

/** 블록 하나예요. 모서리 없는 상자라 붙여 쌓으면 이음선 없이 매끈한 덩어리로 보여요. */
const BLOCK = new THREE.BoxGeometry(1, 1, 1)
/** 꼬리가 끊긴 뒤 다시 자라기까지(초)예요. 그동안은 뭉툭한 꼬리 뿌리만 남은 채로 똑같이 지내요. */
const REGROW = 180
/** 아무 일 없이 이만큼(초) 지나면 잠들어요. */
const SLEEP_AFTER = 20
/** 들고 흔들 때 이만큼(초) 안에 방향을 네 번 넘게 바꾸면 꼬리가 빠져요. */
const SHAKE_WINDOW = 1.2
const SHAKE_FLIPS = 4
/** 이만큼(px) 넘게 끌려야 흔든 걸로 쳐요. */
const SHAKE_PX = 6
/** 위아래로 기어갈 때 세운 몸의 높이예요. 매달릴 때처럼 머리 끝에서 꼬리 끝까지 칸 안에 들어와요. */
const CLIMB_Y = -3
/** 잘 때 위에서 더 내려다보는 각도, 크기, 높이예요. 앉은 모습과 같은 무게로 보이고 바닥이 같아요. */
/** 잘 때 바닥 높이예요. 앉은 모습과 바닥이 같아요. 크기는 다른 자세와 같은 블록 크기 그대로예요. */
const SLEEP_Y = 2.8
/** 공고 종이: 가운데 자리와 크기예요. 도마뱀은 종이 오른쪽 가장자리에 세로로 매달려 얼굴을 내밀어요. */
const PAPER_X = -9
const PAPER_W = 13
const PAPER_H = 17
/** 종이에 매달린 도마뱀의 자리예요. 크기는 다른 자세와 같고, 매달릴 때와 같은 높이라 머리 끝에서 꼬리 끝까지 칸 안에 들어와요. */
const PEEK_X = 3

type Slot = 'body' | 'belly' | 'stripe' | 'eye' | 'shine'
type Part = 'body' | 'tail'
type FaceStyle = 'open' | 'blink' | 'happy' | 'wide' | 'annoyed'

interface Eye {
  left: [number, number]
  cells: [number, number][]
  shine?: [number, number]
  mirror?: boolean
  w?: number
}

/** 앞면 칸에 칠하는 눈이에요. 두 얼굴(네 발, 앉기)의 앞면은 x -4에서 4, y 8에서 15칸으로 좌표가 같아요. */
const EYES: Record<FaceStyle, Eye> = {
  // 세로로 긴 큰 눈(2x5)에 왼쪽 위 하이라이트
  open: { left: [-4, 3], cells: [[0, 0], [1, 0], [0, 1], [1, 1], [0, 2], [1, 2], [0, 3], [1, 3], [0, 4], [1, 4]], shine: [0, 4] },
  blink: { left: [-4, 3], cells: [[0, 1], [1, 1]] },
  happy: { left: [-4, 2], cells: [[0, 1], [0, 2], [1, 3], [2, 2], [2, 1]] },
  wide: { left: [-4, 2], cells: [[0, 0], [1, 0], [2, 0], [0, 1], [1, 1], [2, 1], [0, 2], [1, 2], [2, 2], [0, 3], [1, 3], [2, 3]], shine: [0, 3] },
  // 들렸을 때: 가늘게 뜬 눈 위로 안쪽이 내려간 눈썹. 싫어하는 얼굴이에요
  annoyed: { left: [-4, 3], w: 2, cells: [[0, 0], [1, 0], [0, 1], [1, 1], [0, 2], [1, 2], [0, 4], [1, 3]], mirror: true },
}
const QUESTION: [number, number][] = [[0, 4], [1, 4], [2, 4], [2, 3], [1, 2], [1, 0]]

function makeMaterials() {
  return {
    // 거칠기를 높여 번들거리지 않는 무광으로 보여요
    body: new THREE.MeshStandardMaterial({ roughness: 0.75 }),
    // 배와 줄무늬는 톤 매핑을 빼요. 밝은 하늘색이 톤 매핑을 거치면 흰색으로 바래서, 매달렸을 때 배가 뚫린 것처럼 보였어요
    belly: new THREE.MeshStandardMaterial({ roughness: 0.6, toneMapped: false }),
    stripe: new THREE.MeshStandardMaterial({ roughness: 0.6, toneMapped: false }),
    // 눈은 순수한 검정 대신 몸 색이 비치는 아주 짙은 남색이라(setColor) 덜 딱딱하고, 하이라이트는 흰색이에요
    eye: new THREE.MeshStandardMaterial({ roughness: 0.25 }),
    shine: new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.3, toneMapped: false }),
  } satisfies Record<Slot, THREE.MeshStandardMaterial>
}

/** 도마뱀을 쌓아요. 블록 한 칸이 1이고, +z가 얼굴 쪽, y가 위예요. */
function makeGecko(mats: ReturnType<typeof makeMaterials>) {
  const cube = (parent: THREE.Object3D, x: number, y: number, z: number, slot: Slot, part: Part = 'body') => {
    const m = new THREE.Mesh(BLOCK, mats[slot])
    m.position.set(x - parent.position.x, y - parent.position.y, z - parent.position.z)
    m.userData.part = part
    parent.add(m)
    return m
  }
  /**
   * 깎아 낸 모서리 칸의 안쪽 반에 반 칸 블록을 채워요. 한 칸짜리 계단이 반 칸짜리 두 단으로 나뉘어 윤곽이 덜 각져 보여요.
   * 범위의 끝에 닿은 축으로만 반으로 줄이고 안쪽으로 반의반 칸 옮겨요(모서리는 반 칸, 꼭짓점은 반의반 칸 크기예요).
   */
  const bevel = (
    parent: THREE.Object3D,
    x: number,
    y: number,
    z: number,
    [x0, x1]: [number, number],
    [y0, y1]: [number, number],
    [z0, z1]: [number, number],
    slot: Slot,
  ) => {
    const inward = (v: number, lo: number, hi: number) => (v === lo ? 0.25 : v === hi ? -0.25 : 0)
    const ox = inward(x, x0, x1)
    const oy = inward(y, y0, y1)
    const oz = inward(z, z0, z1)
    cube(parent, x + ox, y + oy, z + oz, slot).scale.set(ox ? 0.5 : 1, oy ? 0.5 : 1, oz ? 0.5 : 1)
  }
  /** 속이 빈 상자. 겉면만 쌓고, 두 축 이상이 끝에 닿는 모서리 칸은 빼고 반 칸 블록(bevel)으로 둥글게 해요. */
  const shell = (
    parent: THREE.Object3D,
    [x0, x1]: [number, number],
    [y0, y1]: [number, number],
    [z0, z1]: [number, number],
    paint: (x: number, y: number, z: number) => Slot,
    onFace?: (x: number, y: number, z: number, m: THREE.Mesh) => void,
  ) => {
    for (let x = x0; x <= x1; x++)
      for (let y = y0; y <= y1; y++)
        for (let z = z0; z <= z1; z++) {
          const ends = Number(x === x0 || x === x1) + Number(y === y0 || y === y1) + Number(z === z0 || z === z1)
          if (ends === 0) continue
          if (ends >= 2) {
            bevel(parent, x, y, z, [x0, x1], [y0, y1], [z0, z1], paint(x, y, z))
            continue
          }
          // 블록은 onFace가 없어도 늘 쌓아요. onFace?.(…, cube())로 쓰면 onFace가 없을 때 cube까지 건너뛰어요
          const m = cube(parent, x, y, z, paint(x, y, z))
          onFace?.(x, y, z, m)
        }
    // 깎은 모서리 안쪽을 메워서 구멍이 안 보이게 해요
    for (let x = x0 + 1; x < x1; x++)
      for (let y = y0 + 1; y < y1; y++)
        for (let z = z0 + 1; z < z1; z++) {
          const near = Number(x === x0 + 1 || x === x1 - 1) + Number(y === y0 + 1 || y === y1 - 1) + Number(z === z0 + 1 || z === z1 - 1)
          if (near >= 2) cube(parent, x, y, z, paint(x, y, z))
        }
  }

  /** 바닥에 부채꼴로 벌린 발가락 다섯과 끝의 빨판이에요. (x, z)가 발바닥 앞쪽, facing은 발이 향한 쪽(+z에서 돌린 각도)이에요. */
  const toes = (parent: THREE.Object3D, x: number, z: number, facing = 0, size = 1) => {
    for (const spread of [-1.1, -0.55, 0, 0.55, 1.1]) {
      const a = facing + spread
      const len = (spread === 0 ? 1.5 : 1.25) * size
      const toe = cube(parent, x + Math.sin(a) * len * 0.5, 0, z + Math.cos(a) * len * 0.5, 'body')
      toe.scale.set(0.45 * size, 0.5 * size, len)
      toe.rotation.y = a
      const pad = cube(parent, x + Math.sin(a) * (len + 0.15), 0.05, z + Math.cos(a) * (len + 0.15), 'belly')
      pad.scale.set(0.7 * size, 0.55 * size, 0.6 * size)
      pad.rotation.y = a
    }
  }

  // 네 발 모델: 돌아다니고, 달리고, 매달릴 때
  const walk = new THREE.Group()
  const head = new THREE.Group()
  head.position.set(0, 8, 3)
  const tail = new THREE.Group()
  tail.position.set(0, 5, -8.5)
  // 다리: 0 앞왼, 1 앞오른, 2 뒤왼, 3 뒤오른. 엉덩이를 축으로 흔들어요
  const LEG_AT: [number, number][] = [[-4.5, 1], [4.5, 1], [-4.5, -6], [4.5, -6]]
  const legs = LEG_AT.map(([x, z]) => {
    const g = new THREE.Group()
    g.position.set(x, 3, z + 0.5)
    return g
  })
  walk.add(head, tail, ...legs)
  // 몸통: 가로 7, 높이 5, 길이 11. 배와 가슴은 밝은 톤, 등에 줄무늬
  // 등에는 가운데 줄과 양옆의 점무늬가 있어서, 벽을 탈 때 위에서 본 등이 단색 판으로 보이지 않아요
  shell(walk, [-3, 3], [2, 6], [-8, 2], (x, y, z) =>
    y === 2 || (z === 2 && y <= 5) ? 'belly' : y === 6 && (x === 0 || (x === -2 && (z === -6 || z === 0)) || (x === 2 && z === -3)) ? 'stripe' : 'body')
  // 머리: 가로 11, 높이 10, 깊이 8. 턱 밑은 하늘색, 정수리와 뒤통수에 줄무늬
  const walkFace = new Map<string, THREE.Mesh>()
  shell(
    head,
    [-5, 5],
    [7, 16],
    [3, 10],
    (x, y, z) => (y === 7 && z >= 6 && Math.abs(x) <= 3 ? 'belly' : (x === 0 && (y === 16 || z === 3)) || (y === 16 && Math.abs(x) === 2 && z === 6) ? 'stripe' : 'body'),
    (x, y, z, m) => {
      if (z === 10) walkFace.set(`${x},${y}`, m)
    },
  )
  // 이음매: 머리, 다리, 꼬리가 돌아가도 몸과 떨어져 보이지 않게 목, 어깨와 엉덩이, 꼬리 뿌리, 가슴을 덧대요
  for (let x = -2; x <= 2; x++) for (let y = 7; y <= 9; y++) for (let z = -1; z <= 2; z++) cube(walk, x, y, z, z === 2 ? 'belly' : 'body')
  for (const [lx, lz] of LEG_AT) for (let y = 3; y <= 5; y++) for (let z = lz; z <= lz + 1; z++) cube(walk, Math.sign(lx) * 4, y, z, 'body')
  for (let x = -1; x <= 1; x++) for (let y = 4; y <= 6; y++) cube(walk, x, y, -9, 'body')
  for (let x = -2; x <= 2; x++) for (let y = 2; y <= 6; y++) for (let z = 3; z <= 4; z++) cube(walk, x, y, z, z === 4 || y === 2 ? 'belly' : 'body')
  // 다리와, 도마뱀붙이처럼 부채꼴로 벌린 발가락 다섯. 발가락 끝에 밝은 빨판이 있어요
  legs.forEach((g, i) => {
    const [lx, lz] = LEG_AT[i]
    for (const x of [lx - 0.5, lx + 0.5]) for (let y = 0; y <= 2; y++) for (let z = lz; z <= lz + 1; z++) cube(g, x, y, z, 'body')
    toes(g, lx, lz + 1.3, i < 2 ? 0 : 0.25 * (i % 2 ? 1 : -1))
  })
  // 꼬리: 몸통만큼 길게 뒤로 뻗었다가 솟아올라 끝이 앞으로 말려요
  const TAIL: [number, number, number, number][] = [
    [4, 6, -9, 3], [4, 5, -10, 3], [4, 5, -11, 2], [5, 6, -12, 2], [5, 6, -13, 2], [6, 7, -14, 2], [7, 8, -15, 2],
    [8, 12, -16, 2], [12, 13, -15, 2], [13, 13, -14, 1], [12, 12, -13, 1], [11, 11, -13, 1],
  ]
  for (const [y0, y1, z, w] of TAIL)
    for (const x of w === 3 ? [-1, 0, 1] : w === 2 ? [-0.5, 0.5] : [0])
      for (let y = y0; y <= y1; y++) cube(tail, x, y, z, z === -16 && y % 2 === 0 && x > 0 ? 'stripe' : 'body', 'tail')

  // 앉은 모델: 가만히 있을 때. 아래가 넓은 몸통, 가슴 앞의 작은 앞발, 양옆으로 벌린 큰 뒷발, 옆으로 비스듬히 솟은 꼬리
  const sit = new THREE.Group()
  const sitHead = new THREE.Group()
  sitHead.position.set(0, 8, 0.5)
  const sitTail = new THREE.Group()
  sitTail.position.set(1.5, 1.5, -3.5)
  const arms = [-1, 1].map((s) => {
    const g = new THREE.Group()
    g.position.set(s * 3, 6.5, 0.5)
    return g
  })
  sit.add(sitHead, sitTail, ...arms)
  // 목 쪽 위층도 머리 아래를 받치게 넓혀서 턱 밑에 단차가 생기지 않아요
  const TORSO: [number, number, number, number, number, number][] = [[1, 3, 4, -3, 2, 3], [4, 5, 3, -3, 2, 2], [6, 7, 3, -2, 1, 2], [8, 8, 3, -2, 1, 2]]
  for (const [y0, y1, half, z0, z1, bellyHalf] of TORSO)
    for (let y = y0; y <= y1; y++)
      for (let x = -half; x <= half; x++)
        for (let z = z0; z <= z1; z++) {
          if (Number(Math.abs(x) === half) + Number(z === z0 || z === z1) >= 2 && y === y0 && y0 > 1) continue
          cube(sit, x, y, z, z === z1 && Math.abs(x) <= bellyHalf ? 'belly' : 'body')
        }
  for (const s of [-1, 1]) {
    for (let x = 2; x <= 5; x++)
      for (let y = 0; y <= 1; y++)
        for (let z = -1; z <= 2; z++) {
          if (y === 1 && (x === 5 || z === -1)) continue
          cube(sit, s * x, y, z, 'body')
        }
    toes(sit, s * 3.6, 2.6, s * 0.35, 1.1)
  }
  arms.forEach((g, i) => {
    const s = i ? 1 : -1
    cube(g, s * 3, 6, 0, 'body')
    cube(g, s * 3, 5, 1, 'body')
    cube(g, s * 2.6, 4.2, 2.2, 'body')
    for (const dx of [-0.45, 0.45]) cube(g, s * 2.4 + dx, 3.6, 2.8, 'body').scale.setScalar(0.6)
  })
  const sitFace = new Map<string, THREE.Mesh>()
  for (let x = -5; x <= 5; x++)
    for (let y = 8; y <= 16; y++)
      for (let z = -3; z <= 4; z++) {
        const ends = Number(Math.abs(x) === 5) + Number(z === -3 || z === 4) + Number(y === 8 || y === 16)
        const slot: Slot = y === 8 && z >= 1 && Math.abs(x) <= 3 ? 'belly' : x === 0 && ((y >= 15 && z <= 0) || z === -3) ? 'stripe' : 'body'
        // 깎은 칸에는 반 칸 블록을 채워 계단을 반으로 나눠요. 옆과 아래 모서리, 정수리 두 단의 가장자리예요
        if (ends >= 2) {
          if (y < 15) bevel(sitHead, x, y, z, [-5, 5], [8, 16], [-3, 4], slot)
          continue
        }
        // 정수리는 두 단으로 깎아서 뚜껑을 얹은 것처럼 보이지 않고 둥글게 이어져요
        if (y === 16 && (Math.abs(x) >= 3 || z <= -1 || z >= 2)) {
          if (Math.abs(x) <= 3 && z >= -1 && z <= 2) bevel(sitHead, x, y, z, [-3, 3], [8, 16], [-1, 2], slot)
          continue
        }
        if (y === 15 && (Math.abs(x) === 5 || z === -3 || z === 4)) {
          bevel(sitHead, x, y, z, [-5, 5], [8, 15], [-3, 4], slot)
          continue
        }
        if (Math.abs(x) < 4 && y > 9 && y < 15 && z > -2 && z < 3) continue
        const m = cube(sitHead, x, y, z, slot)
        if (z === 4) sitFace.set(`${x},${y}`, m)
      }
  // 꼬리가 끊겼을 때 남는 뭉툭한 꼬리 뿌리. 꼬리가 있을 땐 첫 마디와 겹쳐서 안 보여요
  for (const [x, y] of [[1, 1], [2, 1], [1, 2], [2, 2]]) cube(sit, x, y, -4, 'body')
  // 꼬리는 바닥을 따라 옆과 뒤로 길게 깔렸다가 끝만 들려요
  const SIT_TAIL: [number, number, number, number][] = [
    [1, 1, -4, 2], [2, 1, -5, 2], [3, 1, -6, 2], [4, 1, -6, 2], [5, 1, -6, 2], [6, 1, -6, 2], [7, 1, -6, 2], [8, 2, -6, 2],
    [9, 3, -6, 2], [10, 4, -5, 1], [10, 5, -5, 1], [11, 6, -5, 1], [11, 7, -5, 1],
  ]
  SIT_TAIL.forEach(([x, y, z, size], i) => {
    for (let dx = 0; dx < size; dx++)
      for (let dy = 0; dy < size; dy++)
        for (let dz = 0; dz < size; dz++) cube(sitTail, x + dx, y + dy, z - dz, dy === size - 1 && dx === size - 1 && i % 2 ? 'stripe' : 'body', 'tail')
  })
  const question = new THREE.Group()
  // 물음표는 몸 색이라 흰 바탕에서도 또렷해요
  for (const [x, y] of QUESTION) {
    const c = new THREE.Mesh(BLOCK, mats.body)
    c.position.set(x - 1, y, 0)
    question.add(c)
  }
  question.scale.setScalar(1.2)
  question.position.set(3.5, 9.5, 2)
  question.visible = false
  sitHead.add(question)

  // 자는 모델: 몸을 동그랗게 말고 엎드려서 긴 꼬리로 몸 앞을 감싸요. 머리는 왼쪽 앞 바닥에 턱을 괴고 눈은 감은 한 줄이에요.
  // 다른 자세와 블록 크기가 같고, 머리는 네 발 모델의 머리와 같은 크기(가로 11, 높이 9, 깊이 8)라 잠들어도 비율이 그대로예요.
  // 무늬를 많이 넣으면 작은 크기에서 얼룩덜룩해 보여서, 등 가운데 줄무늬와 꼬리 마디만 밝은 톤이에요
  const sleep = new THREE.Group()
  const sleepTail = new THREE.Group()
  const placed = new Set<string>()
  const put = (parent: THREE.Object3D, x: number, y: number, z: number, slot: Slot, part: Part = 'body') => {
    const k = `${x},${y},${z}`
    if (placed.has(k)) return
    placed.add(k)
    cube(parent, x, y, z, slot, part)
  }
  // 머리: 네 발 모델의 머리처럼 모서리를 깎은 상자. 앞면(z 8)에 감은 눈 두 줄, 턱 밑은 밝은 배 색, 정수리와 뒤통수에 줄무늬
  for (let x = -11; x <= -1; x++)
    for (let y = 0; y <= 8; y++)
      for (let z = 1; z <= 8; z++) {
        const ends = Number(x === -11 || x === -1) + Number(y === 0 || y === 8) + Number(z === 1 || z === 8)
        if (ends >= 2) {
          bevel(sleep, x, y, z, [-11, -1], [0, 8], [1, 8], 'body')
          continue
        }
        const eye = z === 8 && y === 4 && (x === -10 || x === -9 || x === -3 || x === -2)
        put(sleep, x, y, z, eye ? 'eye' : y === 0 && z >= 4 && x >= -9 && x <= -3 ? 'belly' : x === -6 && (y === 8 || z === 1) ? 'stripe' : 'body')
      }
  // 몸 언덕: 네 발 모델의 몸통(가로 7, 높이 5, 길이 11)을 둥글게 만 덩어리. 머리 오른쪽 뒤에 있고 등 가운데에 줄무늬
  const moundTop = (x: number, z: number) => {
    const d = Math.hypot((x - 2) / 7, (z + 3) / 6)
    return d > 1 ? -1 : Math.round(5.5 * Math.sqrt(1 - d * d))
  }
  for (let x = -5; x <= 9; x++)
    for (let z = -9; z <= 3; z++) {
      const top = moundTop(x, z)
      if (top < 0) continue
      for (let y = 0; y <= top; y++) put(sleep, x, y, z, x === 2 && y === top ? 'stripe' : 'body')
      // 옆 칸보다 한 칸 낮으면 위에 반 칸 높이 블록을 얹어, 언덕의 계단이 반 칸씩 둥글게 이어져요
      if ([[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dz]) => moundTop(x + dx, z + dz) > top)) cube(sleep, x, top + 0.75, z, 'body').scale.y = 0.5
    }
  // 턱 옆에 접어 넣은 앞발 둘(네 발 모델의 발과 같은 두 칸 굵기)
  for (const x0 of [-13, 0]) for (let x = x0; x <= x0 + 1; x++) for (const z of [5, 6]) put(sleep, x, 0, z, 'body')
  // 꼬리: 몸 뒤에서 나와 오른쪽을 돌아 몸 앞을 낮게 감싸고, 끝이 코 앞에서 살짝 말려 올라가 머리에 거의 닿아요(C자로 닫혀요).
  // 네 발 모델의 꼬리처럼 뿌리는 세 칸, 가운데는 두 칸, 끝은 한 칸 굵기예요
  const SLEEP_TAIL: [number, number, number][] = [
    [6, -10, 3], [8, -9, 3], [9, -7, 3], [10, -5, 2], [10, -3, 2], [10, -1, 2], [9, 1, 2], [8, 3, 2], [7, 5, 2], [5, 6, 2], [3, 7, 2], [1, 8, 2], [-1, 9, 2], [-3, 9.5, 2], [-5, 10, 1], [-7, 10, 1], [-9, 10, 1], [-11, 10, 1], [-12, 9.5, 1],
  ]
  sleepTail.position.set(6, 0, -10)
  sleep.add(sleepTail)
  SLEEP_TAIL.forEach(([x, z, size], i) => {
    for (let dx = 0; dx < size; dx++)
      for (let dz = 0; dz < size; dz++)
        for (let y = 0; y < size; y++) put(sleepTail, x + dx, y, Math.round(z) + dz, y === size - 1 && i % 2 && dx === 0 ? 'stripe' : 'body', 'tail')
  })
  // 꼬리 끝: 코 앞에서 위로 말려 올라가요
  for (const [x, y, z] of [[-13, 1, 9], [-13, 2, 9], [-13, 3, 8]]) put(sleepTail, x, y, z, 'body', 'tail')
  // 꼬리가 끊겼을 때 남는 뭉툭한 꼬리 뿌리
  for (const [x, y] of [[5, 0], [6, 0], [5, 1], [6, 1]]) put(sleep, x, y, -9, 'body')

  return { walk, head, tail, legs, walkFace, sit, sitHead, sitTail, arms, sitFace, question, sleep, sleepTail }
}

/** 펫 하나를 canvas에 그려요. petScene의 createPetScene과 같은 함수를 돌려줘서 PetStage가 그대로 써요. */
export function createGeckoScene(canvas: HTMLCanvasElement, still: boolean, color: string) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true })
  renderer.setPixelRatio(Math.min(2, window.devicePixelRatio || 1))
  renderer.outputColorSpace = THREE.SRGBColorSpace
  renderer.toneMapping = THREE.ACESFilmicToneMapping
  renderer.setClearColor(0x000000, 0)

  const scene = new THREE.Scene()
  // 앞에서 부드럽게 비춰요. 옆면이 너무 어두우면 무거워 보여서 채움 빛을 넉넉히 둬요
  // 빛이 세면 화면을 정면으로 보는 밝은 면(매달렸을 때의 배)이 하얗게 날아가서, 전체 빛을 낮게 둬요
  // 아래에서 받는 빛(그늘)은 회색 대신 몸과 같은 색상의 진한 톤이에요(setColor). 그늘이 회색이면 칙칙해 보여요
  const hemi = new THREE.HemisphereLight('#ffffff', '#7d8796', 1.15)
  scene.add(hemi)
  const key = new THREE.DirectionalLight('#ffffff', 1.4)
  key.position.set(0.35, 1, 0.8)
  scene.add(key)
  const fill = new THREE.DirectionalLight('#ffffff', 0.55)
  fill.position.set(-0.8, 0.3, 0.6)
  scene.add(fill)

  const mats = makeMaterials()
  const g = makeGecko(mats)
  // root: 칸 안의 자리, tilt: 윗면이 보이게 살짝 숙이기, turn: 바라보는 쪽
  const root = new THREE.Group()
  const tilt = new THREE.Group()
  tilt.rotation.x = 0.3
  const turn = new THREE.Group()
  root.add(tilt)
  tilt.add(turn)
  turn.add(g.walk, g.sit, g.sleep)
  scene.add(root)
  // 바닥 그림자는 가장자리가 흐려지는 둥근 그림자예요. 테두리가 딱딱한 원보다 바닥에 앉은 느낌이 자연스러워요
  const shadowCanvas = document.createElement('canvas')
  shadowCanvas.width = shadowCanvas.height = 64
  const shadowPaint = shadowCanvas.getContext('2d')
  if (shadowPaint) {
    const fade = shadowPaint.createRadialGradient(32, 32, 0, 32, 32, 32)
    fade.addColorStop(0, 'rgba(0,0,0,1)')
    fade.addColorStop(0.55, 'rgba(0,0,0,0.6)')
    fade.addColorStop(1, 'rgba(0,0,0,0)')
    shadowPaint.fillStyle = fade
    shadowPaint.fillRect(0, 0, 64, 64)
  }
  const shadowMap = new THREE.CanvasTexture(shadowCanvas)
  const shadow = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.MeshBasicMaterial({ color: '#000', map: shadowMap, transparent: true, opacity: 0.2, depthWrite: false }))
  shadow.position.z = -40
  scene.add(shadow)

  // 공고 종이: 흰 종이에 옅은 회색 테두리, 작은 회색 칸(기업 로고 자리)과 글 줄 넷. 빛을 받지 않아 기울어도 회색으로 보이지 않아요
  const paperMats = [
    new THREE.MeshBasicMaterial({ color: '#ffffff', toneMapped: false }),
    new THREE.MeshBasicMaterial({ color: '#e4e7ec', toneMapped: false }),
    new THREE.MeshBasicMaterial({ color: '#c9d4e8', toneMapped: false }),
  ]
  const paper = new THREE.Group()
  {
    const card = new THREE.Mesh(new RoundedBoxGeometry(PAPER_W, PAPER_H, 0.8, 3, 0.6), paperMats[0])
    card.position.y = PAPER_H / 2
    const edge = new THREE.Mesh(new RoundedBoxGeometry(PAPER_W + 0.5, PAPER_H + 0.5, 0.6, 3, 0.8), paperMats[1])
    edge.position.set(0, PAPER_H / 2, -0.4)
    const logo = new THREE.Mesh(new RoundedBoxGeometry(3, 3, 0.3, 2, 0.4), paperMats[2])
    logo.position.set(-PAPER_W / 2 + 3, PAPER_H - 3.2, 0.5)
    paper.add(card, edge, logo)
    for (const [w, y] of [[9, PAPER_H - 7.6], [9, PAPER_H - 9.8], [7, PAPER_H - 12], [5, PAPER_H - 14.2]]) {
      const line = new THREE.Mesh(new RoundedBoxGeometry(w, 1, 0.3, 2, 0.4), paperMats[2])
      line.position.set(-PAPER_W / 2 + 1.8 + w / 2, y, 0.5)
      paper.add(line)
    }
  }
  paper.rotation.x = 0.3
  paper.visible = false
  scene.add(paper)

  // 칸은 위아래 30칸(블록 기준)을 보여줘요. 앉은 도마뱀이 칸의 절반을 조금 넘게 차지해요
  const VIEW = 30
  const camera = new THREE.OrthographicCamera(-1, 1, 1, -1, -200, 200)
  camera.position.z = 100
  const ground = -VIEW / 2 + 2.5
  let halfW = VIEW / 2

  const resize = () => {
    const w = canvas.clientWidth || 1
    const h = canvas.clientHeight || 1
    renderer.setSize(w, h, false)
    halfW = (VIEW / 2) * (w / h)
    Object.assign(camera, { left: -halfW, right: halfW, top: VIEW / 2, bottom: -VIEW / 2 })
    camera.updateProjectionMatrix()
  }
  resize()

  // 테마 색: 디자이너가 흔히 쓰는 같은 색상의 명도 단계예요. 몸은 메인 컬러를 조금 진하게,
  // 줄무늬는 한 단계, 배는 두 단계 밝게 하고 채도를 낮춰요. 색상(hue)은 그대로라 어느 테마든 한 가족으로 보여요
  const setColor = (hex: string) => {
    const hsl = { h: 0, s: 0, l: 0 }
    new THREE.Color(hex).getHSL(hsl)
    // 메인 컬러를 그대로 칠하면 블록 면마다 쨍하게 번쩍여서, 캐릭터 일러스트처럼 채도를 덜어 낸 같은 색상의 톤으로 칠해요.
    // 몸은 중간 밝기의 차분한 톤, 등줄무늬는 한 단계 밝고 옅게, 배는 거의 흰빛의 파스텔이에요. 어느 테마든 같은 비율이라 한 가족으로 보여요
    mats.body.color.setHSL(hsl.h, hsl.s * 0.72, Math.min(0.54, Math.max(0.44, hsl.l - 0.06)))
    mats.stripe.color.setHSL(hsl.h, hsl.s * 0.62, 0.7)
    mats.belly.color.setHSL(hsl.h, Math.min(1, hsl.s * 0.85), 0.8)
    // 배와 줄무늬는 화면을 정면으로 보는 면이 많아 위에서 오는 빛을 덜 받아 회색으로 탁해져서, 자기 색으로 은은하게 밝혀요
    mats.belly.emissive.copy(mats.belly.color).multiplyScalar(0.28)
    mats.stripe.emissive.copy(mats.stripe.color).multiplyScalar(0.18)
    mats.eye.color.setHSL(hsl.h, 0.45, 0.1)
    hemi.groundColor.setHSL(hsl.h, hsl.s * 0.55, 0.32)
  }
  setColor(color)

  let faceKey = ''
  /** mouth: 입을 그릴지. 싫어하는 얼굴(annoyed)이면 가운데가 올라간 ∧ 모양이에요. */
  const drawFace = (style: FaceStyle, mouth: boolean) => {
    const k = `${style}|${mouth}`
    if (k === faceKey) return
    faceKey = k
    for (const face of [g.walkFace, g.sitFace]) {
      for (const m of face.values()) m.material = mats.body
      const e = EYES[style]
      e.left.forEach((left, side) => {
        for (const [cx, cy] of e.cells) {
          const col = e.mirror && side ? (e.w ?? 3) - 1 - cx : cx
          const m = face.get(`${left + col},${10 + cy}`)
          if (m) m.material = mats.eye
        }
        if (e.shine) {
          const m = face.get(`${left + e.shine[0]},${10 + e.shine[1]}`)
          if (m) m.material = mats.shine
        }
      })
      if (mouth) {
        const cells = style === 'annoyed' ? [[-1, 9], [0, 10], [1, 9]] : [[-1, 9], [0, 9], [1, 9]]
        for (const [mx, my] of cells) {
          const m = face.get(`${mx},${my}`)
          if (m) m.material = mats.eye
        }
      }
    }
  }

  // 잠깐 떠다니다 사라지는 블록(달릴 때 흔적, 꽃가루, 땀방울, 끊긴 꼬리)
  interface Bit {
    obj: THREE.Object3D
    vx: number
    vy: number
    g: number
    life: number
    born: number
    spin: number
    floor?: number
  }
  const bits: Bit[] = []
  const fading = (hex: number) => new THREE.MeshStandardMaterial({ color: hex, roughness: 0.5, transparent: true })
  const spawn = (obj: THREE.Object3D, x: number, y: number, rest: Partial<Bit>) => {
    obj.position.set(x, y, 30)
    obj.rotation.x = 0.3
    scene.add(obj)
    bits.push({ obj, vx: 0, vy: 0, g: 0, life: 1, spin: 0, born: clock.getElapsedTime(), ...rest })
  }
  const bit = (hex: number, size: number) => {
    const m = new THREE.Mesh(BLOCK, fading(hex))
    m.scale.setScalar(size)
    return m
  }

  // three.js의 Clock은 그만 쓰라는 경고가 떠서, 켠 뒤 흐른 시간(초)만 재는 작은 시계로 대신해요
  const startedAt = performance.now()
  const clock = { getElapsedTime: () => (performance.now() - startedAt) / 1000 }
  let mood: PetMood = 'idle'
  let lookX = 0
  let x = 0
  let y = 0
  let dir = 1
  let yaw = 0.4
  let moodAt = 0
  let hopStart = -10
  let pokeAt = -10
  let nextHop = 3
  let hopFrom = 0
  let hopTo = 0
  let blinkAt = -1
  let nextBlink = 1.5
  let lastActive = 0
  let grabbed = false
  // 화면을 돌아다니는 빠르기(px/초, 위가 +)예요. 펫 칸을 옮기는 쪽(InAppPet)이 알려 줘요
  let moveX = 0
  let reading = false
  let moveY = 0
  // 컴퓨터가 얼마나 뜨거운지(0 보통, 1 조금 뜨거움, 2 뜨거움, 3 매우 뜨거움). macOS 앱이 발열 단계를 알려 줘요
  let heat = 0
  let nextSweat = 0
  let releaseAt = -10
  let swing = 0
  let swingSpeed = 0
  let tailGone = 0
  let snapAt = -10
  let flips: number[] = []
  let lastSign = 0
  let nextBit = 0
  let frame = 0
  let lastPose = ''
  let poseAt = -10
  let last = 0

  const dropTail = (vx: number) => {
    const now = clock.getElapsedTime()
    tailGone = now
    snapAt = now
    // 꼬리는 매달린 채 흔들 때만 빠져요. 화면이 가려져 한동안 그리지 않았어도 늘 매달린 네 발 모델의 꼬리를 떼요
    const from = g.tail
    const piece = from.clone(true)
    piece.traverse((o) => {
      const m = o as THREE.Mesh
      if (m.isMesh) m.material = (m.material as THREE.Material).clone()
      if (m.isMesh) (m.material as THREE.Material).transparent = true
    })
    from.parent?.add(piece)
    piece.updateMatrixWorld(true)
    scene.attach(piece)
    for (const t of [g.tail, g.sitTail, g.sleepTail]) t.visible = false
    // 매달린 채 끊기면 꼬리가 세로로 서 있어서, 바닥에 옆으로 길게 눕혀요. 흔든 쪽 칸 끝으로 튕겨 나가 도마뱀과 떨어진 바닥에 떨어져요
    // 꼬리는 뿌리에서 -z로 뻗고 끝이 +y로 말려 있어요. y로 반 바퀴 돌려 뿌리를 칸 끝에 두고 안쪽으로 뻗게 한 뒤,
    // x로 눕혀 말린 끝이 바닥 쪽으로 가게 해요. 위에서 살짝 내려다보는 각도(0.3)는 남겨요
    const side = Math.sign(vx) || 1
    piece.rotation.set(0.3 - Math.PI / 2, side * Math.PI / 2, 0)
    piece.scale.setScalar(1)
    // 말린 끝(뿌리보다 4칸 넘게 솟은 칸)은 숨겨서 바닥에 곧게 누운 꼬리로 보여요
    piece.traverse((o) => {
      if ((o as THREE.Mesh).isMesh && o.position.y > 4) o.visible = false
    })
    // 뿌리가 펫 칸 경계 근처에 오게 해서 꼬리가 칸 밖으로 많이 나가지 않아요. 도마뱀 발(±7칸)과는 충분히 떨어져요
    piece.position.x = side * (VIEW / 2 + 1)
    piece.updateMatrixWorld(true)
    const box = new THREE.Box3().setFromObject(piece)
    bits.push({ obj: piece, vx: 0, vy: 6, g: 70, life: 6.5, born: now, spin: 0, floor: ground - (box.min.y - piece.position.y) })
  }

  const render = () => {
    const t = clock.getElapsedTime()
    const dt = Math.min(0.05, t - last)
    last = t

    // 초기화: 네 발 모델을 기본으로 두고, 동작마다 앉은 모델이나 자는 모델로 바꿔 끼워요
    g.walk.visible = true
    g.sit.visible = false
    g.walk.rotation.set(0, 0, 0)
    g.walk.position.set(0, 0.5, 0)
    g.walk.scale.set(1, 1, 1)
    g.sit.position.set(0, 0.5, 0)
    g.sit.scale.set(1, 1, 1)
    g.head.rotation.set(0, 0, 0)
    g.sitHead.rotation.set(0, 0, 0)
    g.sleep.visible = false
    g.sleep.scale.set(1, 1, 1)
    g.tail.rotation.set(0, 0, 0)
    g.sitTail.rotation.set(0, 0, 0)
    g.legs.forEach((l) => l.rotation.set(0, 0, 0))
    g.arms.forEach((a) => a.rotation.set(0, 0, 0))
    g.question.visible = false
    paper.visible = false
    const seat = () => {
      g.walk.visible = false
      g.sit.visible = true
    }

    if (t > nextBlink) {
      blinkAt = t
      nextBlink = t + 2.5 + Math.random() * 3
    }
    const blinking = t < blinkAt + 0.12
    let style: FaceStyle = blinking ? 'blink' : 'open'
    let mouth = false
    let wantYaw = 0.45 + lookX * 0.5
    let hopY = 0
    let onWall = false

    if (!still) {
      const busy = mood === 'dance'
      if (grabbed) {
        // 고양이 목덜미 잡히듯: 목 뒤를 잡혀 머리는 위, 몸통은 아래로 늘어져요. 앞발은 위로 허우적, 뒷발은 아래로 버둥
        swingSpeed += (-38 * swing - 3 * swingSpeed) * dt
        swing = Math.max(-0.7, Math.min(0.7, swing + swingSpeed * dt))
        const hang = -1.5
        g.walk.rotation.x = hang
        g.walk.rotation.z = swing + Math.sin(t * 9) * 0.05
        g.walk.position.y = 2
        g.head.rotation.x = -hang - 0.12
        g.head.rotation.z = -swing * 0.4 + Math.sin(t * 9 + 1) * 0.05
        g.legs.forEach((l, i) => {
          const front = i < 2
          const phase = i % 2 ? Math.PI : 0
          l.rotation.x = front ? hang + Math.sin(t * 16 + phase) * 0.55 : -hang + Math.sin(t * 13 + phase) * 0.6
          l.rotation.z = (i % 2 ? 1 : -1) * (front ? 0.5 : 0.25)
        })
        g.tail.rotation.y = Math.sin(t * 7) * 0.35
        wantYaw = 0.15 + Math.sin(t * 2.5) * 0.1
        // 머리 꼭대기가 칸 위로 잘리지 않게, 매달린 몸 전체(머리 끝에서 꼬리 끝까지 27칸)가 칸 안에 들어오는 높이예요
        y = VIEW / 2 - 18 - ground
        x = 0
        // 찡그린 눈썹에 실눈, 입은 일자로 꾹. 가끔 질끈 감고, 꼬리가 빠진 순간만 깜짝 놀라요
        style = t - snapAt < 1 ? 'wide' : Math.floor(t * 2.5) % 4 === 3 ? 'blink' : 'annoyed'
        mouth = true
        if (t > nextBit) {
          nextBit = t + 0.25
          const side = Math.random() < 0.5 ? -1 : 1
          spawn(bit(0xbfe9ff, 0.7), x + side * 5, ground + y + 9, { vx: side * 8, vy: 10, g: 40, life: 0.6 })
        }
      } else if (t - releaseAt < 0.6 && y > 0) {
        // 놓으면 떨어져요
        y = Math.max(0, y - dt * 60)
        style = 'wide'
        g.legs.forEach((l, i) => (l.rotation.z = (i % 2 ? 1 : -1) * 0.7))
      } else if (busy) {
        // 분석하거나 자료를 받는 동안: 칸 안을 왔다 갔다 다다다 달려요. 대각선 발을 번갈아 내딛어요
        y = Math.abs(Math.sin(t * 16)) * 0.6
        if (x > halfW - 12) dir = -1
        if (x < -halfW + 12) dir = 1
        x += dir * 14 * dt
        wantYaw = dir * 1.35
        g.legs.forEach((l, i) => (l.rotation.x = Math.sin(t * 16 + (i === 0 || i === 3 ? 0 : Math.PI)) * 0.9))
        g.walk.rotation.x = Math.sin(t * 32) * 0.04
        if (t > nextBit) {
          nextBit = t + 0.07
          spawn(bit(Math.random() < 0.5 ? mats.stripe.color.getHex() : mats.belly.color.getHex(), 0.6 + Math.random() * 0.5), x - dir * 7, ground + 1 + Math.random() * 6, {
            vx: -dir * (4 + Math.random() * 6),
            life: 0.45,
            spin: Math.random() * 6 - 3,
          })
        }
        lastActive = t
      } else if (moveX || moveY) {
        // 화면을 돌아다닐 때. 옆으로는 옆모습으로 걷고, 위아래로는 배와 얼굴을 보이며 네 발로 기어요. 대각선 발을 번갈아 내딛어요
        const step = t * 11
        const pair = (i: number) => (i === 0 || i === 3 ? 0 : Math.PI)
        // 칸이 통째로 움직이니 도마뱀은 칸 가운데로 돌아와요
        x += (0 - x) * Math.min(1, dt * 4)
        if (Math.abs(moveY) > Math.abs(moveX)) {
          // 위아래로 갈 때는 사다리를 타는 캐릭터처럼 몸을 세우고 뒤돌아 등을 보여요. 머리는 늘 위이고(내려갈 때도 뒤로 살금살금),
          // 앞발을 번갈아 머리 옆으로 쭉 뻗고 뒷발로 밀어 올려요. 위에서 본 납작한 실루엣은 진짜 도마뱀 같아 징그러워서 쓰지 않아요.
          // 몸을 세운 뒤 통째로 반 바퀴 돌려 등이 화면 쪽이에요. 크기는 매달릴 때와 같아요
          const up = moveY > 0
          onWall = true
          const hang = -1.5
          const climb = up ? step : -step * 0.8
          wantYaw = Math.PI
          g.walk.rotation.x = hang
          g.walk.rotation.z = Math.sin(climb) * 0.07
          g.walk.position.y = 2
          g.head.rotation.x = -hang - 0.12
          // 가끔 어깨 너머로 고개를 살짝 돌려요
          g.head.rotation.y = Math.sin(t * 0.8) * 0.3
          // 대각선 짝(앞왼과 뒤오른, 앞오른과 뒤왼)이 함께 움직여요. 앞발은 머리 위로 뻗었다가 벽을 짚고 끌어내리고,
          // 뒷발은 몸 아래로 밀어내요. 다리는 벽 쪽(배 쪽)으로만 움직이고 등 너머로 넘어가지 않아요. 옮기는 발만 벽에서 살짝 들려요
          g.legs.forEach((l, i) => {
            const front = i < 2
            const phase = climb + pair(i)
            const reach = Math.sin(phase)
            const lift = Math.max(0, Math.cos(phase))
            l.rotation.x = front ? hang + 0.35 - reach * 0.35 : -hang - 0.35 + reach * 0.35
            l.rotation.z = (i % 2 ? 1 : -1) * ((front ? 0.5 : 0.35) + lift * 0.25)
          })
          g.tail.rotation.y = Math.sin(climb) * 0.35
          y = CLIMB_Y - ground + Math.max(0, Math.sin(climb * 2)) * 0.5
        } else {
          // 옆으로 갈 때는 옆모습으로 종종종 걸어요
          // 도마뱀은 머리를 낮게 들고 걸어서, 코를 앞아래로 숙이고 얼굴 앞면이 조금 보이게 덜 돌려요
          wantYaw = Math.sign(moveX) * 1.15
          g.head.rotation.x = 0.3
          y = Math.abs(Math.sin(step)) * 0.4
          // 도마뱀처럼 다리를 옆으로 벌리고, 걸음마다 몸과 꼬리를 좌우로 흔들어요
          g.legs.forEach((l, i) => {
            l.rotation.x = Math.sin(step + pair(i)) * 0.7
            l.rotation.z = (i % 2 ? 1 : -1) * 0.45
          })
          g.walk.position.y = -0.8
          g.walk.rotation.y = Math.sin(step) * 0.14
          g.tail.rotation.y = -Math.sin(step) * 0.35
        }
        lastActive = t
      } else if (mood === 'happy' || t - hopStart < 1.4) {
        // 끝났거나 눌렸을 때: 앉은 채 점프하며 두 앞발을 번쩍, 꽃가루
        seat()
        const age = t - Math.max(hopStart, moodAt)
        if (age < 0.05 && !still) {
          const colors = [mats.body.color.getHex(), mats.belly.color.getHex(), mats.stripe.color.getHex(), 0xffffff]
          for (let i = 0; i < 18; i++)
            spawn(bit(colors[i % 4], 0.5 + Math.random() * 0.4), x + Math.random() * 4 - 2, ground + 10, {
              vx: Math.random() * 30 - 15,
              vy: 18 + Math.random() * 18,
              g: 60,
              life: 1.2,
              spin: Math.random() * 10 - 5,
            })
        }
        hopY = Math.max(0, Math.sin(Math.min(age, 0.6) / 0.6 * Math.PI)) * 4
        // 두 팔을 머리 위로 V자로 번쩍. 꼬리는 팔과 겹치지 않게 뒤로 보내요
        g.arms.forEach((a, i) => {
          a.rotation.z = (i ? 1 : -1) * (2.4 + Math.sin(t * 12 + i) * 0.2)
          a.rotation.x = -0.6
        })
        g.sitTail.rotation.y = -0.6 + Math.sin(t * 9) * 0.15
        style = 'happy'
        mouth = true
        wantYaw = 0.25
        lastActive = t
      } else if (mood === 'error') {
        // 실패했을 때: 앉아서 고개를 갸웃하고 머리 위에 물음표
        seat()
        g.question.visible = true
        g.question.position.y = 9.5 + Math.sin(t * 3) * 0.4
        g.sitHead.rotation.z = 0.15 + Math.sin(t * 0.8) * 0.05
        wantYaw = 0.3
        lastActive = t
      } else if (mood === 'talk') {
        seat()
        mouth = Math.sin(t * 14) > 0
        g.arms[1].rotation.z = 0.6 + Math.sin(t * 4) * 0.3
        wantYaw = 0.3
        lastActive = t
      } else if (reading) {
        // 공고 탐색, 추천 공고: 공고 종이 오른쪽 가장자리에 세로로 착 달라붙어 얼굴을 내밀고 같이 봐요.
        // 매달렸을 때처럼 몸을 세우고, 앞발은 위쪽 가장자리를, 뒷발은 아래쪽 가장자리를 붙잡아요. 꼬리는 아래로 늘어져 살랑여요
        paper.visible = true
        paper.position.set(PAPER_X, ground, -6)
        x = PEEK_X
        y = CLIMB_Y - ground
        const hang = -1.5
        g.walk.rotation.x = hang
        g.walk.position.y = 2
        g.head.rotation.x = -hang - 0.12
        g.head.rotation.z = 0.12 + Math.sin(t * 0.9) * 0.05
        g.legs.forEach((l, i) => {
          const front = i < 2
          l.rotation.x = front ? hang - 0.2 : -hang + 0.2
          l.rotation.z = i % 2 ? 0.25 : -0.7
        })
        g.tail.rotation.y = Math.sin(t * 1.5) * 0.15
        wantYaw = -0.2
        lastActive = t
      } else if (t - lastActive > SLEEP_AFTER) {
        // 오래 가만히 두면 몸을 동그랗게 말고 꼬리로 감싼 채 잠들어요. 숨 쉴 때 등이 천천히 오르내려요
        g.walk.visible = false
        g.sleep.visible = true
        g.sleep.scale.set(1, 1 + Math.sin(t * 1.6) * 0.03, 1)
        g.sleep.position.set(0, SLEEP_Y, 0)
        x += (0 - x) * Math.min(1, dt * 4)
        style = 'blink'
        wantYaw = 0.2
        if (t > nextBit) {
          nextBit = t + 1.6
          const zed = new THREE.Group()
          const mat = fading(mats.stripe.color.getHex())
          // 대각선을 두 칸 굵기로 해서 작아도 Z로 읽혀요
          for (const [zx, zy] of [[0, 3], [1, 3], [2, 3], [3, 3], [2, 2], [3, 2], [1, 1], [2, 1], [0, 0], [1, 0], [2, 0], [3, 0]]) {
            const c = new THREE.Mesh(BLOCK, mat)
            c.scale.setScalar(0.5)
            c.position.set(zx * 0.5, zy * 0.5, 0)
            zed.add(c)
          }
          spawn(zed, x + 6, ground + 17, { vx: 1.5, vy: 2.5, life: 2.2 })
        }
      } else {
        // 평소: 앉아서 숨 쉬듯 들썩이고 두리번거리다가, 가끔 폴짝폴짝 뛰어 자리를 옮겨요
        // 많이 더우면 늘어져서 뛰지 않아요
        const hopping = heat < 2 && t >= nextHop && t < nextHop + 0.5
        if (hopping) {
          if (hopFrom === hopTo) {
            hopFrom = x
            hopTo = Math.max(-halfW + 12, Math.min(halfW - 12, x + (Math.random() < 0.5 ? -1 : 1) * (4 + Math.random() * 5)))
            if (Math.abs(hopTo - hopFrom) < 1) hopTo = -hopFrom
          }
          const p = (t - nextHop) / 0.5
          x = hopFrom + (hopTo - hopFrom) * p
          hopY = Math.sin(p * Math.PI) * 4
          wantYaw = Math.sign(hopTo - hopFrom) * 1.25
          g.walk.rotation.x = (p - 0.5) * 0.5
          g.legs[0].rotation.x = g.legs[1].rotation.x = -0.9
          g.legs[2].rotation.x = g.legs[3].rotation.x = 0.9
        } else {
          if (t >= nextHop + 0.5) {
            // 한 번 뛰고 나면 가끔 한 번 더 이어서 뛰어요
            nextHop = t + (Math.random() < 0.4 ? 0.15 : 4 + Math.random() * 6)
            hopFrom = hopTo = x
          }
          seat()
          g.sit.scale.y = 1 + Math.sin(t * 2) * 0.015
          g.sitHead.rotation.z = Math.sin(t * 1.1) * 0.05
          g.sitTail.rotation.y = Math.sin(t * 2.2) * 0.15
          wantYaw += Math.sin(t * 0.35) * 0.12
          // 더울 때: 이마에서 땀이 흐르고, 더 뜨거우면 한 손으로 부채질, 아주 뜨거우면 축 늘어져 헥헥거려요
          if (heat >= 1 && t > nextSweat) {
            nextSweat = t + 2.6 / heat
            const side = Math.random() < 0.5 ? -1 : 1
            spawn(bit(0xbfe9ff, 0.6), x + side * (3 + Math.random() * 2), ground + 14, { vx: side * 2, vy: 3, g: 30, life: 0.9 })
          }
          if (heat >= 2) {
            g.arms[1].rotation.z = 1.5 + Math.sin(t * 18) * 0.35
            g.arms[1].rotation.x = -0.4
            g.sitHead.rotation.x = 0.1
            wantYaw = 0.3
          }
          if (heat >= 3) {
            g.sit.scale.y = 0.95 + Math.sin(t * 7) * 0.025
            g.sitHead.rotation.x = 0.18
            g.sitTail.rotation.y = Math.sin(t * 0.8) * 0.05
            style = blinking ? 'blink' : 'annoyed'
            mouth = Math.sin(t * 8) > 0
          }
        }
      }
      // 달리거나 매달리거나 떨어지는 중이 아니면 바닥에 앉아요. 동작이 바뀌어도 공중에 뜬 채 남지 않아요
      if (!grabbed && !busy && !moveX && !moveY && !reading && t - releaseAt >= 0.6) y = 0
      // 놓은 뒤에는 흔들림이 잦아들어요
      if (!grabbed) {
        swingSpeed += (-38 * swing - 9 * swingSpeed) * dt
        swing += swingSpeed * dt
      }
    } else {
      g.walk.visible = false
      g.sit.visible = true
    }

    // 꼬리 다시 자라기
    if (tailGone) {
      const grown = t - tailGone - REGROW
      if (grown > 0) {
        const k = Math.min(1, grown / 1.5)
        for (const tl of [g.tail, g.sitTail, g.sleepTail]) {
          tl.visible = true
          tl.scale.setScalar(0.05 + 0.95 * k)
        }
        if (k >= 1) tailGone = 0
      }
    }

    // 자세 모델(네 발, 앉기, 자기)이 바뀌는 순간 툭 바뀌어 보이지 않게, 0.2초 동안 살짝 눌렸다 펴져요(크기는 그대로예요)
    const pose = g.sleep.visible ? 'sleep' : g.sit.visible ? 'sit' : 'walk'
    if (pose !== lastPose) {
      lastPose = pose
      poseAt = t
    }
    const settle = (1 - Math.min(1, (t - poseAt) / 0.2)) ** 2
    root.scale.set(1 + 0.04 * settle, 1 - 0.07 * settle, 1 + 0.04 * settle)
    yaw += (wantYaw - yaw) * Math.min(1, dt * 6)
    turn.rotation.y = yaw
    drawFace(style, mouth)
    root.position.set(x, ground + y + hopY, 0)
    const lift = paper.visible ? 0 : y + hopY
    const k = Math.max(0.35, 1 - lift / 20)
    shadow.position.set(paper.visible ? PAPER_X + 2 : x, ground - 0.4, -40)
    shadow.scale.set((paper.visible ? 12 : 8) * k, 1.5 * k, 1)
    ;(shadow.material as THREE.MeshBasicMaterial).opacity = onWall ? 0 : (grabbed ? 0.08 : document.documentElement.classList.contains('dark') ? 0.45 : 0.22) * k

    for (let i = bits.length - 1; i >= 0; i--) {
      const b = bits[i]
      const age = t - b.born
      b.vy -= b.g * dt
      b.obj.position.x += b.vx * dt
      b.obj.position.y += b.vy * dt
      if (b.floor !== undefined) {
        // 끊긴 꼬리: 바닥에 떨어져서 꿈틀대다 사라져요
        if (b.obj.position.y < b.floor) {
          b.obj.position.y = b.floor
          b.vy = 0
          b.vx *= 0.8
        }
        const wiggle = Math.max(0, 1 - age / 4)
        b.obj.rotation.z = Math.sin(age * 24) * 0.35 * wiggle
      } else b.obj.rotation.z += b.spin * dt
      const fade = b.floor !== undefined ? Math.max(0, Math.min(1, (b.life - age) / 1.5)) : Math.max(0, 1 - age / b.life)
      b.obj.traverse((o) => {
        const m = o as THREE.Mesh
        if (m.isMesh) (m.material as THREE.MeshStandardMaterial).opacity = fade
      })
      if (age > b.life) {
        scene.remove(b.obj)
        b.obj.traverse((o) => {
          const m = o as THREE.Mesh
          if (m.isMesh && m.material !== mats.body) (m.material as THREE.Material).dispose()
        })
        bits.splice(i, 1)
      }
    }

    renderer.render(scene, camera)
  }

  const loop = () => {
    frame = requestAnimationFrame(loop)
    if (document.hidden) return
    render()
  }
  if (still) render()
  else loop()

  return {
    setMood(next: PetMood) {
      if (next !== mood) {
        moodAt = clock.getElapsedTime()
        lastActive = moodAt
      }
      mood = next
      if (still) render()
    },
    look(value: number) {
      const next = Math.max(-1, Math.min(1, value))
      if (Math.abs(next - lookX) > 0.02) lastActive = clock.getElapsedTime()
      lookX = next
    },
    /** 공고를 늘어놓은 화면을 보는 중이면 공고 종이에 매달려 같이 봐요. */
    read(on: boolean) {
      if (on === reading) return
      reading = on
      lastActive = clock.getElapsedTime()
      if (still) render()
    },
    /** 바로 잠들어요. 개발 서버의 `window.__pet`으로 자는 모습을 볼 때 써요. */
    nap() {
      lastActive = clock.getElapsedTime() - SLEEP_AFTER - 1
    },
    /** 컴퓨터가 뜨거운 정도(0에서 3)예요. macOS 앱이 알려 준 발열 단계를 따라 땀, 부채질, 헥헥거림이 늘어요. */
    setHeat(level: number) {
      heat = Math.max(0, Math.min(3, Math.round(level)))
      if (still) render()
    },
    /** 화면을 돌아다니는 빠르기(px/초, 위가 +)예요. 둘 다 0이면 멈춰요. */
    move(vx: number, vy: number) {
      moveX = vx
      moveY = vy
      if (vx || vy) lastActive = clock.getElapsedTime()
      if (still) render()
    },
    /** 잡거나 놓아요. */
    grab(on: boolean) {
      if (on === grabbed) return
      grabbed = on
      lastActive = clock.getElapsedTime()
      if (!on) releaseAt = clock.getElapsedTime()
      else flips = []
      if (still) render()
    },
    /** 끌려간 거리(px)예요. 끄는 쪽 반대로 흔들리고, 짧은 시간에 여러 번 세게 흔들면 꼬리가 빠져요. */
    pull(dx: number) {
      swingSpeed -= dx * 0.05
      if (!grabbed || tailGone || Math.abs(dx) < SHAKE_PX) return
      const now = clock.getElapsedTime()
      const sign = Math.sign(dx)
      if (sign !== lastSign) {
        lastSign = sign
        flips.push(now)
      }
      flips = flips.filter((f) => now - f < SHAKE_WINDOW)
      if (flips.length >= SHAKE_FLIPS) {
        dropTail(sign * 12)
        flips = []
      }
    },
    hop() {
      hopStart = clock.getElapsedTime()
      pokeAt = hopStart
      lastActive = hopStart
      if (still) render()
    },
    setColor(hex: string) {
      setColor(hex)
      if (still) render()
    },
    resize() {
      resize()
      render()
    },
    dispose() {
      cancelAnimationFrame(frame)
      scene.traverse((object) => {
        const m = object as THREE.Mesh
        if (!m.isMesh) return
        for (const material of Array.isArray(m.material) ? m.material : [m.material]) material.dispose()
      })
      shadow.geometry.dispose()
      shadowMap.dispose()
      paper.traverse((o) => (o as THREE.Mesh).geometry?.dispose())
      renderer.dispose()
      void pokeAt
    },
  }
}
