import {Miniflare} from 'miniflare';
export function local(key,port=0){
  return new Miniflare({
    host:'127.0.0.1',port,compatibilityDate:'2026-04-01',
    modules:['worker','form'].map(name=>({type:'ESModule',path:'live/'+name+'.mjs'})),
    bindings:{ADMIN_KEY:key},durableObjects:{ROOMS:{className:'Room',useSQLite:true}}
  });
}
