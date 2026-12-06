// 아바타 그리기 모듈 (직접 그린 SVG 도형만 사용 - 외부 이미지/저작권 문제 없음)
// 아바타는 "숫자 번호 묶음"으로 저장돼요. 예) {face:0, skin:3, hair:2, ...}
// 이 숫자들이 DB(avatar_items)의 key('hair:2' 등)와 1:1로 대응해서, 나중에 유료 아이템을 붙이기 쉬워요.

export const SKIN = ['#fde7d6', '#fde3d0', '#fbd5b8', '#f4c79d', '#efc08f', '#e3a977', '#d29a6a', '#b57d54', '#96653f', '#6f4a2c'];
export const HAIR_COLORS = ['#4a2c1a', '#a0724a', '#f2cf55', '#c9735c', '#3d3b3b', '#b8bcc2'];
export const CLOTH_COLORS = ['#ffffff', '#3a3a3a', '#10a373', '#f7a8c4', '#5bb86a', '#f7d14c'];

// 각 부품의 개수 (서버 004_seed_basic.sql 의 avatar_items 개수와 같아야 해요)
export const COUNTS = { face: 5, skin: 10, hair: 12, hairColor: 6, brow: 8, eye: 16, mouth: 6, blush: 7, top: 3, topColor: 6 };

export const DEFAULT_AVATAR = Object.freeze({
  face: 0, skin: 1, hair: 0, hairColor: 0, brow: 0, eye: 1, mouth: 1, blush: 1,
  top: 0, topColor: 0, cap: false, glasses: false, bag: false,
});

const OUT = '#3b2a20';   // 외곽선 색
const INK = '#2b1b14';   // 눈/눈썹 색
const PINK = '#f28b82';
// 얼굴형 5종: 0 동글 / 1 계란형 / 2 통통하고 넓은 동글 / 3 V라인 / 4 갸름한 긴 얼굴 (개수는 그대로 5개라서 서버 설정 변경 없음)
const FACES = [
  { rx: 54, ry: 50, shape: 'round' },
  { rx: 50, ry: 56, shape: 'oval' },
  { rx: 60, ry: 50, shape: 'round' },
  { rx: 58, ry: 52, shape: 'heart' },
  { rx: 50, ry: 57, shape: 'long' },
];
const CY = 98; // 머리 중심 y

const clamp = (v, max) => {
  const n = Number.isInteger(v) ? v : parseInt(v, 10);
  return Number.isFinite(n) && n >= 0 && n < max ? n : 0;
};

export function sanitizeAvatar(av = {}) {
  const out = { ...DEFAULT_AVATAR };
  for (const k of Object.keys(COUNTS)) if (av[k] !== undefined) out[k] = clamp(av[k], COUNTS[k]);
  for (const k of ['cap', 'glasses', 'bag']) out[k] = av[k] === true;
  return out;
}

export function randomAvatar() {
  const r = (n) => Math.floor(Math.random() * n);
  const av = {};
  for (const k of Object.keys(COUNTS)) av[k] = r(COUNTS[k]);
  av.skin = r(8); // 너무 어두운 쪽 몰림 방지는 아니고, 균형을 위해 앞쪽 위주
  av.cap = Math.random() < 0.2;
  av.glasses = Math.random() < 0.2;
  av.bag = Math.random() < 0.2;
  return av;
}

// ---------- 얼굴 요소 ----------
const f = (n) => Math.round(n * 10) / 10;

