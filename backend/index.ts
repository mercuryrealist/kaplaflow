const reply=(status,data,origin)=>new Response(JSON.stringify(data),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store","Vary":"Origin",...(origin?{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"apikey, authorization, content-type, x-client-info","Access-Control-Allow-Methods":"POST, OPTIONS"}:{})}});
Deno.serve(async req=>{
 const origin=req.headers.get("origin")||"";
 const allowed=(Deno.env.get("KF_ALLOWED_ORIGINS")||"").split(",").map(s=>s.trim()).filter(Boolean);
 const secret=Deno.env.get("KF_TURNSTILE_SECRET");
 const hmacSecret=Deno.env.get("KF_RATE_SECRET");
 if(!allowed.includes(origin)) return reply(403,{error:"origin_not_allowed"},"");
 if(req.method==="OPTIONS") return reply(200,{},origin);
 if(req.method!=="POST") return reply(405,{error:"method_not_allowed"},origin);
 if(!secret||!hmacSecret) return reply(503,{error:"verification_not_configured"},origin);
 try{
  const reader=req.body?.getReader(); if(!reader) return reply(400,{error:"invalid_body"},origin);
  const chunks=[];let size=0;while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>8192){await reader.cancel();return reply(413,{error:"body_too_large"},origin)}chunks.push(value)}
  const bytes=new Uint8Array(size);let pos=0;for(const c of chunks){bytes.set(c,pos);pos+=c.length}
  let b;try{b=JSON.parse(new TextDecoder().decode(bytes))}catch{return reply(400,{error:"invalid_json"},origin)}
  const valid=(x,min,max)=>typeof x==="string"&&x.trim().length>=min&&x.length<=max;
  const uuid=x=>typeof x==="string"&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(x);
  if(!b||!uuid(b.business_id)||!uuid(b.service_id)||!valid(b.customer_name,2,100)||!valid(b.vehicle,2,100)||!valid(b.phone,10,30)||! /^[0-9+ ()-]+$/.test(b.phone)||!["standard","suv","large"].includes(b.vehicle_type)||!valid(b.note??"",0,500)||b.notice_ack!==true||!valid(b.token,1,2048))return reply(400,{error:"invalid_fields"},origin);
  let phone=b.phone.replace(/\D/g,"");if(phone.length===12&&phone.startsWith("90"))phone=phone.slice(2);if(phone.length===11&&phone.startsWith("0"))phone=phone.slice(1);if(!/^\d{10}$/.test(phone))return reply(400,{error:"invalid_phone"},origin);
  const verify=await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify",{method:"POST",body:new URLSearchParams({secret,response:b.token}),signal:AbortSignal.timeout(8000)});
  const result=await verify.json();if(!verify.ok||result.success!==true||result.action!=="kf_quote"||result.hostname!==new URL(origin).hostname)return reply(400,{error:"captcha_failed"},origin);
  const key=await crypto.subtle.importKey("raw",new TextEncoder().encode(hmacSecret),{name:"HMAC",hash:"SHA-256"},false,["sign"]);
  const sig=await crypto.subtle.sign("HMAC",key,new TextEncoder().encode(b.business_id+":"+phone));
  const subject=Array.from(new Uint8Array(sig),x=>x.toString(16).padStart(2,"0")).join("");
  const modern=JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")||"{}").default;
  const apiKey=modern||Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const url=Deno.env.get("SUPABASE_URL");if(!apiKey||!url)return reply(503,{error:"backend_not_configured"},origin);
  const r=await fetch(url+"/rest/v1/rpc/kf_submit_verified_quote",{method:"POST",headers:{"Content-Type":"application/json",apikey:apiKey,...(!modern?{Authorization:"Bearer "+apiKey}:{})},body:JSON.stringify({p_business:b.business_id,p_service:b.service_id,p_name:b.customer_name.trim(),p_phone:phone,p_vehicle:b.vehicle.trim(),p_type:b.vehicle_type,p_note:(b.note||"").trim(),p_subject:subject}),signal:AbortSignal.timeout(8000)});
  if(!r.ok){const error=await r.json().catch(()=>({}));return reply(error.message==="RATE_LIMIT"?429:400,{error:error.message==="RATE_LIMIT"?"rate_limit":"quote_rejected"},origin)}
  return reply(201,{ok:true},origin)
 }catch{return reply(503,{error:"service_unavailable"},origin)}
});
