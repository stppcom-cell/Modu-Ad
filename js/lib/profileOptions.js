// 프로필 추가 정보 선택지 (성별·연령대·업종). 서버(020)와 같은 id 를 써요. 새 항목은 서버 check 도 같이 늘려야 해요.
export const GENDERS = [
  { id: 'male', label: '남성' }, { id: 'female', label: '여성' }, { id: 'none', label: '밝히지 않음' },
];
export const AGE_GROUPS = [
  { id: '10s', label: '10대' }, { id: '20s', label: '20대' }, { id: '30s', label: '30대' },
  { id: '40s', label: '40대' }, { id: '50s', label: '50대' }, { id: '60s', label: '60대 이상' },
];
export const INDUSTRIES = [
  { id: 'food', label: '음식' }, { id: 'cafe', label: '카페' }, { id: 'beauty', label: '미용·뷰티' },
  { id: 'fashion', label: '패션·잡화' }, { id: 'edu', label: '교육' }, { id: 'health', label: '건강·운동' },
  { id: 'retail', label: '도소매' }, { id: 'service', label: '서비스' }, { id: 'etc', label: '기타' },
  { id: 'none', label: '해당 없음(개인)' },
];
