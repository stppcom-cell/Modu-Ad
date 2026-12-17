// 화면 조각을 만드는 도우미. 사용자가 쓴 글은 항상 "글자(text)"로만 넣어서 XSS(스크립트 심기) 공격을 막아요.
// innerHTML 은 우리가 직접 만든 SVG(아이콘/아바타)에만 사용합니다.

export function h(tag, attrs, ...children) {
  const el = document.createElement(tag);
  if (attrs) {
    for (const [k, v] of Object.entries(attrs)) {
      if (v == null || v === false) continue;
      if (k === 'class') el.className = v;
      else if (k === 'style' && typeof v === 'object') Object.assign(el.style, v);
      else if (k === 'dataset') Object.assign(el.dataset, v);
      else if (k === 'html') el.innerHTML = v; // 신뢰된 SVG 문자열 전용
      else if (k.startsWith('on') && typeof v === 'function') el.addEventListener(k.slice(2).toLowerCase(), v);
      else if (v === true) el.setAttribute(k, '');
      else el.setAttribute(k, String(v));
    }
  }
  appendAll(el, children);
  return el;
}

function appendAll(el, children) {
  for (const c of children.flat(Infinity)) {
    if (c == null || c === false) continue;
    el.append(c.nodeType ? c : document.createTextNode(String(c)));
  }
}

/** 배열·null·글자 모두 안전하게 자식으로 추가 (브라우저 기본 append 는 배열을 글자로 바꿔버려서 이걸 써요) */
export function add(el, ...children) { appendAll(el, children); return el; }
/** 기존 내용을 지우고 새로 채우기 */
export function fill(el, ...children) { el.replaceChildren(); appendAll(el, children); return el; }

export const $ = (sel, root = document) => root.querySelector(sel);
export const $$ = (sel, root = document) => [...root.querySelectorAll(sel)];
export const clear = (el) => el.replaceChildren();

export function debounce(fn, ms = 300) {
  let t;
  return (...a) => {
    clearTimeout(t);
    t = setTimeout(() => fn(...a), ms);
  };
}

// ---------- 아이콘 (직접 그린 단순 선 아이콘) ----------
const ICONS = {
  home: 'M3 11.5 12 4l9 7.5V20a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z',
  gift: 'M3 9h18v4H3z M12 9v12 M5 13v8h14v-8 M12 9c-2-4-6-4-6-1.5S10 9 12 9z M12 9c2-4 6-4 6-1.5S14 9 12 9z',
  plus: 'M12 5v14M5 12h14',
  plusCircle: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z M12 8v8M8 12h8',
  user: 'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8z M4 21c0-4 4-6 8-6s8 2 8 6',
  search: 'M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14z M20 20l-4-4',
  bell: 'M6 17v-6a6 6 0 1 1 12 0v6l2 2H4z M10 21h4',
  pin: 'M12 21s7-6.2 7-11a7 7 0 1 0-14 0c0 4.8 7 11 7 11z M12 12a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z',
  external: 'M14 4h6v6 M20 4l-9 9 M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5',
  heart: 'M12 20s-8-5-8-11a4.5 4.5 0 0 1 8-2.5A4.5 4.5 0 0 1 20 9c0 6-8 11-8 11z',
  thumb: 'M7 11v9H4v-9z M7 11l4-7c1.5 0 2.5 1 2 3l-.7 3H19a2 2 0 0 1 2 2.3l-1 6a2 2 0 0 1-2 1.7H7',
  comment: 'M4 5h16v11H9l-5 4z',
  eye: 'M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z M12 9.5a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5z',
  share: 'M14 5l6 6-6 6 M20 11H9a5 5 0 0 0-5 5v2',
  close: 'M6 6l12 12M18 6L6 18',
  back: 'M15 5l-7 7 7 7',
  camera: 'M4 8h4l2-3h4l2 3h4v11H4z M12 17a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7z',
  map: 'M9 4 3 6v14l6-2 6 2 6-2V4l-6 2z M9 4v14 M15 6v14',
  star: 'M12 3l2.8 5.8 6.2.9-4.5 4.4 1.1 6.2L12 17.3 6.4 20.3l1.1-6.2L3 9.7l6.2-.9z',
  chevronDown: 'M6 9l6 6 6-6',
  chevronRight: 'M9 5l7 7-7 7',
  dice: 'M5 4h14a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1z M8.5 8.5h.01 M15.5 8.5h.01 M12 12h.01 M8.5 15.5h.01 M15.5 15.5h.01',
  trash: 'M4 7h16 M9 7V4h6v3 M6 7l1 13h10l1-13',
  flag: 'M5 21V4 M5 4h12l-2 4 2 4H5',
  check: 'M5 12l5 5 9-10',
  calendar: 'M4 6h16v14H4z M4 10h16 M8 3v4 M16 3v4',
  copy: 'M9 9h11v11H9z M5 15V4h11',
  edit: 'M4 20h4L19 9l-4-4L4 16z',
  target: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18z M12 15a3 3 0 1 0 0-6 3 3 0 0 0 0 6z',
};

