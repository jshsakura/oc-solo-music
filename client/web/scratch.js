// 판을 손으로 돌릴 때의 소리입니다. 앱(Dart)이 window.soloScratch 를 부릅니다.
(function () {
  var ctx, node, opening, rest;

  function open() {
    if (opening) return opening;
    var Ctx = window.AudioContext || window.webkitAudioContext;
    if (!Ctx) return (opening = Promise.resolve(false));
    // 아이폰의 무음 스위치가 스크래치 소리만 끄지 않게, 음악과 같은 갈래로 냅니다.
    try { if (navigator.audioSession) navigator.audioSession.type = 'playback'; } catch (e) { /* 없는 브라우저 */ }
    ctx = new Ctx({ latencyHint: 'interactive' });
    if (!ctx.audioWorklet) return (opening = Promise.resolve(false));
    return (opening = ctx.audioWorklet.addModule('scratch-worklet.js').then(function () {
      node = new AudioWorkletNode(ctx, 'solo-groove', { numberOfInputs: 0, outputChannelCount: [2] });
      node.connect(ctx.destination);
      return true;
    }).catch(function () { return false; }));
  }

  function post(m, move) { open().then(function (ok) { if (ok) node.port.postMessage(m, move || []); }); }

  // 쓰지 않을 때는 소리 장치를 쉬게 해서 배터리를 아낍니다.
  function sleepSoon() {
    clearTimeout(rest);
    rest = setTimeout(function () { if (ctx && ctx.state === 'running') ctx.suspend(); }, 1500);
  }
  function wake() {
    clearTimeout(rest);
    if (ctx && ctx.state !== 'running') ctx.resume().catch(function () {});
  }

  // 브라우저는 손이 닿은 순간에만 소리를 허락합니다. 첫 손길에 미리 열어 두면 첫 스크래치부터 소리가 납니다.
  function unlock() {
    ['touchend', 'click', 'keydown'].forEach(function (n) { window.removeEventListener(n, unlock, true); });
    open();
    wake();
    sleepSoon();
  }
  ['touchend', 'click', 'keydown'].forEach(function (n) { window.addEventListener(n, unlock, true); });

  window.soloScratch = {
    chunk: function (n, pcm) { post({ type: 'chunk', n: n, pcm: pcm }, [pcm]); },
    clear: function () { if (node) post({ type: 'clear' }); },
    move: function (secs, speed, cruise) { open(); wake(); post({ type: 'move', secs: secs, speed: speed, cruise: cruise }); },
    tick: function () { open(); wake(); post({ type: 'tick' }); sleepSoon(); },
    end: function () { post({ type: 'end' }); sleepSoon(); },
  };
})();