function eye(i, cx, cy, side) {
  const dot = (rx, ry) => `<ellipse cx="${cx}" cy="${cy}" rx="${rx}" ry="${ry}" fill="${INK}"/>`;
  const hi = (dx, dy, r) => `<circle cx="${cx + dx}" cy="${cy + dy}" r="${r}" fill="#fff"/>`;
  const stroke = (d, w = 3.5) => `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
  switch (i) {
    case 0: return dot(4.5, 4.5);
    case 1: return dot(6, 6);
    case 2: return dot(7.5, 7.5);
    case 3: return dot(5, 7.5);
    case 4: return dot(6, 6.5) + hi(2, -2.5, 2);
    case 5: return dot(5.5, 8) + hi(2, -3.5, 2.2) + hi(-2, 2.5, 1.2);
    case 6: return stroke(`M${cx - 8} ${cy + 4} Q${cx} ${cy - 8} ${cx + 8} ${cy + 4}`);
    case 7: return stroke(`M${cx - 6} ${cy + 3} Q${cx} ${cy - 5} ${cx + 6} ${cy + 3}`, 3);
    case 8: return stroke(`M${cx - 8} ${cy - 2} Q${cx} ${cy + 8} ${cx + 8} ${cy - 2}`);
    case 9: return stroke(`M${cx - 7} ${cy} L${cx + 7} ${cy}`, 3.5);
    case 10: // > <  (안쪽으로)
      return side < 0
        ? stroke(`M${cx - 6} ${cy - 7} L${cx + 5} ${cy} L${cx - 6} ${cy + 7}`)
        : stroke(`M${cx + 6} ${cy - 7} L${cx - 5} ${cy} L${cx + 6} ${cy + 7}`);
    case 11: // < >  (바깥쪽으로)
      return side < 0
        ? stroke(`M${cx + 6} ${cy - 7} L${cx - 5} ${cy} L${cx + 6} ${cy + 7}`)
        : stroke(`M${cx - 6} ${cy - 7} L${cx + 5} ${cy} L${cx - 6} ${cy + 7}`);
    case 12: // 윙크: 왼쪽 점, 오른쪽 ^
      return side < 0 ? dot(5, 5.5) : stroke(`M${cx - 8} ${cy + 4} Q${cx} ${cy - 8} ${cx + 8} ${cy + 4}`);
    case 13: return dot(7.5, 5);
    case 14: return dot(5, 6) + stroke(`M${cx + side * 5} ${cy - 3} L${cx + side * 11} ${cy - 7}`, 2.5);
    default: return `<path d="M${cx - 7} ${cy + 2} Q${cx} ${cy - 7} ${cx + 7} ${cy + 2} Z" fill="${INK}"/>`;
  }
}

function brow(i, cx, y, side) {
  const P = (dx, dy) => `${f(cx + (side < 0 ? dx : -dx))} ${f(y + dy)}`;
  const path = (d, w = 3.5) => `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
  switch (i) {
    case 0: return path(`M${P(-9, 1)} Q${P(0, -4)} ${P(9, 1)}`);
    case 1: return path(`M${P(-9, 2)} Q${P(0, -8)} ${P(9, 2)}`, 4);
    case 2: return path(`M${P(-9, -3)} L${P(9, 3)}`);
    case 3: return path(`M${P(-9, 3)} L${P(9, -3)}`);
    case 4: return path(`M${P(-9, 0)} L${P(9, 0)}`);
    case 5: return path(`M${P(-6, 1)} Q${P(0, -4)} ${P(6, 1)}`);
    case 6: return path(`M${P(-9, 1)} Q${P(-1, -5)} ${P(9, 0)}`, 4.5);
    default: return path(`M${P(-9, 2)} Q${P(-4, -4)} ${P(1, 0)} Q${P(5, 3)} ${P(9, -1)}`, 3);
  }
}

