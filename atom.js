'use strict';

// An illustrative projection, not a literal trajectory. Each plane corresponds
// to one occupied shell and carries the dataset's exact number of electrons.
class AtomView {
  constructor(canvas, reduce) {
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');
    this.reduce = reduce;
    this.visible = true;
    this.angle = 0;
    this.yaw = 0;
    this.pitch = 0;
    this.vx = this.vy = this.burst = 0;
    this.selected = null;
    this.frame = 0;
    this.last = 0;
    this.playing = !reduce.matches;
    try { this.manuallyPaused = localStorage.getItem('pt-atom-paused') === 'yes'; } catch {}
    this.playing &&= !this.manuallyPaused;
    this.stars = this.makeStars();
    this.tick = this.tick.bind(this);
    this.bindDrag();
    this.observer = new ResizeObserver(() => this.resize());
    this.observer.observe(canvas);
    this.visibility = new IntersectionObserver(entries => {
      this.visible = entries[0].isIntersecting;
      this.invalidate();
    });
    this.visibility.observe(canvas);
    document.addEventListener('visibilitychange', () => this.invalidate());
    reduce.addEventListener('change', () => {
      this.vx = this.vy = this.burst = 0;
      this.playing = !reduce.matches && !this.manuallyPaused;
      this.onMotionChange?.(this.playing);
      this.invalidate();
    });
  }

  resize() {
    const {width, height} = this.canvas.getBoundingClientRect();
    const scale = Math.min(window.devicePixelRatio || 1, 2.5);
    if (this.w === width && this.h === height && this.scale === scale) return;
    this.w = width;
    this.h = height;
    this.scale = scale;
    this.canvas.width = Math.round(width * this.scale);
    this.canvas.height = Math.round(height * this.scale);
    this.invalidate();
  }

  toggle() {
    this.playing = !this.playing;
    this.manuallyPaused = !this.playing;
    try { localStorage.setItem('pt-atom-paused', this.playing ? 'no' : 'yes'); } catch {}
    this.vx = this.vy = this.burst = 0;
    this.onMotionChange?.(this.playing);
    this.invalidate();
  }

  highlight(index) {
    this.selected = index;
    this.invalidate();
  }

  pulse() {
    if (!this.reduce.matches && this.playing) this.burst = 1;
    this.invalidate();
  }

  setElement(el, accent, light) {
    if (this.el !== el) {
      this.selected = null;
      this.el = el;
      const n = el.shells.length;
      this.orbits = el.shells.map((count, i) => {
        const outer = n - 1 - i;
        const radius = n === 1 ? .93 : 1 - .54 * outer / (n - 1);
        // Orient the foremost shells to avoid foreshortening into a single line.
        const theta = [-32, 47, -67, 76, 5, 32, -8][outer] * Math.PI / 180;
        const tilt = [.35,.34,.48,.63,.65,.52,.7][outer];
        const c = Math.cos(theta), s = Math.sin(theta);
        return {
          a: [radius * c, radius * s, 0],
          b: [-radius * s * tilt, radius * c * tilt, radius * Math.sqrt(1 - tilt * tilt)],
          count, i, outer, radius
        };
      });
      this.nucleus = this.makeNucleus(el.number);
    }
    if (accent !== this.color || light !== this.light) {
      this.light = light;
      this.color = accent;
      this.buildSprites();
    }
    if (this.w == null) this.resize();
    this.invalidate();
  }

  makeStars() {
    // Deterministic, so changing an element never flickers the background.
    let seed = 3629;
    const random = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
    return Array.from({length: 164}, () => {
      const a = random() * Math.PI * 2;
      const r = .22 + random() * .92;
      return {x: Math.cos(a)*r, y: Math.sin(a)*r*.85, size: .15+random()*.52, alpha: .08+random()*.45, offset: random()*6.28};
    });
  }

  makeNucleus(z) {
    // A stylized luminous core. The beads give it depth, not an isotope count.
    if (z === 1) return [{ x: 0, y: 0, z: 0, r: .132, pearl: false }];
    const count = Math.min(32, 3 + Math.ceil(Math.sqrt(z)*3.8));
    const scale = .102 + Math.min(.049, z * .002);
    return Array.from({length: count}, (_,i) => {
      const y = (i + .5) * 2 / count - 1;
      const base = Math.sqrt(1 - y*y);
      const phi = i * 2.39996323;
      return { x: base*Math.cos(phi)*scale, y: y*scale, z: base*Math.sin(phi)*scale,
        r: scale*(.32 + 1.14 / Math.sqrt(count)), pearl: i%3 === 1 };
    });
  }

