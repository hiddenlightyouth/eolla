// 강아지 종족. 네 발로 앉은 몸(mammal.mjs)에 주둥이, 코, 귀, 꼬리를 더한다.
// 색은 종족 파일의 종별 털색 몇 가지 중 하나(분양 때 무작위, 알부터 같은 색)이고, 여기 coat에는 포인트 색만 둔다(앱 PetTint). 무료 품종은 무늬가 다르고, 유료 품종(paid)은 머리와 몸 치수, 털 구름, 귀, 주둥이, 꼬리까지 바뀌어 실루엣만 봐도 품종이 보인다(docs/eolla-rules.md 7절).
// quirk: 품종 버릇 동작(앱 PetScene이 재생). 무료는 종족 공통(꼬리 흔들기), 유료는 품종마다 다르다.
// shape: dims(품종 전용 치수, mammal.mjs), cloud(털 구름), ear('none' 털에 묻힌 귀, 'nub' 갈기 위 작고 둥근 귀, 'droop' 기본, 'erect' 선 세모 귀, 'big' 크게 선 귀, 'pom' 곱슬 방울 귀, 'tiny' 털에 묻힌 작은 귀),
//        muzzle('broad' 넓적하고 짧은 주둥이, 'fox' 좁고 긴 주둥이, 'tiny' 아주 작은 주둥이, 'none' 코만), tail('curl' 등 위로 말림, 'stub' 꼬리 없는 하트 엉덩이, 'pom' 방울 꼬리, 'puff' 등 위 털 뭉치, 'fan' 부채 꼬리),
//        fur('pom' 머리와 다리 방울 털, 'long' 솜뭉치 갈기), legs('short'), cheeks(흰 볼)
import { tailLine } from '../shapes.mjs'
import { mammalEntry, cloud } from '../mammal.mjs'

export const DOG_BREEDS = [
  // 무료 셋. 모양(무늬)은 품종마다 하나, 색은 종족 파일(dog.family.json)의 털색 몇 가지 중 하나다.
  { id: 'nureong', name: '누렁이', blaze: true, coat: { nose: '3A2E2A' } },
  { id: 'baekgu', name: '흰둥이', coat: { nose: '3A2E2A' } },
  { id: 'spotty', name: '점박이', patch: true, coat: { nose: '3A2E2A' } },
  // 유료: 비숑. 머리 전체가 솜사탕 공이고 귀는 털에 묻힌다. 까만 눈과 코가 얼굴 가운데에 모여 있다. 등 위에 털 뭉치 꼬리.
  { id: 'bichon', name: '비숑', paid: true, quirk: 'bounce',
    shape: { dims: { headY: 1, eyeX: -1 }, ear: 'none', muzzle: 'none', tail: 'puff', fur: 'long', paws: 'pom', cloud: { top: true, grow: 1.6, growY: 1.8, growZ: 1.6, lift: 0.4, chest: 'body', tufts: false } },
    coat: { nose: '2A211D', mark: 'belly' } },
  // 유료: 차우차우. 머리를 감싸는 커다란 사자 갈기, 갈기 위에 작고 둥근 귀, 넓적하고 짧은 주둥이와 큰 까만 코,
  // 통통한 몸과 등 위로 말린 굵은 꼬리. 버릇은 갈기 부풀리기. 혀는 내밀지 않는다(EOLLA-351).
  { id: 'chowchow', name: '차우차우', paid: true, quirk: 'puff',
    shape: { dims: { headX: 1, hw: 1 }, ear: 'nub', muzzle: 'broad', tail: 'curl', fur: 'long', cloud: { grow: 4, growY: 3.6, lift: -1.2, slot: 'body', tip: 'body', chest: 'body' } },
    coat: { nose: '1E1816', mark: 'body' } },
  // 유료: 웰시코기. 아주 짧은 다리와 긴 몸, 머리보다 큰 세모 귀, 밝은 이마 줄과 가슴, 꼬리 없는 하트 모양 밝은 엉덩이.
  { id: 'corgi', name: '웰시코기', paid: true, quirk: 'wiggle', blaze: true, shape: { dims: { depth: 3 }, ear: 'big', legs: 'short', tail: 'stub', cheeks: true, blaze: 'wide', butt: true },
    coat: { nose: '2E2420', mark: 'body' } },
  // 유료: 토이푸들(곰돌이 컷). 머리 전체가 매끈하고 둥근 털 공, 앞으로 볼록 나온 밝은 주둥이, 볼 옆에 붙은 둥근 귀,
  // 몸과 다리까지 털이 꽉 차 통통하다. 머리 위에만 곱슬을 얹으면 파마처럼 보여서(사용자 의견) 몸 전체를 털로 감쌌다.
  { id: 'poodle', name: '푸들', paid: true, quirk: 'beg',
    shape: { ear: 'pom', muzzle: 'teddy', tail: 'pom', fur: 'teddy', paws: 'pom', cloud: { top: true, grow: 0.8, growY: 0.8, growZ: 0.8, lift: 0.4, chest: 'body', tufts: false } },
    coat: { nose: '2E2420' } },
  // 유료: 포메라니안. 몸까지 감싸는 커다란 밝은 털 공, 털 위로 빼꼼 나온 작은 귀, 아주 작은 주둥이, 등에 얹은 부채 꼬리.
  { id: 'pomeranian', name: '포메라니안', paid: true, quirk: 'spin',
    shape: { ear: 'tiny', muzzle: 'tiny', tail: 'fan', fur: 'long', cloud: { grow: 3.2, growY: 3.4, lift: -1.6, slot: 'belly', tip: 'belly', chest: 'belly' } },
    coat: { nose: '2E2420', mark: 'body' } },
]

