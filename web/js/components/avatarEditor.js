// 아바타 꾸미기 도구 (가입 화면 + 아바타 화면에서 같이 사용)
// 시트의 모든 요소: 얼굴형 / 피부색 / 헤어스타일 / 헤어컬러 / 눈썹·눈·입·볼터치 / 옷(반팔·후드·줄무늬) / 옷컬러 / 모자·안경·가방
import { h, add, fill, svgEl } from '../lib/dom.js';
import { avatarSvg, sanitizeAvatar, randomAvatar, COUNTS, SKIN, HAIR_COLORS, CLOTH_COLORS } from '../lib/avatar.js';
import { avatarFull } from './avatarView.js';

const TABS = [
  { id: 'face', label: '얼굴' },
  { id: 'hair', label: '헤어' },
  { id: 'feature', label: '이목구비' },
  { id: 'cloth', label: '의상' },
  { id: 'acc', label: '액세서리' },
];

const TOP_NAMES = ['반팔', '후드', '줄무늬'];

export function avatarEditor(initial, { onChange } = {}) {
  let av = sanitizeAvatar(initial);
  let tab = 'face';
  const stage = h('div', { class: 'av-stage' });
  const tabs = h('div', { class: 'av-tabs', role: 'tablist' });
  const panel = h('div', { class: 'av-body' });
  const el = h('div', null, stage, h('div', { class: 'av-panel' }, tabs, panel));

  const set = (patch) => { av = sanitizeAvatar({ ...av, ...patch }); drawStage(); drawPanel(); onChange?.(av); };

  function drawStage() { fill(stage, avatarFull(av, 150)); }

  function optionGrid(title, key, crop = 'head') {
    return h('div', null,
      h('div', { class: 'opt-title' }, title),
      h('div', { class: 'opt-grid' }, Array.from({ length: COUNTS[key] }, (_, i) => h('button', {
        class: `opt ${av[key] === i ? 'sel' : ''}`, 'aria-label': `${title} ${i + 1}`, onclick: () => set({ [key]: i }),
      }, svgEl(avatarSvg({ ...av, [key]: i, cap: false, glasses: false, bag: false }, { crop }))))));
  }

  function swatches(title, key, colors) {
    return h('div', null,
      h('div', { class: 'opt-title' }, title),
      h('div', { class: 'swatches' }, colors.map((c, i) => h('button', {
        class: `swatch ${av[key] === i ? 'sel' : ''}`, style: { background: c }, 'aria-label': `${title} ${i + 1}`, onclick: () => set({ [key]: i }),
      }))));
  }

  function toggle(label, key) {
    return h('button', { class: `opt ${av[key] ? 'sel' : ''}`, 'aria-pressed': av[key], onclick: () => set({ [key]: !av[key] }) },
      h('div', { class: 'acc-btn' }, svgEl(avatarSvg({ ...av, [key]: true }, { crop: key === 'bag' ? 'full' : 'head' }), ''), h('small', null, label)));
  }

  function drawPanel() {
    fill(tabs, ...TABS.map((t) => h('button', { role: 'tab', class: t.id === tab ? 'on' : '', onclick: () => { tab = t.id; drawPanel(); } }, t.label)));
    fill(panel);
    if (tab === 'face') {
      add(panel, optionGrid('얼굴형', 'face'), swatches('피부색', 'skin', SKIN));
    } else if (tab === 'hair') {
      add(panel, optionGrid('헤어스타일', 'hair'), swatches('헤어 컬러', 'hairColor', HAIR_COLORS));
    } else if (tab === 'feature') {
      add(panel, optionGrid('눈썹', 'brow', 'face'), optionGrid('눈', 'eye', 'face'), optionGrid('입', 'mouth', 'face'), optionGrid('볼터치', 'blush', 'face'));
    } else if (tab === 'cloth') {
      add(panel, 
        h('div', null, h('div', { class: 'opt-title' }, '의상'),
          h('div', { class: 'opt-grid' }, TOP_NAMES.map((n, i) => h('button', { class: `opt ${av.top === i ? 'sel' : ''}`, 'aria-label': n, onclick: () => set({ top: i }) },
            svgEl(avatarSvg({ ...av, top: i, cap: false, bag: false }, { crop: 'full' })))))),
        swatches('의상 컬러', 'topColor', CLOTH_COLORS));
    } else {
      add(panel, h('div', null, h('div', { class: 'opt-title' }, '액세서리 (눌러서 켜고 끄기)'),
        h('div', { class: 'opt-grid' }, toggle('모자', 'cap'), toggle('안경', 'glasses'), toggle('가방', 'bag'))));
    }
  }

  drawStage();
  drawPanel();
  return {
    el,
    get value() { return av; },
    randomize() { set(randomAvatar()); },
  };
}
