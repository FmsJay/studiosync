'use strict';
window.ssIcon=(()=>{
const I={
undo:['M9 14 4 9l5-5','M4 9h10.5a5.5 5.5 0 0 1 0 11H11'],
redo:['m15 14 5-5-5-5','M20 9H9.5a5.5 5.5 0 0 0 0 11H13'],
more:[['f','M5 10.5a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3zm7 0a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3zm7 0a1.5 1.5 0 1 1 0 3 1.5 1.5 0 0 1 0-3z']],
studio:['M3 11l9-8 9 8M5 10v10h5v-6h4v6h5V10'],
session:['M15 20v-2a5 5 0 0 0-5-5H8a5 5 0 0 0-5 5v2M9 4a3 3 0 1 0 0 6 3 3 0 1 0 0-6M16 4a3 3 0 0 1 0 6m1 3a5 5 0 0 1 4 5v2'],
project:['M4 6h10v4H4zM10 14h10v4H10zM7 3v18'],
chat:['M4 4h16v13H10l-6 4zM8 9h8m-8 4h4'],
history:['M3 5v5h5M3 10a9 9 0 1 1 2 8M12 7v5l3 2'],
plugins:['M9 3v5m6-5v5M6 8h12v3a6 6 0 0 1-12 0zM12 17v4'],
health:['M2 12h5l3-8 4 16 3-8h5'],
mixer:['M5 4v5m0 5v6M12 4v10m0 4v2M19 4v2m0 5v9M3 9h4v4H3zM10 14h4v4h-4zM17 7h4v4h-4z'],
theme:['M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16z',['f','M12 4a8 8 0 0 1 0 16z']],
feedback:['M4 10v4h3l9 4V6l-9 4z','M19 9.5a4 4 0 0 1 0 5','M8 14.5l1.5 5h2.5l-1-4'],
bell:['M6 16.5V11a6 6 0 0 1 12 0v5.5l1.5 1.5h-15z','M10 21h4'],
play:[['f','M8 5.5v13a.8.8 0 0 0 1.2.7l10.4-6.5a.8.8 0 0 0 0-1.4L9.2 4.8a.8.8 0 0 0-1.2.7z']],
stop:[['f','M7.5 6h9A1.5 1.5 0 0 1 18 7.5v9a1.5 1.5 0 0 1-1.5 1.5h-9A1.5 1.5 0 0 1 6 16.5v-9A1.5 1.5 0 0 1 7.5 6z']],
record:[['f','M12 5.5a6.5 6.5 0 1 1 0 13 6.5 6.5 0 0 1 0-13z']],
settings:['M4 7h9M18 7h2M4 17h3M12 17h8','M15.5 4.5a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5zM9.5 14.5a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5z'],
close:['M6 6l12 12M18 6 6 18'],
help:['M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18z','M9.5 9.5a2.5 2.5 0 1 1 3.6 2.3c-.7.3-1.1 1-1.1 1.7v.5',['f','M12 16a1.1 1.1 0 1 1 0 2.2 1.1 1.1 0 0 1 0-2.2z']],
check:['m5 12.5 4.5 4.5L19 7'],
warning:['M10.3 4.6 2.9 17.5A2 2 0 0 0 4.6 20.5h14.8a2 2 0 0 0 1.7-3L13.7 4.6a2 2 0 0 0-3.4 0z','M12 9.5v4',['f','M12 15.6a1.1 1.1 0 1 1 0 2.2 1.1 1.1 0 0 1 0-2.2z']],
chevron:['m6 9 6 6 6-6'],
next:['m9 6 6 6-6 6'],
minimise:['M5 12h14'],
tostrip:['M4.5 9.5h15a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-15a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1z'],
tobutton:[['f','M12 8a4 4 0 1 1 0 8 4 4 0 0 1 0-8z']],
maximise:['M6 6h12v12H6z'],
restore:['M5 9h10v10H5z','M9 9V5h10v10h-4'],
fullscreen:['M4 9V4h5','M15 4h5v5','M20 15v5h-5','M9 20H4v-5'],
leavefull:['M9 4v5H4','M20 9h-5V4','M15 20v-5h5','M4 15h5v5'],
dockright:['M5 4h14a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1z',['f','M14.5 4H19a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1h-4.5z']],
dockleft:['M5 4h14a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1z',['f','M9.5 4H5a1 1 0 0 0-1 1v14a1 1 0 0 0 1 1h4.5z']],
dockbottom:['M5 4h14a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1z',['f','M4 14.5V19a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-4.5z']],
undock:['M10 5H5a1 1 0 0 0-1 1v13a1 1 0 0 0 1 1h13a1 1 0 0 0 1-1v-5','M14 4h6v6','M20 4l-9 9'],
mic:['M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3z','M6 11a6 6 0 0 0 12 0','M12 17v4'],
micoff:['M15 10.5V6a3 3 0 0 0-6 0v5a3 3 0 0 0 3 3','M6 11a6 6 0 0 0 9.5 4.9M18 11v.5','M12 17v4','M4 3l16 18'],
deaf:['M7 7.6A8 8 0 0 0 4 14v5a1 1 0 0 0 1 1h2v-6H4','M10.5 4.1A8 8 0 0 1 20 12v5','M20 14h-3','M4 3l16 18'],
video:['M4 7h10a1 1 0 0 1 1 1v8a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V8a1 1 0 0 1 1-1z','m15 11 6-3.5v9L15 13'],
lock:['M6 11h12v9H6z','M8.5 11V8a3.5 3.5 0 0 1 7 0v3'],
follow:['M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z','M12 9.5a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5z'],
going:['M12 19V5','m6 11 6-6 6 6'],
coming:['M12 5v14','m6 13 6 6 6-6'],
away:['M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16z','M12 8v4.5l3 2'],
keep:['M4 4.5v5h5','M4.6 9.5a8 8 0 1 1-.5 4','M12 8v4.5l3 2'],
search:['M10.5 4a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13z','m15.5 15.5 4.5 4.5'],
};
const NS='http://www.w3.org/2000/svg';
function ssIcon(name,label,doc){
doc=doc||document;
const parts=I[name];
if(!parts)throw new Error('ssIcon: no icon called '+ name);
const svg=doc.createElementNS(NS,'svg');
svg.setAttribute('viewBox','0 0 24 24');
svg.setAttribute('class','ssi ssi-'+ name);
if(label){svg.setAttribute('role','img');svg.setAttribute('aria-label',label);}else svg.setAttribute('aria-hidden','true');
svg.setAttribute('focusable','false');
for(const p of parts){
const e=doc.createElementNS(NS,'path');
if(Array.isArray(p)){e.setAttribute('class','f');e.setAttribute('d',p[1]);}else e.setAttribute('d',p);
svg.append(e);
}
return svg;
}
ssIcon.names=Object.keys(I);
return ssIcon;
})();