export function icon(name, size = 22) {
  const span = document.createElement('span');
  span.className = 'icon';
  span.innerHTML = `<svg viewBox="0 0 24 24" width="${size}" height="${size}" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${ICONS[name] || ''}"/></svg>`;
  return span;
}

export function svgEl(svgString, className = '') {
  const span = document.createElement('span');
  span.className = className;
  span.innerHTML = svgString;
  return span;
}

// ---------- 알림(토스트) ----------
export function toast(message, ms = 2600) {
  let box = document.getElementById('toasts');
  if (!box) {
    box = h('div', { id: 'toasts', 'aria-live': 'polite' });
    document.body.append(box);
  }
  const t = h('div', { class: 'toast' }, message);
  box.append(t);
  setTimeout(() => {
    t.classList.add('out');
    setTimeout(() => t.remove(), 300);
  }, ms);
}

// ---------- 바텀시트 / 모달 ----------
export function openSheet(content, { title = '', onClose } = {}) {
  const overlay = h('div', { class: 'overlay' });
  const sheet = h('div', { class: 'sheet', role: 'dialog', 'aria-modal': 'true' });
  const close = () => {
    document.removeEventListener('keydown', onKey);
    overlay.remove();
    document.body.classList.remove('no-scroll');
    onClose?.();
  };
  const onKey = (e) => e.key === 'Escape' && close();
  const head = h('div', { class: 'sheet-head' },
    h('strong', null, title),
    h('button', { class: 'icon-btn', 'aria-label': '닫기', onclick: close }, icon('close')));
  sheet.append(head, content);
  overlay.append(sheet);
  overlay.addEventListener('click', (e) => e.target === overlay && close());
  document.addEventListener('keydown', onKey);
  document.body.append(overlay);
  document.body.classList.add('no-scroll');
  return { close, sheet };
}

export function confirmDialog(message, { okText = '확인', cancelText = '취소', danger = false } = {}) {
  return new Promise((resolve) => {
    let done = false;
    const finish = (v) => {
      if (done) return;
      done = true;
      ctl.close();
      resolve(v);
    };
    const body = h('div', { class: 'sheet-body' },
      h('p', { class: 'confirm-msg' }, message),
      h('div', { class: 'row gap' },
        h('button', { class: 'btn ghost grow', onclick: () => finish(false) }, cancelText),
        h('button', { class: `btn grow ${danger ? 'danger' : 'primary'}`, onclick: () => finish(true) }, okText)));
    const ctl = openSheet(body, { title: '확인', onClose: () => finish(false) });
  });
}

export function timeAgo(iso) {
  const s = Math.max(0, (Date.now() - new Date(iso).getTime()) / 1000);
  if (s < 60) return '방금 전';
  if (s < 3600) return `${Math.floor(s / 60)}분 전`;
  if (s < 86400) return `${Math.floor(s / 3600)}시간 전`;
  if (s < 86400 * 7) return `${Math.floor(s / 86400)}일 전`;
  return new Date(iso).toLocaleDateString('ko-KR', { month: 'long', day: 'numeric' });
}

export function fmtNum(n) {
  return Number(n || 0).toLocaleString('ko-KR');
}
