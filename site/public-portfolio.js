'use strict';
const esc=x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const $=s=>document.querySelector(s);
const unwrap=r=>{if(r.error)throw r.error;return r.data};
const config=window.KF_CONFIG||{},slug=new URLSearchParams(location.search).get('studio')||'';
const client=window.supabase&&config.url&&config.key?window.supabase.createClient(config.url,config.key,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}}):null;
const pageSize=8;let studio=null,offset=0,requestId=0;
const status=s=>$('#public-portfolio-status').textContent=s;
function header(b){const main=$('.public-portfolio');main.classList.add('studio-custom');main.style.setProperty('--studio-accent',pilotAccent(b));$('#public-portfolio-hero').innerHTML='<div><div class="section-kicker"><span></span> FLOW PORTFOLIO / STÜDYO VİTRİNİ</div><h1>'+esc(b.name)+'<br><em>Uygulama portföyü.</em></h1><p class="muted">'+esc(b.brand_intro||'İşletmenin yayınladığı önce / sonra fotoğrafları ve uygulama detayları.')+'</p></div><a class="primary" href="./?studio='+encodeURIComponent(b.slug)+'">Bu işletmeden teklif iste ↗</a>';document.title=b.name+' | KaplaFlow portföy'}
async function loadPublic(){const req=++requestId;const grid=$('#public-portfolio-grid');grid.innerHTML='';status('Çalışmalar yükleniyor…');$('#public-portfolio-pages').hidden=true;$('#public-portfolio-refresh').disabled=true;try{if(!client||!/^[a-z0-9][a-z0-9-]{2,49}$/.test(slug))throw Error('Invalid link');studio=unwrap(await client.from('kf_businesses').select('id,name,slug,brand_accent,brand_tagline,brand_intro').eq('slug',slug).eq('published',true).maybeSingle());if(req!==requestId)return;if(!studio){status('Bu işletmenin herkese açık vitrini bulunamadı.');return}header(studio);
const rows=unwrap(await client.from('kf_portfolios').select('id,title,vehicle,service,description,published_at').eq('business_id',studio.id).eq('published',true).order('published_at',{ascending:false}).order('id').range(offset,offset+pageSize));if(req!==requestId)return;const visible=rows.slice(0,pageSize);let photos=new Map();if(visible.length){const paths=visible.flatMap(p=>Object.keys(portfolioSlots).map(k=>p.id+'/'+k+'.jpg'));const signed=unwrap(await client.storage.from('kf-portfolio').createSignedUrls(paths,120));for(const p of signed){if(p.path&&p.signedUrl&&!p.error)photos.set(p.path,p.signedUrl)}}if(req!==requestId)return;
let count=0;grid.innerHTML=visible.map(p=>{const urls=Object.fromEntries(Object.keys(portfolioSlots).map(k=>[k,photos.get(p.id+'/'+k+'.jpg')||null]));if(!urls.before||!urls.after)return '';count++;return portfolioPreview(p,urls)}).join('');
status(visible.length?('Gösterilen '+count+' çalışma'+(count<visible.length?' · Bazı fotoğraflar yüklenemedi; yenileyebilirsiniz.':'')):'Henüz yayınlanmış portföy çalışması yok.');
$('#public-portfolio-pages').hidden=offset===0&&rows.length<=pageSize;$('#public-portfolio-prev').disabled=offset===0;$('#public-portfolio-next').disabled=rows.length<=pageSize;
}catch(e){if(req===requestId){console.error(e);grid.innerHTML='';status('Vitrin yüklenemedi veya bağlantı geçersiz.')}}finally{if(req===requestId){$('#public-portfolio-refresh').hidden=false;$('#public-portfolio-refresh').disabled=false}}}
$('#public-portfolio-prev').onclick=()=>{offset=Math.max(0,offset-pageSize);loadPublic()};
$('#public-portfolio-next').onclick=()=>{offset+=pageSize;loadPublic()};
$('#public-portfolio-refresh').onclick=()=>loadPublic();
loadPublic();
