import {local} from './local.mjs';
const mf=local(process.env.UZUME_ADMIN_KEY||'local-demo',Number(process.env.PORT||8787));
console.log((await mf.ready).origin);
