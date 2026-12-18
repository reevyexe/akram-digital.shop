import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const origins = new Set(["https://reevyexe.store","https://www.reevyexe.store","https://reevyexe.github.io","http://localhost:5500","http://127.0.0.1:5500"]);
function response(body:Record<string,unknown>,status=200,origin:string|null=null) {
  return new Response(JSON.stringify(body),{status,headers:{"Access-Control-Allow-Origin":origin&&origins.has(origin)?origin:"https://reevyexe.store","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Content-Type":"application/json; charset=utf-8","Vary":"Origin"}});
}
Deno.serve(async(req:Request)=>{
 const origin=req.headers.get("origin");
 if(req.method==="OPTIONS")return new Response("ok",{headers:{"Access-Control-Allow-Origin":origin&&origins.has(origin)?origin:"https://reevyexe.store","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"}});
 if(req.method!=="POST")return response({error:"Method not allowed."},405,origin);
 try {
  const token=(req.headers.get("Authorization")||"").replace(/^Bearer\s+/,"");
  if(!token)return response({error:"Authentication required."},401,origin);
  const url=Deno.env.get("SUPABASE_URL")!,anon=Deno.env.get("SUPABASE_ANON_KEY")!,service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const userClient=createClient(url,anon,{global:{headers:{Authorization:"Bearer "+token}},auth:{persistSession:false,autoRefreshToken:false}});
  const {data:auth,error:authError}=await userClient.auth.getUser(token);
  if(authError||!auth.user)return response({error:"Invalid or expired session."},401,origin);
  if(!auth.user.email_confirmed_at)return response({error:"Verify your email before continuing."},403,origin);
  const parts=token.split(".");
  if(parts.length!==3)return response({error:"Invalid session."},401,origin);
  const claims=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(parts[1].replace(/-/g,"+").replace(/_/g,"/").padEnd(Math.ceil(parts[1].length/4)*4,"=")),c=>c.charCodeAt(0))));
  const sessionId=claims.session_id;
  if(typeof sessionId!=="string")return response({error:"Invalid session."},401,origin);
  const admin=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:active,error:activeError}=await admin.rpc("is_active_auth_session",{p_session_id:sessionId,p_user_id:auth.user.id});
  if(activeError||active!==true)return response({error:"Invalid or expired session."},401,origin);
  const {data:limited,error:limitError}=await admin.rpc("consume_function_rate_limit",{p_user_id:auth.user.id,p_action:"arena-draw",p_max_requests:5,p_window_seconds:60});
  if(limitError)throw limitError;
  if(limited!==true)return response({error:"Rate limit exceeded. Please wait before trying again."},429,origin);
  const body=await req.json().catch(()=>({}));
  const tournamentId=typeof body.tournament_id==="string"?body.tournament_id:"";
  if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(tournamentId))return response({error:"Choose a valid tournament."},400,origin);
  const {data:role,error:roleError}=await admin.from("tournament_admins").select("role").eq("user_id",auth.user.id).maybeSingle();
  if(roleError)throw roleError;
  if(role?.role!=="owner")return response({error:"Owner access required."},403,origin);
  const {data,error}=await admin.rpc("generate_arena_group_draw",{p_admin_id:auth.user.id,p_tournament_id:tournamentId});
  if(error)throw error;
  if(!data?.success)return response({error:data?.message||"The draw could not be generated.",...data},data?.status||409,origin);
  return response(data,200,origin);
 } catch(error) {
  console.error("arena-draw failed",error instanceof Error?error.name:"UnknownError");
  return response({error:"An internal error occurred while generating the draw."},500,origin);
 }
});