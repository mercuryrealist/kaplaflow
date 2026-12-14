/* Flow Backup v1: authenticated encryption, local-only recovery. */
const backupMagic='KFBAK001',backupMaxPhotos=32*1024*1024,backupMaxPlain=64*1024*1024,backupMaxFile=backupMaxPlain+52;
const backupGroups=['services','leads','inspections','finance','recover','portfolios','portfolioJobs','locations'];
const backupUuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
function backupRequireCrypto(){if(!window.isSecureContext||!globalThis.crypto?.subtle)throw Error('Şifreli yedek için HTTPS ve güncel tarayıcı gerekiyor.')}
function backupPassword(s){if(typeof s!=='string'||s.length<12||s.length>128)throw Error('Yedek parolası 12–128 karakter olmalı.');return s}
function backupBytes64(bytes){let s='';for(let i=0;i<bytes.length;i+=8192)s+=String.fromCharCode(...bytes.subarray(i,i+8192));return btoa(s)}
function backupDecode64(s){if(typeof s!=='string'||s.length>2796204||s.length%4!==0||!/^[A-Za-z0-9+/]*={0,2}$/.test(s))throw Error('Geçersiz fotoğraf verisi.');const a=atob(s);return Uint8Array.from(a,c=>c.charCodeAt(0))}
function backupValidate(p){
 if(!p||p.format!=='kaplaflow-backup-v1'||typeof p.demo!=='boolean'||typeof p.created_at!=='string'||!Number.isFinite(Date.parse(p.created_at))||!p.records||!Array.isArray(p.photos))throw Error('Yedek biçimi desteklenmiyor.');
 const r=p.records,validId=x=>typeof x==='string'&&(p.demo?/^[a-zA-Z0-9_-]{1,80}$/.test(x):backupUuid.test(x));
 if(!r.business||!validId(r.business.id))throw Error('İşletme kaydı geçersiz.');
 for(const k of backupGroups)if(!Array.isArray(r[k])||r[k].length>20000||r[k].some(v=>!v||typeof v!=='object'||Array.isArray(v)))throw Error('Kayıt listesi geçersiz: '+k);
 const ids=new Set(r.leads.map(x=>x.id)),pi=new Set(r.portfolios.map(x=>x.id)),ii=new Set(r.inspections.map(x=>x.lead_id));
 if([...ids,...pi].some(x=>!validId(x))||ids.size!==r.leads.length||pi.size!==r.portfolios.length)throw Error('Kayıt kimliği geçersiz.');
 for(const k of ['services','leads','portfolios','locations'])if(r[k].some(x=>x.business_id!==r.business.id))throw Error('İşletme kapsamı uyuşmuyor.');
 for(const k of ['inspections','finance','recover','portfolioJobs'])if(r[k].some(x=>!ids.has(x.lead_id)))throw Error('Bağlı iş kaydı eksik.');
 if(r.portfolioJobs.some(x=>!pi.has(x.portfolio_id)))throw Error('Portföy ilişkisi eksik.');
 if(p.photos.length>160000)throw Error('Fotoğraf listesi çok büyük.');
 const paths=new Set();let total=0;
 for(const f of p.photos){if(!f||!['inspection','portfolio'].includes(f.kind)||!validId(f.id)||typeof f.slot!=='string'||!(f.kind==='inspection'?ii.has(f.id)&&/^(front|rear|left|right|detail[1-4])$/.test(f.slot):pi.has(f.id)&&/^(before|after|detail[12])$/.test(f.slot)))throw Error('Fotoğraf ilişkisi geçersiz.');
 const path=f.kind+'/'+f.id+'/'+f.slot+'.jpg';if(paths.has(path))throw Error('Tekrarlanan fotoğraf.');paths.add(path);
 const bytes=backupDecode64(f.data);if(bytes.length!==f.bytes||bytes.length<4||bytes.length>2097152||bytes[0]!==255||bytes[1]!==216||bytes[2]!==255)throw Error('Fotoğraf doğrulaması başarısız.');
 total+=bytes.length;if(total>backupMaxPhotos)throw Error('Fotoğraf boyutu sınırı aşıldı.')}
 return {records:backupGroups.reduce((n,k)=>n+r[k].length,1),photos:p.photos.length,bytes:total};
}
async function backupKey(password,salt){const enc=new TextEncoder(),material=await crypto.subtle.importKey('raw',enc.encode(backupPassword(password)),{name:'PBKDF2'},false,['deriveKey']);return crypto.subtle.deriveKey({name:'PBKDF2',hash:'SHA-256',salt,iterations:600000},material,{name:'AES-GCM',length:256},false,['encrypt','decrypt'])}
async function backupSeal(payload,password){
 backupRequireCrypto();backupValidate(payload);const plain=new TextEncoder().encode(JSON.stringify(payload));if(plain.length>backupMaxPlain)throw Error('Yedek 64 MiB veri sınırını aşıyor.');
 const head=new Uint8Array(36);head.set(new TextEncoder().encode(backupMagic));const salt=crypto.getRandomValues(new Uint8Array(16)),iv=crypto.getRandomValues(new Uint8Array(12));head.set(salt,8);head.set(iv,24);
 const key=await backupKey(password,salt),cipher=await crypto.subtle.encrypt({name:'AES-GCM',iv,additionalData:head,tagLength:128},key,plain);return new Blob([head,cipher],{type:'application/octet-stream'})
}
async function backupOpen(file,password){
 backupRequireCrypto();backupPassword(password);if(!file||file.size<52||file.size>backupMaxFile)throw Error('Yedek dosyası boyutu geçersiz.');
 const bytes=new Uint8Array(await file.arrayBuffer()),head=bytes.slice(0,36);if(new TextDecoder().decode(head.slice(0,8))!==backupMagic)throw Error('KaplaFlow yedek biçimi tanınmadı.');
 const key=await backupKey(password,head.slice(8,24));let plain;try{plain=await crypto.subtle.decrypt({name:'AES-GCM',iv:head.slice(24,36),additionalData:head,tagLength:128},key,bytes.slice(36))}catch{throw Error('Parola yanlış veya yedek dosyası değiştirilmiş.')}
 const p=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(plain));return {payload:p,summary:backupValidate(p)}
}
/* ZIP (STORE, no compression). Only local recovery, generated safe paths. */
function backupCRC32(bytes){let c=0xffffffff;for(const b of bytes){c^=b;for(let j=0;j<8;j++)c=(c>>>1)^((c&1)?0xedb88320:0)}return (c^0xffffffff)>>>0}
function backupZip(payload){
 backupValidate(payload);const enc=new TextEncoder(),records=enc.encode(JSON.stringify({format:payload.format,created_at:payload.created_at,demo:payload.demo,records:payload.records},null,2)),parts=[],central=[];let offset=0,centralSize=0;
 function add(path,data){const n=enc.encode(path),crc=backupCRC32(data),local=new Uint8Array(30+n.length),l=new DataView(local.buffer),cen=new Uint8Array(46+n.length),c=new DataView(cen.buffer);l.setUint32(0,0x04034b50,true);l.setUint16(4,20,true);l.setUint16(12,33,true);l.setUint32(14,crc,true);l.setUint32(18,data.length,true);l.setUint32(22,data.length,true);l.setUint16(26,n.length,true);local.set(n,30);
 c.setUint32(0,0x02014b50,true);c.setUint16(4,20,true);c.setUint16(6,20,true);c.setUint16(14,33,true);c.setUint32(16,crc,true);c.setUint32(20,data.length,true);c.setUint32(24,data.length,true);c.setUint16(28,n.length,true);c.setUint32(42,offset,true);cen.set(n,46);parts.push(local,data);central.push(cen);offset+=local.length+data.length;centralSize+=cen.length}
 if(payload.photos.length>=65535)throw Error('ZIP dosya sayısı sınırı aşıldı.');add('kayitlar.json',records);for(const f of payload.photos)add(f.kind+'/'+f.id+'/'+f.slot+'.jpg',backupDecode64(f.data));const end=new Uint8Array(22),v=new DataView(end.buffer);v.setUint32(0,0x06054b50,true);v.setUint16(8,central.length,true);v.setUint16(10,central.length,true);v.setUint32(12,centralSize,true);v.setUint32(16,offset,true);return new Blob([...parts,...central,end],{type:'application/zip'})
}
