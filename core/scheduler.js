import e from"wx";import{scheduleCard as t,isDue as n}from"../core/fsrs.js";import{fingerprint as r}from"../core/text.js";import{CARDS as i}from"../data/cards.js";import{STORAGE_KEY as a,CUSTOM_CARDS_KEY as o,EVICTED_IDS_KEY as s,CONTENT_OVERRIDES_KEY as c,MAX_CARDS as l}from"../config/config.js";function rd(k){try{let r=e.getStorageSync(k);if(typeof r==`string`&&r){try{r=JSON.parse(r)}catch{return null}}if(r&&typeof r==`object`)return r}catch{}return null}
function u(t,n){var r=rd(t);if(r)return r;var b=rd(t+`_bak`);if(b)return b;return n}function d(t,n){try{e.setStorageSync(t,n)}catch{}try{e.setStorageSync(t+`_bak`,JSON.stringify(n))}catch{}if(!rd(t)&&!rd(t+`_bak`)){try{e.setStorageSync(t,JSON.stringify(n))}catch{}}}export function rebuildFromHistory(){var h=rd(`shanji_history`)||rd(`shanji_history_bak`);if(!Array.isArray(h)||!h.length)return null;var st={};h.slice().sort(function(x,y){return x.at-y.at}).forEach(function(ev){if(ev&&ev.cardId&&ev.rating)st[ev.cardId]=t(st[ev.cardId]||null,ev.rating,ev.at,{examMode:!!ev.exam})});return Object.keys(st).length?st:null}
export function loadState(){var e=u(a,null);if(!e||typeof e!=`object`||!Object.keys(e).length){var rb=rebuildFromHistory();if(rb){d(a,rb);return rb}if(e&&typeof e==`object`)return e;return e={},d(a,e),e}var t=!1;for(var n in e)e[n]&&e[n].lastRating===`easy`&&(e[n].lastRating=`good`,t=!0);return t&&d(a,e),e}export function saveState(e){d(a,e)}function m(){return u(o,[])}function h(e){d(o,e)}function g(){var e=u(s,[]);return Array.isArray(e)?e:[]}function _(e){d(s,e)}function v(){return u(c,{})}function y(e){d(c,e)}function b(e,t){var n=t[e.id];n&&(n.front!=null&&(e.front=n.front),n.back!=null&&(e.back=n.back),n.trap!=null&&(e.trap=n.trap),n.tags!=null&&(e.tags=n.tags),n.category!=null&&(e.category=n.category),n.deckName!=null&&(e.deckName=n.deckName))}export function getAllCards(){for(var e=g(),t={},n=0;n<e.length;n++)t[e[n]]=!0;for(var a=v(),o=loadState(),s=[],c=0;c<i.length;c++)if(!t[i[c].id]){var l=Object.assign({},i[c]);b(l,a),l.source=`builtin`,s.push(l)}for(var u=m(),d=0;d<u.length;d++)if(!t[u[d].id]){var _=Object.assign({},u[d]);_.source=`custom`,s.push(_)}for(var x={},S={},C=0;C<s.length;C++){var w=r(s[C]);if(x[w]===void 0)x[w]=C;else{var T=s[x[w]],E=s[C],D=o[T.id],O=o[E.id];if(O&&(D?(O.lastReview>D.lastReview&&(o[T.id]=O),delete o[E.id]):(o[T.id]=O,delete o[E.id])),E.source===`custom`){var k=m();k=k.filter(function(e){return e.id!==E.id}),h(k)}var A=a[E.id];A&&(a[T.id]||(a[T.id]=A),delete a[E.id],y(a)),S[C]=!0}}for(var j=[],M=0;M<s.length;M++)S[M]||j.push(s[M]);return saveState(o),j}export function getDueCards(e){for(var t=loadState(),r=getAllCards(),i=[],a=0;a<r.length;a++){var o=t[r[a].id];n(o,e)&&i.push(r[a].id)}return i.sort(function(e,n){return(t[e]?t[e].nextReview:0)-(t[n]?t[n].nextReview:0)}),i}export function getExamCards(){for(var e=getAllCards(),t=[],n=0;n<e.length;n++)t.push(e[n].id);return t}export function getCard(e){for(var t=getAllCards(),n=0;n<t.length;n++)if(t[n].id===e)return t[n];return null}export function gradeAndUpdate(e,n,r){var i=loadState(),a=i[e]||null,o=t(a,n,Date.now(),{examMode:!!r});return i[e]=o,saveState(i),{state:o,scheduledDays:o.scheduledDays,hint:o.hint,prevProgress:a}}export function getTodayStats(e){var t=getAllCards(),n=loadState(),r=getDueCards(e),i=new Date(e);i.setHours(0,0,0,0);for(var a=i.getTime(),o=0,s=0;s<t.length;s++){var c=n[t[s].id];c&&c.lastReview>=a&&c.reps>0&&o++}return{dueCount:r.length,reviewedToday:o,totalToday:o+r.length}}function D(e,t){if(e.length<=l)return[];for(var n=[],r=e.length-l,i=[],a=0;a<e.length;a++){var o=e[a],s=t[o.id],c=!1,u=99,d=0;s&&s.lastRating?s.lastRating===`again`||s.lastRating===`hard`?c=!0:s.lastRating===`good`&&(u=1,d=s.nextReview||0):(u=o.source===`custom`?2:3,d=0),c||i.push({id:o.id,card:o,priority:u,sortKey:d,source:o.source,index:a})}i.sort(function(e,t){return e.priority===t.priority?e.priority===1?t.sortKey-e.sortKey:t.index-e.index:e.priority-t.priority});for(var f=m(),p=g(),b=v(),x=0;x<i.length&&n.length<r;x++){var S=i[x].id,C=i[x].source;delete t[S],C===`custom`&&(f=f.filter(function(e){return e.id!==S})),b[S]&&delete b[S],C===`builtin`&&p.push(S),n.push(S);for(var w=-1,T=0;T<e.length;T++)if(e[T].id===S){w=T;break}w>=0&&e.splice(w,1)}return h(f),_(p),y(b),n}function O(){return`custom-`+Date.now()+`-`+Math.floor(Math.random()*1e4)}export function importCards(e){if(!Array.isArray(e)||e.length===0)return{added:0,updated:0,skipped:0,evicted:0,total:getAllCards().length};for(var t=loadState(),n=m(),i=v(),a=getAllCards(),o={},s=0;s<a.length;s++){var c=r(a[s]);if(!o[c]){var l=-1;if(a[s].source===`custom`){for(var u=0;u<n.length;u++)if(n[u].id===a[s].id){l=u;break}}o[c]={id:a[s].id,source:a[s].source,customIdx:l,card:a[s]}}}for(var d=0,b=0,S=0,C={},w=0;w<e.length;w++){var T=e[w];if(T){var E=T.front==null?T.question==null?``:T.question:T.front,k=T.back==null?T.answer==null?``:T.answer:T.back;if(!E||!k){S++;continue}var A=T.trap==null?``:T.trap,j=T.tags||[],M=T.category||`imported`,N=T.deckName||``,c=r({front:E,back:k});if(C[c]){S++;continue}C[c]=!0;var P=o[c];if(P){var F=P.id;if(P.source===`custom`&&P.customIdx>=0){var I=n[P.customIdx];I.front=E,I.back=k,A&&(I.trap=A),j&&j.length&&(I.tags=j),M&&(I.category=M),N&&(I.deckName=N)}else i[F]={front:E,back:k,trap:A,tags:j,category:M,deckName:N};b++}else{for(var L=T.id||O(),R=!1,z=0;z<a.length;z++)if(a[z].id===L){R=!0;break}R&&(L=O());var B={id:L,front:E,back:k,trap:A,tags:j,category:M,deckName:N,source:`custom`};n.push(B),a.push(B),o[c]={id:L,source:`custom`,customIdx:n.length-1,card:B},d++;for(var V=g(),H=-1,U=0;U<V.length;U++)if(V[U]===L){H=U;break}H>=0&&(V.splice(H,1),_(V))}}}y(i);var W=D(a,t);return h(n),saveState(t),{added:d,updated:b,skipped:S,evicted:W.length,total:a.length}}
// --- 差异化招牌：考前盲抽冲刺（弱卡优先微队列）+ 卡壳急救封顶 ---
export function weakScore(progress) {
  if (!progress) return 0;
  var s = (progress.lapses || 0) * 3;
  if (progress.lastRating === 'again') s += 2;
  else if (progress.lastRating === 'hard') s += 1;
  if (typeof progress.difficulty === 'number') s += progress.difficulty / 5;
  if (typeof progress.stability === 'number' && progress.stability > 0 && progress.stability < 3) s += 1;
  return s;
}
export function getWeakCards(limit) {
  var n = (typeof limit === 'number' && limit > 0) ? Math.floor(limit) : 10;
  var state = loadState();
  var cards = getAllCards();
  var scored = cards.map(function (c, i) {
    return { id: c.id, score: weakScore(state[c.id]), idx: i, due: state[c.id] ? (state[c.id].nextReview || 0) : 0 };
  });
  scored.sort(function (a, b) { return b.score - a.score || a.due - b.due || a.idx - b.idx; });
  return scored.slice(0, n).map(function (x) { return x.id; });
}
// 用过卡壳急救提示后评级封顶 hard（again 不受影响），防看提示刷 good
export function capRatingAfterHint(rating, hintUsed) {
  if (hintUsed && rating === 'good') return 'hard';
  return rating;
}

// 撤回恢复：走 loadState/saveState（兼容字符串存储），绝不手写空对象清进度
export function restoreProgress(cardId, prevProgress) {
  var state = loadState();
  if (prevProgress) state[cardId] = prevProgress;
  else delete state[cardId];
  saveState(state);
  return state;
}
