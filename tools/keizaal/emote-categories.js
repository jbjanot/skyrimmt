// Keizaal emote wheel, SkyrimMT additions (injected by scripts/keizaal.sh): category tabs above the library's cards,
// the wheel left of the library, and its key as a toggle.
// Works on the DOM only, never on Keizaal's app.js: a card is recognised by its image (assets/animations/<name>.png),
// its drag & drop and the wheel stay Keizaal's. An emote missing from CATS (a Keizaal update) lands in "Autres".
(() => {
  const CATS = {
    'Poses': 'idle-crossedarms handsbehindback handonchin staticpose-a nervous shy fidget barcounter walllean leantable sitledge sitcross laiddown warmhands warmhandssitting warmarms study lookfar examine peekcorner-left peekcorner-right kneel wipebrow note bookreading playdoll',
    'Parler': 'talk-a talk-b talk-c talk-d spectator-talking handonchin response-positive response-negative mesmerize',
    'Gestes': 'wave salute silentbow getattention pointfar pointclose pointfar2 response-positive response-negative apologize hug holdright give take laugh crying surrender ceremony-chest ceremony-welcome',
    'Émotions': 'crying shy laugh hug apologize taunt1 taunt2 taunt3 taunt4',
    'Hostile': 'taunt1 taunt2 taunt3 taunt4 stab defensivegesture standoffish whinekick',
    'Fête': 'war-cheer spectator-cheer shieldcheer clapping applaud3 applaud4 applaud5 applaud-sarcastic toast cicerodance1 cicerodance2 pray getattention',
    'Taverne': 'drink bardrinking toast eating drinktray barcounter',
    'Lecture': 'note bookreading ledger writetable study',
    'Musique': 'drum lute flute blowhorn-imperial blowhorn-stormcloak pray',
    'Métiers': 'sweeping hoe chiselkneeling chiselstanding hammertable hammerwall scrapebark bucketfill stonepickup pickup pickup-ground pullchain carrypot drinktray flowernet cleansword lockpick searchchest searchtable sell',
    'Blessé': 'injured wounded1 wounded2 wounded3 cough bleedout playdead cower boundknees executionee blessingkneel',
    'Rituel': 'pray blessingkneel kneel meditate ceremony-welcome ceremony-blessing ceremony-chest handcut blacksacrament ritualspell ritualskull1 ritualskull2 mesmerize',
  };
  const ALL = 'Toutes', OTHER = 'Autres', KEY = 'skyrimmt-emote-category';
  const tags = {};   // image name -> "cat cat …" (attribute values, ~= matches one word)
  Object.keys(CATS).forEach((c, i) => CATS[c].split(' ').forEach((n) => { tags[n] = (tags[n] ? tags[n] + ' ' : '') + 'c' + i; }));
  const names = Object.keys(CATS).concat(OTHER);
  const id = (c) => (c === OTHER ? 'other' : 'c' + Object.keys(CATS).indexOf(c));
  let current = localStorage.getItem(KEY) || ALL;
  if (current !== ALL && names.indexOf(current) < 0) current = ALL;

  const css = document.createElement('style');
  css.textContent =
    '.skmt-cats{display:flex;flex-wrap:wrap;gap:.35rem;margin-top:.9rem;flex-shrink:0}' +
    '.skmt-cats button{padding:.28rem .6rem;border:1px solid rgba(201,170,110,.35);border-radius:999px;background:rgba(0,0,0,.35);' +
    'color:rgba(232,220,195,.8);font:inherit;font-size:.74rem;letter-spacing:.08em;text-transform:uppercase;cursor:pointer}' +
    '.skmt-cats button:hover{border-color:rgba(201,170,110,.8);color:#f3e6c4}' +
    '.skmt-cats button.on{border-color:#c9aa6e;background:rgba(201,170,110,.22);color:#f3e6c4}' +
    '.skmt-cats.searching button{opacity:.45}' +
    // whole titles on the cards (Keizaal cuts them to one line with "…"); their box sits at the card's bottom, so a
    // second line grows upwards
    'button[data-skmt-card] .line-clamp-1{display:block!important;-webkit-line-clamp:none!important;overflow:visible!important}';
  const filter = document.createElement('style');
  document.head.append(css, filter);

  let bar = null;
  function makeBar() {
    const b = document.createElement('div');
    b.className = 'skmt-cats font-serif';
    [ALL].concat(names).forEach((c) => {
      const btn = document.createElement('button');
      btn.type = 'button'; btn.textContent = c; btn.dataset.cat = c;
      btn.addEventListener('click', () => { current = c; localStorage.setItem(KEY, c); apply(); });
      b.append(btn);
    });
    return b;
  }

  function apply() {
    document.querySelectorAll('button img[src*="assets/animations/"]').forEach((img) => {   // library and wheel
      const b = img.closest('button');
      if (!b.hasAttribute('data-skmt-card')) b.setAttribute('data-skmt-card', '');
    });
    const cards = Array.from(document.querySelectorAll('.pause-panel button.cursor-grab img[src*="assets/animations/"]'));
    let others = 0;
    cards.forEach((img) => {
      const n = img.getAttribute('src').split('/').pop().replace(/\.png$/, '');
      const t = tags[n] || 'other';
      if (t === 'other') others++;
      const card = img.closest('button');
      if (card.dataset.emcat !== t) card.dataset.emcat = t;
    });
    if (cards.length) {
      const scroll = cards[0].closest('button').parentElement.parentElement;   // grid -> its scrolling box
      if (!bar || bar.nextElementSibling !== scroll) { if (bar) bar.remove(); bar = makeBar(); scroll.before(bar); }
      // the library stays open (keizaal.sh's panel-open patch): centre the wheel in the space left of it. Keizaal's own
      // width for that panel ("w-[34rem] max-w-[38vw]"), in CSS so it follows the interface size setting (rem)
      // ponytail: shifted even if that patch stopped applying after a Keizaal update (keizaal.sh warns then)
      const screen = scroll.closest('.pause-panel').parentElement.parentElement;
      if (!screen.style.paddingRight) screen.style.paddingRight = 'min(34rem, 38vw)';
    }
    if (!bar) return;
    // typing a name searches every emote: the category would hide what the search finds
    const input = bar.parentElement && bar.parentElement.querySelector('input');
    const searching = !!(input && input.value);
    bar.classList.toggle('searching', searching);
    Array.from(bar.children).forEach((b) => {
      b.classList.toggle('on', b.dataset.cat === current);
      if (b.dataset.cat === OTHER) b.style.display = others || current === OTHER ? '' : 'none';
    });
    const rule = searching || current === ALL ? ''
      : '.pause-panel button[data-emcat]:not([data-emcat~="' + id(current) + '"]){display:none!important}';
    if (filter.textContent !== rule) filter.textContent = rule;
  }

  // The emote key as a toggle: the game calls the menu store's releaseAnimationHold when the key comes up, which
  // closed the wheel. Now that release keeps it open (pinned); the next press toggles it shut, its release closes it
  // and gives the game its focus back, as Keizaal's own close does. Playing an emote closes it too.
  function closeWheel() {
    window.useMenuStore.setState({ animationOpen: false, animationPinned: false });
    if (window.skyrimPlatform) window.skyrimPlatform.sendMessage('release-browser-focus');
  }
  let toggled = false;
  function toggleKey() {
    const m = window.useMenuStore;
    if (toggled || !m || typeof m.getState().releaseAnimationHold !== 'function') return;
    toggled = true;
    m.setState({ releaseAnimationHold: () => (m.getState().animationOpen ? m.setState({ animationPinned: true }) : closeWheel()) });
  }
  document.addEventListener('click', (e) => {   // after React's own click handler, which plays the emote
    const b = e.target.closest && e.target.closest('button');
    if (toggled && b && b.querySelector('img[src*="assets/animations/"]')) setTimeout(closeWheel, 0);
  });

  let queued = false;
  new MutationObserver(() => {
    if (queued) return;
    queued = true;
    setTimeout(() => { queued = false; toggleKey(); apply(); }, 30);   // batches React's bursts of DOM changes
  }).observe(document.body, { childList: true, subtree: true });
  document.addEventListener('input', apply, true);
})();
