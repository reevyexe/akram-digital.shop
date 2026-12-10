import { createAdminClient, enforceRateLimit, handleOptions, jsonResponse, requireVerifiedUser, safeError } from "../_shared/http.ts";

type Json = Record<string, unknown>;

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

async function advanceBracket(admin: any, tournamentId: string) {
  const { data: matches, error } = await admin.from("matches")
    .select("id,stage,match_number,status,winner_player_id,winner_player_id_archived,player_1,player_2,player_1_archived_id,player_2_archived_id,group_id")
    .eq("tournament_id", tournamentId);
  if (error) throw error;
  const all = matches || [];
  const hasStage = (stage: string) => all.filter((m: any) => m.stage === stage);
  const addMatches = async (stage: string, pairs: Array<[string,string]>) => {
    if (!pairs.length) return;
    const ids=[...new Set(pairs.flat())];
    const {data:activePlayers,error:activeError}=await admin.from("players").select("id").in("id",ids);
    if(activeError)throw activeError;
    const activeSet=new Set((activePlayers||[]).map((p:any)=>p.id));
    const rows = pairs.map(([p1,p2],i) => ({
      tournament_id: tournamentId,
      player_1: activeSet.has(p1)?p1:null, player_2: activeSet.has(p2)?p2:null,
      player_1_archived_id: activeSet.has(p1)?null:p1, player_2_archived_id: activeSet.has(p2)?null:p2,
      stage, match_number: i + 1, status: "scheduled"
    }));
    const { error: insertError } = await admin.from("matches").insert(rows);
    if (insertError) throw insertError;
    return rows.length;
  };

  const groups = hasStage("group");
  if (groups.length === 24 && groups.every((m: any) => m.status === "confirmed") && hasStage("quarter_final").length === 0) {
    const { data: standings, error: standingsError } = await admin.from("arena_group_standings")
      .select("group_name,player_id,display_name,status,points,goal_difference,goals_for")
      .eq("tournament_id", tournamentId);
    if (standingsError) throw standingsError;
    const byGroup = new Map<string, any[]>();
    for (const row of standings || []) {
      if(!["registered","active","waitlisted"].includes(row.status))continue;
      const list = byGroup.get(row.group_name) || [];
      list.push(row); byGroup.set(row.group_name,list);
    }
    const qualifiers: Record<string, { first: string; second: string }> = {};
    for (const name of ["Group A","Group B","Group C","Group D"]) {
      const list = (byGroup.get(name) || []).sort((a,b) =>
        b.points-a.points || b.goal_difference-a.goal_difference || b.goals_for-a.goals_for
      );
      if (list.length < 2) {
        await admin.from("admin_inbox").insert({
          category:"system",title:"Group standings need review",
          body:name+" does not contain four eligible players. Review the group before creating the quarter-finals.",
          reference_id:null
        });
        return;
      }
      if (list[2] && list[1].points===list[2].points && list[1].goal_difference===list[2].goal_difference && list[1].goals_for===list[2].goals_for) {
        await admin.from("admin_inbox").insert({
          category:"system",title:"Group qualification tie needs review",
          body:name+" has a tie for qualification after points, goal difference and goals scored. An administrator must resolve it before the quarter-final bracket is created.",
          reference_id:null
        });
        return;
      }
      qualifiers[name] = { first:list[0].player_id, second:list[1].player_id };
    }
    await addMatches("quarter_final",[
      [qualifiers["Group A"].first,qualifiers["Group B"].second],
      [qualifiers["Group B"].first,qualifiers["Group A"].second],
      [qualifiers["Group C"].first,qualifiers["Group D"].second],
      [qualifiers["Group D"].first,qualifiers["Group C"].second]
    ]);
    return;
  }

  const qf = hasStage("quarter_final");
  if (qf.length === 4 && qf.every((m: any) => m.status === "confirmed" && m.winner_player_id) && hasStage("semi_final").length === 0) {
    const ordered = [...qf].sort((a:any,b:any)=>(a.match_number||0)-(b.match_number||0));
    await addMatches("semi_final",[
      [ordered[0].winner_player_id||ordered[0].winner_player_id_archived,ordered[1].winner_player_id||ordered[1].winner_player_id_archived],
      [ordered[2].winner_player_id||ordered[2].winner_player_id_archived,ordered[3].winner_player_id||ordered[3].winner_player_id_archived]
    ]);
    return;
  }

  const semis = hasStage("semi_final");
  if (semis.length === 2 && semis.every((m: any) => m.status === "confirmed" && m.winner_player_id) && hasStage("final").length === 0) {
    const ordered = [...semis].sort((a:any,b:any)=>(a.match_number||0)-(b.match_number||0));
    await addMatches("final",[[ordered[0].winner_player_id||ordered[0].winner_player_id_archived,ordered[1].winner_player_id||ordered[1].winner_player_id_archived]]);
  }
}

