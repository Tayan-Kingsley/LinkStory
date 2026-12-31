(()=> {
  if(window.__LS_DESIGNER_BRIDGE__||window.parent===window)return;
  window.__LS_DESIGNER_BRIDGE__=true;
  const CHANNEL='linkstory-designer';
  const isTrustedEditor=origin=>{
    try{
      const host=new URL(origin).hostname;
      return /^adm-kingsley(?:-[a-z0-9-]+)?\.vercel\.app$/.test(host)||host==='localhost';
    }catch{return false}
  };
  let enabled=false,selected=null,history=[];
  const post=data=>window.parent.postMessage({channel:CHANNEL,...data},'*');
  const ignored=el=>!el||el===document.documentElement||el===document.body||el.closest('[data-ls-designer-ui],script,style,link,meta,svg defs');
  const selectorFor=el=>{
    if(el.id)return '#'+CSS.escape(el.id);
    const parts=[];let node=el;
    while(node&&node.nodeType===1&&node!==document.body){
      let part=node.tagName.toLowerCase();
      if(node.classList.length)part+='.'+[...node.classList].slice(0,2).map(CSS.escape).join('.');
      const siblings=node.parentElement?[...node.parentElement.children].filter(x=>x.tagName===node.tagName):[];
      if(siblings.length>1)part+=':nth-of-type('+(siblings.indexOf(node)+1)+')';
      parts.unshift(part);node=node.parentElement;
      if(parts.length>=5)break;
    }
    return parts.join(' > ');
  };
  const describe=el=>{
    if(!el)return null;
    const css=getComputedStyle(el),rect=el.getBoundingClientRect();
    return {
      selector:selectorFor(el),tag:el.tagName.toLowerCase(),id:el.id||'',
      classes:[...el.classList].slice(0,8),text:(el.innerText||el.alt||'').trim().slice(0,180),canEditText:el.children.length===0,
      color:css.color,backgroundColor:css.backgroundColor,fontSize:css.fontSize,
      fontWeight:css.fontWeight,borderRadius:css.borderRadius,width:Math.round(rect.width),
      height:Math.round(rect.height),page:location.pathname
    };
  };
  const style=document.createElement('style');
  style.dataset.lsDesignerUi='1';
  style.textContent='[data-ls-designer-hover]{outline:2px solid #ffd166!important;outline-offset:2px!important;cursor:crosshair!important}[data-ls-designer-selected]{outline:2px solid #ffd166!important;outline-offset:3px!important;box-shadow:0 0 0 4px #ffd16635!important}';
  document.head.appendChild(style);
  const clearMarks=()=>{
    document.querySelectorAll('[data-ls-designer-hover]').forEach(el=>el.removeAttribute('data-ls-designer-hover'));
    document.querySelectorAll('[data-ls-designer-selected]').forEach(el=>el.removeAttribute('data-ls-designer-selected'));
  };
  const select=el=>{
    if(ignored(el))return;
    clearMarks();selected=el;el.setAttribute('data-ls-designer-selected','1');
    post({type:'selection',element:describe(el)});
  };
  document.addEventListener('mouseover',event=>{
    if(!enabled)return;const el=event.target;
    if(ignored(el)||el===selected)return;
    document.querySelectorAll('[data-ls-designer-hover]').forEach(node=>node.removeAttribute('data-ls-designer-hover'));
    el.setAttribute('data-ls-designer-hover','1');
  },true);
  document.addEventListener('click',event=>{
    if(!enabled)return;
    const el=event.target;
    if(ignored(el))return;
    event.preventDefault();event.stopPropagation();event.stopImmediatePropagation();
    select(el);
  },true);
  const remember=()=>{if(!selected)return;history.push({el:selected,text:selected.innerHTML,style:selected.getAttribute('style')});if(history.length>50)history.shift()};
  window.addEventListener('message',event=>{
    if(event.source!==window.parent||!isTrustedEditor(event.origin))return;
    const msg=event.data||{};
    if(msg.channel!==CHANNEL)return;
    if(msg.type==='hello'){
      post({type:'ready',url:location.href,title:document.title,page:location.pathname});
    }else if(msg.type==='mode'){
      enabled=!!msg.enabled;clearMarks();
      if(!enabled)selected=null;
      post({type:'mode',enabled});
    }else if(msg.type==='apply'&&selected){
      remember();
      const patch=msg.patch||{};
      if(typeof patch.text==='string'&&selected.children.length===0){
        if(['IMG','INPUT','TEXTAREA','VIDEO','AUDIO'].includes(selected.tagName))selected.setAttribute('aria-label',patch.text);
        else selected.textContent=patch.text;
      }
      const allowed=['color','backgroundColor','fontSize','fontWeight','borderRadius'];
      allowed.forEach(key=>{if(typeof patch[key]==='string')selected.style[key]=patch[key]});
      post({type:'selection',element:describe(selected),changed:true});
    }else if(msg.type==='insert'&&msg.kind){
      const node=msg.kind==='button'?document.createElement('button'):msg.kind==='image'?document.createElement('img'):document.createElement('p');
      if(msg.kind==='button'){node.type='button';node.textContent='Novo botão';node.style.cssText='padding:12px 18px;border:0;border-radius:10px;background:#111;color:#fff;cursor:pointer'}
      else if(msg.kind==='image'){node.alt='Nova imagem';node.src='https://placehold.co/640x360?text=Imagem';node.style.cssText='max-width:100%;height:auto'}
      else{node.textContent='Novo texto';node.style.cssText='font-size:18px;line-height:1.5'}
      node.dataset.lsDesignerInserted='1';document.body.appendChild(node);select(node);
      history.push({el:node,created:true});
    }else if(msg.type==='undo'){
      const item=history.pop();if(!item)return;
      if(item.created)item.el.remove();
      else if(item.el?.isConnected){item.el.innerHTML=item.text;if(item.style===null)item.el.removeAttribute('style');else item.el.setAttribute('style',item.style)}
      selected=null;clearMarks();post({type:'undone'});
    }
  });
  post({type:'bridge-loaded',page:location.pathname});
})();