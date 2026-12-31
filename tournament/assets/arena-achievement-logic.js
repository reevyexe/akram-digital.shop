(function(root){
function buildAchievementHistory({official=[],friendly=[],userId}) {
  const history=official.map(m=>({
    ...m,kind:"official",at:m.confirmed_at||m.created_at,
    won:m.winner_player_id===userId||m.winner_player_id_archived===userId,
    draw:m.winner_player_id==null&&m.winner_player_id_archived==null&&m.score_1!=null&&m.score_2!=null&&Number(m.score_1)===Number(m.score_2),
    opponent:(m.player_1===userId||m.player_1_archived_id===userId)
      ?(m.player_2||m.player_2_archived_id):(m.player_1||m.player_1_archived_id)
  }));
  for(const m of friendly) history.push({
    ...m,kind:"friendly",at:m.confirmed_at||m.created_at,
    won:m.player_1===userId?Number(m.score_1)>Number(m.score_2):Number(m.score_2)>Number(m.score_1),
    draw:m.score_1!=null&&m.score_2!=null&&Number(m.score_1)===Number(m.score_2),
    opponent:m.player_1===userId?m.player_2:m.player_1
  });
  return history.sort((a,b)=>new Date(a.at)-new Date(b.at)
    ||String(a.kind).localeCompare(String(b.kind))||String(a.id).localeCompare(String(b.id)));
}

function calculateAchievementMetrics(all,userId,player={}) {
  const wins=all.filter(m=>m.won).length;
  const draws=all.filter(m=>m.draw).length;
  const losses=all.length-wins-draws;
  const friendlies=all.filter(m=>m.kind==="friendly");
  const friendlyWins=friendlies.filter(m=>m.won).length;
  const days=new Set(all.map(m=>new Date(m.at).toLocaleDateString("en-CA",{timeZone:"Africa/Algiers"}))).size;
  let unbeaten=0,streak=0;
  for(let i=all.length-1;i>=0;i--){if(!all[i].won&&!all[i].draw)break;unbeaten++}
  for(let i=all.length-1;i>=0&&all[i].won;i--)streak++;
  const repeatCounts={},friendlyRivalCounts={};
  for(const m of all)if(m.opponent){repeatCounts[m.opponent]=(repeatCounts[m.opponent]||0)+1;if(m.kind==="friendly")friendlyRivalCounts[m.opponent]=(friendlyRivalCounts[m.opponent]||0)+1}
  const repeatOpponentCount=Math.max(0,...Object.values(repeatCounts));
  const rivalry=Math.max(0,...Object.values(friendlyRivalCounts));
  const distinctRivals=Object.keys(repeatCounts).length;
  return {wins,draws,losses,friendlies,friendlyWins,days,unbeaten,streak,repeatOpponentCount,rivalry,distinctRivals,
    accountDays:Math.floor((Date.now()-new Date(player.created_at||Date.now()).getTime())/86400000)};
}

root.ArenaAchievementLogic={buildAchievementHistory,calculateAchievementMetrics};
})(typeof window!=="undefined"?window:globalThis);