async function sendFixtureEmail(admin: any, playerIds: string[], fixture: any) {
  const key = Deno.env.get("RESEND_API_KEY");
  const from = Deno.env.get("RESEND_FROM_EMAIL");
  if (!key || !from) return;
  const { data: p1 } = await admin.auth.admin.getUserById(playerIds[0]);
  const { data: p2 } = await admin.auth.admin.getUserById(playerIds[1]);
  const recipients = [p1?.user?.email,p2?.user?.email].filter(Boolean);
  if (!recipients.length) return;
  const response = await fetch("https://api.resend.com/emails",{
    method:"POST",
    headers:{"Authorization":`Bearer ${key}`,"Content-Type":"application/json"},
    body:JSON.stringify({
      from,to:recipients,subject:"Your Reevyexe Arena fixture is ready",
      html:`<p>Your Reevyexe Arena fixture has been published.</p><p>Open the <a href="https://reevyexe.store/tournament/fixtures.html">fixture centre</a> to see your opponent and countdown. Times use Algeria time (GMT+1).</p>`
    })
  });
  if (!response.ok) throw new Error("Fixture email could not be sent.");
}

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");
  const options = handleOptions(req);
  if (options) return options;
  if (req.method !== "POST") return corsError("Method not allowed.",405,origin);

  try {
    const user = await requireVerifiedUser(req);
    await enforceRateLimit(user.id,"arena-admin",60,60);
    const body = await req.json().catch(()=>({}));
    const action = typeof body.action === "string" ? body.action : "";
    const admin = createAdminClient();

    const { data: roleRow, error: roleError } = await admin.from("tournament_admins")
      .select("role").eq("user_id",user.id).maybeSingle();
    if (roleError) throw roleError;
    if (!roleRow || !["owner","admin"].includes(roleRow.role)) {
      return corsError("Administrator access is required.",403,origin);
    }

    if (action === "overview") {
      const [tournaments,players,directory,groups,matches,reports,inbox,moderation,announcements,newsletters,polls,posts,audit,attendance] = await Promise.all([
        admin.from("tournaments").select("id,name,status,max_players,starts_on,scheduled_start_at,registration_closed_at,draw_at,timezone").order("created_at",{ascending:false}),
        admin.from("players").select("id,display_name,status,tournament_id,group_id,club_id,instagram_url,availability_status,warning_count,inactive_match_count,is_banned,created_at").order("created_at"),
        admin.from("arena_player_directory").select("id,display_name,tournament_id,group_id,status,club_id,base_team_name,instagram_url,availability_status,is_archived"),
        admin.from("groups").select("id,tournament_id,name").order("name"),
        admin.from("matches").select("id,tournament_id,group_id,player_1,player_2,player_1_archived_id,player_2_archived_id,score_1,score_2,status,stage,match_number,scheduled_at,preparation_started_at,result_deadline_at,screenshot_submitted_at,next_fixture_due_at,winner_player_id,winner_player_id_archived,is_surrender,no_show_resolution").order("created_at"),
        admin.from("match_reports").select("id,match_id,submitted_by,proposed_score_1,proposed_score_2,notes,status,reviewed_by,created_at,reviewed_at,submitted_at,screenshot_path,ai_review_status,ai_review_notes").eq("status","pending").order("created_at"),
        admin.from("admin_inbox").select("*").in("status",["open","in_review"]).order("created_at",{ascending:false}).limit(100),
        admin.from("moderation_reports").select("*").in("ai_status",["pending","reviewed"]).order("created_at",{ascending:false}).limit(100),
        admin.from("official_announcements").select("*").order("created_at",{ascending:false}).limit(50),
        admin.from("arena_newsletters").select("*").order("created_at",{ascending:false}).limit(50),
        admin.from("community_polls").select("*").eq("is_official",true).order("created_at",{ascending:false}).limit(50),
        admin.from("community_posts").select("id,author_id,body,is_pinned,created_at").order("created_at",{ascending:false}).limit(100),
        admin.from("admin_audit_log").select("*").order("created_at",{ascending:false}).limit(100),
        admin.from("match_attendance").select("*").order("checked_in_at",{ascending:false}).limit(200)
      ]);
      for (const r of [tournaments,players,directory,groups,matches,reports,inbox,moderation,announcements,newsletters,polls,posts,audit,attendance]) if (r.error) throw r.error;
      const evidence = await Promise.all((reports.data||[]).map(async (r:any)=>{
        if(!r.screenshot_path) return {...r,screenshot_url:null};
        const {data,error}=await admin.storage.from("arena-match-evidence").createSignedUrl(r.screenshot_path,600);
        return {...r,screenshot_url:error?null:data?.signedUrl||null};
      }));
      return jsonResponse({success:true,role:roleRow.role,tournaments:tournaments.data,players:players.data,directory:directory.data,groups:groups.data,matches:matches.data,reports:evidence,inbox:inbox.data,moderation:moderation.data,announcements:announcements.data,newsletters:newsletters.data,polls:polls.data,posts:posts.data,audit:audit.data,attendance:attendance.data},200,origin);
    }

    if (action === "review_result") {
      const reportId = String(body.report_id||"");
      const decision = String(body.decision||"");
      const {data:report,error:reportError}=await admin.from("match_reports").select("*").eq("id",reportId).maybeSingle();
      if(reportError)throw reportError;if(!report||report.status!=="pending")return corsError("This screenshot is no longer awaiting review.",409,origin);
      const {data:match,error:matchError}=await admin.from("matches").select("*").eq("id",report.match_id).maybeSingle();
      if(matchError)throw matchError;if(!match)return corsError("The fixture could not be found.",404,origin);
      if(decision==="reject"){
        const {error:re}=await admin.from("match_reports").update({status:"rejected",reviewed_by:user.id,reviewed_at:new Date().toISOString()}).eq("id",reportId);
        if(re)throw re;
        const {error:me}=await admin.from("matches").update({status:"scheduled",reported_by:null,screenshot_submitted_at:null,next_fixture_due_at:null,preparation_started_at:new Date().toISOString(),result_deadline_at:new Date(Date.now()+36*3600000).toISOString(),reminder_sent_at:null,no_show_checked_at:null}).eq("id",match.id);
        if(me)throw me;
        await writeAudit(admin,user.id,"reject_match_evidence","match",match.id,{report_id:reportId,reason:String(body.reason||"Evidence rejected")});
        await notifyPlayers(admin,[match.player_1,match.player_2],"match_evidence_rejected","Screenshot needs a new submission","The submitted screenshot was not accepted. Check the fixture and submit valid evidence.","/tournament/fixtures.html",match.id);
        return jsonResponse({success:true,message:"Evidence rejected. The fixture is ready for a new submission."},200,origin);
      }
      if(!["approve","edit"].includes(decision))return corsError("Choose approve, edit or reject.",400,origin);
      const score1=decision==="edit"?Number(body.score_1):Number(report.proposed_score_1);
      const score2=decision==="edit"?Number(body.score_2):Number(report.proposed_score_2);
      const effectivePlayer1=match.player_1||match.player_1_archived_id;
      const effectivePlayer2=match.player_2||match.player_2_archived_id;
      if(!Number.isInteger(score1)||!Number.isInteger(score2)||score1<0||score2<0||score1>99||score2>99)return corsError("Enter valid non-negative scores.",400,origin);
      let winnerId:string|null=null,winnerArchivedId:string|null=null;
      if(score1>score2){if(match.player_1)winnerId=match.player_1;else winnerArchivedId=match.player_1_archived_id;}
      else if(score2>score1){if(match.player_2)winnerId=match.player_2;else winnerArchivedId=match.player_2_archived_id;}
      else {
        const supplied=String(decision==="edit"?body.winner_player_id:report.proposed_winner_player_id||"");
        if(supplied!==effectivePlayer1&&supplied!==effectivePlayer2)return corsError("A tied score requires the verified winner after extra time and penalties.",400,origin);
        if(supplied===match.player_1||supplied===match.player_2)winnerId=supplied;else winnerArchivedId=supplied;
      }
      if(decision==="edit"||match.score_1!==score1||match.score_2!==score2){
        const {error:ae}=await admin.from("match_result_audit").insert({
          match_id:match.id,admin_user_id:user.id,old_score_1:match.score_1,old_score_2:match.score_2,
          new_score_1:score1,new_score_2:score2,reason:String(body.reason||"Administrator result review").slice(0,1000)
        });
        if(ae)throw ae;
      }
      const {error:me}=await admin.from("matches").update({
        score_1:score1,score_2:score2,status:"confirmed",confirmed_at:new Date().toISOString(),
        winner_player_id:winnerId,winner_player_id_archived:winnerArchivedId,is_surrender:body.is_surrender===true,
        next_fixture_due_at:match.next_fixture_due_at||new Date(Date.now()+12*3600000).toISOString()
      }).eq("id",match.id);
      if(me)throw me;
      const {error:re}=await admin.from("match_reports").update({status:"approved",reviewed_by:user.id,reviewed_at:new Date().toISOString()}).eq("id",reportId);
      if(re)throw re;
      await writeAudit(admin,user.id,decision==="edit"?"edit_match_result":"approve_match_result","match",match.id,{report_id:reportId,score_1:score1,score_2:score2,reason:String(body.reason||"")});
      await notifyPlayers(admin,[match.player_1,match.player_2],"match_result_confirmed","Match result confirmed",`The verified result is ${score1}–${score2}. Your tournament statistics and group table have been updated.`,"/tournament/fixtures.html",match.id);
      await advanceBracket(admin,match.tournament_id);
      return jsonResponse({success:true,score_1:score1,score_2:score2,winner_player_id:winnerId},200,origin);
    }

    if (action === "resolve_fixture") {
      const matchId=String(body.match_id||"");
      const {data:match,error:matchError}=await admin.from("matches").select("*").eq("id",matchId).maybeSingle();
      if(matchError)throw matchError;if(!match)return corsError("Fixture not found.",404,origin);
      const score1=Number(body.score_1),score2=Number(body.score_2);
      if(!Number.isInteger(score1)||!Number.isInteger(score2)||score1<0||score2<0||score1>99||score2>99)return corsError("Enter valid non-negative scores.",400,origin);
      const effectivePlayer1=match.player_1||match.player_1_archived_id,effectivePlayer2=match.player_2||match.player_2_archived_id;
      let winnerId:string|null=null,winnerArchivedId:string|null=null;
      if(score1>score2){if(match.player_1)winnerId=match.player_1;else winnerArchivedId=match.player_1_archived_id;}
      else if(score2>score1){if(match.player_2)winnerId=match.player_2;else winnerArchivedId=match.player_2_archived_id;}
      else {
        const supplied=String(body.winner_player_id||"");
        if(supplied!==effectivePlayer1&&supplied!==effectivePlayer2)return corsError("A tied score requires the player who won after extra time and penalties.",400,origin);
        if(supplied===match.player_1||supplied===match.player_2)winnerId=supplied;else winnerArchivedId=supplied;
      }
      const reason=String(body.reason||"Administrator fixture decision").slice(0,1000);
      const {error:ae}=await admin.from("match_result_audit").insert({
        match_id:match.id,admin_user_id:user.id,old_score_1:match.score_1,old_score_2:match.score_2,
        new_score_1:score1,new_score_2:score2,reason
      });if(ae)throw ae;
      const {error:me}=await admin.from("matches").update({
        score_1:score1,score_2:score2,status:body.cancelled===true?"cancelled":"confirmed",
        confirmed_at:new Date().toISOString(),winner_player_id:winnerId,winner_player_id_archived:winnerArchivedId,
        is_surrender:body.is_surrender===true,
        no_show_resolution:body.no_show_resolution||"admin_decision",
        next_fixture_due_at:new Date(Date.now()+12*3600000).toISOString()
      }).eq("id",match.id);if(me)throw me;
      await admin.from("match_reports").update({status:"rejected",reviewed_by:user.id,reviewed_at:new Date().toISOString()}).eq("match_id",match.id).eq("status","pending");
      await writeAudit(admin,user.id,"resolve_fixture","match",match.id,{score_1:score1,score_2:score2,reason,no_show_resolution:body.no_show_resolution||null});
      await notifyPlayers(admin,[match.player_1,match.player_2],"fixture_resolved","Fixture decision recorded",`The administrator recorded the fixture decision: ${score1}–${score2}.`,"/tournament/fixtures.html",match.id);
      return jsonResponse({success:true},200,origin);
    }

    if (action === "publish_next_fixture") {
      const {data:tournament,error:te}=await admin.from("tournaments").select("id,scheduled_start_at").in("status",["registration_closed","in_progress"]).order("created_at").limit(1).maybeSingle();
      if(te)throw te;if(!tournament)return corsError("There is no drawn tournament ready for fixtures.",409,origin);
      if(!tournament.scheduled_start_at)return corsError("Set the tournament start date before publishing the first fixture.",409,origin);
      if(new Date(tournament.scheduled_start_at).getTime()>Date.now())return corsError("The scheduled tournament start time has not arrived yet.",409,origin);
      const {data:pending,error:pe}=await admin.from("matches").select("id").eq("tournament_id",tournament.id).eq("status","reported").limit(1);
      if(pe)throw pe;if(pending?.length)return corsError("Review the submitted screenshot before publishing another fixture.",409,origin);
      const {data:active,error:activeError}=await admin.from("matches").select("id").eq("tournament_id",tournament.id).eq("status","scheduled").not("preparation_started_at","is",null).limit(1);
      if(activeError)throw activeError;if(active?.length)return corsError("The currently published fixture must be completed or resolved before another is published.",409,origin);
      const {data:due,error:de}=await admin.from("matches").select("next_fixture_due_at").eq("tournament_id",tournament.id).not("next_fixture_due_at","is",null).order("next_fixture_due_at",{ascending:false}).limit(1).maybeSingle();
      if(de)throw de;if(due?.next_fixture_due_at&&new Date(due.next_fixture_due_at).getTime()>Date.now())return corsError("The 12-hour waiting period has not finished yet.",409,origin);
      const {data:next,error:ne}=await admin.from("matches").select("*").eq("tournament_id",tournament.id).eq("status","scheduled").is("preparation_started_at",null).order("created_at").limit(1).maybeSingle();
      if(ne)throw ne;if(!next)return corsError("There are no unpublished fixtures remaining.",404,origin);
      const now=new Date(),deadline=new Date(now.getTime()+36*3600000);
      const {data:teams,error:teamError}=await admin.from("arena_player_directory").select("id,base_team_name").in("id",[next.player_1,next.player_2]);
      if(teamError)throw teamError;
      const teamMap=Object.fromEntries((teams||[]).map((p:any)=>[p.id,p.base_team_name]));
      const {data:published,error:ue}=await admin.from("matches").update({
        scheduled_at:now.toISOString(),preparation_started_at:now.toISOString(),result_deadline_at:deadline.toISOString(),
        player_1_base_team_snapshot:next.player_1_base_team_snapshot||teamMap[next.player_1]||null,
        player_2_base_team_snapshot:next.player_2_base_team_snapshot||teamMap[next.player_2]||null
      }).eq("id",next.id).eq("status","scheduled").is("preparation_started_at",null).select("*").maybeSingle();
      if(ue)throw ue;if(!published)return corsError("Another scheduler action already published this fixture. Refresh and try again.",409,origin);
      await admin.from("tournaments").update({status:"in_progress"}).eq("id",tournament.id);
      await notifyPlayers(admin,[next.player_1,next.player_2],"fixture_published","Your next Arena fixture is ready","Your 12-hour preparation period has started. Contact your opponent using the Instagram links on the fixture page.","/tournament/fixtures.html",next.id);
      await sendFixtureEmail(admin,[next.player_1,next.player_2],published);
      await writeAudit(admin,user.id,"publish_fixture","match",next.id,{preparation_started_at:now.toISOString(),result_deadline_at:deadline.toISOString()});
      return jsonResponse({success:true,fixture:published},200,origin);
    }

    if (action === "pin_post") {
      const postId=String(body.post_id||""),pinned=body.pinned===true;
      const {error}=await admin.from("community_posts").update({is_pinned:pinned,pinned_at:pinned?new Date().toISOString():null,pinned_by:pinned?user.id:null}).eq("id",postId);
      if(error)throw error;
      await writeAudit(admin,user.id,pinned?"pin_community_post":"unpin_community_post","community_post",postId);
      return jsonResponse({success:true},200,origin);
    }

    if (action === "moderation_decision") {
      const reportId=String(body.report_id||""),decision=String(body.decision||"");
      const {data:report,error:re}=await admin.from("moderation_reports").select("*").eq("id",reportId).maybeSingle();
      if(re)throw re;if(!report)return corsError("Moderation report not found.",404,origin);
      if(decision==="dismiss"){
        const {error}=await admin.from("moderation_reports").update({ai_status:"dismissed",admin_decision:"dismissed",reviewed_by:user.id,reviewed_at:new Date().toISOString()}).eq("id",reportId);
        if(error)throw error;
      }else if(["warn","ban","delete_content"].includes(decision)){
        if(decision==="delete_content"){
          const table=report.content_type==="post"?"community_posts":report.content_type==="reply"?"community_replies":"community_polls";
          const {error}=await admin.from(table).delete().eq("id",report.content_id);if(error)throw error;
        }else{
          const {data:target,error}=await admin.from(report.content_type==="post"?"community_posts":report.content_type==="reply"?"community_replies":"community_polls").select(report.content_type==="poll"?"created_by":"author_id").eq("id",report.content_id).maybeSingle();
          if(error)throw error;
          const targetId=target?.author_id||target?.created_by;
          if(!targetId)return corsError("The content author could not be found.",404,origin);
          if(decision==="warn"){
            const {data:player,error:playerError}=await admin.from("players").select("warning_count").eq("id",targetId).single();if(playerError)throw playerError;
            await admin.from("players").update({warning_count:(player.warning_count||0)+1}).eq("id",targetId);
            await notifyPlayers(admin,[targetId],"community_warning","Arena community warning","A community moderator has issued a warning about content that did not follow the Arena rules.","/tournament/hub.html",report.content_id);
          }else{
            const {error:banError}=await admin.from("players").update({is_banned:true,banned_at:new Date().toISOString(),ban_reason:String(body.reason||"Community rules violation").slice(0,500),status:"disqualified"}).eq("id",targetId);
            await admin.auth.admin.updateUserById(targetId,{ban_duration:"876000h"});
            if(banError)throw banError;
            await notifyPlayers(admin,[targetId],"account_banned","Arena account restricted","Your Arena account has been restricted by an administrator. Contact the organiser if you believe this is a mistake.","/tournament/",report.content_id);
          }
        }
        const {error}=await admin.from("moderation_reports").update({ai_status:"actioned",admin_decision:decision,reviewed_by:user.id,reviewed_at:new Date().toISOString()}).eq("id",reportId);
        if(error)throw error;
      }else return corsError("Choose dismiss, warn, ban or delete_content.",400,origin);
      await writeAudit(admin,user.id,"moderation_"+decision,"moderation_report",reportId,{content_type:report.content_type,content_id:report.content_id});
      return jsonResponse({success:true},200,origin);
    }

    if (action === "player_action") {
      const targetId=String(body.player_id||""),decision=String(body.decision||"");
      if(!targetId||!["warn","ban","delete"].includes(decision))return corsError("Choose a player and a valid action.",400,origin);
      const {data:target,error:targetError}=await admin.from("players").select("id,display_name,warning_count").eq("id",targetId).maybeSingle();
      if(targetError)throw targetError;if(!target)return corsError("Player not found.",404,origin);
      if(decision==="delete"&&roleRow.role!=="owner")return corsError("Only the Arena owner can delete player accounts.",403,origin);
      if(decision==="delete"&&String(body.confirm_display_name||"")!==target.display_name)return corsError("Type the exact player name to confirm account deletion.",400,origin);
      const {data:targetAdmin,error:targetAdminError}=await admin.from("tournament_admins").select("role").eq("user_id",targetId).maybeSingle();
      if(targetAdminError)throw targetAdminError;if(targetAdmin)return corsError("Administrator accounts are protected from player actions.",403,origin);
      if(decision==="warn"){
        const {error}=await admin.from("players").update({warning_count:(target.warning_count||0)+1}).eq("id",targetId);if(error)throw error;
        await notifyPlayers(admin,[targetId],"arena_warning","Reevyexe Arena warning",String(body.reason||"Please review the Arena rules."),"/tournament/rules.html",targetId);
      }else if(decision==="ban"){
        const {error}=await admin.from("players").update({is_banned:true,banned_at:new Date().toISOString(),ban_reason:String(body.reason||"Administrator decision").slice(0,500),status:"disqualified"}).eq("id",targetId);if(error)throw error;
        const {error:authBanError}=await admin.auth.admin.updateUserById(targetId,{ban_duration:"876000h"});if(authBanError)throw authBanError;
      }else{
        const {error}=await admin.auth.admin.deleteUser(targetId);if(error)throw error;
      }
      await writeAudit(admin,user.id,"player_"+decision,"player",targetId,{reason:String(body.reason||"")});
      return jsonResponse({success:true,decision},200,origin);
    }

    if (action === "publish_announcement" || action === "publish_newsletter") {
      const title=String(body.title||"").trim(),content=String(body.body||"").trim();
      if(title.length<3||content.length<1)return corsError("A title and body are required.",400,origin);
      const table=action==="publish_announcement"?"official_announcements":"arena_newsletters";
      const {data:item,error}=await admin.from(table).insert({author_id:user.id,title,body:content,published_at:body.publish===false?null:new Date().toISOString()}).select("*").single();
      if(error)throw error;
      await writeAudit(admin,action,table,item.id,{title,published:body.publish!==false});
      return jsonResponse({success:true,item},201,origin);
    }

    if (action === "create_official_poll") {
      const question=String(body.question||"").trim(),options=Array.isArray(body.options)?body.options.map((x:unknown)=>String(x).trim()).filter(Boolean):[];
      if(question.length<5||options.length<2||options.length>5)return corsError("Enter a question and between 2 and 5 options.",400,origin);
      const {data:poll,error}=await admin.from("community_polls").insert({
        created_by:user.id,question,is_official:true,is_closed:false,published_at:body.publish===false?null:new Date().toISOString()
      }).select("*").single();
      if(error)throw error;
      const {error:optionError}=await admin.from("community_poll_options").insert(options.map((option_text:string,sort_order:number)=>({poll_id:poll.id,option_text,sort_order})));
      if(optionError)throw optionError;
      await writeAudit(admin,"create_official_poll","community_poll",poll.id,{question});
      return jsonResponse({success:true,poll},201,origin);
    }

    if (action === "resolve_inbox") {
      const inboxId=String(body.inbox_id||""),status=String(body.status||"resolved");
      if(!["resolved","dismissed","in_review"].includes(status))return corsError("Invalid inbox status.",400,origin);
      const {error}=await admin.from("admin_inbox").update({status,resolved_at:status==="resolved"||status==="dismissed"?new Date().toISOString():null,resolved_by:user.id}).eq("id",inboxId);
      if(error)throw error;
      await writeAudit(admin,"resolve_admin_inbox","admin_inbox",inboxId,{status});
      return jsonResponse({success:true},200,origin);
    }

    if (action === "set_tournament_start") {
      const tournamentId=String(body.tournament_id||""),startAt=String(body.scheduled_start_at||"");
      const date=new Date(startAt);
      if(!tournamentId||!Number.isFinite(date.getTime()))return corsError("Choose a valid tournament start date and time.",400,origin);
      const {error}=await admin.from("tournaments").update({scheduled_start_at:date.toISOString(),starts_on:date.toISOString().slice(0,10),timezone:"Africa/Algiers"}).eq("id",tournamentId);
      if(error)throw error;
      await writeAudit(admin,user.id,"set_tournament_start","tournament",tournamentId,{scheduled_start_at:date.toISOString()});
      return jsonResponse({success:true,scheduled_start_at:date.toISOString()},200,origin);
    }

    return corsError("Unknown administrator action.",400,origin);
  } catch (error) {
    const message=safeError(error);
    const status=message.includes("Rate limit")?429:message.includes("Authentication")||message.includes("session")||message.includes("Verify")?401:400;
    return corsError(message,status,origin);
  }
});
