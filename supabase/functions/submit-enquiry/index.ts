import { createAdminClient, handleOptions, jsonResponse } from "../_shared/http.ts";
const allowed=new Set(["https://reevyexe.store","https://www.reevyexe.store","https://reevyexe.github.io","http://localhost:5500","http://127.0.0.1:5500"]);
const clean=(v:unknown,max:number)=>typeof v==="string"?v.trim().slice(0,max):"";
const fail=(message:string,status:number,origin:string|null)=>jsonResponse({success:false,message},status,origin);
async function hash(value:string){const digest=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(value));return [...new Uint8Array(digest)].map(x=>x.toString(16).padStart(2,"0")).join("")}
Deno.serve(async(req:Request)=>{
 const origin=req.headers.get("origin"),options=handleOptions(req);if(options)return options;
 if(req.method!=="POST")return fail("Method not allowed.",405,origin);
 if(origin&&!allowed.has(origin))return fail("Origin not allowed.",403,origin);
 try{
  const body=await req.json().catch(()=>null) as Record<string,unknown>|null;if(!body)return fail("Invalid request.",400,origin);
  if(clean(body.website,200))return jsonResponse({success:true},200,origin);
  const name=clean(body.name,100),email=clean(body.email,254),subject=clean(body.subject,160),message=clean(body.message,5000),source=clean(body.source_path,200)||"/";
  if(name.length<2||! /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||subject.length<2||message.length<5)return fail("Please complete all fields with a valid email address.",400,origin);
  // Trust only Cloudflare's edge-provided address. Forwarded headers can be supplied by direct callers.
  const ip=req.headers.get("cf-connecting-ip")||"unknown";
  const admin=createAdminClient(),ipHash=await hash(ip),{data:allowedToSend,error:limitError}=await admin.rpc("consume_owner_enquiry_rate_limit",{p_ip_hash:ipHash});
  if(limitError)throw limitError;if(allowedToSend!==true)return fail("Too many enquiries from this connection. Please try again later.",429,origin);
  const {error}=await admin.from("owner_enquiries").insert({name,email,subject,message,source_path:source});if(error)throw error;
  return jsonResponse({success:true,message:"Your enquiry has been received."},200,origin);
 }catch(error){console.error("submit-enquiry failed",error instanceof Error?error.message:"unknown");return fail("Your enquiry could not be sent. Please try again or use the WhatsApp contact option.",500,origin)}
});