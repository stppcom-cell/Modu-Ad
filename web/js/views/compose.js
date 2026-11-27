// 글쓰기(+버튼): 사진 최대 5장(자동 리사이즈/압축) · 위치(지도) · 카테고리 · 열람 보상 별점(0~5) · 무료 주기 확인
import { h, add, fill, icon, toast, fmtNum, timeAgo } from '../lib/dom.js';
import { state, TABS, categoryById } from '../state.js';
import * as api from '../services/api.js';
import { uploadImages, removeFiles } from '../services/storage.js';
import { previewUrl } from '../lib/image.js';
import { subbar } from '../components/tabbar.js';
import { pickLocation } from '../components/mapPicker.js';
import { pickRegion } from '../components/regionPicker.js';
import { starSelector } from '../components/stars.js';
import { loadRegions, regionFull } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { go } from '../router.js';

const MAX_PHOTOS = 5;

export async function render() {
  await loadRegions();
  const d = {
    tab: state.profile.member_type || 'personal', content: '', category: state.profile.interests?.[0] || null,
    region: state.profile.region_code, files: [], place: null, rewardLevel: 1,
  };
  const unit = state.settings.view_reward_unit || 10;
  let quota = null;

  const root = h('main', { class: 'page no-nav' });
  const quotaBox = h('div');
  const tabsEl = h('div', { class: 'chips wrap' });
  const ta = h('textarea', { placeholder: '우리 가게를 소개해요! 무료로 홍보할 수 있어요 😊', maxlength: 2000, 'aria-label': '내용' });
  const count = h('span', { class: 'hint' }, '0 / 2000');
  const thumbs = h('div', { class: 'thumbs' });
  const optBox = h('div');
  const submit = h('button', { class: 'btn blue', style: { borderRadius: '999px' } }, '올리기');

  ta.addEventListener('input', () => { d.content = ta.value; count.textContent = `${ta.value.length} / 2000`; });

  const fileInput = h('input', { type: 'file', accept: 'image/*', multiple: true, class: 'hidden' });
  fileInput.addEventListener('change', () => {
    const picked = [...fileInput.files].filter((f) => f.type.startsWith('image/'));
    const room = MAX_PHOTOS - d.files.length;
    if (picked.length > room) toast(`사진은 최대 ${MAX_PHOTOS}장까지예요`);
    picked.slice(0, room).forEach((f) => d.files.push({ file: f, url: previewUrl(f) }));
    fileInput.value = '';
    drawThumbs();
  });

  function drawThumbs() {
    fill(thumbs, 
      ...d.files.map((p, i) => h('div', { class: 'thumb' }, h('img', { src: p.url, alt: '' }),
        h('button', { 'aria-label': '사진 삭제', onclick: () => { URL.revokeObjectURL(p.url); d.files.splice(i, 1); drawThumbs(); } }, icon('close', 14)))),
      d.files.length < MAX_PHOTOS ? h('button', { class: 'add-photo', 'aria-label': '사진 추가', onclick: () => fileInput.click() }, icon('plus', 28)) : '');
  }

  function drawTabs() {
    fill(tabsEl, ...TABS.map((t) => h('button', { class: `chip outline ${d.tab === t.id ? 'sel' : ''}`, onclick: () => { d.tab = t.id; drawTabs(); } }, t.label)));
  }

  function drawOptions() {
    const cat = categoryById(d.category);
    const stars = starSelector(d.rewardLevel, (v) => { d.rewardLevel = v; drawCost(); });
    const cost = h('p', { class: 'hint' });
    function drawCost() {
      cost.textContent = d.rewardLevel === 0
        ? '열람 보상 없음: 사람들이 글을 읽어도 내 포인트가 줄지 않아요.'
        : `읽는 사람이 ${d.rewardLevel * unit}P를 받아요 (내 포인트에서 차감, 잔액이 없으면 보상 없이 노출만 돼요).`;
    }
    drawCost();
    fill(optBox, 
      h('button', { class: 'opt-row', onclick: async () => {
        const r = await pickLocation(d.place);
        if (r === undefined) return;
        d.place = r; drawOptions();
      } }, icon('pin', 20), h('span', null, '위치 추가'), h('span', { class: 'val' }, d.place ? (d.place.name || '지도에서 선택함') : '선택 안 함', icon('chevronRight', 16))),
      h('div', { class: 'opt-row', style: { flexWrap: 'wrap' } },
        icon('target', 20), h('span', null, '카테고리 선택'),
        h('span', { class: 'val' }, cat ? `#${cat.name}` : '선택 안 함')),
      h('div', { class: 'chips wrap', style: { marginTop: '8px' } },
        state.categories.map((c) => h('button', { class: `chip outline ${d.category === c.id ? 'sel' : ''}`, onclick: () => { d.category = d.category === c.id ? null : c.id; drawOptions(); } }, `#${c.name}`))),
      h('button', { class: 'opt-row', onclick: async () => {
        const r = await pickRegion({ value: d.region, minLevel: 2, title: '노출 지역' });
        if (r) { d.region = r; drawOptions(); }
      } }, icon('pin', 20), h('span', null, '노출 지역'), h('span', { class: 'val' }, regionFull(d.region))),
      h('div', { class: 'opt-row', style: { flexWrap: 'wrap' } },
        icon('star', 20), h('span', null, '열람 보상 별점'), h('span', { class: 'val' }, stars),
        h('div', { style: { width: '100%', fontWeight: 400 } }, cost)));
  }

  async function loadQuota() {
    try {
      quota = await api.getQuota();
      if (quota.free_available) {
        fill(quotaBox, h('div', { class: 'quota-box ok' }, '✅ 지금 무료로 올릴 수 있어요!'));
      } else {
        fill(quotaBox, h('div', { class: 'quota-box' },
          `⏳ 무료 등록은 ${timeAgo(quota.next_free_at).replace('전', '')} 기준으로 다시 열려요. 지금 올리면 ${fmtNum(quota.extra_cost)}P가 차감돼요 (보유 ${fmtNum(quota.points)}P).`));
      }
    } catch { /* 서버가 최종 판단하므로 표시만 생략 */ }
  }

  submit.addEventListener('click', async () => {
    const content = d.content.trim();
    if (!content) return toast('내용을 입력해 주세요');
    submit.disabled = true;
    submit.textContent = d.files.length ? '사진 올리는 중…' : '올리는 중…';
    let paths = [];
    try {
      if (d.files.length) paths = await uploadImages(d.files.map((x) => x.file), (i, n) => { submit.textContent = `사진 ${i}/${n}…`; });
      try {
        await api.createPost({
          tab: d.tab, content, category: d.category, region: d.region, imagePaths: paths,
          placeName: d.place?.name || null, lat: d.place?.lat ?? null, lng: d.place?.lng ?? null, rewardLevel: d.rewardLevel,
        });
      } catch (e) {
        await removeFiles(paths.flatMap((p) => [p, p.replace(/\.(webp|jpg)$/, '_t.$1')])); // 글 등록이 실패하면 사진도 정리
        throw e;
      }
      d.files.forEach((p) => URL.revokeObjectURL(p.url));
      toast('홍보 글을 올렸어요! 🎉');
      state.homeFilter = null;
      go('/home', { replace: true });
    } catch (e) {
      toast(friendlyError(e));
      submit.disabled = false; submit.textContent = '올리기';
    }
  });

  drawTabs(); drawThumbs(); drawOptions(); loadQuota();

  add(root, 
    subbar('새 글 작성하기', { right: submit, onBack: () => history.back() }),
    h('div', { class: 'pad' },
      quotaBox,
      h('div', { class: 'label', style: { marginBottom: '6px' } }, '올릴 탭'), tabsEl,
      h('div', { class: 'compose-box', style: { marginTop: '12px' } }, ta, h('div', { class: 'row between' }, h('span', { class: 'hint' }, `사진 최대 ${MAX_PHOTOS}장 · 자동 최적화`), count), thumbs, fileInput),
      optBox,
      h('p', { class: 'hint', style: { marginTop: '14px' } }, '올린 글은 신고가 쌓이면 자동으로 숨겨질 수 있어요. 불법·허위 광고는 금지예요.')));
  return { el: root };
}
