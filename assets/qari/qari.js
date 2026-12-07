/*
 * IQRA QARI: the app's guide, a young Qari drawn as an SVG illustration and
 * animated by moving its parts. No libraries.
 *
 *   const qari = IqraQari.mount(element, { view: 'full', scene: true });
 *   qari.play('recite');                        // see IqraQari.actions
 *   qari.play('point', { dir: 'left', level: 'up' });
 *   qari.play('stern', { level: 2 });           // 1 gentle .. 3 strict
 *   qari.play('dua', { hold: true });           // hands raised in dua
 *   qari.say('Assalamu alaikum!');              // talks, emits 'say'
 *   qari.setCaption('بِسْمِ ٱللَّهِ');           // Arabic above his head
 *   qari.lookAt(x, y);                          // -1..1 each
 *   qari.on('done', name => ...);
 */
(function () {
  'use strict';
  const NS = 'http://www.w3.org/2000/svg';
  const RAD = Math.PI / 180;

  const C = {
    skin: '#F3C8A2', skinLight: '#FADDC2', skinShade: '#E2A780', skinLine: '#C4835E',
    blush: '#F2948A', hair: '#35241A', brow: '#4A2F21', lash: '#22150E',
    irisIn: '#8A5631', irisOut: '#2C170C',
    cloth: '#FFFFFF', clothShade: '#E6EBEF', clothLine: '#C3CDD6',
    teal: '#227C9E', tealDark: '#17607C', gold: '#D8AC4F', goldDark: '#B0852F',
    lip: '#B4574B', mouth: '#7A2A26', tongue: '#E1817A',
    cover: '#1F6B52', coverDark: '#144A39', page: '#FFF6E2', pageLine: '#E2CFA8',
    wood: '#BE8752', woodDark: '#8C5A2E', woodLine: '#6B4320',
    bg: '#E3F0F3', bgLine: '#CFE3E9',
  };
  const BISMILLAH = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ';
  const ARABIC_FONT = '"Amiri", "KFGQPC Uthman Taha Naskh", "Noto Naskh Arabic", "Geeza Pro", serif';
  const VIEWS = { full: '-40 0 480 540', bust: '78 66 244 236' };

  // Arms are drawn for his right arm (screen left) and mirrored for the
  // left. a1 swings the upper arm out from hanging down, a2 bends the
  // forearm from there, fs shortens the forearm when it points at us, ha is
  // the hand's own angle and hf how much it holds that angle instead of
  // following the forearm. Angles are degrees.
  const REST = {
    hr: 0, hx: 0, hy: 0, ex: 0, ey: 0, lid: 0, br: 0, ba: 0, c: 5, mw: 12, o: 0,
    Ra1: 11.4, Ra2: -71, Rfs: 0.75, Rha: -32, Rhf: 1, Rhand: 'rest',
    La1: 11.4, La2: -71, Lfs: 0.75, Lha: -32, Lhf: 1, Lhand: 'rest',
  };
  const pose = (over) => Object.assign({}, REST, over);

  const POSES = {
    idle: pose({}),
    recite: pose({ hy: 4, ey: 0.9, lid: 0.55, br: 0.15, c: 2, mw: 11 }),
    wave: pose({ Ra1: 95, Ra2: 72, Rfs: 1, Rhf: 0, Rhand: 'open', c: 7, o: 0.45, mw: 14, br: 0.5, hr: -3 }),
    talk: pose({ Ra1: 22, Ra2: -112, Rfs: 0.9, Rha: -150, Rhf: 0.6, Rhand: 'open', c: 4, br: 0.3 }),
    listen: pose({ Ra1: 150, Ra2: 50, Rfs: 1, Rhf: 0, Rhand: 'open', hr: -6, ex: 0.6, ey: -0.2,
      br: 0.45, c: 2, mw: 10 }),
    think: pose({ Ra1: -33, Ra2: -128, Rfs: 1, Rhf: 0, Rhand: 'point', hr: 5, ex: 0.6, ey: -0.7,
      br: 0.3, c: 0, mw: 8 }),
    celebrate: pose({ Ra1: 11, Ra2: -131, Rfs: 0.95, Rha: 0, Rhf: 1, Rhand: 'thumb',
      c: 7, o: 0.55, mw: 15, lid: 0.25, br: 0.5, hy: -2 }),
    dua: pose({ Ra1: -21.6, Ra2: -82.5, Rfs: 0.85, Rha: -5, Rhf: 1, Rhand: 'dua',
      La1: -21.6, La2: -82.5, Lfs: 0.85, Lha: -5, Lhf: 1, Lhand: 'dua',
      hy: 3, ey: 0.75, lid: 0.45, br: 0.2, c: 3, mw: 10 }),
    stern: pose({ Ra1: 22, Ra2: -194, Rfs: 1, Rhf: 0, Rhand: 'point', ba: 12, br: -0.25, c: -3, mw: 10 }),
  };

  // How long each one-off action lasts before he goes back to idle.
  const TIMED = { wave: 2.6, nod: 1.6, shake: 1.6, celebrate: 3, stern: 2.8, dua: 5 };

  function pointPose(dir, level) {
    const A = dir === 'right' ? 'L' : 'R';
    const toward = dir === 'right' ? 1 : -1;
    const p = pose({
      hr: 4 * toward, ex: toward, c: 6, br: 0.35,
      ey: level === 'up' ? -0.6 : level === 'down' ? 0.6 : 0,
    });
    p[A + 'a1'] = { up: 138, mid: 120, down: 55 }[level] || 120;
    p[A + 'a2'] = level === 'down' ? 5 : 15;
    p[A + 'fs'] = 1;
    p[A + 'hf'] = 0;
    p[A + 'hand'] = 'point';
    return p;
  }

  // --- drawing -----------------------------------------------------------------

  // Hands are drawn with the wrist at 0,0 and the fingers along +y. Each
  // shape is outlined once as a whole (a wide stroke under a plain fill), so
  // only its silhouette and the drawn creases show.
  const nail = (x, y) => `<ellipse cx="${x}" cy="${y}" rx="1.8" ry="2.2" fill="${C.skinLight}" stroke="none"/>`;
  const solid = (shapes) => `<g stroke="${C.skinLine}" stroke-width="2.8">${shapes}</g><g stroke="none">${shapes}</g>`;
  const crease = (d, color) => `<path d="${d}" fill="none" stroke="${color || C.skinLine}" stroke-width="1.1" stroke-linecap="round"/>`;
  // An open hand drawn upright, wrist at 0,0 and fingers up. The palm and the
  // four fingers are one outline, the fingers side by side with short lines
  // between their tips, and the thumb grows out of the -x side, turned out by
  // thumbTurn degrees. tops are the fingertips' heights. back shows the back
  // of the hand (nails and knuckles) instead of the palm.
  function openHand(tops, thumbTurn, back) {
    const xs = [-9.2, -3.1, 3, 8.9];
    let d = `M-8 10L-8.6 2C-11.6 -2 -12.6 -12 -12.2 -21L-12.2 ${tops[0] + 3}`;
    let marks = '';
    xs.forEach((x, i) => {
      d += `A3 3 0 0 1 ${x + 3} ${tops[i] + 3}`;
      if (i < 3) {
        const valley = Math.max(tops[i], tops[i + 1]) + 5;
        d += `L${x + 3} ${valley}L${xs[i + 1] - 3} ${tops[i + 1] + 3}`;
        marks += crease(`M${x + 3.05} ${valley}V${valley + 6}`);
      }
      if (back) marks += nail(x, tops[i] + 4.2) + crease(`M${x - 1.6} -20Q${x} -21.6 ${x + 1.6} -20`, C.skinShade);
    });
    d += 'L12.2 -20C12.6 -12 11.8 -3 8.6 2L8 10Z';
    const thumb = `<path transform="translate(-10.4 -9) rotate(${thumbTurn})"` +
      ' d="M-3.9 2C-4.1 -5 -3.7 -10 -3 -12.5A3 3 0 0 1 3 -12.5C3.5 -8 3.7 -3 3.9 2Z"/>';
    const palmSide = back ? '' :
      `<ellipse cx="0.5" cy="-12" rx="7.5" ry="6.5" fill="${C.skinShade}" opacity="0.35" stroke="none"/>` +
      crease('M-8.5 -17.5Q0 -14.5 9.5 -19', C.skinShade);
    return solid(`<path d="${d}"/>` + thumb) + palmSide + marks;
  }
  // Hands that hang from the arm have their fingers along +y.
  const down = (svg) => `<g transform="scale(1 -1)">${svg}</g>`;
  const HANDS = {
    open: down(openHand([-36, -39, -38, -32.5], -42, false)),
    point: '<g transform="scale(1.06)">' + solid('<rect x="-8" y="-9" width="16" height="12" rx="3"/>' +
        '<rect x="-12.2" y="8" width="6.2" height="24" rx="3.1"/>' +
        '<path d="M-12 0Q-14 13 -9 20Q1 25 10.5 20Q13.5 11 11.5 0Q0 -2.5 -12 0Z"/>' +
        '<rect x="-6.4" y="12" width="6.4" height="10.5" rx="3.2"/><rect x="-0.2" y="11.5" width="6.4" height="10.5" rx="3.2"/>' +
        '<rect x="5.6" y="10.5" width="5.8" height="9.5" rx="2.9"/>') +
      nail(-9.1, 28.5) + crease('M-0.1 14.5V20.5') + crease('M5.8 14V19.5') +
      `<rect x="-13" y="4" width="6.4" height="13" rx="3.2" transform="rotate(-62 -10 6)" stroke="${C.skinLine}" stroke-width="1.3"/></g>`,
    // An open palm turned up towards his face, as in dua, drawn upright: the
    // wrist is below. The thumb is on the outside, the little finger inside.
    // Raised clear of the cuff, with the wrist bending up out of the sleeve.
    dua: `<g transform="scale(1.06) translate(0 -9)">${openHand([-37.5, -40, -39, -33.5], -30, false)}</g>`,
    // A thumbs-up seen from the knuckles, drawn upright: the wrist is below.
    thumb: '<g transform="scale(1.06)">' + solid('<rect x="-8" y="-3" width="16" height="12" rx="3"/>' +
        '<rect x="-11" y="-28" width="21" height="28" rx="7"/>' +
        '<rect x="-12.5" y="-28" width="22" height="7.2" rx="3.6"/><rect x="-12.5" y="-21.2" width="22" height="7" rx="3.5"/>' +
        '<rect x="-12" y="-14.6" width="21" height="7" rx="3.5"/><rect x="-11" y="-8.2" width="18.5" height="6.8" rx="3.4"/>' +
        '<rect x="0.5" y="-44" width="7.4" height="20" rx="3.7" transform="rotate(8 4 -26)"/>') +
      crease('M-11 -21.2H7M-10.5 -14.6H6.5M-9.5 -8.2H5') + nail(6.2, -39.5) + crease('M0.8 -27Q4 -25 8 -27', C.skinShade) + '</g>',
    // Resting on the mushaf, back of the hand up: turned round, so the thumb is inside.
    rest: `<g transform="rotate(180)">${openHand([-31, -33, -32.5, -28.5], -24, true)}</g>`,
  };

  // A rounded sleeve from p1 to p2, w1 and w2 half-widths.
  function capsule(p1, p2, w1, w2) {
    const dx = p2[0] - p1[0], dy = p2[1] - p1[1], L = Math.hypot(dx, dy) || 1;
    const nx = -dy / L, ny = dx / L;
    const f = (v) => v.toFixed(2);
    return `M${f(p1[0] + nx * w1)} ${f(p1[1] + ny * w1)}L${f(p2[0] + nx * w2)} ${f(p2[1] + ny * w2)}` +
      `A${w2} ${w2} 0 0 0 ${f(p2[0] - nx * w2)} ${f(p2[1] - ny * w2)}` +
      `L${f(p1[0] - nx * w1)} ${f(p1[1] - ny * w1)}A${w1} ${w1} 0 0 0 ${f(p1[0] + nx * w1)} ${f(p1[1] + ny * w1)}Z`;
  }

  function mouthPath(w, c, o) {
    const cx = 200, cy = 241, y = cy - c;
    const up = cy + c * 0.15 - o;
    const lo = cy + c * 0.9 + o * 15;
    return { d: `M${cx - w} ${y}Q${cx} ${up} ${cx + w} ${y}Q${cx} ${lo} ${cx - w} ${y}Z`, up, lo };
  }

  function eyeLid(cx, cy, lid) {
    const end = cy - 1 + lid * 4, ctrl = cy - 22 + lid * 33;
    return {
      lash: `M${cx - 14.5} ${end}Q${cx} ${ctrl} ${cx + 14.5} ${end}`,
      crease: `M${cx - 11} ${end - 7}Q${cx} ${ctrl - 8} ${cx + 11} ${end - 7}`,
      fill: `M${cx - 20} ${cy - 20}L${cx + 20} ${cy - 20}L${cx + 20} ${end}L${cx + 14.5} ${end}` +
        `Q${cx} ${ctrl} ${cx - 14.5} ${end}L${cx - 20} ${end}Z`,
    };
  }

  function eye(u, side, cx, cy) {
    return `<g>
      <ellipse data-k="white${side}" cx="${cx}" cy="${cy}" rx="14" ry="16" fill="#fff"/>
      <g clip-path="url(#${u}eye${side})">
        <ellipse cx="${cx}" cy="${cy - 15}" rx="16" ry="8" fill="#E9DCD6"/>
        <g data-k="iris${side}">
          <circle cx="${cx}" cy="${cy + 0.5}" r="10.6" fill="url(#${u}iris)"/>
          <circle cx="${cx}" cy="${cy + 0.5}" r="10.6" fill="none" stroke="#24120A" stroke-width="1.4"/>
          <path d="M${cx - 6.5} ${cy + 5.5}Q${cx} ${cy + 10.5} ${cx + 6.5} ${cy + 5.5}" fill="none"
            stroke="#C08A55" stroke-width="2" stroke-linecap="round" opacity="0.7"/>
          <circle cx="${cx}" cy="${cy + 0.5}" r="4.8" fill="#120804"/>
          <ellipse cx="${cx + 3.6}" cy="${cy - 3.8}" rx="3.4" ry="3.1" fill="#fff"/>
          <circle cx="${cx - 3.8}" cy="${cy + 4.4}" r="1.4" fill="#fff" opacity="0.85"/>
        </g>
        <path data-k="lid${side}" fill="${C.skin}"/>
      </g>
      <path data-k="crease${side}" fill="none" stroke="${C.skinShade}" stroke-width="1.4" stroke-linecap="round" opacity="0.8"/>
      <path data-k="lash${side}" fill="none" stroke="${C.lash}" stroke-width="3.4" stroke-linecap="round"/>
    </g>`;
  }

  // Torso and crossed legs under the thobe. Each shoulder is a circle of
  // radius 16 round the arm's joint, the same circle the sleeve starts with,
  // so the shoulder keeps one smooth outline however the arm turns.
  const TORSO = 'M168 266C148 268 126 272 116.6 278L106.8 284.9A16 16 0 0 0 100 298C100 318 104 380 110 432' +
    'L290 432C296 380 300 318 300 298A16 16 0 0 0 293.2 284.9L283.4 278C274 272 252 268 232 266Q200 286 168 266Z';
  const LAP_EDGE = 'M104 404C76 416 50 438 40 466C32 488 44 504 66 506L334 506C356 504 368 488 360 466' +
    'C350 438 324 416 296 404';
  const LAP = `<path d="${LAP_EDGE}Q200 396 104 404Z"/>`;
  // A bare foot tucked under the knee, seen from its inner side: the heel
  // and ankle go under the thobe, the toes point out.
  function foot(right) {
    const m = right ? ' transform="matrix(-1 0 0 1 400 0)"' : '';
    return `<g${m} fill="${C.skin}" stroke="${C.skinLine}" stroke-width="1.6" stroke-linejoin="round">
        <circle cx="88.5" cy="497.5" r="3.6"/><circle cx="94.5" cy="495.5" r="3.6"/><circle cx="100.5" cy="494" r="3.4"/>
        <path d="M148 486C132 488 116 491 104 494C96 495.5 88 497 84 499.5C79 502.5 78.5 509 84 511C89 512.8 96 511.5 103 511
          C112 510.5 118 508.5 126 509.5C134 510.5 140 513.5 146 512.5Z"/>
        <path d="M86 503Q90 499.5 95 501" fill="none" stroke="${C.skinShade}" stroke-width="1.2" stroke-linecap="round"/>
        <ellipse cx="81.6" cy="504.6" rx="1.7" ry="2.3" fill="${C.skinLight}" stroke="none"/>
        <path d="M86 510.4C94 511.4 100 510.2 104 509.6M112 508.6Q120 507 128 508.2" fill="none" stroke="#F7C3B4" stroke-width="2" stroke-linecap="round"/>
        <path d="M120 495Q126 492 132 493" fill="none" stroke="${C.skinShade}" stroke-width="1.2" stroke-linecap="round"/>
      </g>`;
  }

  // A child's face: full cheeks and a soft, rounded chin.
  const HEAD = 'M200 100C252 100 280 138 280 186C280 214 270 234 252 248C238 258 220 263 200 263' +
    'C180 263 162 258 148 248C130 234 120 214 120 186C120 138 148 100 200 100Z';
  function ear() {
    return `<path d="M130 176C118 166 106 174 107 191C108 208 117 219 131 214Z" fill="${C.skin}"
        stroke="${C.skinLine}" stroke-width="1.6" stroke-linejoin="round"/>
      <path d="M126 184C118 181 113 189 115 198C116.5 205 121 209 127 207" fill="${C.skinShade}" opacity="0.7"
        stroke="${C.skinLine}" stroke-width="1.5" stroke-linecap="round"/>
      <path d="M122 191Q119 196 123 200" fill="none" stroke="${C.skinLine}" stroke-width="1.3" stroke-linecap="round"/>`;
  }
  // Short hair showing under the kufi at the temple, down to a sideburn.
  function hair(u) {
    return `<path d="M122.5 160L152 157.5C145 162 140 169 138.5 176C137.5 180 137 184 135 187.5Q131.5 190.5 128.5 187
        C124.5 180 122 170 122.5 160Z" fill="url(#${u}hair)"/>
      <path d="M130 164Q129.5 174 131 183M137 163Q134.5 170 134.5 178M144 161.5Q140 165 138 170" fill="none"
        stroke="#6A4834" stroke-width="1.1" stroke-linecap="round" opacity="0.8"/>`;
  }

  const KUFI = 'M124 149C121 113 156 92 200 92C244 92 279 113 276 149Q200 136 124 149Z';
  // Gold diamonds that follow the curve of the kufi's band.
  function bandDiamonds() {
    let out = '';
    for (let i = 0; i < 11; i++) {
      const t = (i + 0.5) / 11, mt = 1 - t;
      const x = mt * mt * 123.5 + 2 * mt * t * 200 + t * t * 276.5;
      const y = mt * mt * 156 + 2 * mt * t * 143 + t * t * 156;
      const w = 4.6 * Math.sin(Math.PI * (0.12 + 0.76 * t)) + 0.6;
      out += `<path d="M${x.toFixed(1)} ${(y - 4.6).toFixed(1)}L${(x + w).toFixed(1)} ${y.toFixed(1)}` +
        `L${x.toFixed(1)} ${(y + 4.6).toFixed(1)}L${(x - w).toFixed(1)} ${y.toFixed(1)}Z" fill="${C.gold}"/>`;
    }
    return out;
  }

  function template(u, font) {
    const book = `
      <path d="M86 344L200 388L200 396L86 352Z" fill="${C.page}" stroke="${C.pageLine}"/>
      <path d="M84 350L200 394L200 450L96 404Z" fill="url(#${u}cover)" stroke="#123D30" stroke-width="1.5" stroke-linejoin="round"/>
      <path d="M97 360L190 396L190 438L105 402Z" fill="none" stroke="${C.gold}" stroke-width="1.6"/>
      <path d="M146 390L154 401L146 412L138 401Z" fill="${C.gold}"/>
      <circle cx="146" cy="401" r="2.2" fill="${C.coverDark}"/>`;
    return `
    <defs>
      <radialGradient id="${u}skin" cx="45%" cy="38%" r="68%">
        <stop offset="0" stop-color="${C.skinLight}"/><stop offset="0.65" stop-color="${C.skin}"/>
        <stop offset="1" stop-color="${C.skinShade}"/>
      </radialGradient>
      <radialGradient id="${u}iris" cx="50%" cy="62%" r="60%">
        <stop offset="0" stop-color="#A86B3A"/><stop offset="0.55" stop-color="${C.irisIn}"/>
        <stop offset="1" stop-color="${C.irisOut}"/>
      </radialGradient>
      <linearGradient id="${u}hair" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#2E1E15"/><stop offset="1" stop-color="#4A3224"/>
      </linearGradient>
      <radialGradient id="${u}blush">
        <stop offset="0" stop-color="${C.blush}" stop-opacity="0.55"/><stop offset="1" stop-color="${C.blush}" stop-opacity="0"/>
      </radialGradient>
      <linearGradient id="${u}cloth" x1="0" x2="1">
        <stop offset="0" stop-color="${C.clothShade}"/><stop offset="0.3" stop-color="#fff"/>
        <stop offset="0.7" stop-color="#fff"/><stop offset="1" stop-color="#DCE3E9"/>
      </linearGradient>
      <linearGradient id="${u}kufi" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" stop-color="#fff"/><stop offset="0.6" stop-color="#F5F7F8"/>
        <stop offset="1" stop-color="#DCE3E8"/>
      </linearGradient>
      <pattern id="${u}knit" width="7" height="7" patternUnits="userSpaceOnUse">
        <circle cx="3.5" cy="3.5" r="1.7" fill="none" stroke="#D9E0E6" stroke-width="0.8"/>
      </pattern>
      <pattern id="${u}band" width="14" height="20" patternUnits="userSpaceOnUse" y="132">
        <rect width="14" height="20" fill="${C.teal}"/>
        <path d="M7 4L12 10L7 16L2 10Z" fill="${C.gold}"/><circle cx="7" cy="10" r="1.7" fill="${C.tealDark}"/>
      </pattern>
      <linearGradient id="${u}cover" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="${C.cover}"/><stop offset="1" stop-color="${C.coverDark}"/>
      </linearGradient>
      <linearGradient id="${u}wood" x1="0" x2="1">
        <stop offset="0" stop-color="${C.wood}"/><stop offset="1" stop-color="${C.woodDark}"/>
      </linearGradient>
      <linearGradient id="${u}lap" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#fff"/><stop offset="0.7" stop-color="#F6F8FA"/><stop offset="1" stop-color="${C.clothShade}"/>
      </linearGradient>
      <clipPath id="${u}torsoClip"><path d="${TORSO}"/></clipPath>
      <clipPath id="${u}lapClip">${LAP}</clipPath>
      <filter id="${u}soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>
      <clipPath id="${u}eyeL"><ellipse data-k="clipL" cx="171" cy="198" rx="14" ry="16"/></clipPath>
      <clipPath id="${u}eyeR"><ellipse data-k="clipR" cx="229" cy="198" rx="14" ry="16"/></clipPath>
      <clipPath id="${u}mouth"><path data-k="mouthClip"/></clipPath>
    </defs>

    <g data-k="scene">
      <path d="M44 520V222Q44 74 200 40Q356 74 356 222V520Z" fill="${C.bg}"/>
      <path d="M78 520V224Q78 102 200 70Q322 102 322 224V520" fill="none" stroke="${C.bgLine}" stroke-width="7"/>
      <path d="M98 520V228Q98 122 200 92Q302 122 302 228V520" fill="none" stroke="${C.bgLine}" stroke-width="2.5"/>
    </g>
    <text data-k="caption" x="200" y="34" text-anchor="middle" direction="rtl"
      font-family='${font}' font-size="27" fill="${C.teal}"></text>

    <g data-k="mat">
      <ellipse cx="200" cy="514" rx="206" ry="21" fill="${C.teal}" stroke="${C.tealDark}" stroke-width="2"/>
      <ellipse cx="200" cy="514" rx="192" ry="15" fill="none" stroke="${C.gold}" stroke-width="1.6" stroke-dasharray="7 4"/>
      <ellipse cx="200" cy="507" rx="170" ry="9" fill="#0B3A4C" opacity="0.35" filter="url(#${u}soft)"/>
    </g>

    <g data-k="body">
      <path d="M183 232L183 274Q200 284 217 274L217 232Z" fill="${C.skin}" stroke="${C.skinLine}" stroke-width="1.6"/>
      <path d="M183 244Q200 262 217 244L217 234L183 234Z" fill="${C.skinShade}"/>
      <g fill="none" stroke="${C.clothLine}" stroke-width="4.4" stroke-linejoin="round">
        <path d="${TORSO}"/><path data-k="uoR"/><g transform="matrix(-1 0 0 1 400 0)"><path data-k="uoL"/></g>
      </g>
      <path d="${TORSO}" fill="url(#${u}cloth)"/>
      <g clip-path="url(#${u}torsoClip)" fill="${C.clothShade}">
        <ellipse cx="200" cy="272" rx="44" ry="14"/>
        <path d="M300 296Q280 340 284 430L304 430Z"/>
        <path d="M100 296Q116 340 112 430L96 430Z" opacity="0.6"/>
      </g>
      <path d="M150 306Q160 322 158 344M250 306Q240 322 242 344M128 404Q156 396 176 408M272 404Q244 396 224 408"
        fill="none" stroke="${C.clothLine}" stroke-width="1.5" stroke-linecap="round"/>
      <g data-k="legs">
        <g fill="url(#${u}lap)">${LAP}</g>
        <path d="${LAP_EDGE}" fill="none" stroke="${C.clothLine}" stroke-width="2.2" stroke-linejoin="round"/>
        <path d="M108 410Q200 426 292 410" fill="none" stroke="${C.clothLine}" stroke-width="1.5" stroke-linecap="round"/>
        <g clip-path="url(#${u}lapClip)" fill="${C.clothShade}">
          <path d="M30 496Q200 482 370 496L370 520L30 520Z"/>
          <path d="M40 470Q64 484 98 486Q66 494 40 488Z" opacity="0.8"/>
          <path d="M360 470Q336 484 302 486Q334 494 360 488Z" opacity="0.8"/>
        </g>
        <path d="M64 456Q92 446 126 452M336 456Q308 446 274 452M110 488Q150 478 178 486M290 488Q250 478 222 486"
          fill="none" stroke="${C.clothLine}" stroke-width="1.5" stroke-linecap="round"/>
        ${foot(false)}${foot(true)}
        <path d="M122 488Q200 474 278 488Q286 500 278 510Q200 518 122 510Q114 500 122 488Z" fill="url(#${u}lap)"
          stroke="${C.clothLine}" stroke-width="2" stroke-linejoin="round"/>
      </g>

      <path d="M193 281L207 281L207 374Q200 379 193 374Z" fill="${C.teal}" stroke="${C.tealDark}" stroke-width="1.3" stroke-linejoin="round"/>
      <path d="M196 284V372M204 284V372" stroke="${C.gold}" stroke-width="0.9" opacity="0.8"/>
      <g fill="${C.gold}" stroke="${C.goldDark}" stroke-width="0.8">
        <circle cx="200" cy="298" r="3.4"/><circle cx="200" cy="320" r="3.4"/><circle cx="200" cy="342" r="3.4"/>
      </g>
      <path d="M166 265Q200 290 234 265" fill="none" stroke="${C.tealDark}" stroke-width="8.5" stroke-linecap="round"/>
      <path d="M166 265Q200 290 234 265" fill="none" stroke="${C.teal}" stroke-width="5.5" stroke-linecap="round"/>
      <path d="M168 268.5Q200 292 232 268.5" fill="none" stroke="${C.gold}" stroke-width="1.2" stroke-linecap="round"/>

      ${upperTemplate('R')}
      <g transform="matrix(-1 0 0 1 400 0)">${upperTemplate('L')}</g>

      <g data-k="head">
        <g data-k="ears">${ear()}<g transform="matrix(-1 0 0 1 400 0)">${ear()}</g></g>
        <path d="${HEAD}" fill="url(#${u}skin)" stroke="${C.skinLine}" stroke-width="1.6"/>
        <path d="M279 176C279 222 252 258 200 263C242 251 266 222 268 174Z" fill="${C.skinShade}" opacity="0.45"/>
        <ellipse cx="200" cy="254" rx="10" ry="3.5" fill="${C.skinLight}" opacity="0.45" filter="url(#${u}soft)"/>
        ${hair(u)}<g transform="matrix(-1 0 0 1 400 0)">${hair(u)}</g>
        <path d="M124 163Q200 150 276 163Q200 161 124 171Z" fill="${C.skinShade}" opacity="0.55"/>

        <g data-k="face">
          <ellipse cx="150" cy="226" rx="18" ry="11" fill="url(#${u}blush)"/>
          <ellipse cx="250" cy="226" rx="18" ry="11" fill="url(#${u}blush)"/>
          ${eye(u, 'L', 171, 198)}
          ${eye(u, 'R', 229, 198)}
          <path data-k="browL" d="M155.5 175.5Q166 163 183 165Q187 166 185.5 170Q172 168.5 157.5 177Q154.5 178 155.5 175.5Z" fill="${C.brow}"/>
          <path data-k="browR" d="M244.5 175.5Q234 163 217 165Q213 166 214.5 170Q228 168.5 242.5 177Q245.5 178 244.5 175.5Z" fill="${C.brow}"/>
          <path d="M204 205Q208.5 213 207 220" fill="none" stroke="${C.skinShade}" stroke-width="2" stroke-linecap="round"/>
          <ellipse cx="200" cy="219.5" rx="7.5" ry="5" fill="${C.skinShade}" opacity="0.35"/>
          <path d="M193.5 221Q200 226.5 206.5 221" fill="none" stroke="${C.skinLine}" stroke-width="2" stroke-linecap="round"/>
          <path d="M195.5 221.5Q196.5 223 197.6 222.8M204.5 221.5Q203.5 223 202.4 222.8" fill="none" stroke="${C.skinLine}"
            stroke-width="1.6" stroke-linecap="round"/>
          <ellipse cx="199" cy="215.5" rx="2.8" ry="2.1" fill="#fff" opacity="0.6"/>
          <path data-k="lipShade" fill="none" stroke="${C.skinShade}" stroke-width="1.6" stroke-linecap="round" opacity="0.5"/>
          <path data-k="dimples" fill="none" stroke="${C.skinShade}" stroke-width="1.5" stroke-linecap="round"/>
          <path data-k="mouth" fill="${C.mouth}" stroke="${C.lip}" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>
          <g clip-path="url(#${u}mouth)">
            <rect data-k="teeth" x="180" width="40" height="5" fill="#fff"/>
            <ellipse data-k="tongue" cx="200" rx="7" ry="4.5" fill="${C.tongue}"/>
          </g>
        </g>

        <path d="${KUFI}" fill="url(#${u}kufi)" stroke="${C.clothLine}" stroke-width="2" stroke-linejoin="round"/>
        <path d="${KUFI}" fill="url(#${u}knit)"/>
        <path d="M200 94Q207 114 206 140M200 94Q193 114 194 140M200 94Q160 102 142 142M200 94Q240 102 258 142"
          fill="none" stroke="#E1E7EB" stroke-width="1.3"/>
        <path d="M146 130Q150 108 180 98" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round"/>
        <path d="M124 148Q200 135 276 148L277 164Q200 151 123 164Z" fill="${C.teal}"
          stroke="${C.tealDark}" stroke-width="1.5" stroke-linejoin="round"/>
        ${bandDiamonds()}
        <path d="M125 150Q200 137 275 150M124 162Q200 149 276 162" fill="none" stroke="${C.gold}" stroke-width="1.2"/>
        <circle cx="200" cy="93.5" r="3.4" fill="${C.teal}" stroke="${C.tealDark}" stroke-width="1"/>
      </g>
    </g>

    <g transform="translate(200 512) scale(0.72) translate(-200 -512)">
      <path d="M150 430L176 430L268 512L236 512Z" fill="url(#${u}wood)" stroke="${C.woodLine}" stroke-width="1.5" stroke-linejoin="round"/>
      <path d="M250 430L224 430L132 512L164 512Z" fill="url(#${u}wood)" stroke="${C.woodLine}" stroke-width="1.5" stroke-linejoin="round"/>
      <path d="M182 470Q200 448 218 470" fill="none" stroke="${C.woodLine}" stroke-width="2"/>
      ${book}
      <g transform="matrix(-1 0 0 1 400 0)">${book}</g>
      <path d="M196 392L204 392L204 452L196 452Z" fill="${C.coverDark}"/>
    </g>

    <g data-k="armR"></g>
    <g data-k="armL" transform="matrix(-1 0 0 1 400 0)"></g>`;
  }

  // His upper arms belong to the body: outlined together with the torso so the
  // shoulders are one shape, with the sleeve's edges drawn below the shoulder.
  function upperTemplate(A) {
    return `<g data-k="upper${A}">
        <path data-u="F" fill="${C.clothShade}"/><path data-u="H" fill="#fff"/>
        <path data-u="edges" fill="none" stroke="${C.clothLine}" stroke-width="2.2" stroke-linecap="round"/>
        <path data-u="fold" fill="none" stroke="${C.clothLine}" stroke-width="1.4" stroke-linecap="round"/>
      </g>`;
  }

  // The forearm is drawn over everything. The end of the upper arm is drawn
  // again under it, cut to a circle round the elbow, so the elbow has no seam.
  function armTemplate(u, A) {
    const clip = `clip-path="url(#${u}elbow${A})"`;
    return `<clipPath id="${u}elbow${A}"><circle data-a="clip" r="26"/></clipPath>
      <g fill="none" stroke="${C.clothLine}" stroke-width="4.4" stroke-linejoin="round">
        <path data-a="elbowE" ${clip}/><path data-a="foreE"/>
      </g>
      <g ${clip}><path data-a="elbowF" fill="${C.clothShade}"/><path data-a="elbowH" fill="#fff"/></g>
      <path data-a="foreF" fill="${C.clothShade}"/><path data-a="foreH" fill="#fff"/>
      <path data-a="folds" fill="none" stroke="${C.clothLine}" stroke-width="1.4" stroke-linecap="round"/>
      <path data-a="opening" fill="${C.tealDark}"/>
      <g data-a="hand" fill="${C.skin}" stroke-linejoin="round"></g>
      <path data-a="cuff" fill="${C.teal}" stroke="${C.tealDark}" stroke-width="1.4" stroke-linejoin="round"/>
      <path data-a="trim" fill="none" stroke="${C.gold}" stroke-width="1.6" stroke-linecap="round"/>`;
  }

  let mounts = 0;

  function mount(container, options) {
    options = options || {};
    const u = `iq${++mounts}-`;
    const font = options.arabicFont || ARABIC_FONT;
    const svg = document.createElementNS(NS, 'svg');
    svg.setAttribute('preserveAspectRatio', 'xMidYMid meet');
    svg.style.display = 'block';
    svg.style.width = '100%';
    svg.style.height = '100%';
    svg.innerHTML = template(u, font);
    container.appendChild(svg);
    const $ = (k) => svg.querySelector(`[data-k="${k}"]`);
    const arms = {};
    for (const A of ['R', 'L']) {
      const g = $('arm' + A);
      g.innerHTML = armTemplate(u, A);
      const part = (k) => g.querySelector(`[data-a="${k}"]`);
      const up = $('upper' + A), upart = (k) => up.querySelector(`[data-u="${k}"]`);
      arms[A] = {
        upper: [$('uo' + A), part('elbowE'), upart('F'), part('elbowF')], upperH: [upart('H'), part('elbowH')],
        edges: upart('edges'), shoulderFold: upart('fold'), clip: part('clip'),
        fore: [part('foreE'), part('foreF')], foreH: part('foreH'), folds: part('folds'),
        cuff: part('cuff'), trim: part('trim'), opening: part('opening'), hand: part('hand'), shape: '',
      };
    }
    const el = {
      head: $('head'), face: $('face'), ears: $('ears'), body: $('body'),
      browL: $('browL'), browR: $('browR'), mouth: $('mouth'), mouthClip: $('mouthClip'),
      teeth: $('teeth'), tongue: $('tongue'), lipShade: $('lipShade'), dimples: $('dimples'), caption: $('caption'), scene: $('scene'),
      eyes: [['L', 171], ['R', 229]].map(([s, cx]) => ({
        cx, iris: $('iris' + s), lid: $('lid' + s), lash: $('lash' + s),
        crease: $('crease' + s), white: $('white' + s), clip: $('clip' + s),
      })),
    };

    let view = options.view || 'full';
    let showScene = options.scene !== false;
    let caption = options.caption === undefined ? '' : options.caption;
    function frame() {
      svg.setAttribute('viewBox', VIEWS[view] || VIEWS.full);
      el.scene.style.display = showScene ? '' : 'none';
      el.caption.textContent = view === 'full' ? caption : '';
    }
    frame();

    // --- animation state ---------------------------------------------------
    const current = Object.assign({}, REST);
    let target = POSES.idle;
    let action = 'idle';
    let actionStart = 0;
    let actionLevel = 1;
    let token = 0;
    let talkingUntil = 0;
    let look = { x: 0, y: 0 }, lookNow = { x: 0, y: 0 };
    let nextBlink = 1.5, blinkStart = -1;
    const listeners = {};
    const emit = (name, ...args) => (listeners[name] || []).forEach((f) => f(...args));
    let time = 0, last = performance.now();

    function play(name, opts) {
      opts = opts || {};
      const my = ++token;
      // A nod or shake keeps the pose, unless that was a one-off reaction.
      if ((name === 'nod' || name === 'shake') && TIMED[action]) target = POSES.idle;
      actionStart = time;
      action = name;
      actionLevel = Math.max(1, Math.min(3, opts.level || 1));
      if (name === 'point') {
        target = pointPose(opts.dir || 'left', opts.level || 'mid');
      } else if (name === 'stern') {
        target = pose(Object.assign({}, POSES.stern, {
          ba: 6 + 4 * actionLevel, br: -0.1 - 0.1 * actionLevel, c: -1 - 1.5 * actionLevel,
        }));
      } else if (POSES[name]) {
        target = POSES[name];
      } else if (name !== 'nod' && name !== 'shake') {
        console.warn('IqraQari: unknown action', name);
        return Promise.resolve();
      }
      if (opts.instant) Object.assign(current, target);
      emit('play', name);
      const length = opts.hold ? 0 : TIMED[name];
      if (!length) return Promise.resolve();
      return new Promise((resolve) => {
        setTimeout(() => {
          if (my === token) {
            if (name !== 'nod' && name !== 'shake') target = POSES.idle;
            action = 'idle';
          }
          emit('done', name);
          resolve();
        }, length * 1000);
      });
    }

    function say(text, opts) {
      opts = opts || {};
      const ms = opts.ms || Math.max(1400, Math.min(7000, text.length * 60));
      talkingUntil = time + ms / 1000;
      if (opts.pose) play(opts.pose, opts);
      else if (action === 'idle' || action === 'recite') play('talk');
      emit('say', text, ms);
      const my = token;
      return new Promise((resolve) => setTimeout(() => {
        if (my === token && action === 'talk') play('idle');
        emit('sayEnd', text);
        resolve();
      }, ms));
    }

    function tick(now) {
      const dt = Math.min((now - last) / 1000, 0.05);
      last = now;
      time += dt;
      const k = 1 - Math.exp(-dt * 8);
      for (const key in current) {
        if (typeof current[key] === 'number') current[key] += (target[key] - current[key]) * k;
        else current[key] = target[key];
      }
      lookNow.x += (look.x - lookNow.x) * k;
      lookNow.y += (look.y - lookNow.y) * k;

      const p = Object.assign({}, current);
      const at = time - actionStart;
      const envelope = Math.min(1, at * 3) * Math.min(1, Math.max(0, ((TIMED[action] || 99) - at) * 3));
      const breath = Math.sin(time * 1.8);
      p.hy += breath * 0.8;
      p.hr += Math.sin(time * 0.5) * 1.2 + lookNow.x * 3;
      p.ex = Math.max(-1, Math.min(1, p.ex + lookNow.x));
      p.ey = Math.max(-1, Math.min(1, p.ey - lookNow.y));
      if (action === 'nod') p.hy += 5 * Math.max(0, Math.sin(at * Math.PI * 2 * 1.7)) * envelope;
      if (action === 'shake') p.hr += 7 * Math.sin(at * Math.PI * 2 * 1.8) * envelope;
      if (action === 'wave') p.Ra2 += 18 * Math.sin(at * 9);
      if (action === 'stern') p.Ra2 += 6 * actionLevel * Math.sin(at * 8) * envelope;
      if (action === 'recite') p.hr += Math.sin(time * 0.9) * 1.5;
      if (action === 'celebrate') {
        p.hy -= 3 * Math.abs(Math.sin(at * 6)) * envelope;
        p.Ra2 += 6 * Math.sin(at * 6) * envelope;
      }

      if (time > nextBlink) { blinkStart = time; nextBlink = time + 2.2 + Math.random() * 3; }
      const b = time - blinkStart;
      if (b >= 0 && b < 0.16) p.lid = Math.max(p.lid, Math.sin((b / 0.16) * Math.PI));

      let open = 0;
      if (time < talkingUntil) {
        open = Math.max(0, Math.sin(time * 14) * 0.6 + Math.sin(time * 5.3) * 0.4);
      } else if (action === 'recite' || action === 'dua') {
        open = 0.5 * Math.max(0, Math.sin(time * 6)) * (0.6 + 0.4 * Math.sin(time * 1.7));
      }
      draw(p, open, lookNow);
      requestAnimationFrame(tick);
    }

    function draw(p, open, lk) {
      el.head.setAttribute('transform', `rotate(${p.hr.toFixed(2)} 200 262) translate(${p.hx.toFixed(2)} ${p.hy.toFixed(2)})`);
      el.face.setAttribute('transform', `translate(${(lk.x * 5).toFixed(2)} ${(-lk.y * 3).toFixed(2)})`);
      el.ears.setAttribute('transform', `translate(${(-lk.x * 2).toFixed(2)} 0)`);

      for (const e of el.eyes) {
        const cy = 198 + p.lid * 5, ry = Math.max(0.01, 16 * (1 - p.lid));
        e.white.setAttribute('cy', cy);
        e.white.setAttribute('ry', ry);
        e.clip.setAttribute('cy', cy);
        e.clip.setAttribute('ry', ry);
        e.iris.setAttribute('transform', `translate(${(p.ex * 4.5).toFixed(2)} ${(p.ey * 4.5).toFixed(2)})`);
        const lid = eyeLid(e.cx, 198, p.lid);
        e.lid.setAttribute('d', lid.fill);
        e.lash.setAttribute('d', lid.lash);
        e.crease.setAttribute('d', lid.crease);
      }
      el.browL.setAttribute('transform', `translate(0 ${(-p.br * 4).toFixed(2)}) rotate(${p.ba.toFixed(2)} 170 167)`);
      el.browR.setAttribute('transform', `translate(0 ${(-p.br * 4).toFixed(2)}) rotate(${(-p.ba).toFixed(2)} 230 167)`);

      const m = mouthPath(p.mw, p.c, p.o + open);
      el.mouth.setAttribute('d', m.d);
      // A soft shadow under the lower lip, and dimples when he smiles.
      el.lipShade.setAttribute('d', `M196 ${(m.lo + 6).toFixed(2)}Q200 ${(m.lo + 7.5).toFixed(2)} 204 ${(m.lo + 6).toFixed(2)}`);
      const cy = 241 - p.c, smile = Math.max(0, Math.min(1, (p.c - 5.5) / 1.5));
      el.dimples.setAttribute('opacity', (smile * 0.6).toFixed(2));
      el.dimples.setAttribute('d', `M${(200 - p.mw - 3.5).toFixed(2)} ${(cy - 3).toFixed(2)}q-1.6 3 0.6 5.5` +
        `M${(200 + p.mw + 3.5).toFixed(2)} ${(cy - 3).toFixed(2)}q1.6 3 -0.6 5.5`);
      el.mouthClip.setAttribute('d', m.d);
      const shown = Math.max(0, Math.min(1, (p.o + open - 0.1) * 4));
      el.teeth.setAttribute('y', (m.up - 1.5).toFixed(2));
      el.teeth.setAttribute('opacity', shown);
      el.tongue.setAttribute('cy', (m.lo - 3).toFixed(2));
      el.tongue.setAttribute('opacity', shown);

      for (const A of ['R', 'L']) drawArm(arms[A], p, A);
    }

    function drawArm(a, p, A) {
      const S = [116, 298];
      const a1 = p[A + 'a1'] * RAD, a2 = p[A + 'a2'] * RAD;
      const E = [S[0] - Math.sin(a1) * 62, S[1] + Math.cos(a1) * 62];
      const fl = 56 * p[A + 'fs'];
      const d = [-Math.sin(a1 + a2), Math.cos(a1 + a2)];
      const W = [E[0] + d[0] * fl, E[1] + d[1] * fl];
      const f = (v) => v.toFixed(2);
      const at = (p0, dir, t, n, off) => [p0[0] + dir[0] * t + n[0] * off, p0[1] + dir[1] * t + n[1] * off];
      const n1 = [-Math.cos(a1), -Math.sin(a1)], u1 = [-Math.sin(a1), Math.cos(a1)];
      const n2 = [-d[1], d[0]];
      const upper = capsule(S, E, 16, 13), fore = capsule(E, W, 13, 10.5);
      a.upper.forEach((e) => e.setAttribute('d', upper));
      a.fore.forEach((e) => e.setAttribute('d', fore));
      const upperH = capsule(at(S, u1, 0, n1, 3), at(E, u1, 0, n1, 3), 12.5, 9.5);
      a.upperH.forEach((e) => e.setAttribute('d', upperH));
      const edge = (side) => {
        const w = (t) => (16 + (13 - 16) * t / 62 + 1.1) * side;
        const p0 = at(S, u1, 20, n1, w(20)), p1 = at(S, u1, 62, n1, w(62));
        return `M${f(p0[0])} ${f(p0[1])}L${f(p1[0])} ${f(p1[1])}`;
      };
      a.edges.setAttribute('d', edge(1) + edge(-1));
      a.clip.setAttribute('cx', f(E[0]));
      a.clip.setAttribute('cy', f(E[1]));
      a.foreH.setAttribute('d', capsule(at(E, d, 0, n2, 2.5), at(W, d, 0, n2, 2.5), 9.5, 7.5));
      const fold = (p0, dir, n, t, w) => {
        const a0 = at(p0, dir, t, n, -w + 1), c = at(p0, dir, t + 3, n, -w + 4), b = at(p0, dir, t + 1, n, -w + 8);
        return `M${f(a0[0])} ${f(a0[1])}Q${f(c[0])} ${f(c[1])} ${f(b[0])} ${f(b[1])}`;
      };
      a.folds.setAttribute('d', fold(E, d, n2, fl * 0.4, 12) + fold(E, d, n2, fl * 0.62, 11.4));
      a.shoulderFold.setAttribute('d', fold(S, u1, n1, 40, 14));
      // The cuff is a band round the end of the sleeve, a little wider than
      // it, with the dark of the sleeve's opening round the wrist.
      const C0 = at(W, d, -9, n2, 0);
      const c = [at(C0, d, 0, n2, 11.8), at(W, d, 0, n2, 12.8), at(W, d, 0, n2, -12.8), at(C0, d, 0, n2, -11.8)];
      const bulge = at(W, d, 2.6, n2, 0);
      a.cuff.setAttribute('d', `M${f(c[0][0])} ${f(c[0][1])}L${f(c[1][0])} ${f(c[1][1])}` +
        `Q${f(2 * bulge[0] - (c[1][0] + c[2][0]) / 2)} ${f(2 * bulge[1] - (c[1][1] + c[2][1]) / 2)} ${f(c[2][0])} ${f(c[2][1])}` +
        `L${f(c[3][0])} ${f(c[3][1])}Z`);
      const t0 = at(C0, d, 3, n2, 11.9), t1 = at(C0, d, 3, n2, -11.9);
      a.trim.setAttribute('d', `M${f(t0[0])} ${f(t0[1])}L${f(t1[0])} ${f(t1[1])}`);
      const o0 = at(W, d, 0, n2, 11), o1 = at(W, d, 0, n2, -11), oc = at(W, d, 5.5, n2, 0);
      a.opening.setAttribute('d', `M${f(o0[0])} ${f(o0[1])}Q${f(2 * oc[0] - W[0])} ${f(2 * oc[1] - W[1])} ${f(o1[0])} ${f(o1[1])}Z`);
      const follow = p[A + 'a1'] + p[A + 'a2'];
      const angle = follow + (p[A + 'ha'] - follow) * p[A + 'hf'];
      if (a.shape !== p[A + 'hand']) {
        a.shape = p[A + 'hand'];
        a.hand.innerHTML = HANDS[a.shape];
      }
      a.hand.setAttribute('transform',
        `translate(${(W[0] + d[0]).toFixed(2)} ${(W[1] + d[1]).toFixed(2)}) rotate(${angle.toFixed(2)})`);
    }

    requestAnimationFrame((now) => { last = now; tick(now); });

    return {
      play,
      say,
      setCaption(text) { caption = text || ''; frame(); },
      lookAt(x, y) { look = { x: x || 0, y: y || 0 }; },
      setView(v) { view = v; frame(); },
      setScene(on) { showScene = !!on; frame(); },
      on(name, fn) { (listeners[name] = listeners[name] || []).push(fn); },
      get action() { return action; },
      svg,
    };
  }

  window.IqraQari = {
    mount,
    actions: ['idle', 'recite', 'wave', 'talk', 'point', 'listen', 'think', 'nod',
      'shake', 'celebrate', 'dua', 'stern'],
    BISMILLAH,
  };
})();
