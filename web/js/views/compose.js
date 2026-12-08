// 광고 등록(+버튼): 사진 최대 5장(자동 리사이즈/압축) · 제목 · 상세내용 · 위치(지명·주소 글) · 카테고리 · 열람 보상 별점
// 글 1개를 올릴 때마다 포인트(기본 100P)가 들어요. 계산과 검사는 서버가 해요.
import { h, add, fill, icon, toast, fmtNum } from '../lib/dom.js';
import { state, TABS, categoryById } from '../state.js';
import * as api from '../services/api.js';
import { uploadImages, removeFiles } from '../services/storage.js';
import { refreshPoints } from '../services/auth.js';
import { previewUrl } from '../lib/image.js';
import { subbar } from '../components/tabbar.js';
import { pickRegion } from '../components/regionPicker.js';
import { starSelector } from '../components/stars.js';
import { loadRegions, regionFull } from '../lib/regions.js';
import { friendlyError } from '../lib/errors.js';
import { joinPost, TITLE_MAX, BODY_MAX } from '../lib/content.js';
import { go } from '../router.js';

const MAX_PHOTOS = 5;

export async function render() {
  await loadRegions();
  const d = {
    tab: state.profile.member_type || 'personal', title: '', body: '', category: state.profile.interests?.[0] || null,
    region: state.profile.region_code, files: [], place: '', rewardLevel: 1,
  };
  const unit = state.settings.view_reward_unit || 10;
  const unlimited = !!state.profile.is_admin;   // 관리자: 포인트 없이 무제한 (서버가 한 번 더 확인)
  const cost = state.settings.post_cost ?? 100;

  const root = h('main', { class: 'page no-nav compose' });
  const costBox = h('div');
  const tabsEl = h('div', { class: 'chips wrap' });
  const titleIn = h('input', { class: 'input', maxlength: TITLE_MAX, placeholder: '제목을 입력하세요', 'aria-label': '제목' });
  const ta = h('textarea', { class: 'textarea', placeholder: '자세한 내용을 적어 주세요', maxlength: BODY_MAX, 'aria-label': '상세 내용' });
  const count = h('span', { class: 'hint' }, `0 / ${BODY_MAX}`);
  const photoBox = h('div');
  const optBox = h('div');
  const placeIn = h('input', { class: 'input', maxlength: 80, placeholder: '예: 해운대 달맞이길 / 부산 해운대구 우동 123', 'aria-label': '위치(지명이나 주소)' });
  placeIn.addEventListener('input', () => { d.place = placeIn.value; });
  const submit = h('button', { class: 'btn primary' });

  titleIn.addEventListener('input', () => { d.title = titleIn.value; });
  ta.addEventListener('input', () => { d.body = ta.value; count.textContent = `${ta.value.length} / ${BODY_MAX}`; });

  const fileInput = h('input', { type: 'file', accept: 'image/*', multiple: true, class: 'hidden' });
  fileInput.addEventListener('change', () => {
    const picked = [...fileInput.files].filter((f) => f.type.startsWith('image/'));
    const room = MAX_PHOTOS - d.files.length;
    if (picked.length > room) toast(`사진은 최대 ${MAX_PHOTOS}장까지예요`);
    picked.slice(0, room).forEach((f) => d.files.push({ file: f, url: previewUrl(f) }));
    fileInput.value = '';
    drawPhotos();
  });

  function drawPhotos() {
    if (!d.files.length) {
      fill(photoBox, h('button', { class: 'photo-drop', onclick: () => fileInput.click() },
        icon('camera', 34), '사진을 업로드하세요', h('small', null, `최대 ${MAX_PHOTOS}장까지 등록 가능 · 자동으로 용량을 줄여 올려요`)));
      return;
    }
    fill(photoBox, h('div', { class: 'thumbs' },
      ...d.files.map((p, i) => h('div', { class: `thumb ${i === 0 ? 'first' : ''}` }, h('img', { src: p.url, alt: '' }),
        h('button', { 'aria-label': '사진 삭제', onclick: () => { URL.revokeObjectURL(p.url); d.files.splice(i, 1); drawPhotos(); } }, icon('close', 14)))),
      d.files.length < MAX_PHOTOS ? h('button', { class: 'add-photo', 'aria-label': '사진 추가', onclick: () => fileInput.click() }, icon('plus', 28)) : ''));
  }

  function drawTabs() {
    fill(tabsEl, ...TABS.map((t) => h('button', { class: `chip outline ${d.tab === t.id ? 'sel' : ''}`, onclick: () => { d.tab = t.id; drawTabs(); } }, t.label)));
  }

  function drawOptions() {
    const cat = categoryById(d.category);
    const stars = starSelector(d.rewardLevel, (v) => { d.rewardLevel = v; drawCost(); });
    const note = h('p', { class: 'hint' });
    const starLabel = h('span', { class: 'star-label' });
    function drawCost() {
      starLabel.textContent = d.rewardLevel ? `${d.rewardLevel}단계 · ${d.rewardLevel * unit}P` : '없음';
      note.textContent = d.rewardLevel === 0
        ? '별을 눌러 1~5점을 정해요. (같은 별을 한 번 더 누르면 보상 없음)'
        : `읽는 사람이 "보상 받기" 버튼을 누르면 글당 1번 ${d.rewardLevel * unit}P를 받아요 (내 포인트에서 차감, 잔액이 없으면 보상 없이 노출만 돼요).`;
    }
    drawCost();
    fill(optBox,
      h('div', { class: 'block-title' }, '카테고리'),
      h('div', { class: 'chips wrap' },
        state.categories.map((c) => h('button', { class: `chip cat ${d.category === c.id ? 'sel' : ''}`, onclick: () => { d.category = d.category === c.id ? null : c.id; drawOptions(); } }, c.name))),
      cat ? '' : h('p', { class: 'hint', style: { marginTop: '6px' } }, '선택하지 않아도 돼요.'),
      h('button', { class: 'opt-row', onclick: async () => {
        const r = await pickRegion({ value: d.region, minLevel: 1, title: '노출 지역 (시·구·동 어디든 선택)' });
        if (r) { d.region = r; drawOptions(); }
      } }, icon('target', 20), h('span', null, '노출 지역'), h('span', { class: 'val' }, regionFull(d.region))),
      h('div', { class: 'opt-row', style: { flexWrap: 'wrap' } },
        icon('star', 20), h('span', null, '열람 보상 별점'), h('span', { class: 'val' }, stars, starLabel),
        h('div', { style: { width: '100%', fontWeight: 400 } }, note)));
  }

  function drawCostBox() {
    const pts = state.profile.points || 0;
    const enough = unlimited || pts >= cost;
    fill(costBox, h('div', { class: `quota-box ${enough ? 'ok' : ''}` },
      unlimited ? '관리자 계정: 포인트 없이 무제한으로 올릴 수 있어요.'
      : enough
        ? `광고 1개를 올릴 때마다 ${fmtNum(cost)}P가 사용돼요. (보유 ${fmtNum(pts)}P)`
        : `포인트가 부족해요. 등록에는 ${fmtNum(cost)}P가 필요해요. (보유 ${fmtNum(pts)}P) · 매일 출석체크하면 포인트를 받을 수 있어요.`));
    submit.disabled = !enough;
    submit.textContent = unlimited ? '등록하기' : enough ? `${fmtNum(cost)}P로 등록하기` : '포인트가 부족해요';
  }

  submit.addEventListener('click', async () => {
    const title = d.title.trim();
    if (!title) { toast('제목을 입력해 주세요'); titleIn.focus(); return; }
    submit.disabled = true;
    submit.textContent = d.files.length ? '사진 올리는 중…' : '등록하는 중…';
    let paths = [];
    try {
      if (d.files.length) paths = await uploadImages(d.files.map((x) => x.file), (i, n) => { submit.textContent = `사진 ${i}/${n}…`; });
      try {
        await api.createPost({
          tab: d.tab, content: joinPost(title, d.body), category: d.category, region: d.region, imagePaths: paths,
          placeName: d.place.trim() || null, lat: null, lng: null, rewardLevel: d.rewardLevel,
        });
      } catch (e) {
        await removeFiles(paths.flatMap((p) => [p, p.replace(/\.(webp|jpg)$/, '_t.$1')])); // 글 등록이 실패하면 사진도 정리
        throw e;
      }
      d.files.forEach((p) => URL.revokeObjectURL(p.url));
      await refreshPoints().catch(() => {});
      toast(unlimited ? '광고를 등록했어요! 🎉' : `광고를 등록했어요! 🎉 (-${fmtNum(cost)}P)`);
      state.homeFilter = null;
      go('/home', { replace: true });
    } catch (e) {
      toast(friendlyError(e));
      drawCostBox();
    }
  });

  drawTabs(); drawPhotos(); drawOptions(); drawCostBox();
  refreshPoints().then(drawCostBox).catch(() => {});   // 최신 포인트로 다시 확인

  add(root,
    subbar('광고 등록하기'),
    h('div', { class: 'pad' },
      costBox,
      photoBox,
      h('div', { class: 'block-title' }, '제목'), titleIn,
      h('div', { class: 'block-title' }, '상세 내용'), ta, h('div', { class: 'row between', style: { marginTop: '4px' } }, h('span', { class: 'hint' }, '사진은 올릴 때 자동으로 작게 줄여져요'), count),
      h('div', { class: 'block-title' }, '위치 (지명이나 주소)'), placeIn,
      h('div', { class: 'block-title' }, '올릴 탭'), tabsEl,
      optBox,
      fileInput,
      h('p', { class: 'hint', style: { marginTop: '14px' } }, '올린 글은 신고가 쌓이면 자동으로 숨겨질 수 있어요. 불법·허위 광고는 금지예요.'),
      h('div', { class: 'submit-bar' }, submit)));
  return { el: root };
}
