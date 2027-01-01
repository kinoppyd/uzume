import {WASI, File, OpenFile} from '@bjorn3/browser_wasi_shim';

export async function spinel(response) {
  const module = await WebAssembly.compile(await response.arrayBuffer());
  const encoder = new TextEncoder(), decoder = new TextDecoder();
  // A fresh instance per edit. Only stdin/out/err are mapped, no preopened
  // filesystem, environment, network access or shared Ruby state.
  return async input => {
    const out = new File([]), err = new File([]);
    const fds = [new File(encoder.encode(input)), out, err].map(f => new OpenFile(f));
    const wasi = new WASI(['uzume-editor'], [], fds);
    const instance = await WebAssembly.instantiate(module, {wasi_snapshot_preview1:wasi.wasiImport});
    if (wasi.start(instance) !== 0) throw Error(decoder.decode(err.data));
    return JSON.parse(decoder.decode(out.data));
  };
}
