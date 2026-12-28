/* LinkStory AT4 — PWA temporariamente desativado.
   A instalação será reavaliada para a etapa AT7. */
(function(){
  document.querySelectorAll('link[rel="manifest"]').forEach(function(el){el.remove();});
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.getRegistrations().then(function(registrations){
      registrations.forEach(function(registration){registration.unregister();});
    }).catch(function(){});
  }
  if ('caches' in window) {
    caches.keys().then(function(keys){
      return Promise.all(keys.filter(function(key){return key.indexOf('linkstory-pwa-')===0;}).map(function(key){return caches.delete(key);}));
    }).catch(function(){});
  }
  window.addEventListener('beforeinstallprompt',function(event){event.preventDefault();},true);
})();
