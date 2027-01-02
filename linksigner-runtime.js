(()=> {
  const SUPABASE_URL='https://qwhpikyxilzwazeneddw.supabase.co';
  const SUPABASE_KEY='sb_publishable_FjocCd5CH-v6Un0Qg_HBdQ_ujxKhD9q';
  const ADMINS=new Set([
    'https://adm-kingsley.vercel.app',
    'https://adm-kingsley-kairox-studio.vercel.app',
    'https://adm-kignsley.vercel.app',
    'https://adm-kignsley-git-linksigner-studio-2027-01-kairox-studio.vercel.app',
    'https://adm-kignsley-6c40vucqz-kairox-studio.vercel.app'
  ]);
  const style=document.createElement('style');
  style.id='linksigner-published-custom-css';
  document.head.appendChild(style);
  let inspect=false,highlight=null;
  const apply=css=>{style.textContent=typeof css==='string'?css:'';};
  const load=async()=>{
    try{
      const response=await fetch(SUPABASE_URL+'/rest/v1/rpc/linksigner_get_custom_css',{
        method:'POST',headers:{apikey:SUPABASE_KEY,'Content-Type':'application/json'},body:'{}',cache:'no-store'
      });
      if(!response.ok)return;
      const rows=await response.json();
      if(Array.isArray(rows)&&rows[0])apply(rows[0].css||'');
    }catch{}
  };
  const selectorFor=el=>{
    if(el.id)return '#'+CSS.escape(el.id);
    const parts=[];let node=el;
    while(node&&node.nodeType===1&&node!==document.documentElement){
      let part=node.localName;
      if(node.classList.length)part+='.'+[...node.classList].filter(c=>!['selected','dragging'].includes(c)).slice(0,3).map(CSS.escape).join('.');
      const parent=node.parentElement;
      if(parent){const siblings=[...parent.children].filter(x=>x.localName===node.localName);if(siblings.length>1)part+=':nth-of-type('+(siblings.indexOf(node)+1)+')';}
      parts.unshift(part);node=node.parentElement;
      if(parts.length>=5)break;
    }
    return parts.join(' > ');
  };
  const clearHighlight=()=>{if(highlight){highlight.style.outline=highlight.dataset.lsSignerOutline||'';highlight.style.outlineOffset=highlight.dataset.lsSignerOutlineOffset||'';delete highlight.dataset.lsSignerOutline;delete highlight.dataset.lsSignerOutlineOffset;highlight=null;}};
  window.addEventListener('message',event=>{
    if(!ADMINS.has(event.origin))return;
    const data=event.data||{};
    if(data.type==='linksigner:apply-css'){apply(data.css);event.source?.postMessage({type:'linksigner:css-applied',length:style.textContent.length},event.origin);}
    if(data.type==='linksigner:inspect'){inspect=true;clearHighlight();}
    if(data.type==='linksigner:stop-inspect'){inspect=false;clearHighlight();}
  });
  document.addEventListener('click',event=>{
    if(!inspect)return;
    const el=event.target instanceof Element?event.target:null;
    if(!el||el===document.documentElement||el===document.body)return;
    event.preventDefault();event.stopPropagation();event.stopImmediatePropagation();
    clearHighlight();highlight=el;
    highlight.dataset.lsSignerOutline=highlight.style.outline||'';
    highlight.dataset.lsSignerOutlineOffset=highlight.style.outlineOffset||'';
    highlight.style.outline='2px solid #e8e8e8';
    highlight.style.outlineOffset='2px';
    const selector=selectorFor(el);
    window.parent.postMessage({type:'linksigner:element-selected',selector,tag:el.localName,text:(el.innerText||'').trim().slice(0,90)},'*');
    inspect=false;
  },true);
  load();
})();