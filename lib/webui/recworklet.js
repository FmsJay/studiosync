class SsRec extends AudioWorkletProcessor{
constructor(options){
super();
this.pick=(options&&options.processorOptions&&options.processorOptions.pick)||0;
this.buf=new Float32Array(4096);
this.n=0;
this.first=true;
this.on=true;
this.port.onmessage=(e)=>{if(e.data==='stop')this.on=false;};
}
push(v){
this.buf[this.n++]=v;
if(this.n===this.buf.length){this.port.postMessage({samples:this.buf});this.buf=new Float32Array(4096);this.n=0;}
}
process(inputs){
const ins=inputs[0]||[];
const a=ins[0],b=ins[1]||ins[0];
if(!this.on){
this.port.postMessage({samples:this.buf.slice(0,this.n),done:true});
return false;
}
if(!a)return true;
if(this.first){this.first=false;this.port.postMessage({first:currentTime});}
for(let i=0;i<a.length;i++){
if(this.pick==='stereo'){this.push(a[i]);this.push(b[i]);}
else this.push(this.pick==='sum'?(a[i]+ b[i])*0.5:this.pick===1?b[i]:a[i]);
}
return true;
}
}
registerProcessor('ss-rec',SsRec);
