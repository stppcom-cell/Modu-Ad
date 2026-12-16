(function(g){
const SKIN=['#fff4ee','#ffe3d1','#f8cdae','#e0a982','#a9714f'];
const HAIR=['#4b3430','#8a5a3b','#e8b765','#2e2b3a','#f59ab5','#a98be0','#7fc4e8','#e2735b','#f2efe9','#7fd1b9'];
const COL=['#ff9ebb','#ffd166','#8fd3b6','#8ec5ff','#b9a2f5','#ff8a7a','#ffffff','#5b5575','#f6c6a0','#7b9e6b'];
const O='#5a4058';
const P=(d,f,s=O)=>`<path d="${d}" fill="${f}" stroke="${s}" stroke-width="2.5" stroke-linejoin="round" stroke-linecap="round"/>`;
const C=(x,y,r,f,s=O)=>`<circle cx="${x}" cy="${y}" r="${r}" fill="${f}" stroke="${s}" stroke-width="2"/>`;
const L=(d,c,w=3)=>`<path d="${d}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linecap="round"/>`;
const heart=(x,y,s,f)=>P(`M${x} ${y+s}C${x-2*s} ${y-s/3} ${x-s/2} ${y-s*1.4} ${x} ${y-s/3}C${x+s/2} ${y-s*1.4} ${x+2*s} ${y-s/3} ${x} ${y+s}Z`,f);
const star=(x,y,r,f)=>P('M'+Array.from({length:10},(_,i)=>{const a=i*Math.PI/5-Math.PI/2,q=i%2?r/2:r;return (x+q*Math.cos(a)).toFixed(1)+' '+(y+q*Math.sin(a)).toFixed(1)}).join('L')+'Z',f);
const CAT=[];
const add=(slot,key,name,price,o={})=>CAT.push({id:slot+'_'+key,slot,name,price,...o});

/* 머리: back=얼굴 뒤, front=앞머리 */
const cap='M45 92C40 45 68 28 100 28C132 28 160 45 155 92C145 75 135 66 128 55C112 74 75 80 55 74Q49 82 45 92Z';
const H=(k,n,p,back,front=cap)=>add('hair',k,n,p,{back:c=>back(c),front:c=>P(front,c)});
H('short','숏컷',0,c=>'');
H('bob','단발',0,c=>P('M44 80C30 170 60 160 75 148L125 148C140 160 170 170 156 80Z',c));
H('long','긴 생머리',100,c=>P('M45 70C30 130 35 190 45 210Q70 220 80 195L120 195Q130 220 155 210C165 190 170 130 155 70Z',c));
H('twin','양갈래',150,c=>P('M48 80C5 90 10 170 30 185Q55 165 58 110Z',c)+P('M152 80C195 90 190 170 170 185Q145 165 142 110Z',c)+C(48,85,7,'#ff7fa8')+C(152,85,7,'#ff7fa8'));
H('bun','똥머리',150,c=>C(62,38,19,c)+C(138,38,19,c));
H('pony','포니테일',120,c=>P('M135 45C200 30 195 140 165 170Q150 130 148 90Z',c));
H('curly','뽀글머리',200,c=>[[48,65],[40,95],[47,125],[62,140],[152,65],[160,95],[153,125],[138,140],[70,38],[100,30],[130,38]].map(([x,y])=>C(x,y,18,c)).join(''));
H('spiky','삐죽머리',100,c=>'', 'M45 92L35 60L55 58L52 32L78 40L95 16L112 36L142 24L142 48L168 55L155 92L135 62L120 75L105 60L85 77L70 65Z');

/* 상의: sleeve 2=긴팔 1=반팔 0=민소매 */
const body='M76 142Q100 152 124 142L132 193Q100 202 68 193Z';
const T=(k,n,p,sleeve,deco,o={})=>add('top',k,n,p,{sleeve,draw:c=>P(o.d||body,c)+deco(c),full:o.full});
T('tee','기본 티',0,1,()=>'');
T('stripe','줄무늬 티',0,1,()=>L('M76 164H124','#fff',5)+L('M73 179H127','#fff',5));
T('heart','하트 니트',80,2,()=>heart(100,168,9,'#ff5d8f'));
T('star','별 티',80,1,()=>star(100,170,13,'#ffe66d'));
T('hoodie','후드티',150,2,c=>P('M76 142Q100 172 124 142Q100 152 76 142Z',c)+L('M93 158V172M107 158V172','#fff')+P('M82 178H118L122 192H78Z',c));
T('shirt','카라 셔츠',120,2,()=>P('M82 143L100 156L90 162Z','#fff')+P('M118 143L100 156L110 162Z','#fff')+[167,178,189].map(y=>C(100,y,2,'#fff')).join(''));
T('sailor','세일러',200,1,()=>P('M76 142L100 170L124 142L120 164L100 176L80 164Z','#fff')+P('M100 170L90 186L100 180L110 186Z','#ff5d7a'));
T('cardigan','가디건',150,2,()=>P('M90 146L100 165L110 146Z','#fff')+L('M100 165V194',O,2)+C(106,174,2.5,'#fff')+C(106,186,2.5,'#fff'));
T('puffer','패딩',250,2,()=>L('M74 162Q100 168 126 162M71 178Q100 185 129 178',O,2)+L('M100 148V196',O,2));
T('apron','멜빵 앞치마',180,1,()=>P('M84 160H116V194H84Z','#7aa7e0')+L('M84 160L80 144M116 160L120 144','#7aa7e0',5));
T('dress','프릴 원피스',300,1,()=>L('M68 210Q76 222 84 212Q92 224 100 213Q108 224 116 212Q124 222 132 210','#fff',5)+heart(100,156,5,'#fff'),{full:true,d:'M78 142Q100 152 122 142L118 165L140 212Q100 226 60 212L82 165Z'});
T('party','별빛 드레스',400,0,()=>star(85,195,6,'#fff')+star(112,182,5,'#fff')+star(122,207,6,'#fff')+L('M82 168H118','#ffd166',5),{full:true,d:'M80 144Q100 156 120 144L116 168L146 222Q100 236 54 222L84 168Z'});

/* 하의 */
const B=(k,n,p,d,deco=()=>'')=>add('bottom',k,n,p,{draw:c=>P(d,c)+deco(c)});
const sh='M70 188H130L132 213H104L100 201L96 213H68Z', lg='M70 188H130L124 237H104L100 204L96 237H76Z', sk='M72 188H128L140 215Q100 225 60 215Z';
B('shorts','반바지',0,sh);
B('pants','긴바지',0,lg);
B('jeans','롤업 청바지',100,lg,()=>L('M76 231H95M105 231H124','#fff',5));
B('skirt','플레어 치마',100,sk);
B('pleats','주름치마',150,sk,()=>L('M82 192L75 217M100 192V219M118 192L125 217',O,2));
B('tutu','튜튜 치마',250,'M72 188H128L148 210L134 208L126 220L112 209L100 222L88 209L74 220L66 208L52 210Z',()=>star(100,203,6,'#fff'));
B('cargo','카고 바지',150,lg,()=>P('M75 208H89V221H75Z','none')+P('M111 208H125V221H111Z','none'));
B('longskirt','롱치마',180,'M74 188H126L138 236Q100 244 62 236Z',()=>heart(116,224,5,'#fff'));

/* 신발 */
const shoe=(k,n,p,f,deco='')=>add('shoes',k,n,p,{draw:()=>P('M74 235H97V244Q97 250 88 250H76Q68 249 74 235Z',f)+P('M103 235H126Q132 249 124 250H112Q103 250 103 244Z',f)+deco});
shoe('sneaker','운동화',0,'#ffffff');
shoe('mary','메리제인',100,'#7a4a5c',L('M76 238H95M105 238H124','#fff',2));
shoe('boots','노랑 장화',150,'#ffd94a',L('M75 236H96M104 236H125','#e0a800',5));
shoe('bunny','토끼 슬리퍼',200,'#ffd1e0',[85,115].map(x=>C(x-4,236,3,'#ffd1e0')+C(x+4,236,3,'#ffd1e0')+C(x,244,2,O)).join(''));

/* 악세사리: 부위별 1개씩 */
const A=(slot,k,n,p,svg)=>add(slot,k,n,p,{draw:()=>svg});
['head','face','neck','hand','back'].forEach(s=>A(s,'none','없음',0,''));
A('head','ribbon','왕리본',100,P('M128 45L104 28Q100 50 108 62Z','#ff6f9c')+P('M128 45L158 36Q164 60 148 66Z','#ff6f9c')+C(128,46,8,'#ff9ebb'));
A('head','cat','고양이 귀',200,P('M50 58L52 18L84 36Z','#5b5575')+P('M150 58L148 18L116 36Z','#5b5575')+P('M57 45L58 28L72 37Z','#ffb6c8')+P('M143 45L142 28L128 37Z','#ffb6c8'));
A('head','rabbit','토끼 귀',200,P('M72 40C45 -5 70 -8 90 33Z','#fff')+P('M128 40C155 -5 130 -8 110 33Z','#fff'));
A('head','crown','왕관',500,P('M75 35L72 6L88 20L100 2L112 20L128 6L125 35Z','#ffd94a')+C(100,25,4,'#ff6f9c'));
A('head','beret','베레모',150,P('M52 48C45 10 145 0 155 42Q110 30 52 48Z','#ff8a7a')+C(102,16,4,'#ff8a7a'));
A('head','flower','꽃핀',80,[[146,55],[158,64],[153,77],[139,77],[134,64]].map(([x,y])=>C(x,y,8,'#fff')).join('')+C(146,67,6,'#ffd166'));
A('face','round','동글 안경',100,C(78,100,15,'none')+C(122,100,15,'none')+L('M93 100H107',O,2));
A('face','sun','선글라스',150,P('M61 92H95Q92 116 78 114Q63 113 61 92Z','#35304a')+P('M105 92H139Q137 113 122 114Q108 116 105 92Z','#35304a')+L('M95 96H105',O));
A('face','heartg','하트 안경',200,heart(78,100,14,'rgba(255,93,143,.6)')+heart(122,100,14,'rgba(255,93,143,.6)')+L('M92 97H108',O,2));
A('neck','scarf','목도리',120,P('M70 138Q100 160 130 138L132 152Q100 174 68 152Z','#ff8a7a')+P('M112 158L128 154L132 188L116 190Z','#ff8a7a'));
A('neck','pearl','진주 목걸이',200,[[82,147],[88,152],[94,155],[100,156],[106,155],[112,152],[118,147]].map(([x,y])=>C(x,y,3.5,'#fff')).join(''));
A('neck','bell','방울 초커',100,L('M80 146Q100 158 120 146','#e5484d',5)+C(100,157,6,'#ffd94a'));
A('hand','balloon','하트 풍선',150,L('M146 188Q175 160 170 115',O,2)+heart(170,95,17,'#ff6f9c'));
A('hand','ice','아이스크림',100,P('M138 185L156 185L147 212Z','#e8b765')+C(147,178,11,'#ffc2d6')+C(147,164,9,'#b8ecd5'));
A('hand','bear','곰인형',300,C(140,180,6,'#c99268')+C(164,180,6,'#c99268')+C(152,192,15,'#c99268')+C(152,211,12,'#c99268')+C(147,190,2,O)+C(157,190,2,O)+C(152,197,4,'#f6d7bd'));
A('back','wings','천사 날개',400,P('M75 160C20 100 0 160 30 165C5 185 35 200 75 185Z','#fff')+P('M125 160C180 100 200 160 170 165C195 185 165 200 125 185Z','#fff'));
A('back','bag','책가방',150,P('M55 150Q100 135 145 150V195Q100 208 55 195Z','#8ec5ff'));
A('back','cape','마법 망토',350,P('M78 145L122 145L165 232Q100 250 35 232Z','#7b5fc4'));

/* 표정 (무료) */
const E=(k,n,s)=>add('eyes',k,n,0,{draw:()=>s});
const eye=x=>`<ellipse cx="${x}" cy="100" rx="7.5" ry="10" fill="#3d2b45"/>`+C(x+3,96,3,'#fff','none')+C(x-3,105,1.5,'#fff','none');
E('shine','반짝눈',eye(78)+eye(122));
E('smile','눈웃음',L('M69 103Q78 91 87 103M113 103Q122 91 131 103',O,4));
E('wink','윙크',eye(78)+L('M113 101Q122 92 131 101',O,4));
E('star','별눈',star(78,100,11,'#ffd166')+star(122,100,11,'#ffd166'));
const M=(k,n,s)=>add('mouth',k,n,0,{draw:()=>s});
M('smile','미소',L('M90 119Q100 129 110 119',O));
M('open','활짝',P('M88 118Q100 140 112 118Z','#ff7a8a'));
M('cat','고양이입',L('M88 119Q94 127 100 120Q106 127 112 119',O));
M('tongue','메롱',L('M89 119H111',O)+P('M96 120Q100 136 108 120Z','#ff7a8a'));

/* ===== 추가 아이템 ===== */
H('wavy','웨이브',150,c=>P('M44 75C25 120 50 150 40 185C38 205 60 215 66 200C75 190 62 175 78 160L122 160C138 175 125 190 134 200C140 215 162 205 160 185C150 150 175 120 156 75Z',c));
H('hime','히메컷',200,c=>P('M44 80C34 150 38 200 52 205L148 205C162 200 166 150 156 80Z',c),'M45 95C38 45 68 28 100 28C132 28 162 45 155 95L148 74Q100 82 52 74Z');
H('sidebraid','옆 땋기',150,c=>[118,136,154,172].map(y=>C(152,y,10,c)).join('')+C(152,186,5,'#ff7fa8'));
H('braids','두 갈래 땋기',200,c=>[112,132,152,172].map(y=>C(46,y,9,c)+C(154,y,9,c)).join('')+C(46,186,5,'#ff7fa8')+C(154,186,5,'#ff7fa8'));
H('cloud','구름 머리',200,c=>C(100,72,74,c));
H('sidepony','옆 포니',120,c=>P('M62 48C5 20 0 110 30 150Q45 115 66 92Z',c)+C(60,52,6,'#ff7fa8'));
H('wolf','울프컷',250,c=>P('M42 80L30 150L48 140L52 185L70 165L82 190L100 168L118 190L130 165L148 185L152 140L170 150L158 80Z',c));
H('pixie','픽시컷',100,c=>'','M45 92C40 45 68 28 100 28C132 28 160 45 155 92C148 78 140 70 135 60C110 78 70 62 52 80Z');

T('tank','레이스 민소매',80,0,()=>L('M80 152Q90 158 100 152Q110 158 120 152','#fff',3));
T('turtle','폴라 니트',120,2,c=>P('M84 144H116V157H84Z',c)+L('M85 151H115','#0003',2));
T('frill','프릴 블라우스',150,1,()=>P('M78 150Q100 162 122 150L120 160Q100 170 80 160Z','#fff')+L('M72 192Q80 199 88 192Q96 199 104 192Q112 199 120 192Q128 199 134 192','#fff',3));
T('vest','다이아 조끼',150,1,()=>P('M100 160L109 172L100 184L91 172Z','#fff')+P('M80 148L100 170L120 148','none'));
T('beart','곰돌이 티',150,1,()=>C(100,172,11,'#c99268')+C(91,162,4,'#c99268')+C(109,162,4,'#c99268')+C(96,170,1.8,O)+C(104,170,1.8,O)+C(100,176,3,'#f6d7bd'));
T('cherry','체리 티',150,1,()=>L('M92 174Q96 162 102 160M108 172Q106 163 102 160','#4a9e5c',2)+C(92,178,6,'#e5484d')+C(108,176,6,'#e5484d'));
T('rain','노랑 우비',200,2,()=>[158,170,182].map(y=>C(100,y,2.5,'#fff')).join('')+P('M80 180H92V190H80Z','none')+P('M108 180H120V190H108Z','none'));
T('pajama','달별 잠옷',180,2,()=>star(88,165,6,'#ffe66d')+star(112,182,5,'#ffe66d')+star(94,186,4,'#ffe66d')+L('M110 158Q104 164 110 170Q116 165 110 158','#ffe66d',3));
T('sundress','꽃무늬 썬드레스',300,0,()=>L('M81 168H119','#fff',4)+[[90,196],[112,202],[100,210]].map(([x,y])=>C(x,y,4,'#fff')).join(''),{full:true,d:'M80 144Q100 152 120 144L120 164L138 212Q100 220 62 212L80 164Z'});
T('robe','마법사 로브',400,2,()=>star(100,190,10,'#ffd166')+L('M100 160V236','#fff5',2)+star(80,222,5,'#fff')+star(122,215,5,'#fff'),{full:true,d:'M76 142Q100 152 124 142L134 196L146 236Q100 246 54 236L66 196Z'});

B('bloomers','호박바지',100,'M68 188H132L138 214Q118 222 103 212L100 204L97 212Q82 222 62 214Z',()=>L('M65 207Q80 213 96 208M135 207Q120 213 104 208','#fff',2));
B('bell','나팔바지',150,'M70 188H130L136 237H104L100 204L96 237H64Z');
B('gingham','체크 치마',150,sk,()=>L('M80 190L72 216M95 190L92 219M110 190L112 219M125 190L130 216M70 200H130M66 209H134','#fff',1.5));
B('denim','데님 미니',120,'M72 188H128L134 208H66Z',()=>L('M72 192H128',"#fff",1.5)+C(100,198,2.5,'#ffd166'));
B('jogger','조거팬츠',120,lg,()=>L('M78 195L80 232M122 195L120 232','#fff',3));
B('starleg','별 레깅스',200,lg,()=>star(82,205,5,'#fff')+star(118,215,5,'#fff')+star(86,228,4,'#fff')+star(114,198,4,'#fff'));

shoe('ribbonflat','리본 구두',120,'#ffb3cf',heart(86,241,3,'#fff')+heart(114,241,3,'#fff'));
shoe('red','빨간 구두',200,'#e5484d',L('M76 238H95M105 238H124','#fff',2));
shoe('starshoe','별 운동화',250,'#ffe9a0',star(86,242,5,'#ff9ebb')+star(114,242,5,'#ff9ebb'));

A('head','bearear','곰 귀',150,C(58,38,13,'#c99268')+C(142,38,13,'#c99268')+C(58,38,6,'#f6d7bd')+C(142,38,6,'#f6d7bd'));
A('head','halo','천사 링',250,'<ellipse cx="100" cy="14" rx="28" ry="8" fill="none" stroke="#ffd94a" stroke-width="5"/>');
A('head','witch','마녀 모자',300,P('M45 46Q100 60 155 46Q140 38 128 38L114 -6L98 -6Q90 30 72 38Q55 40 45 46Z','#5b4a8a')+L('M78 36Q100 42 122 36','#ffd166',5));
A('head','santa','산타 모자',250,P('M48 56Q58 10 105 12Q145 14 152 56Q100 42 48 56Z','#e5484d')+P('M45 50Q100 38 155 50L155 60Q100 48 45 60Z','#fff')+C(132,14,8,'#fff'));
A('head','tiara','티아라',350,P('M70 36L76 14L88 28L100 8L112 28L124 14L130 36Q100 30 70 36Z','#ffe9a0')+C(100,24,3,'#ff6f9c'));
A('head','clips','별 핀',80,star(136,54,9,'#ffd94a')+star(150,68,7,'#ff9ebb'));
A('head','phones','헤드폰',200,L('M48 95Q40 20 100 20Q160 20 152 95','#ff9ebb',6)+C(47,100,12,'#ff6f9c')+C(153,100,12,'#ff6f9c'));
A('head','cap','야구모자',150,P('M52 52C52 12 148 12 148 52Q100 42 52 52Z','#5aa0ff')+P('M62 48Q40 64 22 54L52 44Z','#5aa0ff'));
A('face','square','사각 안경',100,P('M62 90H94V112H62Z','none')+P('M106 90H138V112H106Z','none')+L('M94 98H106',O,2));
A('face','mask','마스크',80,P('M72 110Q100 104 128 110Q124 136 100 140Q76 136 72 110Z','#fff')+L('M72 114L62 108M128 114L138 108',O,2));
A('face','whisker','고양이 수염',60,L('M50 112H72M50 121H72M128 112H150M128 121H150',O,2));
A('face','freckle','주근깨',60,[[85,112],[90,116],[80,117],[115,112],[110,116],[120,117]].map(([x,y])=>C(x,y,1.5,'#c98a6b','none')).join(''));
A('face','starblush','별 볼터치',100,star(65,118,7,'#ffb3cf')+star(135,118,7,'#ffb3cf'));
A('neck','nribbon','리본 장식',100,P('M100 152L80 142L80 162Z','#ff6f9c')+P('M100 152L120 142L120 162Z','#ff6f9c')+C(100,152,4,'#ff9ebb'));
A('neck','lei','꽃 목걸이',200,[[82,148],[90,154],[100,157],[110,154],[118,148]].map(([x,y],i)=>C(x,y,5.5,['#ff9ebb','#ffe66d','#fff'][i%3])).join(''));
A('neck','starneck','별 목걸이',150,L('M82 146Q100 162 118 146','#ffd94a',2)+star(100,162,7,'#ffd94a'));
A('hand','umbrella','우산',150,L('M148 150V214',O,3)+P('M120 160Q148 126 176 160Q162 152 148 160Q134 152 120 160Z','#ff9ebb'));
A('hand','flowers','꽃다발',150,L('M148 190V222M142 192L148 222M154 192L148 222','#4a9e5c',3)+C(140,184,7,'#ff9ebb')+C(156,184,7,'#ffd94a')+C(148,176,7,'#fff'));
A('hand','lolli','막대사탕',100,L('M150 218V182',O,3)+C(150,170,13,'#ff9ebb')+L('M150 170m-6 0a6 6 0 1 1 6 6','#fff',3));
A('hand','wand','마법봉',250,L('M142 204L166 164','#b9a2f5',5)+star(169,158,12,'#ffd94a'));
A('hand','gift','선물상자',200,P('M135 195H168V224H135Z','#8ec5ff')+L('M151 195V224M135 205H168','#fff',4)+heart(151,190,5,'#ff6f9c'));
A('back','butterfly','나비 날개',350,P('M75 158C25 95 5 135 35 160C10 175 30 205 75 182Z','#ffb3e6')+P('M125 158C175 95 195 135 165 160C190 175 170 205 125 182Z','#ffb3e6')+C(38,150,6,'#fff')+C(162,150,6,'#fff'));
A('back','foxtail','여우 꼬리',250,P('M125 195C180 188 190 238 150 234C162 218 140 214 125 206Z','#ff9e5a')+P('M168 232C175 224 182 228 180 238Z','#fff'));
A('back','starbag','별 가방',200,P('M55 150Q100 138 145 150V195Q100 206 55 195Z','#ffe66d')+star(100,172,12,'#fff'));

const bigEye=x=>`<ellipse cx="${x}" cy="100" rx="9" ry="12" fill="#3d2b45"/>`+C(x+3,95,4,'#fff','none')+C(x-3,106,2,'#fff','none');
E('big','왕눈',bigEye(78)+bigEye(122));
E('dot','콩눈',C(78,100,5,'#3d2b45','none')+C(122,100,5,'#3d2b45','none'));
E('heart','하트눈',heart(78,100,10,'#ff5d8f')+heart(122,100,10,'#ff5d8f'));
E('sleepy','졸린눈',L('M69 101H87M113 101H131',O,4)+L('M70 101L66 106M130 101L134 106',O,2));
E('cateye','고양이눈','<ellipse cx="78" cy="100" rx="7.5" ry="10" fill="#7fd18f" stroke="#5a4058" stroke-width="2"/><ellipse cx="122" cy="100" rx="7.5" ry="10" fill="#7fd18f" stroke="#5a4058" stroke-width="2"/><ellipse cx="78" cy="100" rx="2" ry="8" fill="#3d2b45"/><ellipse cx="122" cy="100" rx="2" ry="8" fill="#3d2b45"/>');
E('lash','속눈썹',eye(78)+eye(122)+L('M69 93L64 88M71 90L68 84M131 93L136 88M129 90L132 84',O,2));
E('droop','처진눈',eye(78)+eye(122)+L('M66 90L90 96M134 90L110 96',O,2.5));
M('smirk','씨익',L('M90 121Q102 128 112 116',O));
M('teeth','이빨 웃음',P('M88 117Q100 132 112 117Z','#fff'));
M('oh','오!','<ellipse cx="100" cy="123" rx="5" ry="6.5" fill="#ff7a8a" stroke="#5a4058" stroke-width="2"/>');
M('sad','시무룩',L('M91 126Q100 118 109 126',O));

const SLOTS=['hair','eyes','mouth','top','bottom','shoes','head','face','neck','hand','back'];
const BY=Object.fromEntries(CAT.map(i=>[i.id,i]));
const DEFAULT={skin:1,hairColor:1,topColor:0,bottomColor:3,hair:'hair_bob',eyes:'eyes_shine',mouth:'mouth_smile',top:'top_tee',bottom:'bottom_shorts',shoes:'shoes_sneaker',head:'head_none',face:'face_none',neck:'neck_none',hand:'hand_none',back:'back_none'};
const PAL={skin:SKIN,hairColor:HAIR,topColor:COL,bottomColor:COL};
/* 저장값이 이상해도 기본값으로 바꿔서 화면이 깨지거나 코드가 주입되지 않게 함 */
function clean(s){const r={...DEFAULT};for(const k in r){const v=s&&s[k];if(PAL[k]){if(Number.isInteger(v)&&v>=0&&v<PAL[k].length)r[k]=v}else if(BY[v]&&BY[v].slot===k)r[k]=v}return r}
function render(state,size=200){
  const s=clean(state),it=k=>BY[s[k]],skin=SKIN[s.skin],hc=HAIR[s.hairColor],tc=COL[s.topColor],top=it('top');
  const limb=(d,c,w)=>L(d,O,w+4)+L(d,c,w);
  const arms=['M76 153L57 186','M124 153L143 186'].map(d=>limb(d,skin,11)).join('');
  const sleeves=['M77 153L','M123 153L'].map((m,i)=>top.sleeve?limb(m+(top.sleeve===2?(i?'139 180':'61 180'):(i?'131 166':'69 166')),tc,15):'').join('');
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -12 200 270" width="${size}" height="${size*1.35}" role="img" aria-label="아바타">`
  +`<ellipse cx="100" cy="251" rx="55" ry="6" fill="#0001"/>`+it('back').draw()+it('hair').back(hc)
  +limb('M87 190V238',skin,13)+limb('M113 190V238',skin,13)
  +(top.full?'':it('bottom').draw(COL[s.bottomColor]))+it('shoes').draw()
  +arms+top.draw(tc)+sleeves+C(56,188,7,skin)+C(144,188,7,skin)
  +C(47,100,10,skin)+C(153,100,10,skin)+`<ellipse cx="100" cy="88" rx="55" ry="56" fill="${skin}" stroke="${O}" stroke-width="2.5"/>`
  +it('neck').draw()+it('eyes').draw()+it('mouth').draw()
  +`<g fill="#ff7f9f" opacity=".4"><ellipse cx="65" cy="117" rx="9" ry="5"/><ellipse cx="135" cy="117" rx="9" ry="5"/></g>`
  +it('hair').front(hc)+it('face').draw()+it('head').draw()+it('hand').draw()+'</svg>';
}
function random(){const s={};for(const k in PAL)s[k]=Math.random()*PAL[k].length|0;for(const k of SLOTS){const l=CAT.filter(i=>i.slot===k);s[k]=l[Math.random()*l.length|0].id}return s}
const seedSQL=()=>'insert into avatar_items(id,price) values\n'+CAT.map(i=>`('${i.id}',${i.price})`).join(',\n')+'\non conflict(id) do update set price=excluded.price;';
g.AvatarSystem={CATALOG:CAT,SLOTS,DEFAULT,PALETTES:PAL,clean,render,random,seedSQL};
})(typeof window!=='undefined'?window:globalThis);

