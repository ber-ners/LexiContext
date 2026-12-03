(function () {
  'use strict';

  var root = document.documentElement;
  root.classList.add('js');

  var stage = document.getElementById('journey-stage');
  var status = document.getElementById('journey-status');
  var tabs = Array.prototype.slice.call(document.querySelectorAll('.step-tab[data-step]'));
  var figures = stage ? Array.prototype.slice.call(stage.querySelectorAll('.journey-figure')) : [];
  var tablist = tabs.length ? tabs[0].parentNode : null;

  function titleOf(tab) {
    var title = tab.querySelector('.step__title');
    return title ? title.textContent.trim() : tab.textContent.trim();
  }

  function applyState(tab) {
    var key = tab.getAttribute('data-step');

    tabs.forEach(function (item) {
      var active = item === tab;
      item.classList.toggle('is-active', active);
      item.setAttribute('aria-selected', active ? 'true' : 'false');
      item.tabIndex = active ? 0 : -1;
    });

    figures.forEach(function (figure) {
      var active = figure.getAttribute('data-step') === key;
      figure.hidden = !active;
      figure.classList.toggle('is-active', active);
    });

    if (stage) {
      stage.setAttribute('aria-labelledby', tab.id);
    }
  }

  function select(tab, moveFocus) {
    applyState(tab);
    if (status) {
      status.textContent = '已切换至：' + titleOf(tab);
    }
    if (moveFocus) {
      tab.focus();
    }
  }

  if (tabs.length && figures.length) {
    if (tablist) {
      tablist.setAttribute('role', 'tablist');
    }
    if (stage) {
      stage.setAttribute('role', 'tabpanel');
    }

    var initial = tabs.filter(function (tab) {
      return tab.classList.contains('is-active');
    })[0] || tabs[0];

    tabs.forEach(function (tab, index) {
      tab.setAttribute('role', 'tab');
      tab.setAttribute('aria-controls', 'journey-stage');
      tab.removeAttribute('href');

      tab.addEventListener('click', function (event) {
        event.preventDefault();
        select(tab, false);
      });

      tab.addEventListener('keydown', function (event) {
        var target = null;

        switch (event.key) {
          case 'ArrowRight':
          case 'ArrowDown':
            target = tabs[(index + 1) % tabs.length];
            break;
          case 'ArrowLeft':
          case 'ArrowUp':
            target = tabs[(index - 1 + tabs.length) % tabs.length];
            break;
          case 'Home':
            target = tabs[0];
            break;
          case 'End':
            target = tabs[tabs.length - 1];
            break;
          case ' ':
          case 'Enter':
            target = tab;
            break;
          default:
            return;
        }

        event.preventDefault();
        select(target, true);
      });
    });

    applyState(initial);
  }

  var reveals = Array.prototype.slice.call(document.querySelectorAll('.reveal'));

  function showAll() {
    reveals.forEach(function (element) {
      element.classList.add('is-in');
    });
  }

  if (reveals.length) {
    if ('IntersectionObserver' in window) {
      var observer = new IntersectionObserver(function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-in');
            observer.unobserve(entry.target);
          }
        });
      }, { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });

      reveals.forEach(function (element) {
        observer.observe(element);
      });
    } else {
      showAll();
    }
  }
})();

