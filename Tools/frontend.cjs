const fs=require('fs'),file=fs.readFileSync('/Applications/T3 Code (Beta).app/Contents/Resources/app.asar'),base=8+file.readUInt32LE(4), tree=JSON.parse(file.toString('utf8',16,16+file.readUInt32LE(12)));
const os=require('os'),path=require('path'),crypto=require('crypto');
process.umask(0o077)
const home=path.join(os.homedir(),'Library/Application Support/EchoCode'),out=path.join(home,process.argv.includes('--stage')?'T3-Longyan-stage':'T3-Longyan'),pair=path.join(home,'pair');
fs.mkdirSync(home,{recursive:true,mode:0o700})
if(!fs.existsSync(pair))fs.writeFileSync(pair,[1,2].map(()=>crypto.randomBytes(32).toString('hex')).join('\n'),{flag:'wx',mode:0o600})
const [auth,proof]=fs.readFileSync(pair,'utf8').split('\n')
const patch=fs.readFileSync(path.join(__dirname,'longyan.js'),'utf8').replace('AUTH_TOKEN',auth).replace('PROOF_TOKEN',proof)
let count=0,patched=0;
function copy(node,rel){
 const dest=path.join(out,rel)
 if(!dest.startsWith(out+'/')&&dest!==out)throw Error('bad path')
 if(node.files){fs.mkdirSync(dest,{recursive:true});for(const [name,v] of Object.entries(node.files))copy(v,path.join(rel,name));return}
 let data=node.unpacked?fs.readFileSync(path.join('/Applications/T3 Code (Beta).app/Contents/Resources/app.asar.unpacked/apps/server/dist/client',rel)):file.subarray(base+Number(node.offset),base+Number(node.offset)+node.size)
 if(node.integrity&&crypto.createHash('sha256').update(data).digest('hex')!==node.integrity.hash)throw Error('asset hash '+rel)
 if(rel==='assets/readAloud-CKQhffdX.js'){
   const js=data.toString(),a=js.indexOf('function Pn(e,t,n,r){if(!(`speechSynthesis`'),b=js.indexOf('var Fn=[',a)
   if(a<0||b<a||!js.includes('return Pn(e,t.voice,t.speed,t.language)'))throw Error('unsupported T3 Code version')
   data=Buffer.from(js.slice(0,a)+patch+js.slice(b));patched++
 }
 if(rel==='assets/_chat.settings.voice-C1oToO6d.js'){
   const src=data.toString()
   const result=src.replaceAll('t({$_hash:`16686b85fec51704`,$_tree:`System voices`})','"百炼云端 · 龙颜"')
     .replace('description:t({$_hash:`eebf4c72cea52c81`','description:r.provider===`system`?"朗读时按需连接阿里云百炼，可完全退出 EchoCode。":t({$_hash:`eebf4c72cea52c81`')
     .replace('children:W.length?(0,$.jsx)(br,','children:r.provider===`system`?"龙颜 · 千问 3.1 Flash":W.length?(0,$.jsx)(br,')
   if(!result.includes('龙颜 · 千问'))throw Error('missing voice label')
   data=Buffer.from(result)
 }
 if(['assets/readAloud-CKQhffdX.js','assets/ChatView-CJEK4jYa.js','assets/_chat.settings.voice-C1oToO6d.js'].includes(rel)){
   data=Buffer.from(require('./rates.cjs')(path.basename(rel),data.toString()))
 }
 fs.writeFileSync(dest,data);count++
}
copy(tree.files.apps.files.server.files.dist.files.client,'')
if(patched!==1||!fs.existsSync(path.join(out,'index.html')))throw Error('missing frontend')
console.log(count,'assets checked, one playback adapter replaced')
