class Counter extends HTMLElement {
  connectedCallback() {
    const button = document.createElement('button');
    button.textContent = 'loading';
    this.replaceChildren(button);
    const worker = this.worker = new Worker('/vm.js', {type:'module'});
    button.onclick = () => worker.postMessage('add');
    worker.onmessage = ({data}) => {
      if (worker === this.worker) button.textContent = data;
    };
  }

  disconnectedCallback() {
    this.worker.onmessage = null;
    this.worker.terminate();
    this.worker = null;
    this.firstChild.onclick = null;
  }
}
customElements.define('uz-counter', Counter);
