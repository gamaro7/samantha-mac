{
const wait=ms=>new Promise(go=>setTimeout(go,ms));
const typed=(text,f)=>text.slice(0,Math.round(text.length*Math.min(1,Math.max(0,f))));
const drop=e=>{e.classList.remove('drop');void e.offsetWidth;e.classList.add('drop')};
const press=async e=>{e.classList.add('press');await wait(180);e.classList.remove('press')};
const whenSeen=(el,play)=>{let playing=false;
 new IntersectionObserver(([e])=>{if(e.isIntersecting&&!playing&&!still.matches){playing=true;play(el).finally(()=>playing=false)}},{threshold:.6}).observe(el)};

const story=$('.story'),desk=story.querySelector('.desk'),field=story.querySelector('.where>span'),search=story.querySelector('.srch em');
const said=story.querySelector('.said'),loupe=story.querySelector('.loupe'),ask=story.querySelector('.desk>.pill'),trains=story.querySelector('.trains'),blanks=[...story.querySelectorAll('.fake')];
const ASK=()=>`${P[who].w}, find me a train from Rome to Florence on Friday`,QUERY='Rome to Florence, Friday',REPLY='The 9:15 is the cheapest, 19 euros. Shall I book it?',ANSWER='Yes, book it';
const STEPS=[[0,'asleep'],[.05,'listening'],[.25,'thinking'],[.33,'acting','field'],[.52,'acting','search'],[.6,'acting','results'],[.7,'speaking','results'],[.86,'click','results']];
loupe.innerHTML=enlarged('asleep');
ask.innerHTML=row('Press “Book” on trains.example.com?<small>A spoken yes isn’t enough for this</small>')+more('','Don’t','Book');
ask.querySelector('canvas').dataset.l=S.click.f;
let shown='';
const show=()=>{const box=story.getBoundingClientRect(),p=Math.min(1,Math.max(0,-box.top/(box.height-innerHeight)));
 const i=STEPS.findLastIndex(([from])=>p>=from),[from,k,place='']=STEPS[i],f=(p-from)/((STEPS[i+1]?.[0]??1)-from);
 const words=k==='listening'?typed(ASK(),f*1.4):k==='click'?ANSWER:'';
 const query=place==='field'?typed(QUERY,f*1.4):i>3?QUERY:'',reply=k==='speaking'?typed(REPLY,f*1.5):'';
 const now=[k,place,words,query,reply,f>.5].join('|');if(now===shown)return;shown=now;
 desk.dataset.s=k;
 desk.querySelectorAll('canvas[data-bar]').forEach(c=>c.dataset.bar=k);
 loupe.querySelector('span').textContent=S[k].l;
 field.innerHTML=(query?esc(query):'<i class="hint">From, to, when</i>')+(place==='field'&&query.length<QUERY.length?'<i class="caret"></i>':'');
 search.classList.toggle('press',place==='search'&&f>.5);
 trains.hidden=place!=='results';blanks.forEach(e=>e.hidden=place==='results');
 if(ask.hidden&&k==='click')drop(ask);
 ask.hidden=k!=='click';
 said.innerHTML=words?`<b>You</b>“${esc(words)}”`:reply?`<b>${P[who].n}</b>“${esc(reply)}”`:'';
};
let queued=false;
addEventListener('scroll',()=>{if(!queued){queued=true;requestAnimationFrame(()=>{queued=false;show()})}},{passive:true});
const stage=story.querySelector('.stage');
const fit=()=>{stage.style.zoom='';const kept=said.innerHTML;said.innerHTML=`<b>You</b>“${esc(ASK())}”`;stage.style.zoom=Math.min(1,(innerHeight-24)/stage.offsetHeight);said.innerHTML=kept};
addEventListener('resize',()=>{fit();show()});fit();show();

whenSeen($('[data-scene^="type|"]'),async el=>{const pill=el.querySelector('.pill'),input=el.querySelector('input'),send=pill.querySelector('.b'),mic=el.querySelector('.mic canvas');
 drop(pill);await wait(700);
 for(const c of 'What’s on my calendar tomorrow?'){input.value+=c;input.scrollLeft=input.scrollWidth;await wait(55)}
 send.disabled=false;await wait(350);await press(send);
 pill.style.visibility='hidden';mic.dataset.bar='thinking';await wait(1300);mic.dataset.bar='speaking';await wait(2600);
 input.value='';send.disabled=true;pill.style.visibility='';mic.dataset.bar='type'});

const facing=$('.face .desk'),lines=[...facing.querySelectorAll('.her,.strip')],shownTime=facing.querySelector('time');
const POINTER='<svg class="pointer" viewBox="0 0 22 30"><path d="M2 2v22l6-6 4 9 4-2-4-9h8Z" fill="#111" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"/></svg>';
facing.insertAdjacentHTML('beforeend',POINTER);
const line=(form,words='')=>lines.forEach(e=>{e.querySelector('canvas').dataset.l=form;e.querySelector('p').innerHTML=words});
const later=minutes=>{shownTime.dataset.ahead=minutes;setClocks()};
const view=(name,ms)=>{facing.dataset.v=name;return wait(ms)};
const hear=async text=>{const words=text.split(' ');for(let i=1;i<=words.length;i++){const at=Math.max(0,i-2);line('listening',`${esc(words.slice(0,at).join(' '))} <span class="un">${esc(words.slice(at,i).join(' '))}</span>`);await wait(210)}
 line('listening',esc(text));await wait(600)};
const tell=async text=>{line('speaking',esc(text));await wait(900+text.length*46)};
if(still.matches){facing.dataset.v='work';line('speaking','Two meetings, then dinner with Amy')}else facing.dataset.v='desk';
whenSeen(facing,async el=>{const hand=el.querySelector('.pointer');
 line('thinking');later(0);await wait(1100);later(5);await wait(700);await view('her',2200);
 await hear('What’s on tomorrow?');line('thinking','Thinking');await wait(900);line('acting','Opening Calendar');await view('work',1500);
 await tell('Two meetings, then dinner with Amy');line('thinking');await view('her',1300);
 await hear('Play our film');line('acting','Pressing Full Screen');await view('film',2200);line('thinking');await wait(1500);
 await hear('Isn’t that moon lovely?');await tell('It is. Shh, this is the good part');line('thinking');await wait(1400);
 await view('her',900);await hear('Good night, '+P[who].n);await view('black',1900);
 await hand.animate([{opacity:1,transform:'translate(50cqw,34cqw)'},{opacity:1,transform:'translate(56cqw,28cqw)'}],{duration:450,easing:'ease-out',fill:'forwards'}).finished;
 await view('desk',2200);hand.getAnimations().forEach(a=>a.cancel());line('thinking');await view('her',900)});

const passing=$('.passing .desk'),notice=passing.querySelector('.pill'),bar=passing.querySelector('.mic canvas'),times=passing.querySelectorAll('.menubar time,.locked time'),plan=k=>passing.querySelector(`[data-plan=${k}]`);
const [sun,moon,gold,night]=['.sun','.moon','.gold','.night'].map(k=>passing.querySelector(k)),RISE=390,SET=1230,DAY=1440;
const near=(t,at,width)=>Math.max(0,1-Math.abs(t-at)/width);
let hour=0;
const goTo=t=>{hour=t;const now=t%DAY,isDay=now>=RISE&&now<=SET,f=isDay?(now-RISE)/(SET-RISE):((now-SET+DAY)%DAY)/(DAY-SET+RISE);
 const up=Math.sin(Math.PI*f),light=isDay?sun:moon;
 light.style.transform=`translate(${6+88*f}cqw,${(passing.clientHeight/passing.clientWidth)*(66-52*up)}cqw)`;sun.style.opacity=isDay?1:0;moon.style.opacity=isDay?0:Math.min(1,up*2);
 gold.style.opacity=Math.max(near(now,SET-40,190),near(now,RISE,120)*.8);night.style.opacity=isDay?Math.max(near(now,SET,70),near(now,RISE,70))*.55:.55+.35*up;
 times.forEach(e=>e.textContent=minuteOf(Math.round(now/5)*5))};
const pass=(to,ms)=>new Promise(go=>{const from=hour,start=performance.now(),run=at=>{const f=Math.min(1,(at-start)/ms),eased=f<.5?2*f*f:1-2*(1-f)**2;goTo(from+(to-from)*eased);f<1?requestAnimationFrame(run):go()};requestAnimationFrame(run)});
const drops=(form,html,isNew=true)=>{bar.dataset.bar=form;notice.innerHTML=html;const line=notice.querySelector('canvas');if(line)line.dataset.l=S[form].f;if(isNew&&html)drop(notice)};
const reminder=(what,at)=>row(`${what}<small>Reminder, ${minuteOf(at)}</small>`)+unhurried('','In 10 minutes','Done');
const planned=(...shown)=>{passing.querySelectorAll('[data-plan]').forEach(e=>e.classList.toggle('gone',!shown.includes(e.dataset.plan)));
 for(const[day,isNext]of[['Today',false],['Tomorrow',true]])passing.querySelector(`[data-day-of=${day}]`).classList.toggle('gone',!shown.some(k=>k.endsWith('next')===isNext))};
if(still.matches){goTo(1020);planned('amy','plants','day-next');drops('due',reminder('Call Amy',1020),false)}else{goTo(530);planned('day','plants');drops('asleep','')}
whenSeen(passing,async el=>{const said='Remind me at five to call Amy'.split(' ');
 await wait(700);for(let i=1;i<=said.length;i++){drops('listening',row(`${said.slice(0,i-1).join(' ')} <span class="un">${said[i-1]}</span>`),i===1);await wait(190)}
 await wait(500);drops('speaking',row(`Call Amy<small>Today at ${minuteOf(1020)}</small>`,b('Undo')),false);planned('day','amy','plants');await wait(2300);drops('asleep','');
 await pass(540,900);plan('day').setAttribute('aria-pressed',true);drops('acting',row('Opening Calendar'));await wait(1300);drops('speaking',row('Two meetings, then dinner with Amy'),false);await wait(2700);drops('asleep','');
 plan('day').removeAttribute('aria-pressed');planned('amy','plants','day-next');await wait(500);
 await pass(1020,4200);plan('amy').classList.add('now');drops('due',reminder('Call Amy',1020));await wait(2300);await press(notice.querySelector('.b.go'));drops('asleep','');
 plan('amy').classList.remove('now');planned('plants','day-next');await wait(700);
 await pass(EVENING-10,3600);el.classList.add('shut');await pass(EVENING,900);el.classList.add('told');await wait(3000);el.classList.remove('told');planned('day-next','plants-next');
 await pass(EVENING+20,700);el.classList.remove('shut');await wait(700);await pass(DAY+530,4200);await wait(300);planned('day','plants');goTo(530)});

const phone=$('.handset'),covered=$('.covered canvas');
const says=(form,words)=>{covered.dataset.l=phone.querySelector('canvas').dataset.l=form;phone.querySelector('.txt').textContent=words;[...phone.querySelectorAll('.tools span')].forEach((e,i)=>e.classList.toggle('on',i<2||form!=='listening'))};
const step=(name,at)=>{phone.dataset.v=name;phone.querySelector('.moved span').textContent=at};
whenSeen(phone,async()=>{step('ask','19:30');says('thinking','Thinking');await wait(1300);
 step('open','19:30');says('acting','Opening Calendar');await wait(1500);
 step('ring','19:30');says('acting','Dragging');await wait(1500);
 step('ring','20:00');await wait(1000);
 step('done','20:00');says('speaking','Done, dinner is at eight.');await wait(2600);says('listening','Listening');await wait(3200)});

const charge=$('[data-scene^="acting|"]');
charge.insertAdjacentHTML('beforeend',POINTER+'<span class="heard" hidden>“Continue”</span>');
whenSeen(charge,async el=>{const mic=el.querySelector('.mic canvas'),[acting,paused]=el.querySelectorAll('.glyphs>div'),hand=el.querySelector('.pointer'),heard=el.querySelector('.heard'),w=el.clientWidth,h=el.clientHeight;
 acting.classList.add('on');await wait(1000);
 await hand.animate([{opacity:0,transform:`translate(${w*.15}px,${h*.92}px)`},{opacity:1,transform:`translate(${w*.42}px,${h*.62}px)`}],{duration:900,easing:'ease-out',fill:'forwards'}).finished;
 mic.dataset.bar='paused';acting.classList.remove('on');paused.classList.add('on');await wait(1500);
 hand.animate([{opacity:1},{opacity:0}],{duration:300,fill:'forwards'});heard.hidden=false;await wait(1100);heard.hidden=true;
 mic.dataset.bar='acting';paused.classList.remove('on');acting.classList.add('on');await wait(1600);acting.classList.remove('on')});

const asking=$('.asking');
whenSeen(asking.parentElement,async el=>{const bars=[...el.querySelectorAll('.count i')];
 bars.forEach(i=>i.animate([{width:'100%'},{width:'30%'}],{duration:2600,fill:'forwards'}));
 await wait(2000);await press(asking.querySelector('.b.go'));asking.style.opacity=.35;await wait(1800);
 asking.style.opacity='';bars.forEach(i=>i.getAnimations().forEach(a=>a.cancel()))});

whenSeen($('.saids .screen'),async el=>{const hills=el.querySelector('.hills');
 for(const chip of el.querySelectorAll('span')){const scrolls=chip.textContent.includes('Scroll');chip.classList.add('on');
  if(scrolls)hills.animate([{transform:'none'},{transform:'translateY(-28px)'},{transform:'none'}],{duration:1500,easing:'ease-in-out'});
  await wait(scrolls?1500:650);chip.classList.remove('on')}});

const choices=$('.choices .body'),MODEL='qwen3.5:27b';
const pane=own=>ownModel(own)+clouds(),viaVenice=ownModel()+clouds({venice:r('Venice','Key saved on this Mac',inUse('Venice'))+modelRows(VENICES+meaning('Private','Uncensored'),picked('Automatic','Private','Uncensored'))});
const room=()=>{const shown=choices.innerHTML;choices.style.minHeight='';choices.style.minHeight=Math.max(...[pane(settingUp(MODEL,true)),viaVenice].map(tallest=>{choices.innerHTML=tallest;return choices.offsetHeight}))+'px';choices.innerHTML=shown};
addEventListener('resize',room);choices.innerHTML=pane();room();
whenSeen(choices,async el=>{await wait(900);await press(el.querySelector('.group>div:first-child .b'));
 el.innerHTML=pane(settingUp(MODEL));await wait(1600);await press(el.querySelector('.local .b.go'));
 el.innerHTML=pane(settingUp(MODEL,true));await wait(2200);
 el.innerHTML=pane(r('Your own model','At localhost:11434',inUse('Your own model'))+modelRows('Found on your server',pop(MODEL)));await wait(3800);el.innerHTML=viaVenice;await wait(4200);el.innerHTML=pane()});
}