  buildSprites() {
    const color = this.color;
    // The two tints share the category hue in the core, with a cooler edge
    // and a warmer reflected light on opposite sides of the glass.
    const mix = (a,b,fraction) => {
      const rgb = [1,3,5].map(i => {
        const v = parseInt(a.slice(i,i+2),16), w = parseInt(b.slice(i,i+2),16);
        return Math.round(v+(w-v)*fraction).toString(16).padStart(2,'0');
      });
      return '#' + rgb.join('');
    };
    const cool = mix(color,'#4bffff',.58);
    const rim = mix(color,'#7f69ff',.55);
    this.cool = cool;
    this.rim = rim;
    const light = this.light;
    const sprite = (stops, x = .5, y = .5, body = false) => {
      const pic = document.createElement('canvas');
      pic.width = pic.height = 96;
      const ctx = pic.getContext('2d');
      const gradient = ctx.createRadialGradient(96*x,96*y,0,48,48,47);
      for (const [at,value] of stops) gradient.addColorStop(at,value);
      ctx.fillStyle = gradient;
      ctx.beginPath();
      ctx.arc(48,48,47,0,Math.PI*2);
      ctx.fill();
      if (body) {
        ctx.fillStyle = '#ffffffbd';
        ctx.beginPath();
        ctx.ellipse(30,22,9,4.6,-.52,0,Math.PI*2);
        ctx.fill();
      }
      return pic;
    };
    this.bloom = sprite([[0,color],[.2,color+'92'],[.58,color+'24'],[1,color+'00']]);
    this.spark = sprite(light ?
      [[0,'#fff'],[.13,'#fff'],[.195,color],[.23,color],[.29,color+'56'],[.55,color+'15'],[1,color+'00']] :
      [[0,'#fff'],[.125,'#fff'],[.17,'#eaffff'],[.22,cool],[.28,color+'ac'],[.55,color+'36'],[1,color+'00']]);
    this.core = sprite([[0,'#f9ffff'],[.22,cool],[.56,color],[.84,mix(rim,'#08122e',.68)],[.97,rim],[1,'#f2fbff']],.27,.23,true);
    this.pearl = sprite([[0,'#fff'],[.38,'#e2faff'],[.6,mix(cool,'#ffffff',.44)],[.81,rim],[1,'#f6ffff']],.28,.26,true);
    this.halo = sprite([[0,'#fff'],[.1,'#ffffffc0'],[.3,cool+'92'],[.58,rim+'23'],[1,color+'00']]);
  }

  bindDrag() {
    const node = this.canvas;
    node.addEventListener('pointerdown', e => {
      if (!e.isPrimary || e.button !== 0) return;
      node.setPointerCapture(e.pointerId);
      this.drag = { id:e.pointerId, x:e.clientX, y:e.clientY, time:e.timeStamp };
      this.vx = this.vy = 0;
    });
    node.addEventListener('pointermove', e => {
      const prev = this.drag;
      if (!prev || prev.id !== e.pointerId) return;
      const dt = Math.max(6,e.timeStamp - prev.time) / 1000;
      const dx = (e.clientX - prev.x) * 3.4 / this.w;
      const dy = (e.clientY - prev.y) * 3.4 / this.h;
      this.yaw += dx;
      this.pitch += dy;
      this.vx = this.vx * .48 + dx / dt * .52;
      this.vy = this.vy * .48 + dy / dt * .52;
      this.drag = {id:e.pointerId, x:e.clientX, y:e.clientY, time:e.timeStamp};
      this.invalidate();
    });
    const release = e => {
      if (!this.drag || e.pointerId !== this.drag.id) return;
      const inertia = this.playing && !this.reduce.matches && e.timeStamp - this.drag.time < 65 && e.type === 'pointerup';
      this.drag = null;
      const factor = inertia ? Math.min(1, 4/Math.hypot(this.vx,this.vy)) : 0;
      this.vx *= factor;
      this.vy *= factor;
      this.invalidate();
    };
    node.addEventListener('pointerup', release);
    node.addEventListener('lostpointercapture', release);
    node.addEventListener('pointercancel', release);
    node.addEventListener('dblclick', () => {
      this.yaw = this.pitch = this.vx = this.vy = 0;
      this.invalidate();
    });
  }

  invalidate() {
    this.dirty = true;
    this.schedule();
  }

  schedule() {
    if (!this.frame && this.visible && !document.hidden) this.frame = requestAnimationFrame(this.tick);
  }

