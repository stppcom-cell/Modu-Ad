// 카카오톡처럼 "지도에서 위치 고르기" (무료: OpenStreetMap + Leaflet)
import { h, add, fill, openSheet, toast, debounce, icon } from '../lib/dom.js';
import { loadLeaflet } from '../lib/loader.js';
import { mapLinks } from '../lib/maplinks.js';
import { currentPosition, searchPlaces, reverseName, DEFAULT_CENTER } from '../services/geo.js';

const TILES = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
export const ATTRIBUTION = '© OpenStreetMap contributors';

/** 작은 지도(보기 전용) 그리기 */
export async function showMiniMap(container, lat, lng) {
  const L = await loadLeaflet();
  const map = L.map(container, { zoomControl: false, dragging: false, scrollWheelZoom: false, doubleClickZoom: false, touchZoom: false, attributionControl: true }).setView([lat, lng], 16);
  L.tileLayer(TILES, { maxZoom: 19, attribution: ATTRIBUTION }).addTo(map);
  L.circleMarker([lat, lng], { radius: 9, color: '#fff', weight: 3, fillColor: '#ff7a59', fillOpacity: 1 }).addTo(map);
  return map;
}

/**
 * 위치 고르기 창 열기.
 * @returns Promise<{lat,lng,name}|null|undefined>  선택=값, 위치 삭제=null, 취소=undefined
 */
export function pickLocation(initial) {
  return new Promise((resolve) => {
    let result;
    let chosen = initial ? { ...initial } : null;
    let map; let marker;

    const nameInput = h('input', { class: 'input', placeholder: '장소 이름 (예: 우리동네 디저트 카페)', maxlength: 80 });
    nameInput.value = chosen?.name || '';
    const searchInput = h('input', { class: 'input', placeholder: '🔍 장소·주소 검색 (예: 해운대역)', type: 'search', maxlength: 40 });
    const results = h('div', { class: 'search-results hidden' });
    const mapBox = h('div', { class: 'map-box' });
    const links = mapLinks(chosen?.lat, chosen?.lng, chosen?.name);
    const okBtn = h('button', { class: 'btn primary grow', disabled: !chosen, onclick: () => {
      result = { lat: chosen.lat, lng: chosen.lng, name: nameInput.value.trim() };
      ctl.close();
    } }, '이 위치로 정하기');

    function setPoint(lat, lng, name) {
      chosen = { lat: Math.round(lat * 1e6) / 1e6, lng: Math.round(lng * 1e6) / 1e6, name: name ?? nameInput.value };
      if (name) nameInput.value = name;
      if (map) {
        if (!marker) marker = window.L.marker([lat, lng], { draggable: true }).addTo(map);
        else marker.setLatLng([lat, lng]);
        marker.off('dragend').on('dragend', () => { const p = marker.getLatLng(); setPoint(p.lat, p.lng); });
        map.setView([lat, lng], Math.max(map.getZoom(), 16));
      }
      okBtn.disabled = false;
      links.update(chosen.lat, chosen.lng, nameInput.value.trim());
    }

    const doSearch = debounce(async () => {
      try {
        const rows = await searchPlaces(searchInput.value);
        fill(results, ...rows.map((r) => h('button', { onclick: () => { results.classList.add('hidden'); setPoint(r.lat, r.lng, r.name); } },
          h('b', null, r.name), h('div', { class: 'muted small' }, r.address.slice(0, 70)))));
        results.classList.toggle('hidden', rows.length === 0);
      } catch { toast('검색에 실패했어요. 지도를 직접 눌러 위치를 정해 주세요.'); }
    }, 600);
    searchInput.addEventListener('input', doSearch);

    const gpsBtn = h('button', { class: 'btn ghost', onclick: async () => {
      try {
        const p = await currentPosition();
        setPoint(p.lat, p.lng, await reverseName(p.lat, p.lng));
      } catch { toast('현재 위치를 가져오지 못했어요. 위치 권한을 확인해 주세요.'); }
    } }, icon('target', 18), '현재 위치');

    const body = h('div', { class: 'sheet-body map-pick' },
      searchInput, results, mapBox, links.el,
      h('p', { class: 'hint' }, '지도를 눌러 핀을 놓거나 핀을 끌어서 옮길 수 있어요. 아래 버튼을 누르면 구글·네이버·카카오 지도에서도 볼 수 있어요.'),
      nameInput,
      h('div', { class: 'row gap' },
        gpsBtn,
        initial ? h('button', { class: 'btn ghost', onclick: () => { result = null; ctl.close(); } }, '위치 삭제') : '',
        okBtn),
      h('p', { class: 'attribution' }, `지도 ${ATTRIBUTION}`));

    const ctl = openSheet(body, { title: '위치 추가', onClose: () => { try { map?.remove(); } catch { /* 닫힘 */ } resolve(result); } });

    loadLeaflet().then((L) => {
      const c = chosen || DEFAULT_CENTER;
      map = L.map(mapBox).setView([c.lat, c.lng], chosen ? 16 : DEFAULT_CENTER.zoom);
      L.tileLayer(TILES, { maxZoom: 19, attribution: ATTRIBUTION }).addTo(map);
      map.on('click', (e) => setPoint(e.latlng.lat, e.latlng.lng));
      if (chosen) setPoint(chosen.lat, chosen.lng);
      setTimeout(() => map.invalidateSize(), 250);
    }).catch(() => toast('지도를 불러오지 못했어요. 인터넷 연결을 확인해 주세요.'));
  });
}
