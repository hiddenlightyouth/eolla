// 고양이 종족. 네 발로 앉은 몸(mammal.mjs)에 귀, 코, 무늬, 꼬리를 더한다.
// 색은 종족 파일의 종별 털색 몇 가지 중 하나(분양 때 무작위, 알부터 같은 색)이고, 여기 coat에는 포인트 색만 둔다(앱 PetTint). 무료 품종은 무늬가 다르고, 유료 품종(paid)은 머리와 몸 치수(dims), 귀, 털 구름, 꼬리까지 바뀌어 실루엣만 봐도 품종이 보인다(docs/eolla-rules.md 7절).
// quirk: 품종 버릇 동작(앱 PetScene이 재생). 무료는 종족 공통(꾹꾹이), 유료는 품종마다 다르다.
// shape: dims(품종 전용 치수), ear('round' 기본, 'tall' 크게 선 귀, 'small' 털에 묻힌 귀, 'tuft' 귀 끝 털),
//        face('flat' 납작한 얼굴), fur('long'), cloud(털 구름 설정), mane(갈기), tail('bushy' 굵은 꼬리, 'wrap' 앞발을 감은 꼬리), points(귀와 꼬리만 진한 색)
import { tailLine } from '../shapes.mjs'
import { mammalEntry, cloud } from '../mammal.mjs'

// 걷는 꼬리의 줄무늬 고리: 뿌리에서부터 측정한 길이 s로 일정한 간격의 고리를 두고, 꼬리 아랫면은 비운다(아래까지 칠하면 벽돌처럼 보였다).
const ring = (s, up, every, width) => up > -0.7 && s % every < width

export const CAT_BREEDS = [
  // 무료 셋. 모양(무늬)은 품종마다 하나, 색은 종족 파일(cat.family.json)의 털색 몇 가지 중 하나다.
  { id: 'cheese', name: '치즈 고양이', striped: true, lightTip: true,
    // 걷는 꼬리(FB-17, poses.mjs breedTail): 줄무늬 고리에 끝이 밝고, 물음표처럼 끝이 살짝 등 쪽으로 돈다.
    walkTail: { reach: 1, rise: 4, curl: 0.4, r: [[0, 1.7], [0.7, 1.5], [1, 1.05]], paint: (t, up, s) => (t > 0.86 ? 'belly' : t > 0.12 && ring(s, up, 2.6, 1) ? 'stripe' : 'body') }, coat: { nose: 'E09592' } },
  { id: 'mackerel', name: '고등어 고양이', striped: true,
    // 걷는 꼬리: 촘촘한 고리 줄무늬에 끝이 진하다.
    walkTail: { reach: 1, rise: 4, curl: 0.4, r: [[0, 1.8], [0.7, 1.6], [1, 1.1]], paint: (t, up, s) => (t > 0.93 ? 'stripe' : t > 0.1 && ring(s, up, 2.2, 1) ? 'stripe' : 'body') }, coat: { nose: 'D8918F' } },
  { id: 'snow', name: '흰 고양이',
    // 걷는 꼬리: 무늬 없이 매끈하고 조금 길게 휜다.
    walkTail: { reach: 1.1, rise: 4.4, curl: 1, r: [[0, 1.45], [1, 1.1]] }, coat: { nose: 'E8A2A2' } },
  // 유료: 러시안블루. 날씬하고 다리가 긴 몸, 크게 선 귀, 무늬 없는 단색, 앞발을 감싼 긴 꼬리.
  { id: 'russianblue', name: '러시안블루', paid: true,
    // 걷는 꼬리: 가장 가늘고 길게 휘어 오른다.
    walkTail: { reach: 1.1, rise: 4.8, curl: 1.3, r: [[0, 1.25], [1, 1]] }, quirk: 'slowblink', shape: { dims: { headX: -1, hw: -1, leg: 1 }, ear: 'tall', tail: 'wrap' },
    coat: { nose: 'D894A0', belly: 'body' } }, // 흰 데 없는 단색이라 배도 몸색
  // 유료: 페르시안. 동그란 얼굴에 코가 눈 가까이 붙은 납작한 얼굴, 털에 묻힌 작은 귀, 얼굴을 감싸는 밝은 털 목도리, 굵은 꼬리.
  // 머리를 옆으로 넓히지 않는다(방석처럼 보였다).
  { id: 'persian', name: '페르시안', paid: true,
    // 걷는 꼬리: 짧고 가운데가 부푼 털 깃, 윗면과 끝이 밝다.
    walkTail: { reach: 0.85, rise: 3.6, curl: 1.5, r: [[0, 1.9], [0.5, 2.6], [1, 1.9]], paint: (t, up) => (t > 0.6 || (t > 0.3 && up > 0.8) ? 'belly' : 'body') }, quirk: 'puff',
    shape: { ear: 'small', face: 'flat', fur: 'long', tail: 'bushy', cloud: { grow: 2.4, growY: 2.2, lift: -1.2, slot: 'belly', tip: 'belly' } },
    coat: { nose: 'E59A98' } },
  // 유료: 메인쿤. 가장 큰 덩치, 귀 끝 긴 털, 사자 같은 갈기, 굵은 줄무늬 꼬리.
  { id: 'mainecoon', name: '메인쿤', paid: true,
    // 걷는 꼬리: 가장 길고 굵은 너구리 꼬리, 넓은 고리 줄무늬에 끝이 진하다.
    walkTail: { reach: 0.95, rise: 3.8, curl: 0.4, r: [[0, 2.2], [0.55, 2.5], [0.85, 2.2], [1, 1.5]], paint: (t, up, s) => (t > 0.95 ? 'stripe' : t > 0.12 && ring(s, up, 3.2, 0.9) ? 'stripe' : 'body') }, quirk: 'sweep', striped: true,
    shape: { dims: { headX: 1, hw: 1 }, ear: 'tuft', fur: 'long', tail: 'bushy', mane: true },
    coat: { nose: 'D08A88' } },
  // 유료: 랙돌. 크고 폭신한 몸에 귀와 꼬리만 진한 색(포인트), 밝은 가슴 털.
  { id: 'ragdoll', name: '랙돌', paid: true,
    // 걷는 꼬리: 굵은 털 깃 전체가 진한 포인트 색이다.
    walkTail: { reach: 0.8, rise: 3.8, curl: 1.2, r: [[0, 1.9], [0.55, 2.5], [1, 1.8]], paint: () => 'stripe' }, quirk: 'flop',
    shape: { dims: { hw: 1 }, fur: 'long', tail: 'bushy', points: true, cloud: { grow: 1.6, growY: 1.6, tip: 'belly', lift: -1.6 } },
    coat: { nose: 'E59A98' } },
]

