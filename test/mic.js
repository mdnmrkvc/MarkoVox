const fs=require('fs');const src=fs.readFileSync('app/Shared/WebViewAudioRecorder.swift','utf8');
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
