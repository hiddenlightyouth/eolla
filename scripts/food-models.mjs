import fs from 'node:fs';

// 먹이 블록 모델. 펫 모델과 같은 좌표 단위(블록 한 칸 = 1)이고, 색은 펫 색과 상관없는 음식 고유 색이다.
// 바닥이 y = 0, 가운데가 x = 0, z = 0이다. 실행: node scripts/food-models.mjs
// 크기는 아기 머리 정도(가로 4에서 6칸)로 맞춘다. 장면에서 펫 키에 맞춰 줄인다.
const C = {
  cricket: '8A5A2E', cricketDark: '6A4220', cricketLeg: '5A3818', cricketShine: 'B07A45', cricketHead: '3E2612', eye: '141414',
  dish: 'F1ECE4', dishShade: 'D9D1C4', puree: 'F59A23', pureeLight: 'FFC861', berry: 'E2475A',
  leaf: '4FAE4E', leafLight: '8AD16E', leafDark: '2F8A3B', stem: 'C9E6A8',
  bowl: 'E4EAF1', bowlShade: 'B9C4D2', water: '4DB8F0', waterMid: '7FCFF7', waterLight: 'C8EEFF',
  fish: '8FA9C2', fishDark: '6E8AA6', fishBelly: 'E6EEF4', fin: '6E8AA6',
  bone: 'F4EBDC', boneShade: 'DCCDB4'
};

function model(id) {
  const cells = [];
  const put = (x, y, z, c, s = [1, 1, 1]) => cells.push({ p: [x, y, z], s, c: C[c] });
  const box = (xs, ys, zs, paint) => {
    for (let x = xs[0]; x <= xs[1]; x++) for (let y = ys[0]; y <= ys[1]; y++) for (let z = zs[0]; z <= zs[1]; z++) {
      const c = paint(x, y, z);
      if (c) put(x, y + 0.5, z, c);
    }
  };
  return { id, cells, put, box };
}

// 귀뚜라미: 마디가 보이는 길쭉한 몸, 진한 머리와 까만 눈, 접어 올린 큰 뒷다리, 등 뒤로 휘어 넘어가는 긴 더듬이.
function cricket() {
  const m = model('food-cricket');
  for (let z = -2; z <= 1; z++) for (const x of [-0.5, 0.5]) {
    m.put(x, 0.5, z, 'cricket');
    m.put(x, 1.5, z, z === -1 ? 'cricketDark' : z === 1 ? 'cricket' : 'cricketShine');
  }
  for (const x of [-0.5, 0.5]) m.put(x, 0.5, -3, 'cricketDark', [1, 1, 1]);
  m.put(0, 1.1, 2.3, 'cricketHead', [1.8, 1.6, 1.2]);
  for (const s of [-1, 1]) {
    m.put(s * 0.75, 1.5, 2.95, 'eye', [0.35, 0.4, 0.2]);
    // 뒷다리: 굵은 넓적다리가 등보다 높이 솟고, 가는 정강이가 바닥으로 내려온다.
    m.put(s * 1.25, 1.9, -1.2, 'cricketLeg', [0.5, 0.9, 2.2]);
    m.put(s * 1.25, 0.8, -2.4, 'cricketLeg', [0.35, 1.6, 0.35]);
    m.put(s * 1.2, 0.3, 0.8, 'cricketLeg', [0.35, 0.6, 0.35]);
    m.put(s * 1.2, 0.3, 1.7, 'cricketLeg', [0.35, 0.6, 0.35]);
    // 더듬이: 머리에서 위로 솟았다가 등 뒤로 길게 넘어간다.
    m.put(s * 0.45, 2.3, 2.8, 'cricketHead', [0.2, 0.9, 0.2]);
    m.put(s * 0.6, 2.85, 1.6, 'cricketHead', [0.2, 0.2, 2.4]);
    m.put(s * 0.8, 2.6, -0.2, 'cricketHead', [0.2, 0.2, 1.4]);
    m.put(s * 0.35, 0.9, -3.8, 'cricketHead', [0.2, 0.2, 0.8]);
  }
  return m;
}