  tick(now) {
    this.frame = 0;
    if (!this.visible || document.hidden || !this.el || !this.w || !this.h) return;
    const moving = this.drag || Math.abs(this.vx) + Math.abs(this.vy) > .015;
    // Render idle motion at a capped cadence; pointer updates always win.
    if (!this.dirty && now - this.last < (moving || this.burst ? 14 : 1000/30 - 1)) {
      this.schedule();
      return;
    }
    const dt = Math.min(.05,(now - this.last)/1000);
    this.last = now;
    this.dirty = false;
    if (this.playing) this.angle += dt;
    this.burst = Math.max(0, this.burst - dt*1.75);
    if (!this.drag && moving) {
      const decay = Math.exp(-5.4*dt);
      this.yaw += this.vx * (1-decay)/5.4;
      this.pitch += this.vy * (1-decay)/5.4;
      this.vx *= decay;
      this.vy *= decay;
    }
    this.draw();
    if (this.playing || this.burst || (moving && !this.drag)) this.schedule();
  }

  draw() {
    const ctx = this.ctx;
    const size = Math.min(this.w*.421, this.h*.536);
    ctx.setTransform(this.scale,0,0,this.scale,0,0);
    ctx.clearRect(0,0,this.w,this.h);
    ctx.translate(this.w*.5,this.h*.5);
    const pitch = this.pitch + .07*Math.sin(this.angle*.29);
    const yaw = this.yaw + .08*Math.sin(this.angle*.21);
    const cx = Math.cos(pitch), sx = Math.sin(pitch);
    const cy = Math.cos(yaw), sy = Math.sin(yaw);
    function project([x,y,z]) {
      const depth = z*cy - x*sy;
      return [size*1.135*(x*cy+z*sy), size*1.07*(y*cx-depth*sx), y*sx+depth*cx];
    }
    const planes = this.orbits.map(orbit => {
      const a = project(orbit.a), b = project(orbit.b);
      return { ...orbit, a, b, near: Math.atan2(b[2],a[2]) };
    });
    // Fit the projected ellipses, including drag orientations at steep angles.
    const fit = Math.min(1, ...planes.flatMap(({a,b}) => [
      this.w * .444 / Math.hypot(a[0],b[0]), this.h * .43 / Math.hypot(a[1],b[1])
    ]));
    ctx.scale(fit,fit);
    this.drawBackground(ctx, size);
    const dots = [];
    for (const orbit of planes) {
      const step = 2*Math.PI / orbit.count;
      const direction = orbit.i % 2 === 0 ? 1 : -1;
      const start = this.angle * direction * (.32 + .16/ orbit.radius) + orbit.i * .86 + .45;
      for (let i=0; i<orbit.count; i++) {
        const t = start + step*i;
        const z = orbit.a[2]*Math.cos(t)+orbit.b[2]*Math.sin(t);
        dots.push({orbit, t, z, direction});
      }
    }
    for (const front of [false,true]) {
      for (const plane of planes) this.drawOrbit(ctx,plane,front);
      for (const dot of dots) if ((dot.z >= 0) === front) this.drawElectron(ctx,dot,size);
      if (!front) this.drawCore(ctx,project,size);
    }
    ctx.globalAlpha = 1;
  }

  drawBackground(ctx, size) {
    ctx.globalAlpha = (this.light ? .17 : .4) + this.burst*.25;
    ctx.drawImage(this.bloom,-size,-size*.85,size*2,size*1.7);
    if (!this.light) {
      ctx.globalCompositeOperation = 'screen';
      ctx.globalAlpha = .45;
      ctx.save();
      ctx.rotate(-.56);
      ctx.drawImage(this.halo,-size*1.08,-size*.29,size*2.16,size*.58);
      ctx.globalAlpha = .24;
      ctx.drawImage(this.halo,-size*1.08,-size*.026,size*2.16,size*.052);
      ctx.restore();
      ctx.globalCompositeOperation = 'source-over';
    }
    ctx.fillStyle = this.color;
    for (const dust of this.stars) {
      ctx.globalAlpha = dust.alpha * (.7+.3*Math.sin(this.angle*.7 + dust.offset));
      const r = dust.size * size/82;
      ctx.beginPath();
      ctx.arc(dust.x*size*1.18,dust.y*size,r,0,2*Math.PI);
      ctx.fill();
    }
    if (this.burst) {
      ctx.globalAlpha = this.burst*.45;
      ctx.lineWidth = 1;
      ctx.strokeStyle = this.color;
      ctx.beginPath();
      ctx.ellipse(0,0,(1.08-this.burst*.89)*size,(.91-this.burst*.69)*size,0,0,2*Math.PI);
      ctx.stroke();
    }
  }

