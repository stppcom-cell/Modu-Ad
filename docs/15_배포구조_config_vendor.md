# 배포 구조 (030) — 꼭 읽기
## 지금 사이트가 서빙되는 방식
- GitHub 저장소 "맨 바깥(루트)"의 index.html / js / css / icons / data / admin / vendor / sw.js 등을 Cloudflare 가 그대로 보여 줘요(빌드 없음).
- 저장소의 `web/` 폴더는 같은 내용의 복사본(원본 보관용). 업로드할 때는 "web 폴더 안의 내용"을 루트에 덮어쓰기.
## 루트에 반드시 있어야 하는 파일
| 위치 | 설명 |
|---|---|
| js/config.js | Supabase 주소 + publishable(공개) 키. 앱이 켜질 때 가장 먼저 읽음. 없으면 "연결 설정이 필요해요" 화면 |
| vendor/supabase.js, vendor/591.supabase.js | Supabase 연결 프로그램(공개 라이브러리, 비밀 값 없음). 없으면 CDN 으로 시도하다 실패할 수 있음 |
- 이 3개는 zip(묶음1)에 안 넣었던 파일들이라, 폴더를 지우고 올리면 사라져요 → **폴더 삭제 금지, 덮어쓰기만**.
- config.js 에 secret / service_role 키는 절대 금지(publishable 또는 anon 만).
## 오류 문구 → 원인
- "web/js/config.js 파일이 없어요" → 루트 js/config.js 없음
- "config.js 의 Supabase 주소 또는 키가 올바르지 않아요" → 샘플 글자("여기에_…")가 남아 있음
- "Supabase 라이브러리를 불러오지 못했어요" → vendor/ 없음 또는 (옛 버전) 주소·키 오류
## 새 컴퓨터/새 채팅에서 복구
이 zip 안의 web/js/config.js, web/vendor/ 를 그대로 루트(js/, vendor/)에 올리면 복구돼요.
