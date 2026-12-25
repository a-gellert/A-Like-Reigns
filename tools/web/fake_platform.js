// Подставная площадка для проверок в браузере (tools/web_smoke.js вставляет файл в страницу).
// Журнал window.__log: всё, что игра сообщила площадке. С ключом --platform=1 ещё и отвечает за неё:
// реклама показывается и закрывается, покупки проходят, таблица рекордов заполнена.
function __spy() {
  var real = window.bridge, log = window.__log, full = window.__fake;
  var bind = function (o, k) { var v = o[k]; return typeof v === 'function' ? v.bind(o) : v; };
  var over = function (o, fake) {
    return new Proxy({}, { get: function (_, k) { return k in fake ? (typeof fake[k] === 'function' && fake[k].get ? fake[k].get() : fake[k]) : bind(o, k); } });
  };
  var wait = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var handlers = {}, emit = function (name, s) { (handlers[name] || []).forEach(function (f) { f(s); }); };
  var parts = {
    platform: over(real.platform, { sendMessage: function (x) { log.push(x); return Promise.resolve(); } })
  };
  if (full) {
    var owned = [], price = { starter: 149, no_ads: 199, heroes_pack: 249, gold_s: 49, gold_m: 129, gold_l: 299 };
    var user = { in: false };
    var show = function (kind, ev, states) {
      log.push('ad:' + kind);
      states.reduce(function (p, s) { return p.then(function () { return wait(s === 'opened' ? 60 : 500); }).then(function () { log.push(kind + ':' + s); emit(ev, s); }); }, Promise.resolve());
    };
    parts.advertisement = over(real.advertisement, {
      isInterstitialSupported: true, isRewardedSupported: true,
      on: function (name, f) { (handlers[name] = handlers[name] || []).push(f); },
      showInterstitial: function () { show('interstitial', 'interstitial_state_changed', ['opened', 'closed']); },
      showRewarded: function (p) { log.push('placement:' + p); show('rewarded', 'rewarded_state_changed', window.__adFail ? ['opened', 'closed'] : ['opened', 'rewarded', 'closed']); }
    });
    parts.payments = over(real.payments, {
      isSupported: true,
      getCatalog: function () { return Promise.resolve(Object.keys(price).map(function (id) { return { id: id, price: price[id] + ' YAN', priceValue: price[id], priceCurrencyCode: 'YAN', priceCurrencyImage: '/icon.png' }; })); },
      purchase: function (id) { log.push('buy:' + id); return wait(200).then(function () { owned.push(id); return { id: id }; }); },
      getPurchases: function () { return Promise.resolve(owned.map(function (id) { return { id: id }; })); },
      consumePurchase: function (id) { log.push('consume:' + id); owned = owned.filter(function (x) { return x !== id; }); return Promise.resolve({}); }
    });
    parts.leaderboards = over(real.leaderboards, {
      type: 'in_game',
      setScore: function (id, v) { log.push('score:' + v); return Promise.resolve(); },
      getEntries: function () {
        var names = ['Марина К.', 'dragon_77', 'Олег', 'Ayşe', 'João', 'kot-voin', 'Света', 'Mr. Pink', '', 'Тимур'];
        return Promise.resolve(names.map(function (n, i) { return { id: i === 6 ? 'me' : 'p' + i, name: n, score: 64 - i * 5, rank: i + 1 }; }));
      }
    });
    parts.player = over(real.player, {
      isAuthorizationSupported: true, id: 'me', authorize: function () { user.in = true; log.push('authorize'); return Promise.resolve(); },
      isAuthorized: Object.assign(function () {}, { get: function () { return user.in; } })
    });
  }
  window.bridge = new Proxy(real, {
    set: function (t, k, v) { t[k] = v; return true; },
    get: function (t, k) { return parts[k] || bind(t, k); }
  });
}
