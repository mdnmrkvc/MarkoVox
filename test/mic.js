const fs=require('fs');const src=fs.readFileSync(process.argv[2]||'app/Shared/WebViewAudioRecorder.swift','utf8');
const js=src.match(/<script>([\s\S]*?)<\/script>/)[1];
async function run(name,deadOpens,lead){let msgs=[],opens=0,procs=[];
 const window={webkit:{messageHandlers:{audioBridge:{postMessage:m=>msgs.push(m)}}}};
 class Ctx{constructor(){this.state='running';this.sampleRate=48000;this.destination={}}resume(){this.state='running';return Promise.resolve()}suspend(){this.state='suspended'}close(){this.state='closed'}
  createMediaStreamSource(){return{connect(){},disconnect(){}}}createGain(){return{gain:{},connect(){},disconnect(){}}}createScriptProcessor(){const p={open:opens,connect(){},disconnect(){this.dead=1}};procs.push(p);return p}}
 window.AudioContext=Ctx;const navigator={mediaDevices:{getUserMedia:async()=>{opens++;return{getTracks:()=>[{stop(){}}]}}}};
 const btoa=s=>Buffer.from(s,'binary').toString('base64');
 new Function('window','navigator','btoa','setInterval','clearInterval',js)(window,navigator,btoa,()=>1,()=>{});
 window.__pfStart(1);let n=0;
 for(let t=0;t<120;t++){await new Promise(r=>setImmediate(r));const p=procs[procs.length-1];if(p&&p.onaudioprocess&&!p.dead){n++;const a=new Float32Array(2048);if(p.open>deadOpens&&n>lead)for(let i=0;i<2048;i++)a[i]=.01*Math.sin(i/5);p.onaudioprocess({inputBuffer:{getChannelData:()=>a}})}}
 const c={};msgs.forEach(m=>c[m.type+(m.name?':'+m.name:'')]=(c[m.type+(m.name?':'+m.name:'')]||0)+1);console.log(name,'opens',opens,JSON.stringify(c))}
(async()=>{await run('good mic',0,0);await run('slow start',0,8);await run('dead once',1,0);await run('dead twice',2,0);await run('always dead',99,0)})();
// Slow mics, like AirPods switching over: stopping or failing part-way must stay quiet or recover.
async function slow(name,{stopAt,fails=0,again,denied}){let msgs=[],opens=0,live=0,procs=[];
 const window={webkit:{messageHandlers:{audioBridge:{postMessage:m=>msgs.push(m)}}}},wait=ms=>new Promise(r=>setTimeout(r,ms));
 class Ctx{constructor(){this.state='suspended';this.sampleRate=24000;this.destination={}}async resume(){await wait(30);this.state='running'}suspend(){this.state='suspended'}close(){this.state='closed'}
  createMediaStreamSource(s){if(!s)throw new TypeError("Argument 1 ('mediaStream') to AudioContext.createMediaStreamSource must be an instance of MediaStream");return{connect(){},disconnect(){}}}
  createGain(){return{gain:{},connect(){},disconnect(){}}}createScriptProcessor(){const p={connect(){},disconnect(){this.dead=1}};procs.push(p);return p}}
 window.AudioContext=Ctx;const navigator={mediaDevices:{getUserMedia:async()=>{opens++;const n=opens;await wait(30);if(denied)throw Object.assign(new Error('no'),{name:'NotAllowedError'});if(n<=fails)throw Object.assign(new Error('route changed'),{name:'NotReadableError'});live++;let on=1;return{getTracks:()=>[{stop(){if(on){on=0;live--}}}]}}}};
 const btoa=s=>Buffer.from(s,'binary').toString('base64');
 new Function('window','navigator','btoa','setInterval','clearInterval',js)(window,navigator,btoa,()=>1,()=>{});
 window.__pfStart(1);if(stopAt!=null){await wait(stopAt);window.__pfStop('cancel');if(again)window.__pfStart(2)}
 await wait(1500);const p=procs[procs.length-1];if(p&&p.onaudioprocess)p.onaudioprocess({inputBuffer:{getChannelData:()=>new Float32Array(2048).fill(.02)}});
 const errs=msgs.filter(m=>m.type==='error').map(m=>m.name+': '+m.message),chunks=msgs.filter(m=>m.type==='chunk').length;
 const want=denied||fails>2?errs.length===1&&live===0:stopAt!=null&&!again?!errs.length&&!chunks&&live===0:!errs.length&&chunks===1&&live===1;
 console.log(want?'ok  ':'FAIL',name,'| opens',opens,'| mics left on',live,'| sound',chunks,errs.join())}
(async()=>{await new Promise(r=>setTimeout(r,300));await slow('stop while mic opens',{stopAt:10});await slow('stop while audio starts',{stopAt:45});await slow('stop then start again',{stopAt:45,again:1});await slow('stop early, start again',{stopAt:10,again:1});
 await slow('fails once',{fails:1});await slow('fails twice',{fails:2});await slow('never works',{fails:99});await slow('not allowed',{denied:1})})();
