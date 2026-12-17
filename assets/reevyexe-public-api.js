/* Lightweight public Supabase REST access. Uses only the public anon key. */
(function(){
"use strict";
const base="https://pwghpvhuyxjfwvudvbwp.supabase.co",key="eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InB3Z2hwdmh1eXhqZnd2dWR2YndwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY3NTcyODEsImV4cCI6MjExMjMzMzI4MX0.xOuGOGqsWZCAAnL7IoDyGq9ArZLuRyRa1oF_NEG6vSI";
const tables=new Set(["owner_products","owner_partners","owner_campaigns","owner_content","owner_member_benefits","owner_site_settings"]);
async function request(url,options,showMessage=false){const response=await fetch(url,options),data=await response.json().catch(()=>null);if(!response.ok)throw new Error(showMessage&&data?.message?data.message:"Reevyexe content is temporarily unavailable.");return data}
window.reevyexePublicApi={
 select(table,params={}){if(!tables.has(table))return Promise.reject(new Error("Unsupported public content."));const q=new URLSearchParams();Object.entries(params).forEach(([k,v])=>q.set(k,String(v)));return request(base+"/rest/v1/"+table+"?"+q.toString(),{headers:{apikey:key,Authorization:"Bearer "+key,Accept:"application/json"}})},
 invoke(name,body){if(name!=="submit-enquiry")return Promise.reject(new Error("Unsupported public action."));return request(base+"/functions/v1/"+name,{method:"POST",headers:{apikey:key,Authorization:"Bearer "+key,"Content-Type":"application/json"},body:JSON.stringify(body)},true)}
};
})();