function mouth(i, y) {
  const line = (d, w = 3) => `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
  switch (i) {
    case 0: return line(`M90 ${y} Q100 ${y + 9} 110 ${y}`);
    case 1: return `<path d="M89 ${y - 2} Q100 ${y} 111 ${y - 2} Q111 ${y + 13} 100 ${y + 13} Q89 ${y + 13} 89 ${y - 2} Z" fill="${PINK}" stroke="${INK}" stroke-width="3" stroke-linejoin="round"/>`;
    case 2: return line(`M92 ${y + 2} L108 ${y + 2}`);
    case 3: return line(`M88 ${y + 2} Q94 ${y - 3} 100 ${y + 2} Q106 ${y + 7} 112 ${y + 2}`, 2.8);
    case 4: return `<ellipse cx="100" cy="${y + 4}" rx="4" ry="5" fill="${PINK}" stroke="${INK}" stroke-width="2.6"/>`;
    default: return `<path d="M86 ${y - 2} Q100 ${y + 3} 114 ${y - 2} Q112 ${y + 18} 100 ${y + 18} Q88 ${y + 18} 86 ${y - 2} Z" fill="${PINK}" stroke="${INK}" stroke-width="3" stroke-linejoin="round"/><path d="M93 ${y + 13} Q100 ${y + 8} 107 ${y + 13} Q100 ${y + 18} 93 ${y + 13}Z" fill="#ff9fa0"/>`;
  }
}

function blush(i, cx, cy) {
  if (i === 0) return '';
  const slashes = (x, y, col) =>
    [-4, 0, 4].map((d) => `<path d="M${x + d - 2} ${y + 4} L${x + d + 2} ${y - 4}" stroke="${col}" stroke-width="1.8" stroke-linecap="round"/>`).join('');
  const oval = (x, y, rx, fill, op = 0.9) => `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${f(rx * 0.68)}" fill="${fill}" opacity="${op}"/>`;
  const pair = (fn) => fn(100 - cx) + fn(100 + cx);
  switch (i) {
    case 1: return pair((x) => oval(x, cy, 10, '#f9b7bf'));
    case 2: return pair((x) => oval(x, cy, 10, '#fdd0d4'));
    case 3: return pair((x) => oval(x, cy, 10, '#f9b7bf') + slashes(x, cy, '#f06a7a'));
    case 4: return pair((x) => oval(x, cy, 10, '#fde0e3'));
    case 5: return pair((x) => oval(x, cy, 8, '#f9c4cb') + slashes(x, cy, '#f48a98'));
    default: return pair((x) => oval(x, cy, 10, '#f7a8b3') + slashes(x, cy, '#e8546a'));
  }
}

