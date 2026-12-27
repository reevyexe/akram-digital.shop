import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser, safeError } from "../_shared/http.ts";

type Json = Record<string, unknown>;

function errorMeta(error: unknown) {
  return {
    error_name: error instanceof Error ? error.name : "UnknownError",
    error_code: error && typeof error === "object" && "code" in error
      ? String((error as { code?: unknown }).code ?? "unknown")
      : "unknown"
  };
}

const corsError = (message: string, status: number, origin: string | null) =>
  jsonResponse({ error: message }, status, origin);

async function writeAudit(admin: any, userId: string, action: string, entityType: string, entityId: string | null, details: Json = {}) {
  const { error } = await admin.from("admin_audit_log").insert({
    admin_user_id: userId, action, entity_type: entityType, entity_id: entityId, details
  });
  if (error) throw error;
}

async function notifyPlayers(admin: any, ids: string[], eventType: string, title: string, body: string, href: string, referenceId: string) {
  const unique = [...new Set(ids.filter(Boolean))];
  if (!unique.length) return;
  const { error } = await admin.from("arena_notifications").insert(unique.map(user_id => ({
    user_id, event_type: eventType, title, body, href, reference_id: referenceId
  })));
  if (error) throw error;
}

async function runAdminOperation(admin:any,userId:string,action:string,payload:Json,origin:string|null,status=200):Promise<Response>{
  const {data,error}=await admin.rpc("admin_manage_operation",{
    p_admin_id:userId,p_action:action,p_payload:payload
  });
  if(error)throw error;
  if(!data?.success)return corsError(data?.message||"The administrator operation could not be completed.",data?.status||409,origin);
  return jsonResponse(data,status,origin);
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  let action = "unknown";
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return corsError("Method not allowed.",405,origin);

  try {
    const user = await requireVerifiedUser(req);
    await enforceRateLimit(user.id,"arena-admin",60,60);
    const body = await req.json().catch(()=>({}));
    action = typeof body.action === "string" ? body.action : "";
    const admin = createAdminClient();

    const { data: roleRow, error: roleError } = await admin.from("tournament_admins")
      .select("role").eq("user_id",user.id).maybeSingle();
    if (roleError) throw roleError;
    if (!roleRow || roleRow.role !== "owner") {
      return corsError("Administrator access is required.",403,origin);
    }

    if (action === "generate_friendly_round") {
      const tournamentId=String(body.tournament_id||"");
      if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(tournamentId))
        return corsError("Choose a valid tournament.",400,origin);
      const {data:round,error:roundError}=await admin.rpc("generate_arena_friendly_round",{
        p_admin_id:user.id,p_tournament_id:tournamentId
      });
      if(roundError)throw roundError;
      if(!round?.success)return corsError(round?.message||"A friendly round could not be generated.",round?.status||409,origin);
      return jsonResponse(round,200,origin);
    }

    if (action === "review_friendly_result") {
      const reportId=String(body.report_id||"");
      const decision=String(body.decision||"");
      if(!reportId)return corsError("A friendly screenshot report is required.",400,origin);
      if(!["approve","edit","reject"].includes(decision))
        return corsError("Choose approve, edit or reject.",400,origin);
      const score1=body.score_1==null?null:Number(body.score_1);
      const score2=body.score_2==null?null:Number(body.score_2);
      if(decision==="edit"&&(score1===null||score2===null||!Number.isInteger(score1)||!Number.isInteger(score2)||score1<0||score2<0||score1>99||score2>99))
        return corsError("Enter whole-number scores between 0 and 99.",400,origin);
      const {data:transition,error:transitionError}=await admin.rpc("admin_review_friendly_match_report",{
        p_admin_id:user.id,
        p_report_id:reportId,
        p_decision:decision,
        p_score_1:score1,
        p_score_2:score2,
        p_reason:String(body.reason||"Administrator friendly-match review").slice(0,1000)
      });
      if(transitionError)throw transitionError;
      if(!transition?.success)return corsError(transition?.message||"The friendly result could not be updated.",transition?.status||409,origin);
      return jsonResponse(transition,200,origin);
    }

    if (action === "overview") {
      const [tournaments,players,directory,groups,matches,reports,inbox,moderation,announcements,newsletters,polls,posts,audit,attendance,automationLogs,standings,emailOutbox,adminUsers] = await Promise.all([
        admin.from("tournaments").select("id,name,status,max_players,starts_on,scheduled_start_at,registration_closed_at,draw_at,draw_scheduled_at,rules_version,timezone").order("created_at",{ascending:false}),
        admin.from("players").select("id,display_name,status,tournament_id,group_id,club_id,instagram_url,email_verified,rules_accepted_at,rules_version,availability_status,warning_count,inactive_match_count,is_banned,team_power,created_at").order("created_at"),
        admin.from("arena_player_directory").select("id,display_name,tournament_id,group_id,status,club_id,base_team_name,instagram_url,availability_status,is_archived,team_power"),
        admin.from("groups").select("id,tournament_id,name").order("name"),
        admin.from("matches").select("id,tournament_id,group_id,player_1,player_2,player_1_archived_id,player_2_archived_id,score_1,score_2,status,stage,match_number,scheduled_at,preparation_started_at,result_deadline_at,screenshot_submitted_at,next_fixture_due_at,winner_player_id,winner_player_id_archived,is_surrender,no_show_resolution").order("created_at"),
        admin.from("match_reports").select("id,match_id,submitted_by,proposed_score_1,proposed_score_2,notes,status,reviewed_by,created_at,reviewed_at,submitted_at,screenshot_path,ai_review_status,ai_review_notes").eq("status","pending").order("created_at"),
        admin.from("admin_inbox").select("*").in("status",["open","in_review"]).order("created_at",{ascending:false}).limit(100),
        admin.from("moderation_reports").select("*").in("ai_status",["pending","reviewed","actioned"]).order("created_at",{ascending:false}).limit(100),
        admin.from("official_announcements").select("*").order("created_at",{ascending:false}).limit(50),
        admin.from("arena_newsletters").select("*").order("created_at",{ascending:false}).limit(50),
        admin.from("community_polls").select("*").eq("is_official",true).order("created_at",{ascending:false}).limit(50),
        admin.from("community_posts").select("id,author_id,body,is_pinned,moderation_state,created_at").order("created_at",{ascending:false}).limit(100),
        admin.from("admin_audit_log").select("*").order("created_at",{ascending:false}).limit(100),
        admin.from("match_attendance").select("*").order("checked_in_at",{ascending:false}).limit(200),
        admin.from("arena_automation_log").select("id,tournament_id,task,status,attempt,details,created_at").order("created_at",{ascending:false}).limit(100),
        admin.from("arena_group_standings").select("*"),
        admin.from("arena_draw_email_outbox").select("id,tournament_id,user_id,recipient_email,event_type,subject,status,attempts,last_error,created_at,sent_at").order("created_at",{ascending:false}).limit(100),
        admin.from("tournament_admins").select("user_id,role").order("created_at")
      ]);
      for (const r of [tournaments,players,directory,groups,matches,reports,inbox,moderation,announcements,newsletters,polls,posts,audit,attendance,automationLogs,standings,emailOutbox,adminUsers]) if (r.error) throw r.error;
      const evidence = await Promise.all((reports.data||[]).map(async (r:any)=>{
        if(!r.screenshot_path) return {...r,screenshot_url:null};
        const {data,error}=await admin.storage.from("arena-match-evidence").createSignedUrl(r.screenshot_path,600);
        return {...r,screenshot_url:error?null:data?.signedUrl||null};
      }));
      return jsonResponse({success:true,role:roleRow.role,tournaments:tournaments.data,players:players.data,directory:directory.data,groups:groups.data,matches:matches.data,reports:evidence,inbox:inbox.data,moderation:moderation.data,announcements:announcements.data,newsletters:newsletters.data,polls:polls.data,posts:posts.data,audit:audit.data,attendance:attendance.data,automation_logs:automationLogs.data,standings:standings.data,email_outbox:emailOutbox.data,admin_users:adminUsers.data},200,origin);
    }

    if (action === "review_result") {
      const reportId=String(body.report_id||"");
      const decision=String(body.decision||"");
      if(!reportId)return corsError("A screenshot report is required.",400,origin);
      const payload={report_id:reportId,decision,score_1:body.score_1,score_2:body.score_2,
        winner_player_id:body.winner_player_id||null,is_surrender:body.is_surrender===true,
        reason:String(body.reason||"Administrator result review").slice(0,1000)};
      const {data:transition,error:transitionError}=await admin.rpc("admin_transition_match",{
        p_admin_id:user.id,p_action:"review_result",p_payload:payload
      });
      if(transitionError)throw transitionError;
      if(!transition?.success)return corsError(transition?.message||"The result could not be updated.",transition?.status||409,origin);
      return jsonResponse(transition,200,origin);
    }

    if (action === "resolve_fixture") {
      // A cancelled group fixture prevents the 24-match gate from completing;
      // a cancelled knockout fixture has no winner to advance. Resolve group
      // both-absent matches as 0–0 and require an explicit result/winner instead.
      if (body.cancelled === true) {
        return corsError("Fixtures cannot be cancelled. Resolve a both-absent group fixture as 0–0, or record the administrator's match decision.",400,origin);
      }
      const payload={match_id:String(body.match_id||""),score_1:body.score_1,score_2:body.score_2,
        winner_player_id:body.winner_player_id||null,no_show_resolution:body.no_show_resolution||null,
        is_surrender:body.is_surrender===true,
        reason:String(body.reason||"Administrator fixture decision").slice(0,1000)};
      const {data:transition,error:transitionError}=await admin.rpc("admin_transition_match",{
        p_admin_id:user.id,p_action:"resolve_fixture",p_payload:payload
      });
      if(transitionError)throw transitionError;
      if(!transition?.success)return corsError(transition?.message||"The fixture could not be resolved.",transition?.status||409,origin);
      return jsonResponse(transition,200,origin);
    }

    if (action === "publish_next_fixture") {
      const {data:tournament,error:te}=await admin.from("tournaments").select("id")
        .in("status",["registration_closed","in_progress"]).order("created_at").limit(1).maybeSingle();
      if(te)throw te;
      if(!tournament)return corsError("There is no drawn tournament ready for fixtures.",409,origin);
      const {data:published,error:publishError}=await admin.rpc("publish_next_arena_fixture",{
        p_admin_id:user.id,p_tournament_id:tournament.id
      });
      if(publishError)throw publishError;
      if(!published?.success)return corsError(published?.message||"The next fixture could not be published.",published?.status||409,origin);
      const fixture=published.fixture;
      return jsonResponse({success:true,fixture,email_queued:true},200,origin);
    }

    if (action === "retry_email") {
      const emailId=String(body.email_id||"");
      if(!emailId)return corsError("Choose an email delivery record.",400,origin);
      const {data:mail,error:mailError}=await admin.from("arena_draw_email_outbox")
        .select("id,status").eq("id",emailId).maybeSingle();
      if(mailError)throw mailError;
      if(!mail)return corsError("Email delivery record not found.",404,origin);
      if(mail.status==="sent")return corsError("This email has already been sent.",409,origin);
      const {error:updateError}=await admin.from("arena_draw_email_outbox").update({
        status:"pending",attempts:0,next_attempt_at:new Date().toISOString(),last_error:null
      }).eq("id",emailId);
      if(updateError)throw updateError;
      await writeAudit(admin,user.id,"retry_arena_email","email_outbox",emailId,{});
      return jsonResponse({success:true,message:"Email queued for retry."},200,origin);
    }

    if (action === "resolve_group_qualification") {
      const tournamentId=String(body.tournament_id||"");
      const groupId=String(body.group_id||"");
      const firstPlayerId=String(body.first_player_id||"");
      const secondPlayerId=String(body.second_player_id||"");
      const reason=String(body.reason||"").trim().slice(0,1000);
      if(!tournamentId||!groupId||!firstPlayerId||!secondPlayerId||!reason){
        return corsError("Choose a tournament, group, two qualifiers and enter the decision reason.",400,origin);
      }
      const {data:decision,error:decisionError}=await admin.rpc("set_arena_group_qualification_override",{
        p_admin_id:user.id,p_tournament_id:tournamentId,p_group_id:groupId,
        p_first_player_id:firstPlayerId,p_second_player_id:secondPlayerId,p_reason:reason
      });
      if(decisionError)throw decisionError;
      if(!decision?.success)return corsError(decision?.message||"The qualification decision could not be saved.",decision?.status||409,origin);
      return jsonResponse(decision,200,origin);
    }

    if (action === "pin_post") {
      const postId=String(body.post_id||""),pinned=body.pinned===true;
      if(!postId)return corsError("Choose a community post.",400,origin);
      return await runAdminOperation(admin,user.id,"pin_post",{post_id:postId,pinned},origin);
    }

    if (action === "moderation_decision") {
      const reportId=String(body.report_id||"");
      const decision=String(body.decision||"");
      const reason=String(body.reason||"Community rules violation").slice(0,500);
      if(!reportId||!["dismiss","warn","ban","delete_content"].includes(decision)){
        return corsError("Choose a report and dismiss, warn, ban or delete_content.",400,origin);
      }

      let authBanApplied=false;
      let priorAuthBanActive=false;
      let priorDbBan=false;
      let targetId:string|null=null;
      if(decision==="ban"){
        const {data:report,error:reportError}=await admin.from("moderation_reports")
          .select("id,content_type,content_id").eq("id",reportId).maybeSingle();
        if(reportError)throw reportError;
        if(!report)return corsError("Moderation report not found.",404,origin);
        const table=report.content_type==="post"?"community_posts":report.content_type==="reply"?"community_replies":report.content_type==="poll"?"community_polls":null;
        if(!table)return corsError("The report has an unsupported content type.",400,origin);
        const {data:content,error:contentError}=report.content_type==="poll"
          ? await admin.from(table).select("created_by").eq("id",report.content_id).maybeSingle()
          : await admin.from(table).select("author_id").eq("id",report.content_id).maybeSingle();
        if(contentError)throw contentError;
        const contentRecord:any=content;
        targetId=report.content_type==="poll" ? contentRecord?.created_by||null : contentRecord?.author_id||null;
        if(!targetId)return corsError("The reported content or its author could not be found.",404,origin);

        const {data:player,error:playerError}=await admin.from("players").select("is_banned").eq("id",targetId).maybeSingle();
        if(playerError)throw playerError;
        if(!player)return corsError("The player account could not be found.",404,origin);
        priorDbBan=player.is_banned===true;

        const {data:authResult,error:authLookupError}=await admin.auth.admin.getUserById(targetId);
        if(authLookupError)throw authLookupError;
        const authUser=authResult?.user as (typeof authResult.user & {banned_until?:string|null})|undefined;
        const bannedUntil=authUser?.banned_until ? Date.parse(authUser.banned_until) : 0;
        priorAuthBanActive=Number.isFinite(bannedUntil)&&bannedUntil>Date.now();
        if(!priorAuthBanActive){
          const {error:banError}=await admin.auth.admin.updateUserById(targetId,{ban_duration:"876000h"});
          if(banError)throw banError;
          authBanApplied=true;
        }
      }

      let transition:any=null;
      let transitionError:any=null;
      try {
        const result=await admin.rpc("admin_moderation_decision",{
          p_admin_id:user.id,p_report_id:reportId,p_decision:decision,p_reason:reason
        });
        transition=result.data;
        transitionError=result.error;
      } catch(error) {
        transitionError=error;
      }

      if(transitionError||!transition?.success){
        if(authBanApplied&&!priorDbBan&&!priorAuthBanActive&&targetId){
          const {error:rollbackError}=await admin.auth.admin.updateUserById(targetId,{ban_duration:"none"});
          if(rollbackError){
            console.error("moderation auth-ban compensation failed");
            throw new Error("The moderation database transition failed and account-ban rollback needs administrator review.");
          }
        }
        if(transitionError)throw transitionError;
        return corsError(transition?.message||"The moderation decision could not be completed.",transition?.status||409,origin);
      }
      return jsonResponse({success:true,already_applied:transition.already_applied===true},200,origin);
    }

    if (action === "promote_waitlisted_player") {
      const targetId=String(body.player_id||"");
      if(!targetId)return corsError("Choose a waitlisted player.",400,origin);
      const {data:promotion,error:promotionError}=await admin.rpc("admin_promote_waitlisted_player",{
        p_admin_id:user.id,p_target_id:targetId
      });
      if(promotionError)throw promotionError;
      if(!promotion?.success)return corsError(promotion?.message||"The waitlisted player could not be promoted.",promotion?.status||409,origin);
      return jsonResponse(promotion,200,origin);
    }

    if (action === "player_action") {
      const targetId=String(body.player_id||""),decision=String(body.decision||"");
      const reason=String(body.reason||"Administrator decision").slice(0,500);
      if(!targetId||!["warn","ban","delete"].includes(decision))return corsError("Choose a player and a valid action.",400,origin);
      const {data:target,error:targetError}=await admin.from("players").select("id,display_name,is_banned").eq("id",targetId).maybeSingle();
      if(targetError)throw targetError;
      if(!target)return corsError("Player not found.",404,origin);
      if(decision==="delete"&&roleRow.role!=="owner")return corsError("Only the Arena owner can delete player accounts.",403,origin);
      if(decision==="delete"&&String(body.confirm_display_name||"")!==target.display_name)return corsError("Type the exact player name to confirm account deletion.",400,origin);
      const {data:targetAdmin,error:targetAdminError}=await admin.from("tournament_admins").select("role").eq("user_id",targetId).maybeSingle();
      if(targetAdminError)throw targetAdminError;
      if(targetAdmin)return corsError("Administrator accounts are protected from player actions.",403,origin);

      if(decision==="delete"){
        const {data:targetAuditRows,error:targetAuditError}=await admin.from("admin_audit_log")
          .select("id").eq("admin_user_id",targetId).limit(1);
        if(targetAuditError)throw targetAuditError;
        if(targetAuditRows?.length)return corsError("This account has retained administrator audit records and cannot be deleted.",409,origin);
        // The verified owner session and exact-name confirmation are sufficient.
        // Do not require password re-entry or a recently-created session.
        // Record the intent before the external Auth deletion so an audit failure cannot
        // leave a successfully deleted account with no corresponding audit trail.
        await writeAudit(admin,user.id,"player_delete_requested","player",targetId,{reason:"Owner-confirmed account deletion"});
        const {error:deleteError}=await admin.auth.admin.deleteUser(targetId);
        if(deleteError){
          await writeAudit(admin,user.id,"player_delete_failed","player",targetId,{
            error_name: deleteError.name || "UnknownError",
            error_code: deleteError.code ?? "unknown"
          });
          return corsError("The player account could not be deleted. No completion was recorded.",409,origin);
        }
        return jsonResponse({success:true,decision},200,origin);
      }

      let authBanApplied=false;
      let priorAuthBanActive=false;
      if(decision==="ban"){
        const {data:authResult,error:authLookupError}=await admin.auth.admin.getUserById(targetId);
        if(authLookupError)throw authLookupError;
        const authUser=authResult?.user as (typeof authResult.user & {banned_until?:string|null})|undefined;
        const bannedUntil=authUser?.banned_until ? Date.parse(authUser.banned_until) : 0;
        priorAuthBanActive=Number.isFinite(bannedUntil)&&bannedUntil>Date.now();
        if(target.is_banned){
          if(!priorAuthBanActive){
            const {error:repairError}=await admin.auth.admin.updateUserById(targetId,{ban_duration:"876000h"});
            if(repairError)throw repairError;
            await writeAudit(admin,user.id,"player_ban_auth_repaired","player",targetId,{});
          }
          return jsonResponse({success:true,decision,already_applied:true,auth_ban_active:true},200,origin);
        }
        if(!priorAuthBanActive){
          const {error:banError}=await admin.auth.admin.updateUserById(targetId,{ban_duration:"876000h"});
          if(banError)throw banError;
          authBanApplied=true;
        }
      }

      let transition:any=null;
      let transitionError:any=null;
      try {
        const result=await admin.rpc("admin_player_action",{
          p_admin_id:user.id,p_target_id:targetId,p_decision:decision,p_reason:reason
        });
        transition=result.data;
        transitionError=result.error;
      } catch(error) {
        transitionError=error;
      }
      if(transitionError||!transition?.success){
        if(authBanApplied&&!priorAuthBanActive){
          const {error:rollbackError}=await admin.auth.admin.updateUserById(targetId,{ban_duration:"none"});
          if(rollbackError){
            console.error("player-action auth-ban compensation failed");
            throw new Error("The player-action database transition failed and account-ban rollback needs administrator review.");
          }
        }
        if(transitionError)throw transitionError;
        return corsError(transition?.message||"The player action could not be completed.",transition?.status||409,origin);
      }
      return jsonResponse({success:true,decision,warning_count:transition.warning_count},200,origin);
    }

    if (action === "publish_announcement" || action === "publish_newsletter") {
      const title=String(body.title||"").trim(),content=String(body.body||"").trim();
      const operation=action;
      return await runAdminOperation(admin,user.id,operation,{
        title,body:content,publish:body.publish!==false
      },origin,201);
    }

    if (action === "create_official_poll") {
      const question=String(body.question||"").trim();
      const options=Array.isArray(body.options)?body.options.map((x:unknown)=>String(x).trim()):[];
      return await runAdminOperation(admin,user.id,"create_official_poll",{
        question,options,publish:body.publish!==false
      },origin,201);
    }

    if (action === "resolve_inbox") {
      const inboxId=String(body.inbox_id||""),status=String(body.status||"resolved");
      if(!inboxId)return corsError("Choose an inbox item.",400,origin);
      return await runAdminOperation(admin,user.id,"resolve_inbox",{inbox_id:inboxId,status},origin);
    }

    if (action === "set_tournament_start") {
      const tournamentId=String(body.tournament_id||""),startAt=String(body.scheduled_start_at||"");
      const date=new Date(startAt);
      if(!tournamentId||!Number.isFinite(date.getTime()))return corsError("Choose a valid tournament start date and time.",400,origin);
      return await runAdminOperation(admin,user.id,"set_tournament_start",{
        tournament_id:tournamentId,scheduled_start_at:date.toISOString()
      },origin);
    }

    return corsError("Unknown administrator action.",400,origin);
  } catch (error) {
    const message = safeError(error);
    const status = message.includes("Rate limit") ? 429
      : message === "Authentication required." || message === "Invalid or expired session." ? 401
      : message === "Verify your email before continuing." ? 403
      : 500;
    console.error("arena-admin request failed", {
      action,
      status,
      ...errorMeta(error)
    });
    return corsError(status === 500 ? "An internal server error occurred. Please try again." : message, status, origin);
  }
});
