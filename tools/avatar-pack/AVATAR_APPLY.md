# 아바타 팩 사용 안내 (Claude에게 이 폴더를 주세요)

사용자는 코딩을 모릅니다. 한 번에 한 단계씩 쉬운 말로 안내하세요. 아래 파일은 완성품이므로 수정하거나 다시 쓰지 말고 그대로 사용하세요.

## 파일
- avatar-widget.js : 아바타 그림 + 꾸미기 화면(랜덤, 탭, 색, 저장, 포인트 상점) 전부 포함. js/avatar/ 에 그대로 복사.
- avatar-core.js : 그림만 있는 버전 (프로필에 아바타만 작게 보여 줄 때. widget에 이미 포함되어 있어 둘 다 불러오지 말 것)
- avatar-system.html : 시연 화면 (같은 그림, 디자인 참고용)
- avatar.sql : Supabase 테이블, 보안 규칙(RLS), 구매 함수, 상품 목록, 관리자 가격 변경 함수

## 적용 순서
1. 앱 구조(프레임워크, 프로필 화면 파일)를 확인하고 바꿀 파일 목록만 짧게 알려 주기.
2. avatar-widget.js 를 js/avatar/ 에 넣고 불러오기 (script 태그 또는 import).
3. 프로필 화면: AvatarSystem.render(저장된아바타, 가로px) 로 표시. 저장값이 없으면 {}.
4. 꾸미기 화면: AvatarEditor.mount(빈 div, { state, owned:[보유 아이템 id], points, buy: async(id)=>{...}, save: async(state)=>{...} })
   - buy: supabase.rpc('buy_item',{p_item:id}) 후 {points:남은포인트} 를 반환
   - save: supabase.from('user_avatars').upsert({user_id,state}) (바뀐 한 행만 저장)
   - demo:true 와 +500P 버튼은 시험용이니 실제 앱에서는 빼기
5. avatar.sql 을 Supabase SQL Editor 에서 실행하도록 안내 (기존 테이블 이름과 겹치는지 먼저 확인). 오류가 나면 문구를 받아 고치기.
6. 보유 아이템은 user_items 와 가격 0 아이템, 포인트는 wallets 에서 읽기.
7. 관리자 페이지: 관리자만 접근. 가격을 버튼으로 바꾸고 supabase.rpc('set_item_price',{p_item,p_price}). 관리자 확인은 서버(admins 표)가 한다.
8. 마지막에 확인표 제공: 랜덤, 저장, 새로고침 후 유지, 포인트 부족 시 구매 거부, 일반 계정은 관리자 페이지 접근 불가.

## 지킬 것
- 포인트 충전은 결제를 검증하는 서버에서만. service_role 키와 비밀번호는 프론트엔드와 GitHub에 넣지 않기.
- 현금 결제 연결은 이번 작업에서 제외. 안드로이드 디지털 상품 판매는 Google Play 결제 정책 확인 필요.
- 그림은 모두 새로 만든 코드이며 외부 이미지가 없어 저작권 문제가 없다.