// ---------- 머리카락 ----------
function hairParts(style, rx, ry, color) {
  const L = 100 - rx, R = 100 + rx, T = CY - ry, c = CY;
  const mass = `M${L - 4} ${c - 2} C${L - 8} ${T - 26} ${R + 8} ${T - 26} ${R + 4} ${c - 2}`;
  const fringe = [
    /* 0 앞 가르마 (가운데에서 양옆으로 갈라짐) */ `L${R - 2} ${c - 8} Q${R - 8} ${c - 22} ${R - 26} ${c - 26} Q${R - 40} ${c - 30} 100 ${c - 36} Q${L + 40} ${c - 30} ${L + 26} ${c - 26} Q${L + 8} ${c - 22} ${L + 2} ${c - 8} L${L - 4} ${c - 2} Z`,
    /* 1 일자 앞머리 */ `L${R - 1} ${c - 8} L${R - 6} ${c - 14} Q100 ${c - 20} ${L + 6} ${c - 14} L${L + 1} ${c - 8} Z`,
    /* 2 옆가르마 */ `L${R - 2} ${c - 8} Q${R - 30} ${c - 24} 94 ${c - 26} Q${L + 20} ${c - 22} ${L + 4} ${c - 6} L${L - 4} ${c - 2} Z`,
    /* 3 곱슬 */ `L${R} ${c - 10} Q${R - 6} ${c - 22} ${R - 18} ${c - 14} Q${R - 28} ${c - 28} ${R - 42} ${c - 16} Q100 ${c - 30} ${L + 42} ${c - 16} Q${L + 28} ${c - 28} ${L + 18} ${c - 14} Q${L + 6} ${c - 22} ${L} ${c - 10} Z`,
    /* 4 웨이브 */ `L${R - 2} ${c - 8} Q${R - 14} ${c - 24} ${R - 30} ${c - 16} Q${R - 48} ${c - 26} 100 ${c - 18} Q${L + 48} ${c - 26} ${L + 30} ${c - 16} Q${L + 14} ${c - 24} ${L + 2} ${c - 8} Z`,
    /* 5 올림머리 */ `L${R - 6} ${c - 12} Q100 ${c - 34} ${L + 6} ${c - 12} Z`,
    /* 6 짧은 헝클 */ `L${R - 3} ${c - 12} L${R - 14} ${c - 24} L${R - 24} ${c - 10} L${R - 40} ${c - 26} Q100 ${c - 12} ${L + 30} ${c - 20} L${L + 14} ${c - 8} L${L + 3} ${c - 14} Z`,
    /* 7 가운데 가르마 긴머리 */ `L${R - 2} ${c - 6} Q${R - 24} ${c - 24} 100 ${c - 28} Q${L + 24} ${c - 24} ${L + 2} ${c - 6} Z`,
    /* 8 옆으로 넘김 */ `L${R - 1} ${c - 10} Q${R - 20} ${c - 14} ${R - 40} ${c - 26} Q${L + 30} ${c - 18} ${L + 3} ${c - 8} Z`,
    /* 9 단발 앞머리 */ `L${R - 2} ${c - 10} L${R - 6} ${c - 16} Q100 ${c - 22} ${L + 6} ${c - 16} L${L + 2} ${c - 10} Z`,
    /* 10 짧은 단발 */ `L${R - 2} ${c - 8} Q100 ${c - 26} ${L + 2} ${c - 8} Z`,
    /* 11 단정 */ `L${R - 2} ${c - 10} Q100 ${c - 26} ${L + 2} ${c - 10} Z`,
  ][style];

  const backLen = { 7: 74, 8: 44, 9: 46, 10: 30 }[style];
  const back = backLen
    ? `<path d="M${L - 6} ${c - 4} C${L - 18} ${c + backLen * 0.5} ${L - 8} ${c + backLen + 4} ${L + 14} ${c + backLen} L${R - 14} ${c + backLen} C${R + 8} ${c + backLen + 4} ${R + 18} ${c + backLen * 0.5} ${R + 6} ${c - 4} Z" fill="${color}" stroke="${OUT}" stroke-width="3" stroke-linejoin="round"/>`
    : style === 5
      ? `<circle cx="100" cy="${T - 18}" r="15" fill="${color}" stroke="${OUT}" stroke-width="3"/>`
      : '';

  const lockLen = { 7: 58, 8: 30, 9: 34, 10: 20 }[style];
  const locks = lockLen
    ? `<path d="M${L - 2} ${c - 6} Q${L - 10} ${c + lockLen * 0.6} ${L + 4} ${c + lockLen} Q${L + 13} ${c + lockLen * 0.4} ${L + 12} ${c - 4} Z" fill="${color}" stroke="${OUT}" stroke-width="3" stroke-linejoin="round"/>` +
      `<path d="M${R + 2} ${c - 6} Q${R + 10} ${c + lockLen * 0.6} ${R - 4} ${c + lockLen} Q${R - 13} ${c + lockLen * 0.4} ${R - 12} ${c - 4} Z" fill="${color}" stroke="${OUT}" stroke-width="3" stroke-linejoin="round"/>`
    : '';

  // 앞 가르마(0번)는 가르마 선을 얇게 그려 줘요
  const hairTop = 0.25 * (c - 2) + 0.75 * (T - 26); // 머리카락 덩어리의 맨 윗점(곡선 계산). 가르마 선이 이 밖으로 안 나가게 해요
  const partLine = style === 0
    ? `<path d="M100 ${c - 36} Q99.5 ${f((c - 36 + hairTop + 5) / 2)} 100 ${f(hairTop + 5)}" fill="none" stroke="rgba(0,0,0,0.35)" stroke-width="2.5" stroke-linecap="round"/>`
    : '';
  const front = `<path d="${mass} ${fringe}" fill="${color}" stroke="${OUT}" stroke-width="3" stroke-linejoin="round"/>${partLine}${locks}`;
  return { back, front };
}

