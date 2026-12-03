import React, { useMemo, useState } from 'react';
import { Check, Search, Volume2, VolumeX } from 'lucide-react';
import { useLang } from '../context/LangContext';
import { useAppState } from '../context/AppStateContext';
import { CaptureCandidate, READING_SAMPLES } from '../data/vocabData';

export const InteractiveCaptureSection: React.FC = () => {
  const { lang, t } = useLang();
  const {
    vocab,
    captureEnabled,
    setCaptureEnabled,
    autoPronounce,
    setAutoPronounce,
    captureCandidate,
    setSelectedWordId,
    todayNewCount,
    showToast,
  } = useAppState();

  const [activeSampleId, setActiveSampleId] = useState(READING_SAMPLES[0].id);
  const [popoverQuery, setPopoverQuery] = useState('');

  const activeSample =
    READING_SAMPLES.find((s) => s.id === activeSampleId) || READING_SAMPLES[0];

  const capturedWordSet = useMemo(
    () => new Set(vocab.map((v) => v.word.toLowerCase())),
    [vocab]
  );

  const dueCount = vocab.filter((v) => v.fsrs.dueNow).length;

  const recentFiltered = useMemo(() => {
    const q = popoverQuery.trim().toLowerCase();
    return vocab.filter(
      (v) =>
        !q ||
        v.word.toLowerCase().includes(q) ||
        v.sentence.toLowerCase().includes(q) ||
        v.sourceApp.toLowerCase().includes(q)
    );
  }, [vocab, popoverQuery]);

  const handleCaptureClick = (candidate: CaptureCandidate) => {
    if (!captureEnabled) {
      showToast(
        '捕获当前已暂停，请先在右侧菜单栏弹窗中重新开启',
        'Capture is paused — re-enable it in the menubar popover first'
      );
      return;
    }
    captureCandidate(candidate);
  };

  const renderInteractiveParagraph = (text: string, idx: number) => {
    const candidateKeys = Object.keys(activeSample.candidates);
    const regex = new RegExp(`\\b(${candidateKeys.join('|')})\\b`, 'gi');
    const parts = text.split(regex);
    return (
      <p key={idx} lang="en">
        {parts.map((part, i) => {
          const lower = part.toLowerCase();
          const cand = activeSample.candidates[lower];
          if (!cand) return <React.Fragment key={i}>{part}</React.Fragment>;
          const isCaptured = capturedWordSet.has(lower);
          return (
            <button
              key={i}
              type="button"
              className={`capture-word-btn ${isCaptured ? 'captured' : ''}`}
              onClick={() => handleCaptureClick(cand)}
              title={
                isCaptured
                  ? t('已收录，点击定位到工作台', 'Captured — click to inspect')
                  : t('点击模拟 ⌘⇧L 捕获并保存原句', 'Click to simulate ⌘⇧L capture')
              }
            >
              {part}
              {isCaptured && (
                <Check
                  size={12}
                  style={{ display: 'inline', marginLeft: 3, verticalAlign: 'middle' }}
                />
              )}
            </button>
          );
        })}
      </p>
    );
  };

  return (
    <section className="section" id="capture">
      <div className="container">
        <div className="section-head-split">
          <div>
            <div className="eyebrow">
              {t('01 / 实时捕获体验', '01 / LIVE CAPTURE STUDIO')}
            </div>
            <h2>
              {lang === 'zh' ? (
                <>
                  少一点切换，
                  <br />
                  <em>多一点记住。</em>
                </>
              ) : (
                <>
                  Less switching.
                  <br />
                  <em>More remembering.</em>
                </>
              )}
            </h2>
          </div>
          <p className="section-lead">
            {t(
              '在浏览器、PDF 或编辑器里点击下方带粉色下划线的英文词，模拟 ⌘⇧L 全局捕获——右侧 macOS 菜单栏弹窗会即时收录原句、来源应用与本地词库释义，并同步进入 FSRS 复习队列。',
              'Click any underlined word in Safari, Preview PDF, or VS Code below to simulate a ⌘⇧L global capture. Watch the macOS menubar popover record the sentence, source app, and local lexicon match in real time.'
            )}
          </p>
        </div>

        <div className="capture-studio">
          {/* Simulated macOS reading window */}
          <div className="reader-card">
            <div className="reader-topbar">
              <div
                className="reader-tabs"
                role="tablist"
                aria-label={t('阅读示例', 'Reading samples')}
                onKeyDown={(e) => {
                  if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
                  e.preventDefault();
                  const i = READING_SAMPLES.findIndex((s) => s.id === activeSample.id);
                  const step = e.key === 'ArrowRight' ? 1 : READING_SAMPLES.length - 1;
                  const next = READING_SAMPLES[(i + step) % READING_SAMPLES.length];
                  setActiveSampleId(next.id);
                  document.getElementById(`reader-tab-${next.id}`)?.focus();
                }}
              >
                {READING_SAMPLES.map((s) => (
                  <button
                    key={s.id}
                    id={`reader-tab-${s.id}`}
                    type="button"
                    role="tab"
                    aria-selected={s.id === activeSample.id}
                    aria-controls="reader-tab-panel"
                    className={`reader-tab ${s.id === activeSample.id ? 'active' : ''}`}
                    onClick={() => setActiveSampleId(s.id)}
                  >
                    {lang === 'zh' ? s.tabLabelZh : s.tabLabelEn}
                  </button>
                ))}
              </div>
              <span className="shortcut-chip">⌘ ⇧ L</span>
            </div>

            <div
              className="reader-body"
              id="reader-tab-panel"
              role="tabpanel"
              aria-labelledby={`reader-tab-${activeSample.id}`}
            >
              <div className="reader-window-title">{activeSample.windowTitle}</div>
              <div className="reader-prose">
                {activeSample.paragraphs.map((p, idx) =>
                  renderInteractiveParagraph(p, idx)
                )}
              </div>
              <div className="reader-hint">
                <span>
                  {t(
                    '提示：点击粉色高亮词立即捕获，绿色表示已收录进词汇库。',
                    'Tip: Click rose-highlighted words to capture; green marks already saved.'
                  )}
                </span>
                <a href="#top" style={{ color: 'var(--pink-deep)', fontWeight: 650 }}>
                  {t('回到顶部工作台查看 ↑', 'Inspect in Workbench ↑')}
                </a>
              </div>
            </div>
          </div>

          {/* Interactive macOS Menubar Popover */}
          <aside className="popover-card" aria-label="RiC Menubar Popover">
            <div className="popover-head">
              <span className="popover-brand">
                <i className={`status-dot ${captureEnabled ? '' : 'paused'}`} />
                RiC
              </span>
              <div style={{ display: 'flex', gap: 6 }}>
                <button
                  type="button"
                  className={`toggle-switch ${autoPronounce ? 'on' : ''}`}
                  onClick={() => setAutoPronounce(!autoPronounce)}
                  title={t('切换捕获时自动朗读', 'Toggle auto-pronounce')}
                >
                  {autoPronounce ? <Volume2 size={12} /> : <VolumeX size={12} />}
                </button>
                <button
                  type="button"
                  className={`toggle-switch ${captureEnabled ? 'on' : ''}`}
                  onClick={() => setCaptureEnabled(!captureEnabled)}
                >
                  {captureEnabled
                    ? t('捕获中', 'Capturing')
                    : t('已暂停', 'Paused')}
                </button>
              </div>
            </div>

            <div className="popover-stats">
              <div className="popover-stat">
                <strong>{todayNewCount}</strong>
                <span>{t('今日捕获', 'Today')}</span>
              </div>
              <div className="popover-stat">
                <strong>{dueCount}</strong>
                <span>{t('待复习', 'Due')}</span>
              </div>
              <div className="popover-stat">
                <strong>{vocab.length}</strong>
                <span>{t('总词汇', 'Total')}</span>
              </div>
            </div>

            <label className="popover-search">
              <Search size={13} color="#b4a5b4" />
              <input
                type="search"
                value={popoverQuery}
                onChange={(e) => setPopoverQuery(e.target.value)}
                placeholder={t('搜索最近捕获的词或来源…', 'Search recent captures…')}
              />
            </label>

            <ul className="popover-list">
              {recentFiltered.slice(0, 6).map((item) => (
                <li key={item.id}>
                  <button
                    type="button"
                    className="popover-item"
                    onClick={() => {
                      setSelectedWordId(item.id);
                      window.location.hash = '#top';
                    }}
                  >
                    <div className="popover-item-top">
                      <strong>{item.word}</strong>
                      <em>{item.sourceApp}</em>
                    </div>
                    <span className="popover-item-sent">{item.sentence}</span>
                  </button>
                </li>
              ))}
            </ul>

            <div className="popover-footer">
              <span>{t('点击条目定位工作台', 'Click item to open workbench')}</span>
              <a href="#review" style={{ color: '#f6a4cc', fontWeight: 650 }}>
                {t('开始复习 →', 'Start review →')}
              </a>
            </div>
          </aside>
        </div>
      </div>
    </section>
  );
};
