// Only replace the contents of plain fenced code. Retain the exact source
// text (including line endings) for insertion, copy, and AST motion offsets.
const themes={light:'github-light',dark:'github-dark'};
const aliases=new Map(Object.entries({
  rb:'ruby', rake:'ruby', gemfile:'ruby', rakefile:'ruby', gemspec:'ruby', ru:'ruby',
  rails:'ruby', 'html.erb':'erb', 'turbo_stream.erb':'erb', rhtml:'erb', jbuilder:'ruby',
  yml:'yaml', sh:'bash', console:'shellsession', irb:'ruby', rbs:'ruby', env:'dotenv'
}));
const escape=s=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
export async function highlight(frames, design, highlighter, bundledLanguages, codeBlocks) {
  const cache=new Map();
  async function paint(source,attrs,language){
    const file=attrs['data-filename']||attrs['data-file']||'';
    const title=attrs['data-caption']||attrs['data-title'];
    const ext=file.toLowerCase().split('/').pop().split('.').pop();
    const id=(language||ext).toLowerCase();
    const lang=aliases.get(id)||id;
    const supported=Object.hasOwn(bundledLanguages,lang);
    if(supported && !highlighter.getLoadedLanguages().includes(lang))await highlighter.loadLanguage(lang);
    const opts={lang:supported?lang:'text',themes,defaultColor:false};
    const key=JSON.stringify([opts.lang,source]);
    if(!cache.has(key))cache.set(key,highlighter.codeToTokens(source,opts).tokens);
    const rows=cache.get(key);
    const mode=attrs['data-header']||design.header||'auto';
    const label=mode==='none'?'':[title,mode!=='language'&&file,
      (mode==='language'||mode==='both'||(mode==='auto'&&!file&&!title))&&language].filter(Boolean).join('  ·  ');
    const first=Number(attrs['data-start']||1);
    const ranges=(attrs['data-highlight']||attrs['data-focus']||'').split(',').map(v=>v.split('-').map(Number));
    const lines=rows.map((tokens,i)=>{
      if(i===rows.length-1&&!tokens.length&&source.endsWith('\n'))return '';
      const num=first+i;
      const mark=ranges.some(([a,b=a])=>a<=num&&num<=b);
      const body=tokens.map(t=>{
        const colors=t.htmlStyle;
        if(!colors)return escape(t.content);
        return '<i style="--light:'+colors['--shiki-light']+';--dark:'+colors['--shiki-dark']+'">'+escape(t.content)+'</i>';
      }).join('');
      return '<samp data-n="'+num+'"'+(mark?' class="marked"':'')+'>'+body+'</samp>';
    }).join('\n');
    const extra=' data-label="'+escape(label)+'" style="--digits:'+String(first+rows.length-1).length+'ch"';
    return {lines,extra};
  }
  for(let i=0;i<frames.length;i++){
    const edits=[];
    async function visit(el){
      const code=el.tagName==='pre'&&el.childNodes.find(c=>c.tagName==='code');
      if(code?.sourceCodeLocation?.endTag&&code.childNodes.every(c=>c.nodeName==='#text')){
        const attrs=Object.fromEntries(el.attrs.map(a=>[a.name,a.value]));
        const language=code.attrs.find(a=>a.name==='class')?.value.match(/\blanguage-([^\s]+)/)?.[1]||'';
        const source=code.childNodes.map(c=>c.value).join('');
        const {lines,extra}=await paint(source,attrs,language);
        const loc=code.sourceCodeLocation;
        edits.push([loc.startTag.endOffset-1,loc.endTag.startOffset,extra+'>'+lines]);
      }else for(const child of el.childNodes||[])await visit(child);
    }
    if(codeBlocks?.[i]){
      // In assembly order, including reserved blocks. Only the shared
      // Markdown serializer supplies these complete, escaped fragments.
      let cursor=0;
      for(const [fragment,source,properties,language] of codeBlocks[i]){
        const start=frames[i].indexOf(fragment,cursor);
        if(start<0)throw Error('Missing code fragment');
        const attrs=Object.fromEntries(Object.entries(properties).map(([key,value])=>['data-'+key,value]));
        const {lines,extra}=await paint(source,attrs,language);
        const open=fragment.indexOf('>',fragment.indexOf('<code'));
        edits.push([start+open,start+fragment.lastIndexOf('</code>'),extra+'>'+lines]);
        cursor=start+fragment.length;
      }
    }else{
      const {parseFragment}=await import('parse5');
      await visit(parseFragment(frames[i],{sourceCodeLocationInfo:true}));
    }
    for(const [a,b,value] of edits.reverse())frames[i]=frames[i].slice(0,a)+value+frames[i].slice(b);
  }
  return frames;
}
