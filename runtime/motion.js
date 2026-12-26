(() => {
  const custom = new Map();
  window.Uzume = {registerAnimation(name, fn) { custom.set(name,fn); }};
  let active;
  function setPaused(paused) {
    if (!active) return;
    for (const animation of active.animations) {
      if (paused && animation.playState==='running') animation.pause();
      else if (!paused && animation.playState==='paused') animation.play();
    }
    stage.toggleAttribute('data-paused',paused);
  }
  window.toggleMotion=()=>setPaused(!stage.hasAttribute('data-paused'));
  Object.assign(window.Uzume,{pause:()=>setPaused(true),resume:()=>setPaused(false),finish});
  const blocks = frame => [...frame.querySelectorAll('.block:not([inert])')];
  function snapshot(frame, next) {
    const back=next<window.frameIndex;
    const plan=JSON.parse((back?frame:frames[next]).dataset.plan);
    const adjacent=Math.abs(next-window.frameIndex)===1;
    if (!adjacent) {
      plan.matches={};
      plan.code={};
    } else if (back) {
      plan.matches=Object.fromEntries(Object.entries(plan.matches).map(([to,from])=>[from,to]));
      for (const diff of Object.values(plan.code || {})) {
        for (const move of diff.moves) [move.from,move.to]=[move.to,move.from];
      }
    }
    const origin = stage.getBoundingClientRect();
    const scale = origin.width/stage.offsetWidth;
    const items=blocks(frame).map(el=>{
      const rect = el.getBoundingClientRect();
      const parent = el.querySelector('pre code');
      const original = parent && [...parent.childNodes];
      const moves = plan.code?.[el.dataset.key]?.moves || [];
      if (parent && moves.length) parent.textContent=parent.textContent;
      const code=parent?.firstChild;
      // Measure text before hiding the frame. Only the common ranges will move.
      const starts = new Map();
      if (code?.nodeType===Node.TEXT_NODE) {
        for (const move of moves) {
          const range = new Range();
          range.setStart(code,move.from);
          range.setEnd(code,move.from+move.length);
          starts.set(move.from,range.getBoundingClientRect());
        }
      }
      if(parent && moves.length) parent.replaceChildren(...original);
      return {el, rect, starts, origin, scale, attrs:el.firstElementChild?.dataset || {}};
    });
    return {items,plan};
  }
  function finish() {
    if (!active) return;
    const group = active;
    active = null;
    for (const animation of group.animations) animation.cancel();
    for (const undo of group.cleanup) undo();
    delete stage.dataset.animating;
    delete stage.dataset.paused;
    document.querySelector('#next').disabled = window.frameIndex===frames.length-1;
  }
  function play(old, frame, previous, back) {
    if (!old || !Element.prototype.animate) return;
    const {plan,items}=old;
    const settings = plan.motion;
    const reverse = back && settings.backward==='reverse';
    const transition = back && !reverse ? settings.backward : settings.transition;
    const group = active = {animations:[],cleanup:[]};
    const split=new Map();
    const keyframes=new Map();
    const scheduled=new WeakSet();
    function run(el,keys,opts,delay=0,direction='normal') {
      const duration=parseFloat(opts.duration);
      if (!keys || (!duration && !delay)) return;
      // A later cue must not overwrite an earlier cue during its delay.
      const fill=scheduled.has(el)?'forwards':'both';
      const easing=opts.easing==='ease-in-out'&&opts.effectRole?
        getComputedStyle(stage).getPropertyValue('--ease-'+opts.effectRole).trim()||opts.easing:opts.easing;
      const animation=el.animate(keys,{duration,delay,easing,fill,direction});
      group.animations.push(animation);
      scheduled.add(el);
    }
    function units(el,unit) {
      if (!split.has(el)) split.set(el,window.uzumeUnits(el,unit,group.cleanup));
      return split.get(el);
    }
    function effect(el,name,opts,delay=0,invert=false) {
      if (!name || name==='none') return;
      opts={...opts,effectRole:name.endsWith('out')?'exit':'enter'};
      const dir=invert?'reverse':'normal';
      if (name==='chars') {
        const chars=units(el,'char');
        if (chars.length) {
          const step=parseInt(opts.duration)/(chars.length+1);
          chars.forEach((span,i)=>run(span,[{opacity:0},{opacity:1}],
            {...opts,duration:step*2},delay+i*step,dir));
          return;
        }
      }
      if (custom.has(name)) return run(el,custom.get(name)(el,opts),opts,delay,dir);
      if (!keyframes.has(name)) {
        const probe=document.createElement('div');
        el.append(probe);
        probe.style.animationName=['fade','chars'].includes(name)?'fade-in':name;
        probe.style.animationDuration='1s';
        const keys=probe.getAnimations()[0]?.effect.getKeyframes();
        probe.remove();
        if (!keys) console.warn('Unknown animation:',name);
        keyframes.set(name,keys);
      }
      run(el,keyframes.get(name),opts,delay,dir);
    }
    function timeline(el,cues,opts,invert) {
      for (const cue of cues) {
        const parts=cue.unit?units(el,cue.unit):[];
        const targets=parts.length?parts:[el];
        targets.forEach((node,index)=>effect(node,cue.name,{...opts,duration:cue.duration},
          cue.delay+index*(cue.stagger||0),invert));
      }
    }
    function move(el,from,to,scale,opts) {
      opts={...opts,effectRole:'move'};
      const x=(from.left-to.left)/scale, y=(from.top-to.top)/scale;
      const sx=from.width/to.width || 1, sy=from.height/to.height || 1;
      if (!to.width || !to.height || !(x || y || sx!==1 || sy!==1)) return;
      run(el,[{transformOrigin:'0 0',transform:'translate('+x+'px,'+y+'px) scale('+sx+','+sy+')'},
              {transformOrigin:'0 0',transform:'none'}],opts);
    }
    function morphCode(el, prior, opts) {
      const code=el.querySelector('pre code');
      const diff=plan.code?.[el.dataset.key];
      if (!code || !diff || !prior.starts.size) return;
      const original=[...code.childNodes];
      const text=code.textContent;
      const before=el.getBoundingClientRect();
      const pieces=[];
      let reordered=false;
      const content=document.createDocumentFragment();
      function append(value,move) {
        if (!value.trim()) {content.append(value);return}
        const span=document.createElement('span');
        span.textContent=value;
        if (move) {
          span.dataset.ast=move.kind;
          span.style.position='relative';
          pieces.push([span,prior.starts.get(move.from),move.from]);
        } else {
          run(span,[{opacity:0},{opacity:0,offset:.55},{opacity:1}],opts);
        }
        content.append(span);
      }
      let pos=0;
      for (const m of diff.moves.sort((a,b)=>a.to-b.to)) {
        if (pieces.length && m.from < pieces.at(-1)[2]) reordered=true;
        append(text.slice(pos,m.to));
        append(text.slice(m.to,m.to+m.length),m);
        pos=m.to+m.length;
      }
      append(text.slice(pos));
      code.replaceChildren(content);
      group.cleanup.push(()=>code.replaceChildren(...original));
      const box=el.getBoundingClientRect();
      if (box.height!==before.height || code.parentElement.scrollWidth>code.parentElement.clientWidth+1) {
        code.replaceChildren(...original);
        return;
      }
      // Project the old glyphs into the new block's local coordinates.
      // The parent already moves and scales, so applying the screen delta
      // directly to each piece would translate it twice.
      const sx=box.width/prior.rect.width, sy=box.height/prior.rect.height;
      for (const [span,from] of pieces) if (from) {
        const to=span.getBoundingClientRect();
        const x=(box.left+(from.left-prior.rect.left)*sx-to.left)/prior.scale;
        const y=(box.top+(from.top-prior.rect.top)*sy-to.top)/prior.scale;
        if (!x && !y) continue;
        // On a reorder, let the right-hand expression clear the left column
        // before it crosses into it. The return trip follows the same path.
        const path=[{left:x+'px',top:y+'px'}];
        if (reordered && Math.abs(x)>1 && Math.abs(y)>1) {
          path.push({left:Math.max(0,x)+'px',top:(x>0?0:y)+'px'});
        }
        path.push({left:'0px',top:'0px'});
        run(span,path,opts);
      }
      const copy=ghost(prior);
      const oldCode=copy.querySelector('pre code');
      oldCode.parentElement.style.background='transparent';
      oldCode.parentElement.style.boxShadow='none';
      const oldText=oldCode.textContent;
      oldCode.replaceChildren();
      let cursor=0;
      for (const m of diff.moves.sort((a,b)=>a.from-b.from)) {
        const hidden=document.createElement('span');
        hidden.style.visibility='hidden';
        hidden.textContent=oldText.slice(m.from,m.from+m.length);
        oldCode.append(oldText.slice(cursor,m.from),hidden);
        cursor=m.from+m.length;
      }
      oldCode.append(oldText.slice(cursor));
      run(copy,[{opacity:1},{opacity:0,offset:.4},{opacity:0}],opts);
    }
    function ghost(item) {
      const clone=item.el.cloneNode(true);
      clone.inert=true;
      Object.assign(clone.style,{position:'absolute',pointerEvents:'none',
        left:(item.rect.left-item.origin.left)/item.scale+'px',top:(item.rect.top-item.origin.top)/item.scale+'px',
        width:item.rect.width/item.scale+'px'});
      stage.append(clone);
      group.cleanup.push(()=>clone.remove());
      return clone;
    }
    try {
      const current=blocks(frame);
      const remaining=new Set(items);
      const exact=new Map(items.map(item=>[item.el.dataset.key,item]));
      plan.timeline.sort((a,b)=>a.delay-b.delay);
      const cuesFor=el=>plan.timeline.filter(c=>c.target===el.dataset.key);
      if (!['none','morph'].includes(transition)) {
        if (reverse) {
          const layer=previous.firstElementChild.cloneNode(true);
          layer.inert=true;
          Object.assign(layer.style,{position:'absolute',inset:0});
          stage.append(layer);
          group.cleanup.push(()=>layer.remove());
          effect(layer,transition,settings,0,true);
        } else effect(frame,transition,settings);
      }
      for (const el of current) {
        const attrs=el.firstElementChild?.dataset || {};
        const opts={...settings,...attrs};
        const mode=back ? (reverse?transition:opts.backward) : opts.transition;
        const prior=exact.get(plan.matches[el.dataset.key]);
        const cues=reverse && prior ? cuesFor(prior.el) : back ? [] : cuesFor(el);
        remaining.delete(prior);
        if (cues.length) {
          timeline(el,cues,opts,reverse);
        } else if (mode==='morph' && prior) {
          if (el.classList.contains('code') && prior.starts.size) {
            morphCode(el,prior,opts);
          } else if (!el.classList.contains('component') && prior.el.textContent!==el.textContent) {
            effect(ghost(prior),'fade-out',opts);
            run(el,[{opacity:0},{opacity:1}],opts);
          }
          move(el,prior.rect,el.getBoundingClientRect(),prior.scale,opts);
        } else if (!prior && (mode==='morph' || (!back && attrs.enter))) {
          effect(el,reverse?opts.exit:opts.enter,opts,0,reverse);
        } else if (mode!==transition) effect(el,mode,opts);
      }
      for (const item of remaining) {
        const opts={...settings,...item.attrs};
        if (item.el.classList.contains('component')) continue;
        const cues=reverse?cuesFor(item.el):[];
        if (cues.length) {
          const copy=ghost(item);
          timeline(copy,cues,opts,true);
        } else if (transition==='morph' || (!back && item.attrs.exit)) {
          effect(ghost(item),reverse?opts.enter:opts.exit,opts,0,reverse);
        }
      }
    } catch (error) { console.warn('Animation skipped',error); finish(); return; }
    if (!group.animations.length) return finish();
    if (reverse) {
      const end=Math.max(...group.animations.map(a=>a.effect.getComputedTiming().endTime));
      for (const a of group.animations) {
        const {delay,duration}=a.effect.getTiming();
        a.effect.updateTiming({delay:end-delay-duration});
      }
    }
    stage.dataset.animating='true';
    document.querySelector('#next').disabled=false;
    Promise.allSettled(group.animations.map(a=>a.finished)).then(()=>{ if (active===group) finish(); });
  }
  window.motion={snapshot,play,finish};
})();