function features(size, breed) {
  const H = size.head, E = size.eye, t = size.trait, shape = breed.shape ?? {}
  const point = shape.points ? 'stripe' : 'body'
  // 꼬리 색은 끝 색(포인트, 흰 끝)과 줄무늬로 나눈다. 잠 자세는 굵은 꼬리에 줄무늬를 두면 벽돌처럼 보여 끝 색만 쓴다(EOLLA-34).
  const tailTip = (f) => (shape.points ? (f < 0.12 ? 'mark' : 'stripe') : f > 0.86 && breed.lightTip ? 'belly' : undefined)
  const tailPaint = (f) => tailTip(f) ?? (breed.striped && Math.floor(f * 9) % 2 ? 'stripe' : 'body')
  const ear = shape.ear ?? 'round'
  return {
    tailW: [2, 1],
    tailLinePaint: tailPaint,
    tailTipPaint: tailTip,
    tailKind: shape.tail, // 걷기와 잠 자세의 품종 꼬리(poses.mjs)
    walkTail: breed.walkTail, // 걷는 꼬리 모양(poses.mjs breedTail, FB-17)
    fur: shape.fur,
    longBody: !!shape.mane, // 메인쿤: 걷는 몸이 다른 고양이보다 두 칸 길다(poses.mjs)
    headPaint: (x, y, z, top) => {
      if (z === H.z1 && Math.abs(x) <= 1 && y <= E.y - 1) return 'belly' // 얼굴 가운데 아래의 밝은 주둥이 자리
      if (breed.striped && top && z >= 0 && (x === 0 || Math.abs(x) === 2)) return 'stripe' // 이마 줄 셋
      return undefined
    },
    // 걷는 몸통: 옆구리와 등에 세로 줄무늬(앉은 몸통과 같은 줄무늬 품종만). 마지막 칸은 비워 엉덩이 쪽이 단정하다.
    // 줄무늬는 두 칸씩 띄운다. 한 칸 간격이면 바탕화면 크기에서 바코드처럼 떨려 보였다(2026-11-22, 디자인 점검).
    walkPaint: (x, y, z, w) => (breed.striped && y > w.y0 && z > w.z0 && z < w.z1 - 1 && (w.z1 - z) % 3 === 0 ? 'stripe' : undefined),
    torsoPaint: (x, y, z, hw, z0) => (breed.striped && (z === z0 || Math.abs(x) === hw) && y % 3 === 0 && y > 1 ? 'stripe' : undefined),
    parts: (b) => {
      for (const s of [-1, 1]) {
        // 귀. 꼬마는 귀가 낮고, 어른이 되어야 솟고 끝이 뾰족해진다. 크게 선 귀(러시안블루)와 귀 끝 털 귀(메인쿤)는 한 칸 넓고 높다.
        const rows = ear === 'small' ? 1 : ear === 'tuft' || ear === 'tall' ? (t >= 1 ? 4 : t >= 0.75 ? 3 : 2) : t >= 1 ? 2 : 1
        const x0 = ear === 'small' ? H.x - 1 : ear === 'tall' || ear === 'tuft' ? H.x - 3 : H.x - 2
        for (let x = x0; x <= H.x; x++)
          for (let z = 0; z <= 1; z++) {
            // 바깥 끝이 가장 높고 안쪽으로 갈수록 낮아지는 세모 귀
            const top = H.y1 + rows - (ear === 'small' ? 0 : Math.floor((H.x - x) * rows / (H.x - x0 + 1)))
            for (let y = b.headTop(x, z) + 1; y <= top; y++) b.put(s * x, y, z, z === 1 && x > x0 && x < H.x && y > H.y1 && y < top ? 'earIn' : point, 'head', true)
          }
        if (t >= 1 && ear !== 'small') b.half(s * (H.x - 0.25), H.y1 + rows + 0.75, 0.5, [0.5, 0.5, 2], point, 'head')
        // 귀 끝 긴 털. 아기와 꼬마는 뾰족한 귀 끝 칸이 없어 털을 아래로 더 늘여 귀에 붙인다. 짧으면 귀에서 떠 보였다(EOLLA-354).
        // 털 위 끝을 낮추면 머리 높이가 달라져 걷는 몸 크기까지 바뀌므로 위 끝은 그대로 둔다.
        if (ear === 'tuft') b.half(s * (H.x - 0.1), H.y1 + rows + (t >= 1 ? 1.6 : 1.25), 0.5, [0.45, t >= 1 ? 2.2 : 2.1, 0.45], 'stripe', 'head')
      }
      // 볼털: 어른의 표시. 긴 털 품종은 꼬마 때부터 풍성하다. 털 구름이 있는 품종은 구름이 대신한다.
      if (!shape.cloud && (t >= 1 || (shape.fur === 'long' && t >= 0.75))) for (const s of [-1, 1]) for (const [dx, dy, dz] of [[0.6, 0.5, 0], [0.9, 1.3, -0.5], [0.5, 2.1, -1]]) b.half(s * (H.x + dx), H.y0 + dy, H.z1 - 1.5 + dz, [1.1, 0.8, 1.4], 'body', 'head')
      if (shape.cloud) cloud(b, H, t, shape.cloud)
      if (shape.mane) cloud(b, H, t, { grow: 1.8, growY: 2.4, lift: -2.6, tip: 'body' }) // 메인쿤 갈기
      if (shape.face === 'flat') {
        // 납작한 얼굴: 코가 눈 가까이 붙고, 주둥이 양쪽이 동그랗게 부풀어 있다.
        b.half(0, E.y - 0.55, H.z1 + 0.6, [0.6, 0.4, 0.14], 'nose', 'head')
        for (const s of [-1, 1]) b.half(s * 0.8, E.y - 1.3, H.z1 + 0.55, [1.5, 1.1, 0.4], 'belly', 'head')
      } else b.half(0, E.y - 0.75, H.z1 + 0.56, [0.6, 0.4, 0.14], 'nose', 'head') // 작은 분홍 코
      const zb = size.torso[0][3], hw = size.torso[0][2], fz = size.torso[0][4] + 1
      if (shape.tail === 'wrap') {
        // 러시안블루: 엉덩이에서 나와 몸 옆을 돌아 모은 앞발 앞을 감싼다(꼬리를 감고 얌전히 앉은 자세).
        const L = t >= 1 ? 1 : 0.7
        tailLine(b, [[1, 1, zb - 1], [hw, 1, zb - 1.5], [hw + 1.2, 1, zb + 1], [hw + 1.2, 1, fz - 1], [hw - 0.5, 1, fz + 1.6], [-2 * L, 1, fz + 1.8], [-3 * L, 1.6, fz + 1.2]], 2, 1, () => 'body')
        return
      }
      // 꼬리: 옆으로 나와 몸 옆에서 위로 길게 솟고 끝이 안쪽으로 말린다. 끝은 머리 아래 끝보다 높지 않다(비율 상한).
      // 꼬마 꼬리는 짧고, 어른 꼬리는 길게 솟는다. 굵은 꼬리(bushy)는 끝까지 굵고, 어른은 굵기 4다.
      const k = t >= 1 ? 1.1 : 0.45 + 0.35 * t
      const lift = Math.min(1, (H.y0 - 1) / (11 * k))
      const pts = [[1, 1, zb - 1], [hw, 1, zb - 2], [hw + 4 * k, 1, zb], [hw + 6 * k, 1, 1], [hw + 6 * k, 3 * k, 3 * k], [hw + 6 * k, 7 * k, 4 * k], [hw + 6 * k, 9.5 * k, 4 * k], [hw + 5.4 * k, 10.6 * k, 4 * k]]
      // 끝은 곧게 세우고 마지막만 살짝 안쪽으로 기운다. 옆으로 꺾어 말면 끝이 깃발처럼 따로 붙은 칸으로 보였다(2026-11-22, 확대 점검).
      const bushy = shape.tail === 'bushy'
      tailLine(b, pts.map(([x, y, z]) => [x, Math.max(1, y * lift), z]), bushy ? (t >= 1 ? 4 : 3) : 2, bushy ? (t >= 1 ? 3 : 2) : t >= 1 ? 2 : 1, tailPaint)
    },
  }
}

export const cat = CAT_BREEDS.flatMap((breed) => ['baby', 'little', 'grown'].map((stage) => mammalEntry('cat', stage, breed, features)))
