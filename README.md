# 참말로유 📣
누구나 무료로 광고하는 지역 기반 홍보 플랫폼 — **웹 + 안드로이드**, 서버 비용 0원 구조.

| 역할 | 서비스 (무료) |
|---|---|
| 앱 소스코드 | **GitHub** |
| 웹사이트 배포 | **Cloudflare Pages** |
| 회원 · 게시글 · 사진 | **Supabase** (로그인·DB·스토리지) |

## 먼저 읽을 문서
1. `docs/01_시작하기.md` — Supabase 연결, 키 넣는 곳, 구글 로그인, 인터넷 공개, 안드로이드 빌드
2. `docs/02_보안_쉬운설명.md` — 어떤 자물쇠를 걸었는지
3. `docs/05_카카오로그인_설정.md` — 카카오 로그인 켜기 (REST 키, 시크릿, 이메일 주의사항)
4. `docs/03_롤백_사용법.md` — 번호(001_, 002_…)로 되돌리기
5. `docs/04_구글플레이_출시.md`

## 폴더 지도 (기능별로 나눠 놓아서 고치기 쉬워요)
```
web/                     ← 앱 화면 전부 (웹 + 안드로이드 공통)
  index.html, privacy.html, terms.html, delete-account.html
  css/                   ← 디자인 (base: 색·글꼴 / components: 버튼 등 / views: 화면별)
  js/main.js             ← 시작점
  js/router.js           ← 화면 전환
  js/views/              ← 화면: login, onboarding, home, post, compose, rewards, avatar, me
  js/components/         ← 재사용 부품: 탭바, 글 카드, 지역 선택, 지도, 아바타 꾸미기, 별점
  js/services/           ← 서버와 대화: auth(로그인), api(데이터), storage(사진), geo(지도검색)
  js/lib/                ← 도구: avatar(캐릭터 그리기), image(사진 압축), supabase, dom, regions, errors
  admin/                 ← 관리자 페이지 (서버가 관리자 확인)
supabase/
  migrations/001~006     ← DB 표 / 보안 규칙 / 포인트 기능 / 기본값 / 지역 / 소셜로그인 이름
  all_in_one.sql         ← 위 5개를 합친 것 (SQL Editor 에 한 번에 붙여넣기)
  functions/delete-account ← 회원 탈퇴 서버 함수
scripts/                 ← snapshot / rollback / versions / build / dev-server / android
tools/                   ← 지역 데이터 생성기, 보안 자동 시험(rls-test)
.github/workflows/       ← 안드로이드 자동 빌드 (웹 배포는 Cloudflare 가 GitHub 을 보고 자동으로 해요)
```
## 빠른 실행
```
cp .env.example .env     # 값 채우기 (docs/01 참고)
node scripts/build-config.mjs
node scripts/dev-server.mjs   # http://localhost:5173
```
## 쓰인 오픈소스 (모두 무료 라이선스)
Supabase JS (MIT), Leaflet (BSD-2), Capacitor (MIT), esbuild (MIT), OpenStreetMap 데이터 (ODbL, 화면에 출처 표시). 아바타 그림·아이콘·UI 는 모두 직접 그린 SVG/CSS 예요.


> 배포 구조(루트 서빙, config.js·vendor 위치)는 docs/15_배포구조_config_vendor.md 를 먼저 보세요.