function features(size, breed) {
  const H = size.head, E = size.eye, t = size.trait, shape = breed.shape ?? {}
  const rows = t >= 0.75 ? 2 : 1
  const half = shape.muzzle === 'fox' ? 1 : shape.muzzle === 'tiny' ? 1 : t >= 0.75 ? 2 : 1
  return {
    tailW: [2, 2],
    bibGap: 1,
    tailLinePaint: (f) => (f > 0.75 ? 'belly' : 'body'),
    tailTipPaint: (f) => (f > 0.75 ? 'belly' : undefined), // 잠 꼬리의 끝 색. 앉은 꼬리와 같은 흰 끝이다(EOLLA-34)
    tailKind: shape.tail ?? 'dog', // 걷기와 잠 자세의 품종 꼬리(poses.mjs). 기본은 짧게 솟는 강아지 꼬리
    fur: shape.fur === 'long' ? 'long' : undefined,
    headPaint: (x, y, z) => {
      // 이마의 밝은 줄. 넓은 줄(웰시코기)은 주둥이까지 이어 흰 볼과 만난다. 눈 사이에서 끊기면 콧등에 주황 띠가 끼어 보였다(EOLLA-343).
      if (breed.blaze && z === H.z1 && Math.abs(x) <= (shape.blaze === 'wide' ? 1 : 0) && (shape.blaze === 'wide' || y > E.y)) return 'belly'
      // 흰 볼. 볼 위 줄까지 칠해 홍조가 흰 볼 안에 들어가게 한다. 아기는 홍조가 주황과 흰색 경계에 걸쳐 얼룩처럼 보였다(EOLLA-343).
      if (shape.cheeks && z === H.z1 && Math.abs(x) >= 2 && y <= E.y - 0.5) return 'belly'
      return undefined
    },
    // 걷는 몸통: 점박이는 등 뒤쪽 한쪽에 얼룩, 흰 엉덩이 품종(웰시코기)은 엉덩이 아래가 밝다.
    // 점박이: 양 옆구리에 큰 얼룩 하나씩과 등에 얼룩 하나. 예전에는 화면에서 안 보이는 쪽 등에만 작게 있어 점박이인데 점이 없었다(2026-11-22).
    walkPaint: (x, y, z, w) => (shape.butt && !w.hold && z <= w.z0 + 1 && y <= w.y0 + 2 ? 'belly' : breed.patch && ((y >= w.y1 - 1 && z >= w.z0 + 1 && z <= w.z0 + 3) || (Math.abs(x) === w.half && y >= w.y0 + 1 && y <= w.y0 + 3 && z >= w.z1 - 4 && z <= w.z1 - 2)) ? 'mark' : undefined),
    // 앉은 몸은 옆구리가 엉덩이와 꼬리에 가려, 위에서 보이는 등과 화면 쪽(-x) 어깨에 얼룩을 둔다.
    torsoPaint: (x, y, z, hw, z0, y1) => (shape.butt && z === z0 && y <= 4 ? 'belly' : breed.patch && ((z <= z0 + 1 && y >= y1 - 1) || (x <= -hw + 1 && y >= y1 - 2 && z >= z0 + 1)) ? 'mark' : undefined),
    parts: (b) => {
      // 주둥이: 기본은 짧고 통통하게, 여우 주둥이는 좁고 길게, 작은 주둥이는 코만 살짝. 아기는 한 칸 위에 둔다.
      const m0 = H.y0 + (t < 0.75 ? 1 : 0), m1 = m0 + (shape.muzzle === 'tiny' ? 0 : rows - 1)
      // 기본 주둥이는 꼬마부터 두 칸 내민다. 한 칸이면 코가 눈 바로 밑에 붙어 햄스터처럼 보였다(2026-11-22, 디자인 점검).
      const len = shape.muzzle === 'fox' ? 2 : shape.muzzle === 'tiny' ? 0 : !shape.muzzle && t >= 0.75 ? 2 : 1
      // 상자 주둥이의 코. 상자는 끝 칸이 반 칸이라 앞면(front)이 칸 끝보다 반 칸 안쪽이고, 코 뒤의 앞 위 모서리는 깎여 있다.
      // 칸 끝에 맞춰 두니 옆에서 코가 주둥이와 떨어져 떠 보였다. 앞면에 붙이고 깎인 자리를 코 폭만큼 메운다(EOLLA-380).
      const boxNose = (top, front, y, [w, h]) => {
        b.half(0, top + 0.25, front - 0.25, [w - 0.1, 0.5, 0.5], 'belly', 'head')
        b.half(0, y, front + 0.06, [w, h, 0.14], 'nose', 'head')
      }
      if (shape.muzzle === 'broad') {
        // 차우차우: 넓적하고 짧게 튀어나온 밝은 주둥이에 큰 까만 코.
        const w = t >= 1 ? 2 : 1, top = H.y0 + (t >= 0.75 ? 1 : 0) + (t < 0.75 ? 1 : 0)
        b.box([-w, w], [H.y0 + (t < 0.75 ? 1 : 0), top], [H.z1 - 1, H.z1 + 1], () => 'belly', 'head', { solid: true })
        boxNose(top, H.z1 + 1, top + 0.25, [t >= 0.75 ? 1.8 : 1.3, 0.9])
      } else if (shape.muzzle === 'none') {
        // 비숑: 털에 묻힌 동그란 주둥이가 눈 아래로 살짝 볼록 나오고 그 위에 까만 코. 코만 붙이면 하얀 판에 눈코만 떠 두부처럼 보였다(EOLLA-343).
        // 아기와 꼬마는 눈이 커서 주둥이를 내밀면 코가 눈에 붙었다. 어른만 주둥이를 두고 아기와 꼬마는 코만 둔다.
        if (t >= 1) {
          b.half(0, E.y - 1.2 - 1.1, H.z1 + 0.8, [3, 2.2, 1.6], 'body', 'head')
          b.half(0, E.y - 1.25, H.z1 + 1.65, [1.1, 0.7, 0.14], 'nose', 'head')
        } else b.half(0, E.y - (t >= 0.75 ? 1.35 : 1.2), H.z1 + 0.56, [t >= 0.75 ? 1.1 : 0.9, 0.8, 0.14], 'nose', 'head')
      }
      else if (shape.muzzle === 'teddy') {
        // 푸들 곰돌이 컷: 눈 아래로 둥글게 볼록 나온 밝은 주둥이와 그 위의 까만 코
        const w = t >= 1 ? 3.4 : t >= 0.75 ? 2.8 : 2.2, h = t >= 1 ? 2.4 : 2
        b.half(0, E.y - 0.6 - h / 2, H.z1 + 0.5, [w, h, 1.4], 'belly', 'head')
        b.half(0, E.y - 0.75, H.z1 + 1.25, [t >= 0.75 ? 1.2 : 0.9, 0.7, 0.2], 'nose', 'head')
      }
      else if (shape.muzzle === 'tiny') {
        // 포메라니안: 눈 바로 아래 짧은 여우 주둥이와 까만 코. 머리 아래 끝에 코만 두면 눈과 멀어져 가슴 털 위에 떠 보였다(EOLLA-343).
        const w = t >= 1 ? 2.4 : 2, h = t >= 1 ? 1.6 : 1.3, d = t >= 0.75 ? 1.2 : 0.9, gap = t >= 1 ? 1 : t >= 0.75 ? 0.85 : 1.35
        b.half(0, E.y - gap - h / 2, H.z1 + d / 2, [w, h, d], 'belly', 'head')
        b.half(0, E.y - gap - 0.05, H.z1 + d + 0.05, [t >= 0.75 ? 1 : 0.8, 0.7, 0.14], 'nose', 'head')
      }
      else {
      b.box([-half, half], [m0, m1], [H.z1 - 1, H.z1 + len], () => 'belly', 'head', { solid: true })
      boxNose(m1, H.z1 + len, m1 + 0.2, [1.1, 0.7])
      }
      const ear = shape.ear ?? 'droop'
      for (const s of ear === 'none' ? [] : [-1, 1]) {
        if (ear === 'nub') {
          // 갈기 위 작고 둥근 귀: 머리 위 바깥쪽에 납작한 반원.
          const x0 = H.x - 2, top = H.y1 + (t >= 0.75 ? 2 : 1)
          for (let x = x0; x <= H.x - 1; x++) for (let z = 0; z <= 1; z++) for (let y = b.headTop(x, z) + 1; y <= top; y++) b.put(s * x, y, z, 'mark', 'head', true)
          b.half(s * (x0 + 0.5), top + 0.4, 0.5, [1.6, 0.6, 1.8], 'mark', 'head')
          continue
        }
        if (ear === 'erect' || ear === 'big' || ear === 'tiny') {
          // 선 귀: 머리 위 바깥 모서리에 세모로 솟는다. 큰 귀(웰시코기)는 한 줄 더 높고 넓다. 작은 귀는 털에 묻혀 한 칸만.
          // 큰 귀(웰시코기)도 머리 위 네 칸까지. 여섯 칸이면 머리보다 커 여우나 토끼처럼 보였다(2026-11-22, 디자인 점검).
          const tall = ear === 'big' ? (t >= 1 ? 4 : t >= 0.75 ? 3 : 2) : ear === 'tiny' ? (t >= 0.75 ? 2 : 1) : t >= 1 ? 3 : 2
          for (let row = 0; row < tall; row++) {
            const w0 = ear === 'big' ? 3 : 2, w = Math.max(1, w0 - Math.floor(row * w0 / tall))
            for (let x = H.x - w; x <= H.x - (ear === 'tiny' ? 1 : 0); x++)
              for (let z = 0; z <= 1; z++) {
                const base = b.headTop(x, z) + 1
                for (let y = base; y <= H.y1 + row + 1; y++) b.put(s * x, y, z, z === 1 && x < H.x && x > H.x - w && row < tall - 1 && ear !== 'tiny' ? 'earIn' : 'mark', 'head', true)
              }
          }
          continue
        }
        if (ear === 'pom') {
          // 곱슬 방울 귀: 머리 옆에 동그란 털 뭉치가 눈높이까지 늘어진다.
          // 머리 위 모서리에서 시작해 눈 아래까지 늘어진다. 머리 가운데 높이에 붙으면 아기와 꼬마가 원숭이처럼 보였다(2026-11-22, 디자인 점검).
          const len = (t >= 1 ? 5 : t >= 0.75 ? 4 : 3) + 2
          for (let i = 0; i < len; i++)
            for (let dx = 0; dx <= 1; dx++)
              for (let z = -1; z <= 1; z++) {
                if (Math.abs(z) === 1 && (i === 0 || i === len - 1) && dx === 1) continue
                b.put(s * (H.x + 1 + dx), H.y1 - i, z, 'mark', 'head', true) // 머리 옆면에 바로 붙인다. 반 칸 띄우면 들었을 때 귀가 떨어져 보였다(EOLLA-354)
              }
          continue
        }
        // 늘어진 귀(기본): 머리 위 바깥 모서리에서 접혀 나와 눈높이까지, 어른은 주둥이 옆까지 늘어진다.
        // 머리 옆 앞쪽에서 접혀 늘어진다. 가운데에 붙이면 비스듬히 볼 때 먼 쪽 귀가 머리에 가려 한쪽 귀만 보였다(2026-11-22).
        const low = Math.round(E.y + 1.5 - (t >= 1 ? 5.5 : 2.6) * t)
        for (let z = 0; z <= 2; z++) {
          const fold = b.headTop(H.x, z) + 1
          b.put(s * H.x, fold, z, 'mark', 'head', true)
          for (let y = low + 1; y <= fold; y++) b.put(s * (H.x + 1), y, z, 'mark', 'head', true)
        }
        b.half(s * (H.x + 1), low + 0.25, 1, [1, 0.5, 2], 'mark', 'head')
      }
      if (shape.cloud) cloud(b, H, t, shape.cloud)
      if (shape.fur === 'pom' && !shape.cloud) {
        // 곱슬 머리털: 머리 위를 덮는 둥근 털 뭉치와 앞발 끝 방울. 칸을 엇갈려 색을 바꿔 곱슬곱슬해 보이게 한다. 어른이 가장 크다.
        const ry = t >= 1 ? 4 : t >= 0.75 ? 3 : 2, rx = H.x + (t >= 1 ? 0.6 : 0.2), cz = (H.z0 + H.z1) / 2 - 0.5, rz = (H.z1 - H.z0) / 2 + 0.3
        for (let x = -H.x - 1; x <= H.x + 1; x++)
          for (let y = H.y1 - 2; y <= H.y1 + ry; y++)
            for (let z = H.z0 - 1; z <= H.z1 - 1; z++) {
              const d = (x / rx) ** 2 + ((y - (H.y1 - 1)) / (ry + 1)) ** 2 + ((z - cz) / rz) ** 2
              if (d > 1 || y <= b.headTop(Math.min(Math.abs(x), H.x), Math.max(H.z0, z)) - 1) continue
              b.put(x, y, z, (x + y + z) % 2 ? 'mark' : 'body', 'head')
            }
      }
      if (shape.fur === 'teddy') {
        // 곰돌이 컷 몸: 몸통을 감싸는 둥근 털(앞다리 앞은 비운다)과 다리마다 털 뭉치.
        const T = size.torso, top = T[T.length - 1][1], hw = T[0][2], z0 = T[0][3], z1 = T[0][4]
        const ex = hw + 0.8, ey = top / 2 + 0.6, ez = (z1 - z0) / 2 + 0.9, cy = top / 2 + 0.3, cz = (z0 + z1) / 2 - 0.3
        for (let x = -Math.ceil(ex); x <= Math.ceil(ex); x++)
          for (let y = 1; y <= Math.ceil(cy + ey); y++)
            for (let z = Math.floor(cz - ez); z <= z1; z++) {
              if ((x / ex) ** 2 + ((y - cy) / ey) ** 2 + ((z - cz) / ez) ** 2 > 1) continue
              const k = `${x},${y},${z}`, fresh = !b.cells.has(k)
              b.put(x, y, z, 'body', 'body')
              if (fresh) b.cells.get(k).fluff = true
            }
        const fz = size.torso[0][4] + 1, x0 = size.leg.x === 1 ? 1 : size.leg.x - 1
        for (const s of [-1, 1]) b.half(s * (x0 + 0.5), (size.leg.top + 1.6) / 2, fz + 0.05, [2.5, size.leg.top - 1.4, 2.3], 'body', s < 0 ? 'armL' : 'armR') // 통통한 털 다리 하나로
      }
      if (shape.fur === 'pom' || shape.paws === 'pom') {
        // 앞발 끝 곱슬 방울
        const fz = size.torso[0][4] + 1, x0 = size.leg.x === 1 ? 1 : size.leg.x - 1
        for (const s of [-1, 1]) b.half(s * (x0 + 0.5), 1.4, fz + 0.2, [2.4, 1.6, 2], 'mark', s < 0 ? 'armL' : 'armR')
      }
      // 꼬리
      const zb = size.torso[0][3], hw = size.torso[0][2], top = size.torso[size.torso.length - 1][1], k = t >= 1 ? 1.15 : 0.5 + 0.3 * t
      if (shape.tail === 'stub') {
        // 웰시코기: 꼬리 없이 둥근 흰 엉덩이가 하트처럼 두 쪽으로 보인다.
        for (const s of [-1, 1]) b.half(s * 1.1, 2.2, zb - 0.5, [2.2, 2.6, 1.2], 'belly', 'tail')
        return
      }
      if (shape.tail === 'puff') { b.half(0, top + 0.8, zb + 0.6, [3, 2.6, 3], 'mark', 'tail'); return } // 비숑: 등 위 털 뭉치
      if (shape.tail === 'fan') {
        // 포메라니안: 등에 납작하게 얹힌 넓은 부채 꼬리
        tailLine(b, [[0, top - 1, zb - 1], [0, top + 1.5 * k, zb - 1.5], [0, top + 2.5 * k, zb + 0.5], [0, top + 2 * k, zb + 2.5]], t >= 1 ? 4 : 3, t >= 1 ? 4 : 3, (f) => (f > 0.5 ? 'belly' : 'body'))
        return
      }
      if (shape.tail === 'curl') {
        // 등 위로 동그랗게 말린 꼬리
        const y0 = Math.max(2, top - 3)
        tailLine(b, [[0, y0, zb - 1], [0, y0 + 2 * k, zb - 2], [0, top + 2 * k, zb - 1.5], [0, top + 2.5 * k, zb + 1], [0, top + 1, zb + 1.5]], 2, t >= 1 ? 3 : 2, (f) => (f > 0.6 ? 'belly' : 'body'))
        return
      }
      // 기본: 옆으로 나와 앞쪽으로 돌아 위로 말린 꼬리. 어른은 끝이 풍성하다. 방울 꼬리는 끝에 털 뭉치.
      if (!shape.tail) {
        // 무료 강아지: 엉덩이에서 몸 옆 뒤쪽으로 나와 바깥으로 휘며 위로 솟는다(낫 모양). 앞쪽까지 돌아 나오면 몸 옆의 하얀 기둥처럼 보였고,
        // 엉덩이 뒤 한가운데에 두면 앞에서 보는 카메라에서 몸에 가려 안 보였다(2026-11-22, 디자인 점검).
        // 앉은 모델을 바탕화면 각도로 보면 옆면이 보이는 쪽은 -x다. 꼬리를 그쪽에 둔다.
        tailLine(b, [[-1, 1, zb - 1], [-(hw + 1), 1.5, zb - 1], [-(hw + 2.2 * k), 2.5 * k, zb], [-(hw + 2.6 * k), 4.5 * k, zb + 0.5], [-(hw + 2 * k), 6 * k, zb + 0.5]], 2, t >= 1 ? 3 : 2, (f) => (f > 0.72 ? 'belly' : 'body'))
        return
      }
      tailLine(b, [[1, 1, zb - 1], [hw, 1, zb - 2], [hw + 3 * k, 1, zb], [hw + 3 * k, 1, 1], [hw + 3 * k, 3 * k, 2 * k], [hw + 2 * k, 5 * k, 2 * k]], 2, t >= 1 && shape.tail !== 'pom' ? 3 : 2, (f) => (f > 0.7 ? 'belly' : 'body'))
      if (shape.tail === 'pom') b.half(hw + 2 * k, 5 * k + 0.8, 2 * k, [2.4, 2.4, 2.4], 'mark', 'tail')
    },
  }
}

export const dog = DOG_BREEDS.flatMap((breed) => ['baby', 'little', 'grown'].map((stage) => mammalEntry('dog', stage, breed, features)))