// ---------- 얼굴 모양 ----------
function headShape(shape, rx, ry, skin) {
  const L = 100 - rx, R = 100 + rx, T = CY - ry, B = CY + ry;
  const attrs = `fill="${skin}" stroke="${OUT}" stroke-width="3" stroke-linejoin="round"`;
  switch (shape) {
    case 'heart': // V라인: 이마는 넓고 턱은 좁게
      return `<path d="M${L} ${CY} A${rx} ${ry} 0 0 1 ${R} ${CY} Q${R - 2} ${CY + ry * 0.62} 108 ${B + 2} Q100 ${B + 6} 92 ${B + 2} Q${L + 2} ${CY + ry * 0.62} ${L} ${CY} Z" ${attrs}/>`;
    default: // 동글 / 계란형 / 통통한 동글 / 갸름한 긴 얼굴은 타원 크기만 다름
      return `<ellipse cx="100" cy="${CY}" rx="${rx}" ry="${ry}" ${attrs}/>`;
  }
}

// ---------- 몸/옷 ----------
let uid = 0;

function body(av, skin, cloth) {
  const sw = `stroke="${OUT}" stroke-width="3" stroke-linejoin="round" stroke-linecap="round"`;
  const legs =
    `<rect x="80" y="232" width="14" height="30" rx="6" fill="${skin}" ${sw}/>` +
    `<rect x="106" y="232" width="14" height="30" rx="6" fill="${skin}" ${sw}/>` +
    `<ellipse cx="85" cy="266" rx="17" ry="9" fill="#fff" ${sw}/>` +
    `<ellipse cx="115" cy="266" rx="17" ry="9" fill="#fff" ${sw}/>`;

  const long = av.top === 1; // 후드티는 긴 소매
  const armH = long ? 30 : 24;
  const arms =
    `<g transform="rotate(8 52 170)"><rect x="42" y="${long ? 176 : 184}" width="15" height="${armH}" rx="7.5" fill="${skin}" ${sw}/></g>` +
    `<g transform="rotate(-8 148 170)"><rect x="143" y="${long ? 176 : 184}" width="15" height="${armH}" rx="7.5" fill="${skin}" ${sw}/></g>`;

  const clipId = `st${++uid}`;
  const torsoPath = 'M70 156 Q100 146 130 156 L134 178 L131 214 L69 214 L66 178 Z';
  const sleeveL = long ? 'M70 156 L47 170 L44 206 L62 208 L68 184 Z' : 'M70 156 L48 168 L50 190 L67 186 Z';
  const sleeveR = long ? 'M130 156 L153 170 L156 206 L138 208 L132 184 Z' : 'M130 156 L152 168 L150 190 L133 186 Z';
  const stripes = av.top === 2
    ? `<clipPath id="${clipId}"><path d="${torsoPath}"/><path d="${sleeveL}"/><path d="${sleeveR}"/></clipPath>` +
      `<g clip-path="url(#${clipId})">${[160, 172, 184, 196, 208].map((y) => `<rect x="30" y="${y}" width="140" height="6" fill="#8fdcbc"/>`).join('')}</g>`
    : '';
  const hood = long
    ? `<path d="M74 156 Q100 132 126 156 Q100 168 74 156 Z" fill="${cloth}" ${sw}/>`
    : '';
  const extra = long
    ? `<path d="M82 198 Q100 208 118 198" fill="none" ${sw}/><path d="M94 160 L94 176 M106 160 L106 176" fill="none" ${sw}/>`
    : '';
  const shorts = `<path d="M70 210 L130 210 L132 238 L103 238 L100 224 L97 238 L68 238 Z" fill="${cloth}" ${sw}/>`;

  const bagBack = av.bag
    ? `<rect x="58" y="160" width="84" height="56" rx="14" fill="#6b5a4c" ${sw}/>`
    : '';
  const bagStraps = av.bag
    ? `<path d="M80 154 L78 204 M120 154 L122 204" stroke="#4a3b30" stroke-width="6" stroke-linecap="round" fill="none"/>`
    : '';

  return (
    bagBack + legs + arms + shorts +
    hood +
    `<path d="${torsoPath}" fill="${cloth}" ${sw}/><path d="${sleeveL}" fill="${cloth}" ${sw}/><path d="${sleeveR}" fill="${cloth}" ${sw}/>` +
    stripes + extra + bagStraps
  );
}