/* ===== 꾸미기 화면 (이 파일만 넣으면 동작) ===== */
(function(g){
const AS=g.AvatarSystem;
const NAMES={hair:'머리',eyes:'눈',mouth:'입',top:'상의',bottom:'하의',shoes:'신발',head:'모자',face:'안경',neck:'목',hand:'손',back:'등',skin:'피부'};
const CSS='.av{font-family:inherit;color:#4a3b63;text-align:center;max-width:520px;margin:auto}.av button{font:inherit;color:inherit;border:2px solid #e4d8fb;background:#fff;border-radius:14px;padding:7px 10px;cursor:pointer}.av button.on{background:#d9c8ff;border-color:#8d6fd8}.av .r{display:flex;flex-wrap:wrap;gap:6px;justify-content:center;margin:8px 0}.av .g{display:grid;grid-template-columns:repeat(auto-fill,minmax(84px,1fr));gap:6px;max-height:380px;overflow:auto}.av .d{width:28px;height:28px;padding:0;border-radius:50%}.av small{display:block}.av .m{min-height:1.4em}';
function mount(el,o){
  o=o||{};
  if(!document.getElementById('av-css')){const s=document.createElement('style');s.id='av-css';s.textContent=CSS;document.head.appendChild(s)}
  let state=AS.clean(o.state),points=o.points|0,tab='top',asked='',busy=false;
  const owned=new Set(AS.CATALOG.filter(i=>!i.price).map(i=>i.id).concat(o.owned||[]));
  el.innerHTML='<div class="av"><div class="p"></div><div class="v"></div><div class="r b"></div><div class="m" role="status"></div><div class="r t"></div><div class="r c"></div><div class="g"></div></div>';
  const q=s=>el.querySelector(s),item=id=>AS.CATALOG.find(i=>i.id===id);
  const need=()=>AS.SLOTS.map(k=>item(state[k])).filter(i=>!owned.has(i.id)&&!(i.slot==='bottom'&&item(state.top).full));
  const msg=t=>{q('.m').textContent=t||''};
  function btn(html,on,fn,cls){const b=document.createElement('button');b.innerHTML=html;if(on)b.className='on';if(cls)b.classList.add(cls);b.onclick=fn;return b}
  function draw(){
    q('.p').textContent=o.hidePoints?'':'내 포인트 '+points+'P';
    q('.v').innerHTML=AS.render(state,230);
    q('.t').replaceChildren(...Object.keys(NAMES).map(k=>btn(NAMES[k],k===tab,()=>{tab=k;draw()})));
    const ck={hair:'hairColor',top:'topColor',bottom:'bottomColor',skin:'skin'}[tab];
    q('.c').replaceChildren(...(ck?AS.PALETTES[ck]:[]).map((c,n)=>{const b=btn('',false,()=>{state[ck]=n;draw()},'d');b.style.background=c;b.style.borderColor=state[ck]===n?'#4a3b63':'#ddd';b.setAttribute('aria-label','색 '+(n+1));return b}));
    q('.g').replaceChildren(...AS.CATALOG.filter(i=>i.slot===tab).map(i=>{const b=btn(AS.render(Object.assign({},state,{[tab]:i.id}),64)+'<small></small><small></small>',state[tab]===i.id,()=>{state[tab]=i.id;asked='';msg(owned.has(i.id)?'':'입어보는 중이에요. 저장하면 구매를 물어봐요.');draw()});const s=b.querySelectorAll('small');s[0].textContent=i.name;s[1].textContent=owned.has(i.id)?'보유':i.price+'P';return b}));
  }
  async function save(){
    if(busy)return;const list=need(),cost=list.reduce((a,i)=>a+i.price,0),key=list.map(i=>i.id).join();
    if(cost>points){msg('포인트가 '+(cost-points)+'P 부족해요.');return}
    if(cost&&asked!==key){asked=key;msg(list.map(i=>i.name).join(', ')+' 구매 '+cost+'P. 저장을 한 번 더 누르면 구매해요.');return}
    busy=true;
    try{
      for(const i of list){const r=o.buy?await o.buy(i.id):null;owned.add(i.id);points=r&&typeof r.points==='number'?r.points:points-i.price}
      if(o.save)await o.save(Object.assign({},state));
      msg('저장했어요!');
    }catch(e){msg('실패했어요: '+(e&&e.message||e))}
    busy=false;asked='';draw();
  }
  const bar=q('.b');
  bar.append(btn('🎲 랜덤',0,()=>{state=AS.random();asked='';msg();draw()}),btn('처음으로',0,()=>{state=AS.clean({});asked='';msg();draw()}),btn('저장',0,save));
  if(o.demo)bar.append(btn('+500P (시연용)',0,()=>{points+=500;draw()}));
  draw();
  return{getState:()=>Object.assign({},state),setPoints:n=>{points=n|0;draw()},setOwned:a=>{(a||[]).forEach(x=>owned.add(x));draw()}};
}
g.AvatarEditor={mount};
})(typeof window!=='undefined'?window:globalThis);
