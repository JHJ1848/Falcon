// Compile the vector identity and launcher sizes. The two original SVGs are editable.
// npm install --no-save @resvg/resvg-js@2.6.2
const {Resvg}=require('@resvg/resvg-js');
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'../..'),out=path.join(root,'game/brand'),press=path.join(root,'reference/release');
const info=JSON.parse(fs.readFileSync(path.join(out,'release.json'),'utf8'));
const ver=fs.readFileSync(path.join(root,'game/project.godot'),'utf8').match(/config\/version="([^"]+)"/)[1];
const read=(f)=>fs.readFileSync(path.join(out,f),'utf8').replace(/^[\s\S]*?<\/title>/,'').replace('</svg>','');
const symbol=read('falcon.svg'),word=read('wordmark.svg');
const mark=(x,y,w,mono=false)=>'<g transform="translate('+x+' '+y+') scale('+(w/1200)+')">'+(mono?symbol.replace(/fill="#\w+"/g,'fill="#FFFFFF"'):symbol)+'</g>';
const logotype=(x,y,w)=>'<g transform="translate('+x+' '+y+') scale('+(w/740)+')">'+word+'</g>';
const font={fontFiles:[path.join(out,'NotoSansSC-Falcon.ttf')],loadSystemFonts:false,defaultFontFamily:'Noto Sans SC'};
const svg=(w,h,vw,vh,contents)=>'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="'+w+'" height="'+h+'" viewBox="0 0 '+vw+' '+vh+'">'+contents+'</svg>';
const render=(source)=>new Resvg(source,{font}).render().asPng();
const app=(name,b)=>fs.writeFileSync(path.join(out,name),b);
const add=(name,b)=>fs.writeFileSync(path.join(press,name),b);
const tile=(rad)=>'<defs><linearGradient id="sky" x1="0.18" y1="0" x2="0.82" y2="1"><stop stop-color="#163955"/><stop offset=".52" stop-color="#0B2035"/><stop offset="1" stop-color="#04111F"/></linearGradient></defs><rect width="1024" height="1024" fill="url(#sky)" rx="'+rad+'"/>';
const icon=(s,rad=210)=>render(svg(s,s,1024,1024,tile(rad)+mark(72,265,886)));
// iOS applies its own corner mask. Render the full-bleed artwork once.
const ios=require('node:child_process').spawnSync('ffmpeg',[
  '-v','error','-f','image2pipe','-i','pipe:0','-pix_fmt','rgb24','-c:v','png',
  '-frames:v','1','-f','image2pipe','pipe:1'
],{input:icon(1024,0),windowsHide:true});
if(ios.status!==0) throw Error('FFmpeg is required to encode the opaque iOS icon');
app('ios.png',ios.stdout);
if (process.argv.includes('--ios-only')) process.exit(0);
const sizes=[16,24,32,48,64,128,256],icons=sizes.map(s=>icon(s));
const hdr=Buffer.alloc(6+16*sizes.length);
hdr.writeUInt16LE(1,2);hdr.writeUInt16LE(sizes.length,4);
let pos=hdr.length;
sizes.forEach((s,i)=>{
 const at=6+i*16;
 hdr[at]=hdr[at+1]=s&255;
 hdr.writeUInt16LE(1,at+4);hdr.writeUInt16LE(32,at+6);
 hdr.writeUInt32LE(icons[i].length,at+8);hdr.writeUInt32LE(pos,at+12);pos+=icons[i].length;
});
app('falcon.ico',Buffer.concat([hdr,...icons]));
const chunk=(tag,buffer)=>{const data=Buffer.alloc(8);data.write(tag);data.writeUInt32BE(8+buffer.length,4);return Buffer.concat([data,buffer]);};
const apple=[['icp4',16],['icp5',32],['icp6',64],['ic07',128],['ic08',256],['ic09',512],['ic10',1024],['ic11',32],['ic12',64],['ic13',256],['ic14',512]];
app('falcon.icns',chunk('icns',Buffer.concat(apple.map(([key,s])=>chunk(key,icon(s))))));
app('icon.png',icon(1024));
app('android-main.png',icon(192,0));
app('android-foreground.png',render(svg(432,432,1024,1024,mark(224,345,583))));
app('android-monochrome.png',render(svg(432,432,1024,1024,mark(224,345,583,true))));
app('android-background.png',render(svg(432,432,1024,1024,tile(0))));
add('play-icon.png',icon(512,0));
const lock=mark(218,10,324)+logotype(130,243,490);
app('splash.png',render(svg(548,242,750,331,lock)));
add('falcon-transparent.png',render(svg(2400,1480,1200,740,symbol)));
add('falcon-lockup.png',render(svg(1500,662,750,331,lock)));
const text=(x,y,s,v,c='#F1F7FF',spacing=0)=>'<text font-family="Noto Sans SC" font-size="'+s+'" x="'+x+'" y="'+y+'" fill="'+c+'" letter-spacing="'+spacing+'">'+v+'</text>';
const photo=(file,x,y,w,h)=>'<image x="'+x+'" y="'+y+'" width="'+w+'" height="'+h+'" xlink:href="data:image/jpeg;base64,'+fs.readFileSync(file,'base64')+'"/>';
const backdrop=photo(path.join(root,'game/menu/poster.jpg'),0,0,1280,720);
const shade='<defs><linearGradient id="left"><stop stop-color="#031323" stop-opacity=".96"/><stop offset=".26" stop-color="#061525" stop-opacity=".83"/><stop offset=".62" stop-color="#071829" stop-opacity=".04"/><stop offset="1" stop-color="#0B1B27" stop-opacity=".03"/></linearGradient><linearGradient id="bottom" x2="0" y2="1"><stop offset=".57" stop-color="#041221" stop-opacity="0"/><stop offset="1" stop-color="#03111F" stop-opacity=".92"/></linearGradient></defs><rect width="1280" height="720" fill="url(#left)"/><rect width="1280" height="720" fill="url(#bottom)"/>';
const cover=backdrop+shade+mark(57,52,106)+text(55,262,76,'夜隼','#F1F7FF',12)+logotype(53,295,435)+'<path d="M58 386H100L94 392H52Z" fill="#FF762E"/>'+text(55,444,23,'从甲板起飞，越过雪线。','#D7EDFA',2)+text(55,661,17,'JHJ1848','#F1F7FF',3)+text(210,661,17,'v'+ver,'#AACDE3',1);
add('launch.png',render(svg(1600,900,1280,720,cover)));
const card=tile(0)+'<rect width="1600" height="900" fill="#091C2E"/><path d="M768 0H1600V900H414Z" fill="#102A42"/><path d="M786 0H803L449 900H432Z" fill="#0A1C2D"/><path d="M815 0H819L465 900H461Z" fill="#29445B"/>'+mark(94,311,436)+logotype(87,604,437)+text(91,133,31,'夜 隼     /     '+ver,'#B3D2EB',2)+'<rect x="852" y="133" width="157" height="157" rx="8" fill="white"/>'+photo(path.join(out,'jhj1848.jpg'),857,138,147,147)+text(851,419,88,info.artist)+text(855,481,28,'游戏开发者','#B3D2EB',7)+'<path d="M855 545H1461" stroke="#335268" stroke-width="2"/><path d="M855 545H930" stroke="#FF762E" stroke-width="5"/>'+text(855,645,38,info.email)+text(855,722,38,info.phone)+text(856,810,22,info.homepage.replace('https://',''),'#B3D2EB',1);
add('developer.png',render(svg(1600,900,1600,900,card)));
console.log('Falcon',ver,'icons, splash and release material exported.');
