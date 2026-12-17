import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser } from "../_shared/http.ts";
type Json = Record<string, unknown>;
const TABLES: Record<string,{table:string;fields:string[]}> = {
 product:{table:"owner_products",fields:["slug","partner_id","name_en","name_ar","description_en","description_ar","availability_en","availability_ar","eligibility_en","eligibility_ar","pricing_notes_en","pricing_notes_ar","category","product_type","provider_url","affiliate_url","icon","display_price","currency","disclosure_en","disclosure_ar","status","featured","sort_order"]},
 partner:{table:"owner_partners",fields:["slug","name","description_en","description_ar","website_url","logo_text","status","sort_order"]},
 campaign:{table:"owner_campaigns",fields:["title_en","title_ar","body_en","body_ar","cta_label_en","cta_label_ar","cta_url","placement","status","starts_at","ends_at","sort_order"]},
 content:{table:"owner_content",fields:["slug","content_type","title_en","title_ar","excerpt_en","excerpt_ar","body_en","body_ar","cover_label","seo_description","status","published_at"]},
 benefit:{table:"owner_member_benefits",fields:["title_en","title_ar","description_en","description_ar","benefit_type","cta_url","status","sort_order"]}
};
const SETTINGS=new Set(["hero_title_en","hero_title_ar","hero_body_en","hero_body_ar","announcement_text_en","announcement_text_ar","maintenance_mode"]);
const fail=(message:string,status:number,origin:string|null)=>jsonResponse({success:false,message},status,origin);
const txt=(v:unknown,max=5000)=>typeof v==="string"?v.trim().slice(0,max):"";
function https(v:unknown):string|null{const s=txt(v,2048);if(!s)return null;try{const u=new URL(s);return u.protocol==="https:"?u.toString():null}catch{return null}}
function payloadFor(type:string,input:unknown):Json|null{
 const cfg=TABLES[type];if(!cfg||!input||typeof input!=="object"||Array.isArray(input))return null;
 const src=input as Json,out:Json={};
 for(const f of cfg.fields){if(!(f in src))continue;const v=src[f];
  if(f==="featured")out[f]=v===true;
  else if(f==="sort_order"){const n=Number(v);if(!Number.isInteger(n)||n<0||n>100000)return null;out[f]=n}
  else if(f==="display_price"){if(v===""||v===null)out[f]=null;else{const n=Number(v);if(!Number.isFinite(n)||n<0||n>100000000)return null;out[f]=n}}
  else if(f==="currency"){const currency=txt(v,3).toUpperCase()||"USD";if(!/^[A-Z]{3}$/.test(currency))return null;out[f]=currency}
  else if(["provider_url","affiliate_url","website_url","program_url","referral_url"].includes(f)){const u=https(v);if(txt(v)&&!u)return null;out[f]=u}
  else if(f==="cta_url"){const s=txt(v,2048);if(!s)out[f]=null;else if(s.startsWith("/")&&!s.startsWith("//"))out[f]=s;else{const u=https(s);if(!u)return null;out[f]=u}}
  else if(["starts_at","ends_at","published_at"].includes(f)){const s=txt(v,60);if(!s)out[f]=null;else{const d=new Date(s);if(Number.isNaN(d.getTime()))return null;out[f]=d.toISOString()}}
  else if(f==="partner_id")out[f]=txt(v,64)||null;
  else out[f]=txt(v,f.startsWith("body_")?12000:5000);
 }
 if("status" in out&&!["draft","published","archived"].includes(String(out.status)))return null;
 if("slug" in out&&!/^[a-z0-9][a-z0-9-]{1,99}$/.test(String(out.slug)))return null;
 if(type==="product"&&(!out.slug||!out.name_en||!out.category))return null;
 if(type==="product"&&!["partner","referral"].includes(String(out.product_type||"partner")))return null;
 if(type==="product"&&out.status==="published"&&!out.provider_url&&!out.affiliate_url)return null;
 if(type==="campaign"&&"placement" in out&&!["hero","announcement","discover","shop"].includes(String(out.placement)))return null;
 if(type==="benefit"&&"benefit_type" in out&&!["information","discount","early_access","support","reward"].includes(String(out.benefit_type)))return null;
 if(type==="partner"&&(!out.slug||!out.name))return null;
 if(type==="campaign"&&!out.title_en)return null;
 if(type==="content"&&(!out.slug||!out.title_en||!["journal","homepage"].includes(String(out.content_type))))return null;
 if(type==="benefit"&&!out.title_en)return null;
 if(type==="content"&&out.status==="published"&&!out.published_at)out.published_at=new Date().toISOString();
 out.updated_at=new Date().toISOString();return out;
}
async function audit(admin:any,actor:string,action:string,entity:string,id:unknown,details:Json={}){
 const {error}=await admin.from("owner_activity_log").insert({actor_id:actor,action,entity_type:entity,entity_id:id==null?null:String(id),details});if(error)throw error;
}
Deno.serve(async(req:Request)=>{
 const origin=req.headers.get("origin"),options=handleOptions(req);if(options)return options;
 if(req.method!=="POST")return fail("Method not allowed.",405,origin);
 let admin:any=null,actorId:string|null=null,action="unknown";
 try{
  const user=await requireVerifiedUser(req);actorId=user.id;await enforceRateLimit(user.id,"owner-console",50,60);
  admin=createAdminClient();
  const {data:owner,error:roleError}=await admin.from("tournament_admins").select("role").eq("user_id",user.id).maybeSingle();
  if(roleError)throw roleError;
  if(owner?.role!=="owner"){
   await admin.from("owner_security_events").insert({actor_id:user.id,event_type:"owner_access_denied",details:{role:owner?.role||"none"}});
   return fail("Owner access is required.",403,origin);
  }
  const body=await req.json().catch(()=>({})) as Json;action=txt(body.action,40);
  if(action==="overview"){
   const defs=[["owner_products","created_at"],["owner_partners","created_at"],["owner_partner_private","updated_at"],["owner_campaigns","created_at"],["owner_content","created_at"],["owner_member_benefits","created_at"],["owner_enquiries","submitted_at"],["owner_site_settings","updated_at"],["owner_activity_log","created_at"],["owner_security_events","created_at"]] as const;
   const results=await Promise.all(defs.map(([table,col])=>admin.from(table).select("*").order(col,{ascending:false}).limit(table==="owner_activity_log"?100:250)));
   for(const r of results)if(r.error)throw r.error;
   const data:Json={};defs.forEach(([name],i)=>data[name]=results[i].data||[]);
   const partnerRows=(data.owner_partners||[]) as Json[],privateRows=(data.owner_partner_private||[]) as Json[],privateByPartner=new Map<string,Json>();
   for(const row of privateRows)privateByPartner.set(String(row.partner_id),row);
   data.owner_partners=partnerRows.map(row=>{const secret=privateByPartner.get(String(row.id));return {...row,program_url:secret?.program_url||"",referral_url:secret?.referral_url||"",commission_notes:secret?.commission_notes||""}});
   delete data.owner_partner_private;
   return jsonResponse({success:true,data,analytics:{provider:"GA4",measurement_id:"G-M27L5GF8SM",reporting_api_connected:false}},200,origin);
  }
  if(action==="save_record"){
   const type=txt(body.type,20),cfg=TABLES[type],record=payloadFor(type,body.record);
   if(!cfg||!record)return fail("The record contains missing or invalid fields.",400,origin);
   const id=txt((body.record as Json)?.id,64);
   if(type==="partner"){
    const source=body.record as Json,programRaw=txt(source.program_url,2048),referralRaw=txt(source.referral_url,2048);
    const programUrl=programRaw?https(programRaw):null,referralUrl=referralRaw?https(referralRaw):null;
    if((programRaw&&!programUrl)||(referralRaw&&!referralUrl))return fail("Partner program and referral URLs must use HTTPS.",400,origin);
    const {data:partnerData,error:partnerError}=await admin.rpc("owner_save_partner",{
     p_id:id||null,p_slug:record.slug,p_name:record.name,p_description_en:record.description_en,p_description_ar:record.description_ar,
     p_website_url:record.website_url,p_logo_text:record.logo_text,p_status:record.status,p_sort_order:record.sort_order,
     p_program_url:programUrl,p_referral_url:referralUrl,p_commission_notes:txt(source.commission_notes,2000)
    });
    if(partnerError)throw partnerError;
    const partner=Array.isArray(partnerData)?partnerData[0]:partnerData;
    if(!partner?.id)throw new Error("Partner save returned no record.");
    await audit(admin,user.id,id?"update":"create",type,partner.id,{status:partner.status||null});
    return jsonResponse({success:true,record:{...partner,program_url:programUrl,referral_url:referralUrl,commission_notes:txt(source.commission_notes,2000)}},200,origin);
   }
   let query=admin.from(cfg.table);
   query=id?query.update(record).eq("id",id):query.insert(record);
   const {data,error}=await query.select("*").single();if(error)throw error;
   await audit(admin,user.id,id?"update":"create",type,data.id,{status:data.status||null});
   return jsonResponse({success:true,record:data},200,origin);
  }
  if(action==="delete_record"){
   const type=txt(body.type,20),cfg=TABLES[type],id=txt(body.id,64);if(!cfg||!id)return fail("Choose a valid record.",400,origin);
   const {error}=await admin.from(cfg.table).delete().eq("id",id);if(error)throw error;
   await audit(admin,user.id,"delete",type,id);return jsonResponse({success:true},200,origin);
  }
  if(action==="update_enquiry"){
   const id=txt(body.id,64),status=txt(body.status,20),note=txt(body.internal_note,1500);
   if(!id||!["open","in_review","resolved","closed"].includes(status))return fail("Choose a valid enquiry status.",400,origin);
   const {data,error}=await admin.from("owner_enquiries").update({status,internal_note:note||null,updated_at:new Date().toISOString(),resolved_at:["resolved","closed"].includes(status)?new Date().toISOString():null}).eq("id",id).select("id,status,updated_at,resolved_at").single();
   if(error)throw error;await audit(admin,user.id,"update_status","enquiry",id,{status});return jsonResponse({success:true,record:data},200,origin);
  }
  if(action==="save_setting"){
   const key=txt(body.key,80);if(!SETTINGS.has(key))return fail("This setting cannot be changed from the owner portal.",400,origin);
   if(typeof body.value==="string"&&body.value.length>1000)return fail("Setting is too long.",400,origin);
   const {data,error}=await admin.from("owner_site_settings").upsert({setting_key:key,setting_value:body.value,is_public:true,updated_at:new Date().toISOString()},{onConflict:"setting_key"}).select("*").single();
   if(error)throw error;await audit(admin,user.id,"update_setting","site_setting",key);return jsonResponse({success:true,record:data},200,origin);
  }
  return fail("Unsupported owner operation.",400,origin);
 }catch(error){
  console.error("owner-console failed",error instanceof Error?error.message:"unknown");
  if(admin&&actorId){try{await admin.from("owner_security_events").insert({actor_id:actorId,event_type:"owner_operation_error",details:{action}})}catch{}}
  return fail("The owner operation could not be completed. Check the dashboard and try again.",500,origin)
 }
});