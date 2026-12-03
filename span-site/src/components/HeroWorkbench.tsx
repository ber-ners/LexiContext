import React, { useMemo, useState } from 'react';
import { Download, Search, Sparkles, Volume2 } from 'lucide-react';
import { useLang } from '../context/LangContext';
import { useAppState } from '../context/AppStateContext';
import { VisualTheme } from '../data/vocabData';

function renderHighlightedSentence(sentence: string, target: string) {
  const escaped = target.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const parts = sentence.split(new RegExp(`(${escaped})`, 'gi'));
  return parts.map((part, i) =>
    part.toLowerCase() === target.toLowerCase() ? <mark key={i}>{part}</mark> : part
  );
}

export const HeroWorkbench: React.FC = () => {
  const { lang, t } = useLang();
  const {
    vocab,
    selectedWordId,
    setSelectedWordId,
    visualTheme,
    setVisualTheme,
    speakWord,
  } = useAppState();

  const [query, setQuery] = useState('');
  const [scope, setScope] = useState<'today' | 'all'>('all');
  const [detailTab, setDetailTab] = useState<'gloss' | 'context' | 'family'>('gloss');

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return vocab.filter((item) => {
      if (scope === 'today' && item.dayOffset !== 0) return false;
      if (!q) return true;
      return (
        item.word.toLowerCase().includes(q) ||
        item.meaningZh.toLowerCase().includes(q) ||
        item.meaningEn.toLowerCase().includes(q) ||
        item.sentence.toLowerCase().includes(q)
      );
    });
  }, [vocab, query, scope]);

  const activeWord =
    vocab.find((v) => v.id === selectedWordId) || filtered[0] || vocab[0];

  const themes: { id: VisualTheme; zh: string; en: string }[] = [
    { id: 'darkPink', zh: '黑粉工作台', en: 'Dark Pink' },
    { id: 'auroraPinkGlass', zh: '粉雾玻璃', en: 'Aurora Glass' },
    { id: 'integratedReading', zh: '精读一体', en: 'Light Reading' },
  ];

  return (
    <section className="hero" id="top">
      <div className="container hero-grid">
        <div className="hero-copy">
          <div className="eyebrow">
            {t('一个更自然的英语学习工作流', 'A more natural way to learn')}
          </div>
          <h1>
            {lang === 'zh' ? (
              <>
                把遇见的英文，
                <br />
                <span className="serif">留在语境里。</span>
              </>
            ) : (
              <>
                Keep the words.
                <br />
                <span className="serif">Keep the context.</span>
              </>
            )}
          </h1>
          <p className="hero-desc">
            {t(
              '阅读时随手摘下词句，离线即时理解，再用 FSRS 在最恰当的时刻复习。右侧就是可交互的工作台。',
              'Capture words in context as you read, understand them offline, and review with FSRS at the right moment.'
            )}
          </p>

          <div className="hero-actions">
            <a className="button button-dark" href="#download">
              <Download size={15} />
              <span>{t('下载 RiC.app', 'Download RiC.app')}</span>
            </a>
            <a className="button button-line" href="#capture">
              <Sparkles size={15} />
              <span>{t('体验交互演示', 'Try interactive demo')}</span>
            </a>
          </div>

          <div className="hero-meta">
            <span>
              <i className="meta-dot" />
              macOS 14+
            </span>
            <span>
              <i className="meta-dot" />
              ⌘⇧L / ⌘⇧E
            </span>
            <span>
              <i className="meta-dot" />
              FSRS
            </span>
            <span>
              <i className="meta-dot" />
              {t('本地优先', 'Local-first')}
            </span>
          </div>
        </div>

        <div className="hero-visual">
          <div className="workbench-header-bar">
            <span className="visual-index">01 — LIVE INTERACTIVE WORKBENCH</span>
            <div className="theme-pills" role="group" aria-label="Visual themes">
              {themes.map((th) => (
                <button
                  key={th.id}
                  type="button"
                  className={`theme-pill ${visualTheme === th.id ? 'active' : ''}`}
                  aria-pressed={visualTheme === th.id}
                  onClick={() => setVisualTheme(th.id)}
                >
                  {lang === 'zh' ? th.zh : th.en}
                </button>
              ))}
            </div>
          </div>

          <div className={`mac-window theme-${visualTheme}`}>
            <div className="mac-titlebar">
              <div className="traffic-group" aria-hidden="true">
                <i className="traffic" />
                <i className="traffic" />
                <i className="traffic" />
              </div>
              <span className="mac-titlebar-center">RiC / VOCABULARY</span>
              <span className="mac-titlebar-badge">
                {vocab.length} {t('词', 'words')}
              </span>
            </div>

            <div className="wb-body">
              <aside className="wb-list-col">
                <label className="wb-search">
                  <Search size={12} />
                  <input
                    type="search"
                    value={query}
                    onChange={(e) => setQuery(e.target.value)}
                    placeholder={t('搜索单词或原句…', 'Filter words…')}
                  />
                </label>

                <div className="wb-filter-row">
                  <button
                    type="button"
                    className={`wb-filter-btn ${scope === 'today' ? 'active' : ''}`}
                    aria-pressed={scope === 'today'}
                    onClick={() => setScope('today')}
                  >
                    {t('今天', 'Today')}
                  </button>
                  <button
                    type="button"
                    className={`wb-filter-btn ${scope === 'all' ? 'active' : ''}`}
                    aria-pressed={scope === 'all'}
                    onClick={() => setScope('all')}
                  >
                    {t('全部', 'All')} ({vocab.length})
                  </button>
                </div>

                <ul className="wb-items">
                  {filtered.map((item) => (
                    <li key={item.id}>
                      <button
                        type="button"
                        className={`wb-item-btn ${activeWord?.id === item.id ? 'active' : ''}`}
                        onClick={() => setSelectedWordId(item.id)}
                      >
                        <div className="wb-item-top">
                          <strong>{item.word}</strong>
                          <time>{item.capturedTime}</time>
                        </div>
                        <span className="wb-item-meaning">
                          {lang === 'zh' ? item.meaningZh : item.meaningEn}
                        </span>
                      </button>
                    </li>
                  ))}
                  {filtered.length === 0 && (
                    <li style={{ fontSize: 11, color: 'var(--wb-muted)', padding: 8 }}>
                      {t('未找到匹配词汇', 'No matching words')}
                    </li>
                  )}
                </ul>
              </aside>

              {activeWord && (
                <div className="wb-detail-col">
                  <div className="wb-word-head">
                    <div>
                      <div className="wb-word-title">
                        <h3>{activeWord.word}</h3>
                        <span className="wb-phonetic">{activeWord.phonetic}</span>
                      </div>
                      <div className="wb-tags" style={{ marginTop: 6 }}>
                        <span className="wb-tag">{activeWord.pos}</span>
                        {activeWord.lexiconTags.map((tag) => (
                          <span key={tag} className="wb-tag">
                            {tag}
                          </span>
                        ))}
                        <span className="wb-tag wb-tag-muted">
                          {activeWord.sourceApp}
                        </span>
                      </div>
                    </div>

                    <button
                      type="button"
                      className="wb-speak-btn"
                      onClick={() => speakWord(activeWord.word)}
                      title={t('朗读单词', 'Pronounce word')}
                    >
                      <Volume2 size={13} />
                      <span>{t('朗读', 'Speak')}</span>
                    </button>
                  </div>

                  <p className="wb-meaning-line">
                    {lang === 'zh' ? activeWord.meaningZh : activeWord.meaningEn}
                  </p>

                  <div className="wb-sentence-box">
                    <p className="wb-sentence-en" lang="en">
                      {renderHighlightedSentence(activeWord.sentence, activeWord.word)}
                    </p>
                    <p className="wb-sentence-zh">{activeWord.sentenceZh}</p>
                  </div>

                  <div
                    className="wb-tabs"
                    role="tablist"
                    aria-label={t('词条详情', 'Word details')}
                    onKeyDown={(e) => {
                      if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
                      e.preventDefault();
                      const order = ['gloss', 'context', 'family'] as const;
                      const i = order.indexOf(detailTab);
                      const next = order[
                        (i + (e.key === 'ArrowRight' ? 1 : order.length - 1)) % order.length
                      ];
                      setDetailTab(next);
                      document.getElementById(`wb-tab-${next}`)?.focus();
                    }}
                  >
                    <button
                      id="wb-tab-gloss"
                      type="button"
                      role="tab"
                      aria-selected={detailTab === 'gloss'}
                      aria-controls="wb-tab-panel"
                      className={`wb-tab ${detailTab === 'gloss' ? 'active' : ''}`}
                      onClick={() => setDetailTab('gloss')}
                    >
                      {t('逐词解释', 'Word Gloss')}
                    </button>
                    <button
                      id="wb-tab-context"
                      type="button"
                      role="tab"
                      aria-selected={detailTab === 'context'}
                      aria-controls="wb-tab-panel"
                      className={`wb-tab ${detailTab === 'context' ? 'active' : ''}`}
                      onClick={() => setDetailTab('context')}
                    >
                      {t('语境笔记', 'Context Note')}
                    </button>
                    <button
                      id="wb-tab-family"
                      type="button"
                      role="tab"
                      aria-selected={detailTab === 'family'}
                      aria-controls="wb-tab-panel"
                      className={`wb-tab ${detailTab === 'family' ? 'active' : ''}`}
                      onClick={() => setDetailTab('family')}
                    >
                      {t('词族与档案', 'Word Family & FSRS')}
                    </button>
                  </div>

                  <div
                    className="wb-tab-content"
                    id="wb-tab-panel"
                    role="tabpanel"
                    aria-labelledby={`wb-tab-${detailTab}`}
                  >
                    {detailTab === 'gloss' && (
                      <div className="wb-token-grid">
                        {activeWord.wordBreakdown.map((tk) => (
                          <div
                            key={tk.token}
                            className={`wb-token-row ${tk.isTarget ? 'target' : ''}`}
                          >
                            <strong>{tk.token}</strong>
                            <span>
                              <em>{tk.pos}</em>{' '}
                              {lang === 'zh' ? tk.glossZh : tk.glossEn}
                            </span>
                          </div>
                        ))}
                      </div>
                    )}

                    {detailTab === 'context' && (
                      <div>
                        <p style={{ margin: '0 0 8px' }}>
                          {lang === 'zh'
                            ? activeWord.memoryNoteZh
                            : activeWord.memoryNoteEn}
                        </p>
                        <div style={{ fontSize: 11, opacity: 0.8 }}>
                          {t('捕获来源：', 'Source: ')}
                          {activeWord.sourceApp} · {activeWord.sourceTitle}
                        </div>
                      </div>
                    )}

                    {detailTab === 'family' && (
                      <div>
                        <div className="wb-token-grid">
                          {activeWord.wordFamily.map((wf) => (
                            <div key={wf.form} className="wb-token-row">
                              <strong>{wf.form}</strong>
                              <span>
                                <em>{wf.pos}</em>{' '}
                                {lang === 'zh' ? wf.glossZh : wf.glossEn}
                              </span>
                            </div>
                          ))}
                        </div>
                        <div className="wb-fsrs-mini">
                          <span>
                            FSRS S: <b>{activeWord.fsrs.stability}d</b>
                          </span>
                          <span>
                            D: <b>{activeWord.fsrs.difficulty}</b>
                          </span>
                          <span>
                            Reps: <b>{activeWord.fsrs.reps}</b>
                          </span>
                        </div>
                      </div>
                    )}
                  </div>
                </div>
              )}
            </div>
          </div>

          <div className="hero-caption">
            <span>CAPTURE / UNDERSTAND / REMEMBER</span>
            <span>{t('全组件实时联动 · 非静态截图', 'LIVE INTERACTIVE DEMO')}</span>
          </div>
        </div>
      </div>
    </section>
  );
};
