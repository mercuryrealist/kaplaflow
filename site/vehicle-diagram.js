/* Original interactive sedan schematic; all views share the same region keys. */
const inspectLegacy=new Set(['left_front','left_rear','right_front','right_rear','glass']);
const inspectColors={'Çizik':'scratch','Göçük':'dent','Taş izi':'chip','Boya / vernik sorunu':'paint','Mevcut film hasarı':'film','Diğer':'other'};
function inspectColor(value){const key=Object.keys(inspectColors).find(k=>String(value||'')===k||String(value||'').startsWith(k+' · '));return value?(inspectColors[key]||'other'):''}
function inspectionDiagram(){
 const p=(k,d,cls='')=>'<path class="car-part '+cls+'" data-zone="'+k+'" role="button" tabindex="0" aria-label="'+esc(inspectRegions[k])+'" aria-pressed="false" d="'+d+'"><title>'+esc(inspectRegions[k])+'</title></path>';
 const fixed=(d,cls='')=>'<path class="car-fixed '+cls+'" d="'+d+'"/>';
 const wheel=(x,y)=>'<circle class="car-tire" cx="'+x+'" cy="'+y+'" r="24"/><circle class="car-rim" cx="'+x+'" cy="'+y+'" r="15"/><circle class="car-hub" cx="'+x+'" cy="'+y+'" r="4"/>';
 const svg=(label,view,body,cls='')=>'<figure class="car-view '+cls+'"><figcaption>'+label+'</figcaption><svg viewBox="'+view+'" role="group" aria-label="'+label+'">'+body+'</svg></figure>';
 const top= fixed('M81 21 Q120 5 159 21 L173 44 Q185 85 183 133 L181 245 Q179 276 164 293 Q120 307 76 293 Q61 276 59 245 L57 133 Q55 85 67 44 Z','outline')+
 fixed('M55 70H63V112H55ZM177 70H185V112H177ZM55 232H63V274H55ZM177 232H185V274H177Z','tire')+
 p('front','M81 21 Q120 5 159 21 L173 44 L164 51 Q120 43 76 51 L67 44Z')+
 p('hood','M76 53 Q120 45 164 53 L161 103 Q120 96 79 103Z')+
 p('windshield','M79 106 Q120 99 161 106 L151 132 Q120 123 89 132Z','glass')+
 p('roof','M91 136 Q120 128 149 136 L149 198 Q120 207 91 198Z')+
 p('rear_glass','M89 202 Q120 211 151 202 L160 228 Q120 237 80 228Z','glass')+
 p('trunk','M80 231 Q120 240 160 231 L165 273 Q120 281 75 273Z')+
 p('rear','M75 276 Q120 284 165 276 L164 293 Q120 307 76 293Z')+
 p('left_fender','M67 48 L74 55 L77 104 L63 117 L59 90Z')+
 p('right_fender','M173 48 L166 55 L163 104 L177 117 L181 90Z')+
 p('left_door_front','M63 121 L86 135 L86 169 L62 169Z')+
 p('left_door_rear','M62 172 L86 172 L86 200 L63 223Z')+
 p('right_door_front','M177 121 L154 135 L154 169 L178 169Z')+
 p('right_door_rear','M178 172 L154 172 L154 200 L177 223Z')+
 p('left_quarter','M63 226 L77 208 L72 275 L65 277 L60 250Z')+
 p('right_quarter','M177 226 L163 208 L168 275 L175 277 L180 250Z')+
 p('left_mirror','M63 117 Q44 106 40 117 L42 128 L62 130Z')+
 p('right_mirror','M177 117 Q196 106 200 117 L198 128 L178 130Z')+
 p('left_headlamp','M69 45 L77 48 L76 63 L63 61Z','lamp')+
 p('right_headlamp','M171 45 L163 48 L164 63 L177 61Z','lamp')+
 p('left_tail','M65 264 L74 266 L73 279 L67 277Z','lamp')+
 p('right_tail','M175 264 L166 266 L167 279 L173 277Z','lamp');
 function side(k,flip){const body=fixed('M19 105 Q22 84 47 77 L103 66 L139 34 Q161 20 221 21 Q265 22 285 45 L312 70 L354 78 Q374 83 379 103 L378 130 L345 137 H42 L19 127Z','outline')+
 wheel(77,132)+wheel(326,132)+
 p('front','M20 105 Q24 89 45 82 L49 101 Q40 115 47 134 L20 126Z')+
 p(k+'_fender','M49 81 L106 67 L126 79 L119 133 L103 133 A26 26 0 0 0 51 133 L47 133 Q41 115 49 101Z')+
 p(k+'_door_front','M128 77 L196 75 L196 128 L125 128Z')+
 p(k+'_door_rear','M199 75 L268 76 L285 99 L282 128 L199 128Z')+
 p(k+'_quarter','M272 75 L311 72 L351 80 L357 104 L351 133 L352 133 A26 26 0 0 0 300 133 L285 133 L288 99Z')+
 p('rear','M354 80 Q374 85 379 103 L378 130 L352 136 L357 104Z')+
 p('hood','M47 77 L103 66 L120 74 L55 83Z')+
 p('trunk','M312 70 L354 78 L350 84 L306 78Z')+
 p('roof','M139 34 Q161 20 221 21 Q265 22 285 45 L278 48 Q259 30 220 30 Q166 29 145 42Z')+
 fixed('M143 44 Q159 34 194 34 L194 70 L119 71Z','window')+
 fixed('M200 34 L224 34 Q258 36 277 52 L290 70 L200 70Z','window')+
 p(k+'_mirror','M125 67 Q117 62 113 71 L114 80 L128 80 L134 73Z')+
 p(k+'_sill','M125 132 L282 132 L286 139 L124 139Z')+
 p(k+'_headlamp','M22 97 Q29 88 46 86 L48 96 L25 104Z','lamp')+
 p(k+'_tail','M350 83 L367 90 L374 102 L353 99Z','lamp')+
 fixed('M173 85h15M244 85h15','detail');
 return svg((k==='left'?'Sol':'Sağ')+' yan','0 0 400 165',flip?'<g transform="translate(400 0) scale(-1 1)">'+body+'</g>':body,'side-view')}
 const front=fixed('M22 107 L26 67 L52 57 L76 22 Q120 12 164 22 L188 57 L214 67 L218 107 Q213 122 198 124 H42 Q27 122 22 107Z','outline')+
 p('windshield','M76 25 Q120 16 164 25 L181 57 H59Z','glass')+
 p('hood','M59 61 H181 L193 77 Q120 68 47 77Z')+
 p('right_headlamp','M29 73 L72 78 L68 91 L30 87Z','lamp')+
 p('left_headlamp','M168 78 L211 73 L210 87 L172 91Z','lamp')+
 p('front','M28 91 L72 95 H168 L212 91 L214 107 Q210 119 198 120 H42 Q30 119 26 107Z')+
 fixed('M84 96H156L151 109H89Z','grille');
 const rear=fixed('M22 107 L26 67 L52 57 L76 22 Q120 12 164 22 L188 57 L214 67 L218 107 Q213 122 198 124 H42 Q27 122 22 107Z','outline')+
 p('rear_glass','M76 25 Q120 16 164 25 L181 57 H59Z','glass')+
 p('trunk','M59 61 H181 L193 80 H47Z')+
 p('left_tail','M29 72 L72 76 L70 90 L29 86Z','lamp')+
 p('right_tail','M168 76 L211 72 L211 86 L170 90Z','lamp')+
 p('rear','M28 91 L72 95 H168 L212 91 L214 107 Q210 119 198 120 H42 Q30 119 26 107Z')+
 fixed('M93 94H147V106H93Z','detail');
 return '<div class="car-sheet"><div class="car-sheet-top">'+svg('Üst görünüş · ön yukarıda','30 0 180 312',top,'top-view')+'<div class="car-ends">'+svg('Ön görünüş · karşıdan','0 0 240 135',front)+svg('Arka görünüş · arkadan','0 0 240 135',rear)+'</div></div><div class="car-sides">'+side('left',false)+side('right',true)+'</div></div><div class="inspect-color-legend">'+Object.entries(inspectColors).map(([name,key])=>'<span><i class="damage-'+key+'"></i>'+esc(name)+'</span>').join('')+'<span><i class="unmarked"></i>İşaretlenmemiş</span></div><p class="inspect-schematic-note">Temsili sedan şeması · işaretsiz bölge hasarsızlık anlamına gelmez. Küçük parçalar listeden de seçilebilir.</p>';
}
