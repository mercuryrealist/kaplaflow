/* Original interactive sedan schematic; all views share the same region keys. */
const inspectLegacy=new Set(['left_front','left_rear','right_front','right_rear','glass']);
const inspectColors={'Çizik':'scratch','Göçük':'dent','Taş izi':'chip','Boya / vernik sorunu':'paint','Mevcut film hasarı':'film','Diğer':'other'};
function inspectColor(value){const key=Object.keys(inspectColors).find(k=>String(value||'')===k||String(value||'').startsWith(k+' · '));return value?(inspectColors[key]||'other'):''}
function inspectionDiagram(){
 const p=(k,d,cls='')=>'<path class="car-part '+cls+'" data-zone="'+k+'" role="button" tabindex="0" aria-label="'+esc(inspectRegions[k])+'" aria-pressed="false" d="'+d+'"><title>'+esc(inspectRegions[k])+'</title></path>';
 const fixed=(d,cls='')=>'<path class="car-fixed '+cls+'" d="'+d+'"/>';
 const line=d=>fixed(d,'seam');
 const mirror=(body,cx)=>'<g transform="translate('+(2*cx)+' 0) scale(-1 1)">'+body+'</g>';
 const wheel=(x,y)=>'<g class="wheel-detail" transform="translate('+x+' '+y+')"><circle class="car-tire" r="29"/><circle class="car-rim" r="20"/><circle class="rim-ring" r="16"/>'+Array.from({length:5},(_,i)=>'<path class="rim-spoke" d="M-3 -5 L-6 -17 L0 -19 L4 -17 L3 -5Z" transform="rotate('+(i*72)+')"/>').join('')+'<circle class="car-hub" r="5"/></g>';
 const svg=(label,view,body,cls='',direction='')=>'<figure class="car-view '+cls+'"><figcaption><span>'+label+'</span><small>'+direction+'</small></figcaption><svg viewBox="'+view+'" role="group" aria-label="'+label+'">'+body+'</svg></figure>';

 // Plan view: long bonnet, tapered glasshouse, distinct short deck and tail lamps.
 const top=fixed('M91 18 Q140 6 189 18 Q211 23 217 53 L220 108 L219 266 Q217 305 195 323 Q140 338 85 323 Q63 305 61 266 L60 108 L63 53 Q69 23 91 18Z','outline')+
 fixed('M58 57H69V102H58ZM211 57H222V102H211ZM58 260H69V300H58ZM211 260H222V300H211Z','tire')+
 p('front','M91 18 Q140 6 189 18 Q208 22 215 40 L199 49 Q140 34 81 49 L65 40 Q72 22 91 18Z')+
 p('hood','M82 51 Q140 36 198 51 L191 113 Q140 101 89 113Z')+
 line('M96 57 L103 103 M184 57 L177 103')+
 p('windshield','M89 116 Q140 104 191 116 L177 155 Q140 147 103 155Z','glass')+
 p('roof','M105 158 Q140 149 175 158 L175 226 Q140 236 105 226Z')+
 line('M113 165 Q140 159 167 165 L167 218 Q140 225 113 218Z')+
 p('rear_glass','M103 229 Q140 239 177 229 L190 265 Q140 274 90 265Z','glass')+
 line('M102 246 Q140 255 178 246 M98 254 Q140 263 182 254')+
 p('trunk','M90 269 Q140 279 190 269 L200 303 Q140 316 80 303Z')+
 p('rear','M79 306 Q140 319 201 306 L195 323 Q140 338 85 323Z')+
 p('left_fender','M65 43 L80 52 L86 113 L63 133 L62 78Z')+
 p('right_fender','M215 43 L200 52 L194 113 L217 133 L218 78Z')+
 p('left_door_front','M63 137 L101 157 L101 191 L63 191Z')+
 p('right_door_front','M217 137 L179 157 L179 191 L217 191Z')+
 p('left_door_rear','M63 195 L101 195 L101 226 L66 250Z')+
 p('right_door_rear','M217 195 L179 195 L179 226 L214 250Z')+
 p('left_quarter','M66 254 L88 233 L88 264 L77 303 L69 305 L63 277Z')+
 p('right_quarter','M214 254 L192 233 L192 264 L203 303 L211 305 L217 277Z')+
 p('left_mirror','M65 129 Q53 115 43 118 Q35 121 38 133 L62 140Z')+
 p('right_mirror','M215 129 Q227 115 237 118 Q245 121 242 133 L218 140Z')+
 p('left_headlamp','M66 39 Q76 40 85 47 L81 61 L64 57Z','headlamp')+
 p('right_headlamp','M214 39 Q204 40 195 47 L199 61 L216 57Z','headlamp')+
 p('left_tail','M66 286 L83 292 L78 307 L69 302Z','tail')+
 p('right_tail','M214 286 L197 292 L202 307 L211 302Z','tail');
 
 // Side profile: front faces left in canonical vehicle-left view. Long hood,
 // sloped windshield, distinct C-pillar, short deck, and open wheel arches.
 function side(k,flip){
 const body=fixed('M25 106 Q27 93 49 85 L139 72 L172 38 Q190 18 245 18 Q285 18 311 38 L347 68 L407 77 Q429 81 438 94 L441 120 Q436 134 417 138 L400 138 C399 116 384 102 362 102 C340 102 324 116 323 138 H137 C136 116 120 102 98 102 C76 102 60 116 59 138 L34 135 Q22 130 22 118Z','outline')+
 p('front','M25 106 Q28 95 46 89 L58 105 Q48 121 56 138 L34 135 Q22 130 22 118Z')+
 p(k+'_fender','M49 85 L139 72 L157 79 L151 130 L140 138 L137 138 C136 116 120 102 98 102 C80 102 65 112 59 128 L57 110Z')+
 p(k+'_door_front','M157 79 L229 78 L226 130 L151 130Z')+
 p(k+'_door_rear','M233 78 L307 78 L325 101 Q313 118 314 130 L230 130Z')+
 p(k+'_quarter','M311 78 L347 69 L407 77 L418 101 L413 138 H400 C399 116 384 102 362 102 C345 102 332 110 325 124 L325 101Z')+
 p('rear','M410 78 Q429 81 438 94 L441 120 Q436 134 417 138 L413 138 L418 101Z')+
 p('hood','M49 85 L139 72 L155 77 L147 83 L60 91Z')+
 p('trunk','M347 68 L407 77 L410 84 L348 76 L332 74Z')+
 p('roof','M172 38 Q190 18 245 18 Q285 18 311 38 L305 45 Q280 26 245 26 Q198 26 179 44Z')+
 p('windshield','M139 72 L172 38 L179 44 L155 72Z','glass')+
 p('rear_glass','M311 38 L347 68 L332 74 L305 45Z','glass')+
 fixed('M182 46 Q197 30 224 30 L224 72 L159 72Z','window')+
 fixed('M232 30 H245 Q279 29 301 47 L324 72 H232Z','window')+
 line('M226 33 V72 M269 33 Q292 43 309 63')+
 p(k+'_mirror','M160 67 Q148 62 144 70 L145 79 Q154 83 165 79 L169 73Z')+
 p(k+'_sill','M141 132 H316 L321 139 H139Z')+
 p(k+'_headlamp','M27 98 Q37 90 54 87 L65 93 L48 103 L27 105Z','headlamp')+
 p(k+'_tail','M407 79 Q425 83 433 92 L434 101 L412 99 L402 91Z','tail')+
 line('M177 90 H192 M251 90 H266 M154 108 Q190 115 226 111 M234 111 Q272 111 309 106')+
 fixed('M26 119 L42 119 L46 127 L28 127Z','intake')+
 fixed('M423 121 L438 118 L436 128 L421 130Z','diffuser')+
 wheel(98,132)+wheel(362,132);
 return svg(k==='left'?'Sol yan':'Sağ yan','0 0 465 170',flip?mirror(body,232.5):body,'side-view',flip?'Ön →':'← Ön');
 }

 // Independent front and rear drawings, not one outline reused.
 const front=fixed('M42 91 L46 74 L68 66 L89 34 Q99 19 130 17 Q165 12 200 17 Q231 19 241 34 L262 66 L284 74 L288 91 L290 132 Q288 150 268 153 H62 Q42 150 40 132Z','outline')+
 fixed('M41 129 H68 V161 Q57 167 43 162Z M262 129 H289 L287 162 Q273 167 262 161Z','tire')+
 p('right_mirror','M66 65 L43 59 Q30 59 29 67 L31 76 H57Z')+
 p('left_mirror','M264 65 L287 59 Q300 59 301 67 L299 76 H273Z')+
 p('roof','M89 34 Q99 19 130 17 Q165 12 200 17 Q231 19 241 34 L236 39 Q204 25 165 25 Q126 25 94 39Z')+
 p('windshield','M96 40 Q125 27 165 27 Q205 27 234 40 L253 67 Q165 57 77 67Z','glass')+
 p('hood','M77 70 Q165 59 253 70 L272 89 Q165 78 58 89Z')+
 line('M93 70 L106 83 M237 70 L224 83')+
 p('front','M46 86 Q165 78 284 86 L288 132 Q286 149 268 151 H62 Q44 149 42 132Z')+
 p('right_headlamp','M48 87 Q70 82 110 91 L102 105 Q74 106 49 98Z','headlamp')+
 p('left_headlamp','M282 87 Q260 82 220 91 L228 105 Q256 106 281 98Z','headlamp')+
 line('M56 92 L99 97 M274 92 L231 97')+
 fixed('M119 90 Q165 82 211 90 L203 113 H127Z','grille')+
 line('M131 95 H199 M130 100 H200 M129 105 H201')+
 fixed('M116 124 Q165 118 214 124 L209 138 H121Z','intake')+
 fixed('M52 114 L96 115 L89 136 L55 135Z M278 114 L234 115 L241 136 L275 135Z','intake')+
 line('M54 142 Q165 151 276 142');
 const rear=fixed('M43 89 Q47 72 73 67 L96 36 Q106 23 134 21 Q165 17 196 21 Q224 23 234 36 L257 67 Q283 72 287 89 L290 124 Q291 145 273 151 H57 Q39 145 40 124Z','outline')+
 fixed('M41 129 H67 V161 Q55 166 43 162Z M263 129 H289 L287 162 Q275 166 263 161Z','tire')+
 p('left_mirror','M72 67 L50 61 Q36 60 35 69 L38 76 H61Z')+
 p('right_mirror','M258 67 L280 61 Q294 60 295 69 L292 76 H269Z')+
 p('roof','M96 36 Q106 23 134 21 Q165 17 196 21 Q224 23 234 36 L228 41 Q165 27 102 41Z')+
 p('rear_glass','M102 42 Q165 28 228 42 L245 69 H85Z','glass')+
 line('M105 50 Q165 42 225 50 M99 58 Q165 51 231 58 M94 65 Q165 58 236 65')+
 p('trunk','M73 70 Q165 62 257 70 L278 88 L266 109 H64 L52 88Z')+
 p('rear','M43 96 L66 108 H264 L287 96 L290 124 Q291 145 273 151 H57 Q39 145 40 124Z')+
 p('left_tail','M48 83 L89 78 L125 86 L118 101 L70 99 L48 94Z','tail')+
 p('right_tail','M282 83 L241 78 L205 86 L212 101 L260 99 L282 94Z','tail')+
 line('M55 88 L111 92 M275 88 L219 92')+
 fixed('M138 88 H192 V103 H138Z','plate')+
 fixed('M50 137 Q165 145 280 137 L273 151 H57Z','diffuser')+
 fixed('M56 129 H90 V133 H56Z M240 129 H274 V133 H240Z','reflector')+
 line('M76 115 Q165 120 254 115');

 return '<div class="car-sheet"><div class="car-sheet-header"><span>ARAÇ GÖVDE HARİTASI</span><small>5 görünüş · 23 parça</small></div><div class="car-sheet-top">'+svg('Üst görünüş','25 0 230 345',top,'top-view','Ön ↑')+'<div class="car-ends">'+svg('Ön görünüş','15 0 300 170',front,'front-view','Far / ızgara')+svg('Arka görünüş','15 0 300 170',rear,'rear-view','Stop / bagaj')+'</div></div><div class="car-sides">'+side('left',false)+side('right',true)+'</div></div><div class="inspect-color-legend">'+Object.entries(inspectColors).map(([name,key])=>'<span><i class="damage-'+key+'"></i>'+esc(name)+'</span>').join('')+'<span><i class="unmarked"></i>İşaretlenmemiş</span></div><p class="inspect-schematic-note">Temsili sedan · İşaretsiz bölge hasarsızlık anlamına gelmez. Küçük parçaları listeden de seçebilirsiniz.</p>';
}
