let version;
async function poll() {
  try {
    const response = await fetch('/_preview',{cache:'no-store'});
    const state = await response.json();
    const message = document.querySelector('#diagnostic');
    message.hidden = !state.error;
    message.textContent = state.error || '';
    if (state.content && (!document.querySelector('#stage') || (version && state.content !== version.content))) {
      if (Number.isInteger(window.frameIndex)) sessionStorage.setItem('uzume:reload',String(window.frameIndex));
      location.reload();
      return;
    }
    if (version && state.css !== version.css) {
      document.querySelector('#theme').href = 'theme.css?v='+state.css;
    }
    version = state;
  } catch {
    // Retain the last good frame while the server restarts.
  }
  setTimeout(poll,350);
}
poll();
