const fs=require('node:fs');
const [htmlPath,versionPath]=process.argv.slice(2);
const {version}=JSON.parse(fs.readFileSync(versionPath,'utf8'));
if(typeof version!=='string'||!/^\d+\.\d+\.\d+(?:\.\d+)?$/.test(version))throw Error('Invalid release version');
let html=fs.readFileSync(htmlPath,'utf8');
const marker="INU_APP_VERSION='"+version+"'";
if(!html.includes(marker)){
 if(!/<\/head>/i.test(html))throw Error('Missing head');
 html=html.replace(/<\/head>/i,()=> '<meta name="inu-release" content="'+marker+'"></head>');
 fs.writeFileSync(htmlPath,html);
}
if(!fs.readFileSync(htmlPath,'utf8').includes(marker))throw Error('Release marker missing');
console.log('Service worker release marker verified:',version);