/* 首屏：选词 → 看原句和释义（真实 ECDICT 词条数据） */
(function () {
  'use strict';

  var textBox = document.getElementById('demo-text');
  if (!textBox) return;

  var samples = [
    {
      sentence: 'The beauty of cherry blossoms is notoriously ephemeral in spring.',
      words: {
        beauty: { surface: 'beauty', headword: 'beauty', phonetic: "'bju:ti", pos: 'n.', context: '美；美感——这里指樱花的美。', dict: 'n. 美，美人', source: 'ECDICT · IELTS' },
        cherry: { surface: 'cherry', headword: 'cherry', phonetic: "'tʃeri", pos: 'n.', context: '樱桃树——cherry blossoms 即樱花。', dict: 'n. 樱桃，樱桃树，樱桃色', source: 'ECDICT · CET4' },
        blossoms: { surface: 'blossoms', headword: 'blossom', phonetic: "'blɒsәm", pos: 'n. / vi.', context: '花朵；开花——与 cherry 组成“樱花”。', dict: 'n. 花，花开的状态，兴旺期\nvi. 开花，兴旺，发展', source: 'ECDICT · IELTS' },
        notoriously: { surface: 'notoriously', headword: 'notorious', phonetic: "nәu'tɒ:riәs", pos: 'adv.', context: '出了名地；众所周知地——强调樱花短暂是出了名的。', dict: 'a. 声名狼藉的，众人皆知的', source: 'ECDICT · IELTS' },
        ephemeral: { surface: 'ephemeral', headword: 'ephemeral', phonetic: "i'femәrәl", pos: 'adj.', context: '短暂的；转瞬即逝的——正说樱花花期极短。', dict: 'a. 朝生暮死的，短命的，短暂的', source: 'ECDICT · IELTS' }
      }
    },
    {
      sentence: 'She studied linguistics for five years, and her research gradually reshaped how we understand memory.',
      words: {
        studied: { surface: 'studied', headword: 'study', phonetic: "'stʌdi", pos: 'v.', context: '学习；研究——句中指她研读语言学五年。', dict: 'n. 学习，研究，学科\nvt. 学习，读书，研究', source: 'ECDICT · IELTS' },
        linguistics: { surface: 'linguistics', headword: 'linguistics', phonetic: "liŋ'gwistiks", pos: 'n.', context: '语言学——她所研究的学科。', dict: 'n. 语言学', source: 'ECDICT · IELTS' },
        research: { surface: 'research', headword: 'research', phonetic: "ri'sә:tʃ", pos: 'n. / v.', context: '研究；调查——指她对语言的系统研究。', dict: 'n. 研究，调查，考察\nvi. 研究，调查', source: 'ECDICT · IELTS' },
        gradually: { surface: 'gradually', headword: 'gradually', phonetic: "'grædʒuәli", pos: 'adv.', context: '逐渐地——强调影响是慢慢形成的。', dict: 'adv. 逐渐地', source: 'ECDICT · CET4' },
        reshaped: { surface: 'reshaped', headword: 'reshape', phonetic: "ri:'ʃeip", pos: 'v.', context: '重塑；改变——指改变了人们理解记忆的方式。', dict: 'vt. 改造，使成新的形状', source: 'ECDICT · TOEFL' },
        memory: { surface: 'memory', headword: 'memory', phonetic: "'memәri", pos: 'n.', context: '记忆；记忆力——指人如何记住与回想。', dict: 'n. 记忆，记忆力，回忆\n[计] 内存', source: 'ECDICT · CET4' }
      }
    },
    {
      sentence: 'The cache stores each snippet locally, so the app can retrieve it instantly even without a network.',
      words: {
        cache: { surface: 'cache', headword: 'cache', phonetic: 'kæʃ', pos: 'n.', context: '缓存——临时存放数据以便快速读取。', dict: 'n. [计] 高速缓冲存储器，缓存', source: 'ECDICT · GRE' },
        snippet: { surface: 'snippet', headword: 'snippet', phonetic: "'snipit", pos: 'n.', context: '片段；摘录——这里指缓存中的小段文本。', dict: 'n. 小片，片断，摘录', source: 'ECDICT · TOEFL' },
        locally: { surface: 'locally', headword: 'locally', phonetic: "'lәukәli", pos: 'adv.', context: '在本地——说明数据存在设备本地。', dict: 'adv. 地方性地，局部性地', source: 'ECDICT · TOEFL' },
        retrieve: { surface: 'retrieve', headword: 'retrieve', phonetic: "ri'tri:v", pos: 'v.', context: '取回；检索——从缓存中读取数据。', dict: 'vt. 取回，恢复，检索\n[计] 检索', source: 'ECDICT · IELTS' },
        instantly: { surface: 'instantly', headword: 'instantly', phonetic: "'instәntli", pos: 'adv.', context: '立即；即刻——强调无需等待网络。', dict: 'adv. 立即地，即刻地', source: 'ECDICT · CET4' },
        network: { surface: 'network', headword: 'network', phonetic: "'netwә:k", pos: 'n.', context: '网络——句意是断网也能取回内容。', dict: 'n. 网络，广播网\n[计] 网络', source: 'ECDICT · IELTS' }
      }
    }
  ];

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function escapeRegExp(s) { return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }

  var sampleButtons = Array.prototype.slice.call(document.querySelectorAll('.demo__sample'));
  var wordEls = [];
  var activeSample = 0;

  function select(key, moveFocus) {
    var entry = samples[activeSample].words[key];
    if (!entry) return;
    wordEls.forEach(function (el) {
      var on = el.getAttribute('data-key') === key;
      el.classList.toggle('is-selected', on);
      el.setAttribute('aria-pressed', on ? 'true' : 'false');
    });
    document.getElementById('demo-word').textContent = entry.surface;
    document.getElementById('demo-phonetic').textContent = entry.phonetic + ' · ' + entry.pos;
    document.getElementById('demo-meaning').textContent = entry.context;
    document.getElementById('demo-dict').textContent = entry.dict;
    var meta = '<span class="tag tag--strategy">' + esc(entry.source) + '</span>';
    if (entry.headword !== entry.surface) meta += '<span class="tag">词元 ' + esc(entry.headword) + '</span>';
    document.getElementById('demo-meta').innerHTML = meta + '<span class="tag">本地词库</span>';
    if (moveFocus) {
      var target = wordEls.filter(function (el) { return el.getAttribute('data-key') === key; })[0];
      if (target) target.focus();
    }
  }

  function onTokenKey(event) {
    var i = wordEls.indexOf(event.currentTarget);
    var next = null;
    switch (event.key) {
      case 'ArrowRight': case 'ArrowDown': next = wordEls[(i + 1) % wordEls.length]; break;
      case 'ArrowLeft': case 'ArrowUp': next = wordEls[(i - 1 + wordEls.length) % wordEls.length]; break;
      case 'Home': next = wordEls[0]; break;
      case 'End': next = wordEls[wordEls.length - 1]; break;
      default: return;
    }
    event.preventDefault();
    if (next) select(next.getAttribute('data-key'), true);
  }

  function renderSample(index) {
    activeSample = index;
    sampleButtons.forEach(function (btn) {
      var on = Number(btn.getAttribute('data-sample')) === index;
      btn.classList.toggle('is-active', on);
      btn.setAttribute('aria-pressed', on ? 'true' : 'false');
    });
    var sample = samples[index];
    textBox.innerHTML = sample.sentence.split(/(\s+)/).map(function (part) {
      if (/^\s+$/.test(part)) return esc(part);
      var key = part.replace(/^[^\w]+|[^\w]+$/g, '').toLowerCase();
      if (sample.words[key]) {
        return '<button type="button" class="demo-token" data-key="' + esc(key) + '" aria-pressed="false">' + esc(part) + '</button>';
      }
      return '<span>' + esc(part) + '</span>';
    }).join('');
    wordEls = Array.prototype.slice.call(textBox.querySelectorAll('.demo-token'));
    wordEls.forEach(function (el) {
      el.addEventListener('click', function () { select(el.getAttribute('data-key'), false); });
      el.addEventListener('keydown', onTokenKey);
    });
    select(Object.keys(sample.words)[0], false);
  }

  sampleButtons.forEach(function (btn) {
    btn.addEventListener('click', function () { renderSample(Number(btn.getAttribute('data-sample'))); });
  });
  var tryBtn = document.getElementById('hero-try');
  if (tryBtn) {
    tryBtn.addEventListener('click', function () {
      var first = wordEls[0];
      if (!first) return;
      select(first.getAttribute('data-key'), true);
      first.scrollIntoView({ block: 'nearest' });
    });
  }
  renderSample(0);
})();

