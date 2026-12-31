import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {runInNewContext} from "node:vm";
const logicContext={};
runInNewContext(readFileSync("tournament/assets/arena-achievement-logic.js","utf8"),logicContext);
const {buildAchievementHistory,calculateAchievementMetrics}=logicContext.ArenaAchievementLogic;

const page=readFileSync("tournament/achievements.html","utf8");
const smoke=readFileSync("scripts/arena-live-browser-smoke.mjs","utf8");
const definitions=[...page.matchAll(/\['([^']*)','([^']*)','([^']*)'(?:,(\d+))?\]/g)];
assert.ok(definitions.length>=80,`Expected at least 80 achievement definitions; found ${definitions.length}.`);
assert.deepEqual(definitions.filter(([, , , ,target])=>target===undefined),[],"Every achievement must have an explicit numeric unlock threshold.");
assert.match(page,/\['First Arrival','Register an Arena account','registered',1\]/);
assert.match(page,/\['Profile Complete','Complete your Arena profile','profile',1\]/);
assert.match(page,/profile:p\.display_name&&p\.club_id\?1:0/);
assert.match(page,/const comingLater=/,"Future badges must be excluded from the attainable completion denominator.");
assert.match(page,/const fetchAllPages=async makeQuery=>/,"Match history must be fetched across all API pages.");
assert.match(page,/\.range\(offset,offset\+pageSize-1\)/,"Match history pagination must continue until the result set is exhausted.");
assert.match(page,/\.order\('confirmed_at',\{ascending:false\}\)\s*\.order\('id',\{ascending:false\}\)/,"Paginated match history must have a deterministic newest-first database order.");
assert.match(page,/available badges unlocked/);
assert.match(page,/friendlyUnavailable\?/);
assert.match(page,/Coming later: verified Championship\/community records are not available yet/);
assert.equal((smoke.match(/"\/tournament\/achievements\.html"/g)||[]).length,2,
  "Achievements must appear exactly once in browser routes and once in consent-gated routes.");

const official=[
 {id:"a",player_1:"u",player_2:"v",winner_player_id:"u",score_1:2,score_2:0,created_at:"2026-01-01T10:00:00Z"},
 {id:"b",player_1:"u",player_2:"w",winner_player_id:null,score_1:1,score_2:1,created_at:"2026-01-02T10:00:00Z"},
 {id:"c",player_1:"archived-x",player_1_archived_id:"u",player_2:"z",winner_player_id_archived:"u",score_1:3,score_2:1,created_at:"2026-01-03T10:00:00Z"},
 {id:"d",player_1:"u",player_2:"v",winner_player_id:"v",score_1:0,score_2:1,created_at:"2026-01-04T10:00:00Z"}
];
const friendly=[
 {id:"f1",player_1:"u",player_2:"v",score_1:4,score_2:1,created_at:"2026-01-05T10:00:00Z"},
 {id:"f2",player_1:"u",player_2:"v",score_1:2,score_2:2,created_at:"2026-01-06T10:00:00Z"}
];
const history=buildAchievementHistory({official,friendly,userId:"u"});
const metrics=calculateAchievementMetrics(history,"u",{created_at:"2025-01-01T00:00:00Z"});
assert.equal(history.length,6,"Official and Friendly confirmed histories should both be included.");
assert.equal(history[2].won,true,"Archived player IDs must still identify the account winner.");
assert.equal(metrics.wins,3);
assert.equal(metrics.draws,2);
assert.equal(metrics.losses,1);
assert.equal(metrics.friendlies.length,2);
assert.equal(metrics.friendlyWins,1);
assert.equal(metrics.distinctRivals,3,"Distinct opponents must be counted once each.");
assert.equal(metrics.repeatOpponentCount,4,"Repeat opponent count must span both match types.");
assert.equal(metrics.rivalry,2,"Friendly rivalry counts must exclude official fixtures.");
assert.equal(metrics.unbeaten,2,"A loss breaks the current unbeaten run after the latest draw and win.");
assert.equal(metrics.streak,0,"A latest loss breaks the current winning streak.");

const ordered=buildAchievementHistory({official:[
 {id:"2",player_1:"u",player_2:"v",winner_player_id:"u",created_at:"2026-02-01T10:00:00Z"},
 {id:"1",player_1:"u",player_2:"v",winner_player_id:"u",created_at:"2026-02-01T10:00:00Z"}
],userId:"u"});
assert.deepEqual(ordered.map(m=>m.id),["1","2"],"Equal timestamps need deterministic ID ordering.");
const noScores=buildAchievementHistory({official:[{id:"x",player_1:"u",player_2:"v",winner_player_id:null,created_at:"2026-02-02T10:00:00Z"}],userId:"u"});
assert.equal(calculateAchievementMetrics(noScores,"u").draws,0,"Missing scores must not count as a draw.");
const empty=calculateAchievementMetrics([],"u");
assert.equal(empty.wins,0);
assert.equal(empty.draws,0);
assert.equal(empty.losses,0);
assert.equal(empty.unbeaten,0);
assert.equal(empty.streak,0);
assert.equal(empty.distinctRivals,0);
console.log(`Validated ${definitions.length} badge definitions and behavioral achievement-history cases.`);
