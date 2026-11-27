// 위치/지도 검색 (모두 무료)
//  - 지도 그림: OpenStreetMap 타일 (무료, 출처 표시 필수)
//  - 장소 검색: Nominatim (무료, 초당 1회 이하 → 입력이 멈춘 뒤에만 검색)
//  - 내 위치: 기기의 GPS (사용자가 "현재 위치" 버튼을 눌렀을 때만 요청)

export function currentPosition() {
  return new Promise((resolve, reject) => {
    if (!navigator.geolocation) return reject(new Error('geo_unsupported'));
    navigator.geolocation.getCurrentPosition(
      (p) => resolve({ lat: p.coords.latitude, lng: p.coords.longitude }),
      (e) => reject(e),
      { enableHighAccuracy: false, timeout: 10000, maximumAge: 60000 },
    );
  });
}

export async function searchPlaces(query) {
  const q = query.trim();
  if (q.length < 2) return [];
  const url = `https://nominatim.openstreetmap.org/search?format=jsonv2&limit=6&accept-language=ko&countrycodes=kr&q=${encodeURIComponent(q)}`;
  const res = await fetch(url, { headers: { Accept: 'application/json' } });
  if (!res.ok) throw new Error('search_failed');
  const rows = await res.json();
  return rows.map((r) => ({
    name: (r.name || r.display_name.split(',')[0]).slice(0, 80),
    address: r.display_name,
    lat: Number(r.lat),
    lng: Number(r.lon),
  }));
}

export async function reverseName(lat, lng) {
  try {
    const url = `https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=18&accept-language=ko&lat=${lat}&lon=${lng}`;
    const res = await fetch(url);
    if (!res.ok) return '';
    const r = await res.json();
    return (r.name || (r.display_name || '').split(',').slice(0, 2).join(' ')).slice(0, 80);
  } catch {
    return '';
  }
}

export const DEFAULT_CENTER = { lat: 37.5665, lng: 126.978, zoom: 14 };