/* 下半页：原生产品界面演示 */
(function () {
  'use strict';

  function $(id) { return document.getElementById(id); }
  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function goStep(step) {
    var tab = document.querySelector('[data-step="' + step + '"].step-tab');
    if (tab) tab.click();
  }
  function activeStep(step) {
    var panel = document.getElementById('journey-' + step);
    return panel && !panel.hidden;
  }

  var WORDS = {
    ephemeral: {
      word: 'ephemeral', phonetic: "i'femәrәl", pos: 'adj.', source: '雅思核心词库 (IELTS) · GRE',
      meaning: 'adj. 短暂的，转瞬即逝的；朝生暮死的',
      note: '词根助记：epi-（在上）+ hemera（一天）→ 仅维持一天的 → 短暂的。',
      examples: [
        { text: 'The beauty of cherry blossoms is notoriously <mark>ephemeral</mark> in spring.', meta: '主例句 · Safari 14:20' },
        { text: 'Social media trends are often <mark>ephemeral</mark>, fading within days.', meta: 'Google Chrome · 2026年11月28日 10:20' }
      ],
      collocations: ['ephemeral pleasures', 'ephemeral sunshine', 'ephemeral season', 'notoriously ephemeral']
    },
    serendipity: {
      word: 'serendipity', phonetic: "ˌserənˈdɪpəti", pos: 'n.', source: '雅思核心词库 (IELTS)',
      meaning: 'n. 意外发现珍奇事物的运气；机缘巧合',
      note: '来自童话〈Serendip〉：三位王子总能意外发现珍贵之物。',
      examples: [{ text: 'Finding that out-of-print edition in a tiny alley shop was pure <mark>serendipity</mark>.', meta: 'Safari 13:20' }],
      collocations: ['pure serendipity', 'a touch of serendipity']
    },
    ubiquitous: {
      word: 'ubiquitous', phonetic: "juːˈbɪkwɪtəs", pos: 'adj.', source: '雅思核心词库 (IELTS)',
      meaning: 'adj. 无处不在的，普遍存在的',
      note: 'ubique（到处）→ ubiquitous → 随处可见的。',
      examples: [{ text: 'Smartphones have become <mark>ubiquitous</mark> in modern daily communication.', meta: 'Google Chrome 11:20' }],
      collocations: ['ubiquitous presence', 'increasingly ubiquitous']
    },
    ambiguous: {
      word: 'ambiguous', phonetic: "æmˈbɪgjuəs", pos: 'adj.', source: '大学英语六级 (CET-6)',
      meaning: 'adj. 模棱两可的；含糊不清的',
      note: 'ambi-（两边）+ ag（走）→ 可往两边走 → 意义不确定的。',
      examples: [{ text: 'The contract clause remained <mark>ambiguous</mark> until both legal teams revised it.', meta: 'VS Code 10:20' }],
      collocations: ['ambiguous wording', 'deliberately ambiguous']
    },
    pragmatic: {
      word: 'pragmatic', phonetic: "ˈprægmætɪk", pos: 'adj.', source: '大学英语六级 (CET-6)',
      meaning: 'adj. 务实的，讲究实际的；实用主义的',
      note: 'pragm（做、行动）+ atic → 看重实际效果的。',
      examples: [{ text: 'The team took a <mark>pragmatic</mark> approach to balancing latency and memory usage.', meta: 'VS Code 09:20' }],
      collocations: ['a pragmatic approach', 'pragmatic solution']
    }
  };

  WORDS.resilient = {
    word: 'resilient', phonetic: "rɪˈzɪliənt", pos: 'adj.', source: '雅思核心词库 (IELTS)',
    meaning: 'adj. 有韧性的；能迅速恢复的', note: 're-（回）+ sil（跳）→ 能弹回来的 → 有韧性的。',
    examples: [{ text: 'A <mark>resilient</mark> team adapts quickly after a setback.', meta: 'VS Code · 昨天 18:40' }],
    collocations: ['resilient system', 'emotionally resilient']
  };
  WORDS.lucid = {
    word: 'lucid', phonetic: "'lu:sɪd", pos: 'adj.', source: '雅思核心词库 (IELTS)',
    meaning: 'adj. 清晰易懂的；头脑清醒的', note: 'luc（光）→ 像光一样清楚 → 表达清晰。',
    examples: [{ text: 'Her <mark>lucid</mark> explanation made the dense topic feel simple.', meta: 'Safari · 昨天 17:05' }],
    collocations: ['a lucid account', 'lucid writing']
  };

  /* 菜单栏弹窗 */
  var captureToggle = $('capture-toggle');
  if (captureToggle) {
    function setCapture(on) {
      captureToggle.setAttribute('aria-pressed', on ? 'true' : 'false');
      $('capture-state').textContent = on ? '捕获中' : '已暂停';
    }
    captureToggle.addEventListener('click', function () {
      setCapture(captureToggle.getAttribute('aria-pressed') !== 'true');
    });
    $('popover-search').addEventListener('input', function (ev) {
      var q = ev.target.value.trim().toLowerCase();
      Array.prototype.forEach.call($('popover-recent').children, function (li) {
        li.hidden = !!q && li.textContent.toLowerCase().indexOf(q) < 0;
      });
    });
    $('popover-settings').addEventListener('click', function () {
      var panel = $('popover-settings-panel');
      panel.hidden = !panel.hidden;
      this.setAttribute('aria-expanded', panel.hidden ? 'false' : 'true');
    });
    $('popover-power').addEventListener('click', function () { setCapture(false); });
    Array.prototype.forEach.call(document.querySelectorAll('.popover__item'), function (btn) {
      btn.addEventListener('click', function () {
        goStep('lookup');
        selectWord(btn.getAttribute('data-word'));
      });
    });
    Array.prototype.forEach.call(document.querySelectorAll('[data-go]'), function (btn) {
      btn.addEventListener('click', function () { goStep(btn.getAttribute('data-go')); });
    });
  }

  /* 词汇工作台 */
  var LIST_META = [
    { word: 'ephemeral', time: '14:20', day: true },
    { word: 'serendipity', time: '13:20', day: true },
    { word: 'ubiquitous', time: '11:20', day: true },
    { word: 'ambiguous', time: '10:20', day: true },
    { word: 'pragmatic', time: '09:20', day: true },
    { word: 'resilient', time: '昨天 18:40', day: false },
    { word: 'lucid', time: '昨天 17:05', day: false }
  ];
  var wbScope = 'day', wbSort = 'time', wbFilter = 'all';
  var mastered = {};
  var selectedWord = 'ephemeral';

  function renderWorkbenchList() {
    var q = $('workbench-search').value.trim().toLowerCase();
    var list = LIST_META.filter(function (m) { return wbScope === 'all' || m.day; });
    if (wbFilter === 'mastered') list = list.filter(function (m) { return !!mastered[m.word]; });
    if (wbFilter === 'unmastered') list = list.filter(function (m) { return !mastered[m.word]; });
    if (q) list = list.filter(function (m) {
      var e = WORDS[m.word];
      return (m.word + ' ' + e.meaning + ' ' + e.examples[0].text.replace(/<[^>]+>/g, '')).toLowerCase().indexOf(q) >= 0;
    });
    if (wbSort === 'alpha') list.sort(function (a, b) { return a.word.localeCompare(b.word); });
    $('workbench-list').innerHTML = list.length ? list.map(function (m) {
      var e = WORDS[m.word];
      return '<li><button type="button" class="workbench__entry' + (m.word === selectedWord ? ' is-active' : '') + '" data-word="' + esc(m.word) + '" aria-pressed="' + (m.word === selectedWord) + '">' +
        '<strong>' + esc(m.word) + '</strong><span>' + esc(e.meaning) + '</span><time>' + esc(m.time) + '</time></button></li>';
    }).join('') : '<li><span class="muted">没有匹配的词条</span></li>';
    $('workbench-date').textContent = '‹　' + (wbScope === 'day' ? '今天（5 词）' : '全部（7 词）') + '　›';
  }

  function selectWord(word) {
    var entry = WORDS[word];
    if (!entry) return;
    selectedWord = word;
    Array.prototype.forEach.call(document.querySelectorAll('.workbench__entry'), function (btn) {
      var on = btn.getAttribute('data-word') === word;
      btn.classList.toggle('is-active', on);
      btn.setAttribute('aria-pressed', on ? 'true' : 'false');
    });
    $('workbench-detail').innerHTML =
      '<h3 lang="en">' + esc(entry.word) + '</h3>' +
      '<div class="pron"><button type="button" class="pron-speaker" data-lang="en-US">♪ 美</button><button type="button" class="pron-speaker" data-lang="en-GB">♪ 英</button><span>' + esc(entry.phonetic) + ' / ' + esc(entry.pos) + ' / ' + esc(entry.source) + '</span>' +
      '<button type="button" class="btn btn--ghost btn--small" id="master-btn" aria-pressed="' + (!!mastered[word]) + '">' + (mastered[word] ? '已掌握 ✓' : '标记已掌握') + '</button></div>' +
      '<div class="card-section"><h4>核心释义</h4><p class="definition">' + esc(entry.meaning) + '</p>' +
      '<p class="note">' + esc(entry.note) + '</p></div>' +
      '<div class="card-section"><h4>情境例句</h4>' + entry.examples.map(function (ex) {
        return '<p class="example" lang="en">' + ex.text + '<small>' + esc(ex.meta) + '</small></p>';
      }).join('') + '</div>' +
      '<div class="card-section"><h4>高频搭配</h4><div class="chips">' + entry.collocations.map(function (c) {
        return '<span lang="en">' + esc(c) + '</span>';
      }).join('') + '</div></div>';
    var detail = $('workbench-detail');
    detail.classList.remove('is-swap');
    void detail.offsetWidth;
    detail.classList.add('is-swap');
    Array.prototype.forEach.call(document.querySelectorAll('.pron-speaker'), function (btn) {
      btn.addEventListener('click', function () {
        if (!('speechSynthesis' in window)) return;
        var u = new SpeechSynthesisUtterance(entry.word);
        u.lang = btn.getAttribute('data-lang');
        window.speechSynthesis.speak(u);
      });
    });
    $('master-btn').addEventListener('click', function () {
      mastered[word] = !mastered[word];
      this.setAttribute('aria-pressed', mastered[word] ? 'true' : 'false');
      this.textContent = mastered[word] ? '已掌握 ✓' : '标记已掌握';
      renderWorkbenchList();
    });
  }

  if ($('workbench-search')) {
    $('workbench-list').addEventListener('click', function (ev) {
      var btn = ev.target.closest('[data-word]');
      if (btn) selectWord(btn.getAttribute('data-word'));
    });
    $('workbench-search').addEventListener('input', renderWorkbenchList);
    Array.prototype.forEach.call(document.querySelectorAll('.workbench__tabs button'), function (btn) {
      btn.addEventListener('click', function () {
        wbScope = btn.getAttribute('data-scope');
        Array.prototype.forEach.call(document.querySelectorAll('.workbench__tabs button'), function (b) {
          b.classList.toggle('is-active', b === btn);
        });
        renderWorkbenchList();
      });
    });
    var filterSteps = ['all', 'mastered', 'unmastered'];
    $('workbench-filter').addEventListener('click', function () {
      wbFilter = filterSteps[(filterSteps.indexOf(wbFilter) + 1) % filterSteps.length];
      this.textContent = ({ all: '全部', mastered: '已掌握', unmastered: '未掌握' })[wbFilter] + ' ⌄';
      renderWorkbenchList();
    });
    $('workbench-sort').addEventListener('click', function () {
      wbSort = wbSort === 'time' ? 'alpha' : 'time';
      this.textContent = (wbSort === 'time' ? '按时间' : '按词条') + ' ⌄';
      renderWorkbenchList();
    });
    Array.prototype.forEach.call(document.querySelectorAll('.workbench__nav button'), function (btn) {
      btn.addEventListener('click', function () {
        var view = btn.getAttribute('data-view');
        if (view === 'review') { goStep('review'); return; }
        if (view === 'stats') { $('facts').scrollIntoView({ behavior: 'smooth' }); return; }
        Array.prototype.forEach.call(document.querySelectorAll('.workbench__nav button'), function (b) {
          b.classList.toggle('is-active', b === btn);
        });
        var extra = $('workbench-extra');
        var workbench = document.querySelector('.workbench');
        if (view === 'words') {
          extra.hidden = true;
          workbench.classList.remove('is-extra');
          return;
        }
        workbench.classList.add('is-extra');
        extra.hidden = false;
        if (view === 'lexicons') {
          extra.innerHTML = '<h4>已安装词库</h4>' +
            ['雅思核心词库 (IELTS) · 5,040 词', '大学英语六级 (CET-6) · 5,407 词', 'GRE 核心词库 · 7,504 词'].map(function (name) {
              return '<div class="extra-row"><span>' + esc(name) + '</span><button type="button" class="btn btn--ghost btn--small" data-toggle>停用</button></div>';
            }).join('');
        } else {
          extra.innerHTML = '<h4>偏好设置</h4>' +
            '<label><input type="checkbox" checked> 自动朗读新词</label>' +
            '<label><input type="checkbox" checked> 显示音标与搭配</label>' +
            '<label><input type="checkbox"> 仅收录词库词</label>';
        }
        Array.prototype.forEach.call(extra.querySelectorAll('[data-toggle]'), function (b) {
          b.addEventListener('click', function () { this.textContent = this.textContent === '停用' ? '启用' : '停用'; });
        });
      });
    });
    renderWorkbenchList();
    selectWord('ephemeral');
  }

  /* 原句复习卡 */
  var REVIEW_CARDS = [
    { word: 'ephemeral', pos: 'adj.', phonetic: '/ɪˈfemərəl/', source: '雅思核心词库 (IELTS)', app: 'Safari',
      sentence: 'The beauty of cherry blossoms is notoriously <mark>ephemeral</mark> in spring.',
      meaning: 'adj. 短暂的，转瞬即逝的', note: '记法：hemera（一天）→ 只维持一天的。' },
    { word: 'pragmatic', pos: 'adj.', phonetic: '/ˈprægmætɪk/', source: '大学英语六级 (CET-6)', app: 'VS Code',
      sentence: 'The team took a <mark>pragmatic</mark> approach to balancing latency and memory usage.',
      meaning: 'adj. 务实的，讲究实际的；实用主义的', note: '记法：pragm（行动）+ atic → 讲求实际效果的。' },
    { word: 'ubiquitous', pos: 'adj.', phonetic: '/juːˈbɪkwɪtəs/', source: '雅思核心词库 (IELTS)', app: 'Google Chrome',
      sentence: 'Smartphones have become <mark>ubiquitous</mark> in modern daily communication.',
      meaning: 'adj. 无处不在的，普遍存在的', note: '记法：ubique（到处）→ 随处可见。' }
  ];
  var cardIndex = 0, completed = 0, flipped = false, deck = 'all';
  var DECKS = { all: [0, 1, 2], daily: [0, 1], book: [1, 2] };
  function deckList() { return DECKS[deck]; }
  function nextCard() {
    var list = deckList();
    cardIndex = list[(list.indexOf(cardIndex) + 1) % list.length];
  }
  function renderReviewCard() {
    var list = deckList();
    var card = REVIEW_CARDS[cardIndex];
    $('flashcard-word').innerHTML = esc(card.word) + ' <small>' + esc(card.pos) + '</small>';
    $('flashcard-sentence').innerHTML = card.sentence;
    $('flashcard-phonetic').textContent = card.phonetic + '　' + card.source;
    $('flashcard-meaning').textContent = card.meaning;
    $('flashcard-note').textContent = card.note;
    $('review-count').textContent = '第 ' + (list.indexOf(cardIndex) + 1) + ' / ' + list.length + ' 词 · 本次已完成 ' + completed;
    $('review-bar').style.width = Math.round((completed / (completed + list.length)) * 100) + '%';
    if ($('review-master')) $('review-master').textContent = '标记已掌握 M';
    setFlip(false);
  }
  function setFlip(next) {
    flipped = next;
    $('flashcard').classList.toggle('is-flipped', flipped);
    $('flashcard-flip').setAttribute('aria-pressed', flipped ? 'true' : 'false');
  }
  if ($('flashcard')) {
    renderReviewCard();
    $('flashcard-flip').addEventListener('click', function () { setFlip(!flipped); });
    $('flashcard-back-flip').addEventListener('click', function () { setFlip(false); });
    Array.prototype.forEach.call(document.querySelectorAll('.review-ui__ratings button'), function (btn) {
      btn.addEventListener('click', function () {
        completed++;
        nextCard();
        renderReviewCard();
      });
    });
    Array.prototype.forEach.call(document.querySelectorAll('.review-ui__seg button'), function (btn) {
      btn.addEventListener('click', function () {
        deck = btn.getAttribute('data-deck');
        cardIndex = deckList()[0];
        completed = 0;
        Array.prototype.forEach.call(document.querySelectorAll('.review-ui__seg button'), function (b) {
          b.classList.toggle('is-active', b === btn);
        });
        renderReviewCard();
      });
    });
    $('review-master').addEventListener('click', function () {
      this.textContent = '已掌握 ✓';
      completed++;
      nextCard();
      renderReviewCard();
    });
    document.addEventListener('keydown', function (ev) {
      if (!activeStep('review')) return;
      if (ev.target && /input|textarea|button/i.test(ev.target.tagName)) return;
      if (ev.key === ' ') { ev.preventDefault(); setFlip(!flipped); }
      else if (ev.key.toLowerCase() === 'm') { ev.preventDefault(); $('review-master').click(); }
      else if (['1', '2', '3', '4'].indexOf(ev.key) >= 0) {
        ev.preventDefault();
        var btn = document.querySelector('.review-ui__ratings [data-rating="' + ev.key + '"]');
        if (btn) btn.click();
      }
    });
  }

  /* 学习统计 */
  var TREND = {
    5: { time: [24, 19, 32, 22, 28], words: [3, 2, 5, 2, 10], reviews: [5, 4, 7, 3, 6], due: [5, 5, 4, 6, 5], labels: ['11/25', '11/26', '11/27', '11/28', '11/29'] },
    30: { time: [18, 22, 16, 27, 24, 31, 26, 29, 21, 34], words: [2, 4, 3, 6, 4, 8, 5, 7, 4, 10], reviews: [4, 6, 5, 8, 7, 9, 6, 10, 5, 12], due: [5, 4, 6, 5, 7, 6, 8, 5, 9, 5], labels: ['1', '4', '8', '12', '16', '20', '24', '27', '29', '30'] },
    90: { time: [12, 16, 14, 20, 18, 24, 21, 27, 25, 30, 28, 33], words: [1, 2, 3, 3, 5, 4, 6, 5, 8, 7, 9, 10], reviews: [2, 3, 4, 4, 6, 5, 7, 6, 8, 7, 9, 10], due: [3, 4, 5, 4, 6, 5, 7, 6, 8, 7, 9, 5], labels: ['6月', '', '7月', '', '8月', '', '9月', '', '10月', '', '11月', ''] }
  };
  var METRIC_LABELS = { words: '新词', reviews: '复习', time: '学习时长', month: '学习时长', due: '待复习' };
  var trendRange = 5, focusMetric = null;
  var visibleSeries = { time: true, words: true };

  function currentSeries() {
    if (focusMetric === 'reviews') return [{ key: 'reviews', color: '#8ba4c9' }];
    if (focusMetric === 'due') return [{ key: 'due', color: '#e8be73' }];
    if (focusMetric === 'time' || focusMetric === 'month') return [{ key: 'time', color: '#8ba4c9' }];
    if (focusMetric === 'words') return [{ key: 'words', color: '#f177af' }];
    return [
      { key: 'time', color: '#8ba4c9' },
      { key: 'words', color: '#f177af' }
    ].filter(function (s) { return visibleSeries[s.key]; });
  }

  function renderTrend() {
    var d = TREND[trendRange];
    if (!d || !$('trend-chart')) return;
    var w = 520, h = 170, max = 40;
    function points(arr) {
      return arr.map(function (v, i) {
        var x = 6 + i * (w - 12) / (arr.length - 1);
        var y = h - 18 - (v / max) * (h - 34);
        return x.toFixed(1) + ',' + y.toFixed(1);
      }).join(' ');
    }
    var svg = '<svg viewBox="0 0 ' + w + ' ' + h + '" preserveAspectRatio="none" role="img" aria-label="学习趋势折线图">' +
      '<line x1="0" y1="42" x2="' + w + '" y2="42" stroke="#3b333a"/><line x1="0" y1="94" x2="' + w + '" y2="94" stroke="#3b333a"/>' +
      '<line x1="0" y1="146" x2="' + w + '" y2="146" stroke="#3b333a"/>' +
      currentSeries().map(function (s) {
        return '<polyline points="' + points(d[s.key]) + '" fill="none" stroke="' + s.color + '" stroke-width="2" pathLength="1"/>';
      }).join('') +
      d.labels.map(function (label, i) {
        if (!label) return '';
        var x = 6 + i * (w - 12) / (d.labels.length - 1);
        return '<text x="' + x.toFixed(1) + '" y="164" text-anchor="middle">' + esc(label) + '</text>';
      }).join('') + '</svg>';
    $('trend-chart').innerHTML = svg;
    $('trend-title').textContent = '近 ' + trendRange + ' 天' + (focusMetric ? METRIC_LABELS[focusMetric] : '学习') + '趋势';
  }
  if ($('trend-chart')) {
    renderTrend();
    Array.prototype.forEach.call(document.querySelectorAll('.range-switch button'), function (btn) {
      btn.addEventListener('click', function () {
        trendRange = Number(btn.getAttribute('data-range'));
        Array.prototype.forEach.call(document.querySelectorAll('.range-switch button'), function (b) {
          b.classList.toggle('is-active', b === btn);
        });
        renderTrend();
      });
    });
    Array.prototype.forEach.call(document.querySelectorAll('[data-metric]'), function (btn) {
      btn.addEventListener('click', function () {
        var m = btn.getAttribute('data-metric');
        focusMetric = focusMetric === m ? null : m;
        Array.prototype.forEach.call(document.querySelectorAll('[data-metric]'), function (b) {
          b.setAttribute('aria-pressed', b === btn && focusMetric === m ? 'true' : 'false');
        });
        renderTrend();
      });
    });
    Array.prototype.forEach.call(document.querySelectorAll('[data-series]'), function (btn) {
      btn.addEventListener('click', function () {
        var key = btn.getAttribute('data-series');
        focusMetric = null;
        Array.prototype.forEach.call(document.querySelectorAll('[data-metric]'), function (b) { b.setAttribute('aria-pressed', 'false'); });
        visibleSeries[key] = !visibleSeries[key];
        btn.setAttribute('aria-pressed', visibleSeries[key] ? 'true' : 'false');
        renderTrend();
      });
    });

    var SOURCE_INFO = { Safari: 'ephemeral / serendipity', 'VS Code': 'ambiguous / pragmatic', 'Google Chrome': 'ubiquitous' };
    Array.prototype.forEach.call(document.querySelectorAll('[data-source]'), function (btn) {
      btn.addEventListener('click', function () {
        var on = btn.getAttribute('aria-pressed') === 'true';
        Array.prototype.forEach.call(document.querySelectorAll('[data-source]'), function (b) { b.setAttribute('aria-pressed', 'false'); });
        btn.setAttribute('aria-pressed', on ? 'false' : 'true');
        $('source-detail').textContent = on ? '' : btn.getAttribute('data-source') + ' · ' + SOURCE_INFO[btn.getAttribute('data-source')];
      });
    });
    Array.prototype.forEach.call(document.querySelectorAll('[data-tag]'), function (btn) {
      btn.addEventListener('click', function () {
        var on = btn.getAttribute('aria-pressed') === 'true';
        Array.prototype.forEach.call(document.querySelectorAll('[data-tag]'), function (b) { b.setAttribute('aria-pressed', 'false'); });
        btn.setAttribute('aria-pressed', on ? 'false' : 'true');
        if (!on) $('source-detail').textContent = btn.getAttribute('data-tag') + ' · 词库标签已筛选';
        else $('source-detail').textContent = '';
      });
    });

    var cells = [];
    for (var w = 0; w < 26; w++) {
      for (var day = 0; day < 7; day++) {
        var level = (w * 7 + day * 3) % 11;
        var lv = level === 0 ? 0 : level > 7 ? 4 : level > 4 ? 3 : level > 2 ? 2 : 1;
        var dt = new Date(Date.now() - (w * 7 + day) * 86400000);
        var label = (dt.getMonth() + 1) + '/' + dt.getDate();
        cells.push('<button type="button" data-level="' + lv + '" data-label="' + label + '" data-value="' + (lv * 2) + '" aria-pressed="false" aria-label="' + label + ' 活动 ' + (lv * 2) + ' 次"></button>');
      }
    }
    $('heatmap-ui').innerHTML = cells.join('');
    $('heatmap-ui').addEventListener('click', function (ev) {
      var cell = ev.target.closest('button');
      if (!cell) return;
      Array.prototype.forEach.call(this.querySelectorAll('button'), function (b) { b.classList.remove('is-selected'); });
      cell.classList.add('is-selected');
      $('heatmap-detail').textContent = cell.getAttribute('data-label') + ' · ' + cell.getAttribute('data-value') + ' 次活动';
    });

    var DONUT = {
      today: ['15', '5', '5', '5', '27 分钟'],
      month: ['142', '38', '47', '57', '5 小时 10 分'],
      '7days': ['61', '16', '21', '24', '2 小时 42 分']
    };
    var currentDonut = DONUT.today;
    Array.prototype.forEach.call(document.querySelectorAll('.donut-switch button'), function (btn) {
      btn.addEventListener('click', function () {
        Array.prototype.forEach.call(document.querySelectorAll('.donut-switch button'), function (b) {
          b.classList.toggle('is-active', b === btn);
        });
        currentDonut = DONUT[btn.getAttribute('data-donut')];
        $('donut').querySelector('span').textContent = currentDonut[0];
        var values = $('donut').parentNode.querySelectorAll('.donut-legend b');
        ['1', '2', '3', '4'].forEach(function (key, i) { values[i].textContent = currentDonut[i + 1]; });
        Array.prototype.forEach.call(document.querySelectorAll('[data-part]'), function (b) { b.setAttribute('aria-pressed', 'false'); });
      });
    });
    Array.prototype.forEach.call(document.querySelectorAll('[data-part]'), function (btn) {
      btn.addEventListener('click', function () {
        var i = Number(btn.getAttribute('data-part'));
        Array.prototype.forEach.call(document.querySelectorAll('[data-part]'), function (b) {
          b.setAttribute('aria-pressed', b === btn ? 'true' : 'false');
        });
        $('donut').querySelector('span').textContent = currentDonut[i + 1];
        var donut = $('donut');
        donut.classList.remove('is-bump');
        void donut.offsetWidth;
        donut.classList.add('is-bump');
      });
    });
    var record = $('stats-record'), timer = null, seconds = 0;
    record.addEventListener('click', function () {
      if (timer) {
        clearInterval(timer);
        timer = null;
        record.setAttribute('aria-pressed', 'false');
        record.textContent = '计时与记录';
      } else {
        record.setAttribute('aria-pressed', 'true');
        timer = setInterval(function () {
          seconds++;
          var mm = String(Math.floor(seconds / 60)).padStart(2, '0');
          var ss = String(seconds % 60).padStart(2, '0');
          record.textContent = '记录中 ' + mm + ':' + ss;
        }, 1000);
      }
    });
  }
})();
