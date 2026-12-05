import React, { useMemo, useState } from 'react';
import { Download, Search, Volume2 } from 'lucide-react';
import { useLang } from '../context/LangContext';
import { useAppState } from '../context/AppStateContext';
import { VisualTheme } from '../data/vocabData';

function highlight(sentence: string, target: string) {
  const escaped = target.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  return sentence.split(new RegExp(`(${escaped})`, 'gi')).map((part, i) =>
    part.toLowerCase() === target.toLowerCase() ? <mark key={i}>{part}</mark> : part
  );
}

const THEMES: { id: VisualTheme; zh: string; en: string }[] = [
  { id: 'darkPink', zh: '黑粉工作台', en: 'Dark Pink' },
  { id: 'auroraPinkGlass', zh: '粉雾玻璃', en: 'Aurora Glass' },
  { id: 'integratedReading', zh: '精读一体', en: 'Light Reading' },
];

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
  const [tab, setTab] = useState<'gloss' | 'context' | 'family'>('gloss');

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

  const active = vocab.find((v) => v.id === selectedWordId) || filtered[0] || vocab[0];

  return (
    <section className="hero" id="top">
      <div className="container">
        <div className="hero-copy">
          <p className="eyebrow">{t('本地优先的 macOS 情境词汇工具', 'A local-first vocabulary app for macOS')}</p>
          <h1 className="hero-title">
            {lang === 'zh' ? (
              <>
                把遇见的英文，<br />
                <em>留在语境里。</em>
              </>
            ) : (
              <>
                Keep the words.<br />
                <em>Keep the context.</em>
              </>
            )}
          </h1>
          <p className="hero-sub">
            {t(
              '在阅读中摘下词句，用本地词库即时理解，再由 FSRS 在恰当的时机带你回到原句。',
              'Capture words as you read, understand them with local lexicons, and let FSRS bring you back to the sentence at the right time.'
            )}
          </p>
          <div className="hero-actions">
            <a className="btn btn-primary" href="#download">
              <Download size={16} aria-hidden="true" />
              <span>{t('下载 RiC.app', 'Download RiC.app')}</span>
            </a>
            <a className="btn btn-quiet" href="#experience">
              <span>{t('体验交互演示', 'Try the interactive demo')}</span>
            </a>
          </div>
          <p className="hero-note">
            {t(
              'macOS 14+ · 无需账号 · 捕获与复习可离线使用 · 下方工作台为可操作的真实交互演示',
              'macOS 14+ · No account · Capture and review work offline · The workbench below is a live, interactive demo'
            )}
          </p>
        </div>

        <div className="hero-stage">
          <div className="stage-bar">
            <span className="stage-label">
              {t('产品工作台 · 实时联动', 'Live workbench')}
            </span>
            <div className="theme-switch" role="group" aria-label={t('应用主题', 'App themes')}>
              {THEMES.map((theme) => (
                <button
                  key={theme.id}
                  type="button"
                  className={`theme-option ${visualTheme === theme.id ? 'active' : ''}`}
                  aria-pressed={visualTheme === theme.id}
                  onClick={() => setVisualTheme(theme.id)}
                >
                  {lang === 'zh' ? theme.zh : theme.en}
                </button>
              ))}
            </div>
          </div>

          <div className={`workbench theme-${visualTheme}`}>
            <div className="wb-titlebar">
              <div className="window-dots" aria-hidden="true">
                <i /><i /><i />
              </div>
              <span className="wb-title">RiC / {t('词汇工作台', 'Vocabulary')}</span>
              <span className="wb-count">{vocab.length} {t('词', 'words')}</span>
            </div>

            <div className="wb-main">
              <aside className="wb-sidebar" aria-label={t('词汇列表', 'Word list')}>
                <label className="wb-search">
                  <Search size={14} aria-hidden="true" />
                  <input
                    type="search"
                    value={query}
                    onChange={(e) => setQuery(e.target.value)}
                    placeholder={t('搜索单词或原句…', 'Search words or sentences…')}
                    aria-label={t('搜索词汇', 'Search vocabulary')}
                  />
                </label>
                <div className="wb-filters">
                  <button
                    type="button"
                    className={`wb-filter ${scope === 'today' ? 'active' : ''}`}
                    aria-pressed={scope === 'today'}
                    onClick={() => setScope('today')}
                  >
                    {t('今天', 'Today')}
                  </button>
                  <button
                    type="button"
                    className={`wb-filter ${scope === 'all' ? 'active' : ''}`}
                    aria-pressed={scope === 'all'}
                    onClick={() => setScope('all')}
                  >
                    {t('全部', 'All')} · {vocab.length}
                  </button>
                </div>
                <ul className="wb-list">
                  {filtered.map((item) => (
                    <li key={item.id}>
                      <button
                        type="button"
                        className={`wb-item ${active?.id === item.id ? 'active' : ''}`}
                        onClick={() => setSelectedWordId(item.id)}
                        aria-current={active?.id === item.id ? 'true' : undefined}
                      >
                        <span className="wb-item-head">
                          <strong>{item.word}</strong>
                          <time>{item.capturedTime}</time>
                        </span>
                        <span className="wb-item-meaning">
                          {lang === 'zh' ? item.meaningZh : item.meaningEn}
                        </span>
                      </button>
                    </li>
                  ))}
                  {filtered.length === 0 && (
                    <li className="wb-empty">{t('未找到匹配词汇', 'No matching words')}</li>
                  )}
                </ul>
              </aside>

              {active && (
                <div className="wb-detail">
                  <div className="wb-detail-head">
                    <div>
                      <div className="wb-word-title">
                        <h2>{active.word}</h2>
                        <span className="wb-phonetic">{active.phonetic}</span>
                      </div>
                      <div className="wb-tags">
                        <span className="wb-tag">{active.pos}</span>
                        {active.lexiconTags.map((tag) => (
                          <span key={tag} className="wb-tag">{tag}</span>
                        ))}
                        <span className="wb-tag muted">{active.sourceApp}</span>
                      </div>
                    </div>
                    <button
                      type="button"
                      className="wb-speak"
                      onClick={() => speakWord(active.word)}
                      aria-label={t('朗读单词', 'Pronounce word')}
                    >
                      <Volume2 size={15} aria-hidden="true" />
                      <span>{t('朗读', 'Speak')}</span>
                    </button>
                  </div>

                  <p className="wb-meaning">{lang === 'zh' ? active.meaningZh : active.meaningEn}</p>

                  <div className="wb-sentence">
                    <p lang="en">{highlight(active.sentence, active.word)}</p>
                    <p className="wb-sentence-zh">{active.sentenceZh}</p>
                  </div>

                  <div
                    className="wb-tabs"
                    role="tablist"
                    aria-label={t('词条详情', 'Word details')}
                    onKeyDown={(e) => {
                      if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
                      e.preventDefault();
                      const order = ['gloss', 'context', 'family'] as const;
                      const i = order.indexOf(tab);
                      const next = order[(i + (e.key === 'ArrowRight' ? 1 : order.length - 1)) % order.length];
                      setTab(next);
                      document.getElementById(`hero-tab-${next}`)?.focus();
                    }}
                  >
                    {(
                      [
                        ['gloss', t('逐词解释', 'Word gloss')],
                        ['context', t('语境笔记', 'Context note')],
                        ['family', t('词族与 FSRS', 'Family & FSRS')],
                      ] as const
                    ).map(([id, label]) => (
                      <button
                        key={id}
                        id={`hero-tab-${id}`}
                        type="button"
                        role="tab"
                        aria-selected={tab === id}
                        aria-controls="hero-tabpanel"
                        className={`wb-tab ${tab === id ? 'active' : ''}`}
                        onClick={() => setTab(id)}
                      >
                        {label}
                      </button>
                    ))}
                  </div>

                  <div
                    className="wb-tab-panel"
                    id="hero-tabpanel"
                    role="tabpanel"
                    aria-labelledby={`hero-tab-${tab}`}
                  >
                    {tab === 'gloss' && (
                      <div className="wb-rows">
                        {active.wordBreakdown.map((row) => (
                          <div key={row.token} className={`wb-row ${row.isTarget ? 'target' : ''}`}>
                            <strong>{row.token}</strong>
                            <span><em>{row.pos}</em> {lang === 'zh' ? row.glossZh : row.glossEn}</span>
                          </div>
                        ))}
                      </div>
                    )}
                    {tab === 'context' && (
                      <div>
                        <p className="wb-note">{lang === 'zh' ? active.memoryNoteZh : active.memoryNoteEn}</p>
                        <p className="wb-source">{t('来源', 'Source')} · {active.sourceApp} · {active.sourceTitle}</p>
                      </div>
                    )}
                    {tab === 'family' && (
                      <div>
                        <div className="wb-rows">
                          {active.wordFamily.map((row) => (
                            <div key={row.form} className="wb-row">
                              <strong>{row.form}</strong>
                              <span><em>{row.pos}</em> {lang === 'zh' ? row.glossZh : row.glossEn}</span>
                            </div>
                          ))}
                        </div>
                        <div className="wb-fsrs">
                          <span>FSRS S <b>{active.fsrs.stability}d</b></span>
                          <span>D <b>{active.fsrs.difficulty}</b></span>
                          <span>Reps <b>{active.fsrs.reps}</b></span>
                        </div>
                      </div>
                    )}
                  </div>
                </div>
              )}
            </div>
          </div>

          <div className="stage-foot">
            <span>CAPTURE · UNDERSTAND · REMEMBER</span>
            <span>{t('组件实时联动 · 非静态截图', 'Live components, not static screenshots')}</span>
          </div>
        </div>
      </div>
    </section>
  );
};
