const fs = require('node:fs');
const vm = require('node:vm');
const obfuscator = require('javascript-obfuscator');
const [input, output] = process.argv.slice(2);
if (!input || !output || input === output) throw Error('Distinct input and output required');
let count = 0;
const html = fs.readFileSync(input,'utf8').replace(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi,(whole,attrs,code)=>{
 if (/\bsrc\s*=/i.test(attrs) || /\btype\s*=/i.test(attrs) || !code.trim()) return whole;
 const transformed = obfuscator.obfuscate(code,{
  compact:true, renameGlobals:false, renameProperties:false,
  identifierNamesGenerator:'hexadecimal', stringArray:true,
  stringArrayThreshold:0.3, stringArrayEncoding:[],
  controlFlowFlattening:false, deadCodeInjection:false,
  selfDefending:false, debugProtection:false, disableConsoleOutput:false,
  transformObjectKeys:false, splitStrings:false, seed:42+count
 }).getObfuscatedCode();
 new vm.Script(transformed);
 if (/<\/script/i.test(transformed)) throw Error('Unsafe script terminator');
 count++;
 return '<script'+attrs+'>'+transformed+'</script>';
});
if (!count) throw Error('No scripts transformed');
fs.writeFileSync(output,html);
console.log('Transformed inline scripts:',count);
