// Package only the adapter. T3 client resources come from the user's installed app.
const fs=require('fs'),rates=require('./rates.cjs')
const recipe={
 'readAloud-CKQhffdX.js':[],
 'ChatView-CJEK4jYa.js':[],
 '_chat.settings.voice-C1oToO6d.js':[
 ['t({$_hash:`16686b85fec51704`,$_tree:`System voices`})','"百炼云端 · 龙颜"'],
 ['description:t({$_hash:`eebf4c72cea52c81`','description:r.provider===`system`?"朗读时按需连接阿里云百炼，可完全退出 EchoCode。":t({$_hash:`eebf4c72cea52c81`'],
 ['children:W.length?(0,$.jsx)(br,','children:r.provider===`system`?"龙颜 · 千问 3.1 Flash":W.length?(0,$.jsx)(br,']
 ]}
for(const [file,ops] of Object.entries(recipe))rates(file,'',ops)
fs.writeFileSync(process.argv[2],JSON.stringify(recipe))
