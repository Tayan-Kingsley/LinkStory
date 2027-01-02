(()=> {
 const SUPABASE_URL='https://qwhpikyxilzwazeneddw.supabase.co',SUPABASE_KEY='sb_publishable_FjocCd5CH-v6Un0Qg_HBdQ_ujxKhD9q';
 const ADMINS=new Set(['https://adm-kingsley.vercel.app','https://adm-kingsley-kairox-studio.vercel.app','https://adm-kignsley.vercel.app','https://adm-kignsley-git-linksigner-studio-2027-01-kairox-studio.vercel.app','https://adm-kignsley-6c40vucqz-kairox-studio.vercel.app']);
 const style=document.createElement('style');style.id='linksigner-published-custom-css';document.head.appendChild(style);
 let inspect=false,dragMode=false,highlight=null,dragStart=null;
 const pageKey=()=>location.pathname.split('/').filter(Boolean).pop()||'index.html';
 const apply=raw=>{
  if(typeof raw!=='string'){style.textContent='';return;}
  const re=/\/\* LINKSIGNER_PAGE:([^*]+)\*\/([\s\S]*?)(?=\/\* LINKSIGNER_PAGE:|$)/g;let m,found=false,css='';
  while((m=re.exec(raw))){found=true;if(m[1].trim()===pageKey()||m[1].trim()==='*')css+=m[2]+'\n';}
  style.textContent=found?css:raw;
 };
 const load=async()=>{try{const r=await fetch(SUPABASE_URL+'/rest/v1/rpc/linksigner_get_custom_css',{method:'POST',headers:{apikey:SUPABASE_KEY,'Content-Type':'application/json'},body:'{}',cache:'no-store'});if(r.ok){const rows=await r.json();if(Array.isArray(rows)&&rows[0])apply(rows[0].css||'');}}catch{}};
 const selectorFor=el=>{if(el.id)return '#'+CSS.escape(el.id);const parts=[];let node=el;while(node&&node.nodeType===1&&node!==document.documentElement){let part=node.localName;if(node.classList.length)part+='.'+[...node.classList].filter(c=>!['selected','dragging'].includes(c)).slice(0,3).map(CSS.escape).join('.');const parent=node.parentElement;if(parent){const siblings=[...parent.children].filter(x=>x.localName===node.localName);if(siblings.length>1)part+=':nth-of-type('+(siblings.indexOf(node)+1)+')';}parts.unshift(part);node=node.parentElement;if(parts.length>=6)break;}return parts.join(' > ');};
 const clearHighlight=()=>{if(highlight){highlight.style.outline=highlight.dataset.lsSignerOutline||'';highlight.style.outlineOffset=highlight.dataset.lsSignerOutlineOffset||'';delete highlight.dataset.lsSignerOutline;delete highlight.dataset.lsSignerOutlineOffset;highlight=null;}};
 const sendSelection=el=>{highlight=el;const selector=selectorFor(el);window.parent.postMessage({type:'linksigner:element-selected',selector,tag:el.localName,text:(el.innerText||el.getAttribute('alt')||'').trim().slice(0,120)},'*');};
 window.addEventListener('message',event=>{
  if(!ADMINS.has(event.origin))return;const d=event.data||{};
  if(d.type==='linksigner:apply-css'){apply(d.css);event.source?.postMessage({type:'linksigner:css-applied',page:pageKey()},event.origin);}
  if(d.type==='linksigner:inspect'){inspect=true;dragMode=false;clearHighlight();}
  if(d.type==='linksigner:stop-inspect'){inspect=false;clearHighlight();}
  if(d.type==='linksigner:drag-mode'){dragMode=!!d.enabled;}
 });
 document.addEventListener('click',event=>{if(!inspect)return;const el=event.target instanceof Element?event.target:null;if(!el||el===document.documentElement||el===document.body)return;event.preventDefault();event.stopPropagation();event.stopImmediatePropagation();clearHighlight();el.dataset.lsSignerOutline=el.style.outline||'';el.dataset.lsSignerOutlineOffset=el.style.outlineOffset||'';el.style.outline='2px solid #e8e8e8';el.style.outlineOffset='2px';sendSelection(el);inspect=false;},true);
 document.addEventListener('pointerdown',event=>{if(!dragMode||!highlight||!(event.target instanceof Element)||!highlight.contains(event.target))return;dragStart={x:event.clientX,y:event.clientY};event.preventDefault();highlight.setPointerCapture?.(event.pointerId);});
 document.addEventListener('pointerup',event=>{if(!dragMode||!dragStart||!highlight)return;const dx=Math.round(event.clientX-dragStart.x),dy=Math.round(event.clientY-dragStart.y);dragStart=null;if(dx||dy)window.parent.postMessage({type:'linksigner:element-moved',dx,dy},'*');});
 load();
})();