// 과일 퓨레: 낮은 흰 접시에 주황 퓨레가 볼록하고, 위에 빨간 열매 한 알.
function fruit() {
  const m = model('food-fruit');
  m.box([-2, 2], [0, 0], [-2, 2], (x, y, z) => (Math.abs(x) === 2 && Math.abs(z) === 2 ? null : Math.abs(x) === 2 || Math.abs(z) === 2 ? 'dishShade' : 'dish'));
  m.box([-1, 1], [1, 1], [-1, 1], (x, y, z) => (x === -1 && z === -1 ? 'pureeLight' : 'puree'));
  m.put(0, 2.5, 0, 'pureeLight');
  m.put(0.5, 3.1, 0.5, 'berry', [0.8, 0.8, 0.8]);
  return m;
}

// 채소: 넓적한 잎 몇 장을 겹쳐 쌓은 더미. 잎끝은 반 칸 블록으로 둥글린다.
function greens() {
  const m = model('food-greens');
  m.box([-2, 1], [0, 0], [-1, 1], (x, y, z) => (x === 1 && z === 1 ? null : (x + z) % 2 ? 'leafDark' : 'leaf'));
  m.box([-1, 2], [1, 1], [-1, 0], (x, y, z) => (x === 2 && z === -1 ? null : x === 0 ? 'stem' : 'leafLight'));
  m.box([-1, 0], [2, 2], [0, 0], (x) => (x === 0 ? 'leaf' : 'leafLight'));
  m.put(0.5, 3.25, 0, 'leafLight', [1, 0.5, 1]);
  m.put(-2.5, 0.25, 0, 'leaf', [1, 0.5, 1]);
  m.put(2.5, 1.25, -0.5, 'leafLight', [1, 0.5, 1]);
  return m;
}

// 물: 낮고 둥근 그릇에 하늘색 물이 가득. 테두리를 낮게 두어 위에서 물이 잘 보인다.
function water() {
  const m = model('food-water');
  for (let x = -2; x <= 2; x++) for (let z = -2; z <= 2; z++) {
    if (Math.abs(x) === 2 && Math.abs(z) === 2) continue;
    m.put(x, 0.3, z, 'bowlShade', [1, 0.6, 1]);
    const edge = Math.abs(x) === 2 || Math.abs(z) === 2;
    if (edge) m.put(x, 0.85, z, 'bowl', [1, 0.5, 1]);
    else m.put(x, 0.85, z, x === -1 && z === -1 ? 'waterLight' : x + z === -1 ? 'waterMid' : 'water', [1, 0.56, 1]);
  }
  return m;
}

// 생선: 접시 위에 옆으로 누운 작은 물고기. 꼬리지느러미는 두 갈래, 배는 밝다(고양이 간식).
function fish() {
  const m = model('food-fish');
  m.box([-2, 2], [0, 0], [-2, 2], (x, y, z) => (Math.abs(x) === 2 && Math.abs(z) === 2 ? null : Math.abs(x) === 2 || Math.abs(z) === 2 ? 'dishShade' : 'dish'));
  for (let z = -1; z <= 2; z++) {
    m.put(0, 1.5, z, z === 2 ? 'fishDark' : 'fish', [1.6, 1, 1]);
    m.put(0, 1.15, z, 'fishBelly', [1.4, 0.3, 1]);
  }
  m.put(0.55, 1.75, 2, 'eye', [0.2, 0.3, 0.3]);
  m.put(-0.55, 1.75, 2, 'eye', [0.2, 0.3, 0.3]);
  for (const y of [1.1, 1.9]) m.put(0, y, -1.9, 'fin', [0.4, 0.6, 0.9]);
  m.put(0, 2.15, 0.5, 'fin', [0.3, 0.4, 1.2]);
  return m;
}

// 뼈 간식: 가운데 막대 양 끝에 둥근 마디가 둘씩(강아지 간식).
function bone() {
  const m = model('food-bone');
  m.put(0, 0.6, 0, 'bone', [1.1, 1.1, 3.2]);
  for (const z of [-1.9, 1.9]) for (const x of [-0.6, 0.6]) m.put(x, 0.65, z, x < 0 ? 'boneShade' : 'bone', [1.1, 1.2, 1.1]);
  return m;
}

const models = [cricket(), fruit(), greens(), water(), fish(), bone()].map(({ id, cells }) => ({ id, cells }));
fs.writeFileSync(process.argv[2] ?? 'eolla/Resources/food-models.json', JSON.stringify(models));
console.log(`Generated ${models.length} food models`);
