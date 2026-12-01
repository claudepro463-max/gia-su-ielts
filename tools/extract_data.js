// Trích dữ liệu học tập từ luyen-ielts.html sang assets/data/content.json
const fs=require('fs');
const src=fs.readFileSync(process.argv[2],'utf8');
const js=src.match(/<script data-own>([\s\S]*?)<\/script>/)[1];
const a=js.indexOf('/* ================= DATA: SPEAKING');
const b=js.indexOf('/* ================= band, tabs');
const body=js.slice(a,b);
const fn=new Function(body+';return {P1T,P2,W1,W2,TY,TIP1,TIP2,TP,WORDS,CAT,EX};');
const d=fn();
const tip=s=>{const m=s.match(/^<b>(.*?)<\/b>\s*(.*)$/);return m?{b:m[1],t:m[2]}:{b:'',t:s.replace(/<[^>]+>/g,'')}};
const out={
 version:1,
 speaking:{part1:d.P1T.map(([topic,src,questions])=>({topic,src,questions})),part2:d.P2.map(c=>({src:c.m,title:c.t,bullets:c.b,part3:c.p3}))},
 writing:{task1:d.W1.map(t=>({src:t.m,kind:t.n,prompt:t.t,charts:t.ch})),task2:d.W2.map(t=>({src:t.m,type:t.k,prompt:t.t})),types:d.TY,
   tips1:Object.fromEntries(Object.entries(d.TIP1).map(([k,v])=>[k,v.map(tip)])),tips2:Object.fromEntries(Object.entries(d.TIP2).map(([k,v])=>[k,v.map(tip)]))},
 vocabulary:{topics:d.TP.map(([id,name])=>({id,name})),words:d.WORDS.map(w=>({word:w.w,ipa:w.i,meaning:w.m,example:w.e,level:w.l,topic:w.tp}))},
 exercises:{categories:d.CAT.map(([id,name])=>({id,name})),items:d.EX.map((e,i)=>Object.assign({id:i},e))}
};
fs.writeFileSync(process.argv[3],JSON.stringify(out,null,1));
const c=out;
console.log('P1 topics',c.speaking.part1.length,'P1 q',c.speaking.part1.reduce((s,t)=>s+t.questions.length,0),'P2',c.speaking.part2.length,'P3',c.speaking.part2.reduce((s,t)=>s+t.part3.length,0));
console.log('W1',c.writing.task1.length,'W2',c.writing.task2.length,'words',c.vocabulary.words.length,'ex',c.exercises.items.length);
const types={};c.exercises.items.forEach(e=>types[e.t]=(types[e.t]||0)+1);console.log(types);