  trace(ctx, plane, start, end, segments, ratio=1) {
    ctx.beginPath();
    for (let i=0; i<=segments; i++) {
      const t = start + (end-start)*i/segments;
      const x = Math.cos(t)*ratio, y = Math.sin(t)*ratio;
      ctx.lineTo(plane.a[0]*x+plane.b[0]*y,plane.a[1]*x+plane.b[1]*y);
    }
  }

  drawOrbit(ctx, plane, front) {
    const focused = this.selected == null || this.selected === plane.i;
    const start = plane.near + (front ? -.5 : .5)*Math.PI;
    const opacity = (focused ? 1 : .14) * (front ? .86 : .44);
    ctx.strokeStyle = this.light ? this.color : plane.outer%2 === 0 ? this.cool : this.rim;
    ctx.globalAlpha = opacity * (this.light ? .08 : .2);
    ctx.lineWidth = 3.1;
    this.trace(ctx,plane,start,start+Math.PI,56);
    ctx.stroke();
    ctx.lineWidth = .92;
    ctx.globalAlpha = opacity;
    ctx.stroke();
    ctx.globalAlpha = opacity*.42;
    ctx.lineWidth = .5;
    this.trace(ctx,plane,start,start+Math.PI,56,1.034);
    ctx.stroke();
    if (plane.outer < 2 && !this.light) {
      ctx.globalAlpha = opacity*.18;
      this.trace(ctx,plane,start,start+Math.PI,56,.95);
      ctx.stroke();
    }
  }

  drawElectron(ctx, {orbit,t,z,direction}, size) {
    const x = orbit.a[0]*Math.cos(t) + orbit.b[0]*Math.sin(t);
    const y = orbit.a[1]*Math.cos(t) + orbit.b[1]*Math.sin(t);
    const focused = this.selected == null || this.selected === orbit.i;
    const bold = orbit.outer === 0 || this.selected === orbit.i;
    const r = Math.max(1.22, (bold ? 4.15 : orbit.count > 15 ? 1.6 : 2.34) * size/98 * (1 + z*.37));
    const opacity = (focused ? 1 : .15) * Math.min(1,.88+.42*z);
    const length = direction*Math.min(.71,3.35/orbit.count);
    ctx.strokeStyle = this.light ? this.color : '#e2f4ff';
    ctx.lineWidth = bold ? 1.57 : .96;
    const steps = bold && orbit.count < 10 ? 6 : 3;
    for (let i=0; i<steps; i++) {
      ctx.globalAlpha = opacity*.8*(1 - i/steps);
      this.trace(ctx,orbit,t-length*i/steps,t-length*(i+1)/steps,4);
      ctx.stroke();
    }
    ctx.globalAlpha = opacity;
    ctx.drawImage(this.spark,x-r*5,y-r*5,r*10,r*10);
    if (bold && !this.light && z > 0) {
      ctx.globalCompositeOperation = 'screen';
      ctx.drawImage(this.halo,x-r*6,y-r*.85,r*12,r*1.7);
      ctx.globalCompositeOperation = 'source-over';
    }
    if (this.light) {
      ctx.fillStyle = this.color;
      ctx.beginPath();
      ctx.arc(x,y,r*.55,0,2*Math.PI);
      ctx.fill();
    }
  }

  drawCore(ctx, project, size) {
    const a = this.angle * .19;
    const beads = this.nucleus.map(b => {
      const [x,y,z] = project([b.x*Math.cos(a)+b.z*Math.sin(a),b.y,b.z*Math.cos(a)-b.x*Math.sin(a)]);
      return {...b,x:x*.88,y:y*.94,z};
    }).sort((a,b) => a.z - b.z);
    ctx.globalAlpha = this.selected == null ? 1 : .45;
    const radius = size*.52;
    ctx.drawImage(this.bloom,-radius,-radius,radius*2,radius*2);
    for (const bead of beads) {
      const r = bead.r*size*(1+this.burst*.09);
      ctx.drawImage(bead.pearl ? this.pearl : this.core,bead.x-r,bead.y-r,r*2,r*2);
    }
    if (!this.light) {
      ctx.globalCompositeOperation = 'screen';
      ctx.globalAlpha = .68;
      ctx.drawImage(this.halo,-size*.37,-size*.37,size*.74,size*.74);
      ctx.globalAlpha = .36;
      ctx.drawImage(this.halo,-size*.85,-size*.04,size*1.7,size*.08);
      ctx.globalCompositeOperation = 'source-over';
    }
    ctx.globalAlpha = 1;
  }
}