function cap(rx) {
  const L = 100 - rx, R = 100 + rx, c = CY;
  return (
    `<path d="M${L - 3} ${c - 12} C${L - 6} ${c - 74} ${R + 6} ${c - 74} ${R + 3} ${c - 12} Z" fill="#10a373" stroke="${OUT}" stroke-width="3" stroke-linejoin="round"/>` +
    `<path d="M${L + 4} ${c - 44} Q100 ${c - 62} ${R - 4} ${c - 44}" fill="none" stroke="#0d7a58" stroke-width="3" stroke-linecap="round"/>` +
    `<ellipse cx="100" cy="${c - 13}" rx="${rx + 8}" ry="8" fill="#10a373" stroke="${OUT}" stroke-width="3"/>`
  );
}

/**
 * 아바타 SVG 문자열 만들기.
 * @param {object} raw  아바타 값(숫자 묶음)
 * @param {{crop?: 'head'|'full', size?: number}} opts
 */
export function avatarSvg(raw, opts = {}) {
  const av = sanitizeAvatar(raw);
  // 기뻐하는 얼굴 (포인트 당첨 팝업용): 웃는 눈 ^ ^ + 활짝 웃는 입 + 볼터치. 저장된 아바타는 바꾸지 않아요.
  if (opts.mood === 'happy') { av.eye = 6; av.mouth = 5; av.brow = 0; if (!av.blush) av.blush = 1; }
  const { rx, ry } = FACES[av.face];
  const skin = SKIN[av.skin];
  const hairColor = HAIR_COLORS[av.hairColor];
  const cloth = CLOTH_COLORS[av.topColor];
  const hair = hairParts(av.hair, rx, ry, hairColor);
  const ex = Math.round(rx * 0.44);
  const eyeY = CY + 8;
  const browY = CY - 4;

  const head =
    `<circle cx="${100 - rx + 2}" cy="${CY + 8}" r="11" fill="${skin}" stroke="${OUT}" stroke-width="3"/>` +
    `<circle cx="${100 + rx - 2}" cy="${CY + 8}" r="11" fill="${skin}" stroke="${OUT}" stroke-width="3"/>` +
    headShape(FACES[av.face].shape, rx, ry, skin);

  const face =
    blush(av.blush, rx - 20, CY + 24) +
    brow(av.brow, 100 - ex, browY, -1) + brow(av.brow, 100 + ex, browY, 1) +
    eye(av.eye, 100 - ex, eyeY, -1) + eye(av.eye, 100 + ex, eyeY, 1) +
    mouth(av.mouth, CY + 30);

  const glasses = av.glasses
    ? `<g fill="rgba(255,255,255,0.28)" stroke="${OUT}" stroke-width="3"><circle cx="${100 - ex}" cy="${eyeY}" r="14"/><circle cx="${100 + ex}" cy="${eyeY}" r="14"/></g>` +
      `<path d="M${100 - ex + 14} ${eyeY} L${100 + ex - 14} ${eyeY}" stroke="${OUT}" stroke-width="3"/>`
    : '';

  const neck = `<rect x="90" y="140" width="20" height="20" fill="${skin}" stroke="${OUT}" stroke-width="3"/>`;
  const shadow = `<ellipse cx="100" cy="279" rx="60" ry="8" fill="#8fa89e" opacity="0.22"/>`;

  const crop = opts.crop || 'full';
  // 'face' 확대는 이목구비 고르기용 미리보기라서 머리카락/옷 없이 얼굴만 그려요
  const inner = crop === 'face'
    ? head + face + glasses
    : shadow + hair.back + body(av, skin, cloth) + neck + head + face + glasses + hair.front + (av.cap ? cap(rx) : '');

  const VB = { head: ['30 12 140 150', 140, 150], face: ['52 70 96 72', 96, 72], full: ['0 0 200 290', 200, 290] }[crop] || ['0 0 200 290', 200, 290];
  const viewBox = VB[0];
  const size = opts.size ? ` width="${opts.size}" height="${Math.round((opts.size * VB[2]) / VB[1])}"` : '';
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${viewBox}"${size} role="img" aria-label="아바타">${inner}</svg>`;
}
