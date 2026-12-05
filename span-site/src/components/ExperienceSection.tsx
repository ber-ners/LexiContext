import React, { useEffect, useMemo, useRef, useState } from 'react';
import {
  Check,
  CheckCircle2,
  RotateCcw,
  Search,
  Volume2,
  VolumeX,
} from 'lucide-react';
import { useLang } from '../context/LangContext';
import {
  computeFsrsIntervalDays,
  useAppState,
} from '../context/AppStateContext';
import { CaptureCandidate, READING_SAMPLES } from '../data/vocabData';

type Phase = 'capture' | 'understand' | 'review';

function highlight(sentence: string, word: string) {
  const escaped = word.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  return sentence.split(new RegExp(`(${escaped})`, 'gi')).map((part, i) =>
    part.toLowerCase() === word.toLowerCase() ? <mark key={i}>{part}</mark> : part
  );
}

/* ------------------------------------------------------------------ */
/* Stage 1 — capture                                                    */
/* ------------------------------------------------------------------ */

const CaptureStage: React.FC<{ onNext: () => void }> = ({ onNext }) => {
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

  const [sampleId, setSampleId] = useState(READING_SAMPLES[0].id);
  const [query, setQuery] = useState('');
  const sample = READING_SAMPLES.find((s) => s.id === sampleId) || READING_SAMPLES[0];

  const capturedSet = useMemo(() => new Set(vocab.map((v) => v.word.toLowerCase())), [vocab]);
  const dueCount = vocab.filter((v) => v.fsrs.dueNow).length;

  const recent = useMemo(() => {
    const q = query.trim().toLowerCase();
    return vocab.filter(
      (v) =>
        !q ||
        v.word.toLowerCase().includes(q) ||
        v.sentence.toLowerCase().includes(q) ||
        v.sourceApp.toLowerCase().includes(q)
    );
  }, [vocab, query]);

  const capture = (candidate: CaptureCandidate) => {
    if (!captureEnabled) {
      showToast(
        '捕获已暂停，请先在右侧重新开启',
        'Capture is paused — re-enable it on the right'
      );
      return;
    }
    captureCandidate(candidate);
  };

  const renderParagraph = (text: string, idx: number) => {
    const keys = Object.keys(sample.candidates);
    const parts = text.split(new RegExp(`\\b(${keys.join('|')})\\b`, 'gi'));
    return (
      <p key={idx} lang="en">
        {parts.map((part, i) => {
          const lower = part.toLowerCase();
          const candidate = sample.candidates[lower];
          if (!candidate) return <React.Fragment key={i}>{part}</React.Fragment>;
          const isCaptured = capturedSet.has(lower);
          return (
            <button
              key={i}
              type="button"
              className={`tap-word ${isCaptured ? 'captured' : ''}`}
              onClick={() => capture(candidate)}
              title={
                isCaptured
                  ? t('已收录，点击查看词条', 'Saved — click to inspect')
                  : t('点击模拟 ⌘⇧L 捕获并保留原句', 'Click to simulate ⌘⇧L capture')
              }
            >
              {part}
              {isCaptured && <Check size={12} aria-hidden="true" />}
            </button>
          );
        })}
      </p>
    );
  };

  return (
    <div className="exp-capture">
      <div className="reader-card">
        <div className="reader-bar">
          <div
            className="reader-tabs"
            role="tablist"
            aria-label={t('阅读示例', 'Reading samples')}
            onKeyDown={(e) => {
              if (e.key !== 'ArrowRight' && e.key !== 'ArrowLeft') return;
              e.preventDefault();
              const i = READING_SAMPLES.findIndex((s) => s.id === sample.id);
              const step = e.key === 'ArrowRight' ? 1 : READING_SAMPLES.length - 1;
              const next = READING_SAMPLES[(i + step) % READING_SAMPLES.length];
              setSampleId(next.id);
              document.getElementById(`capture-tab-${next.id}`)?.focus();
            }}
          >
            {READING_SAMPLES.map((s) => (
              <button
                key={s.id}
                id={`capture-tab-${s.id}`}
                type="button"
                role="tab"
                aria-selected={s.id === sample.id}
                aria-controls="capture-panel"
                className={`reader-tab ${s.id === sample.id ? 'active' : ''}`}
                onClick={() => setSampleId(s.id)}
              >
                {lang === 'zh' ? s.tabLabelZh : s.tabLabelEn}
              </button>
            ))}
          </div>
          <span className="shortcut">⌘ ⇧ L</span>
        </div>
        <div className="reader-body" id="capture-panel" role="tabpanel" aria-labelledby={`capture-tab-${sample.id}`}>
          <p className="reader-window">{sample.windowTitle}</p>
          <div className="reader-prose">{sample.paragraphs.map(renderParagraph)}</div>
          <div className="reader-foot">
            <span>{t('轻触带下划线的词，模拟全局划词捕获。', 'Tap an underlined word to simulate a global capture.')}</span>
            <button type="button" className="text-link" onClick={onNext}>
              {t('查看理解 →', 'See understanding →')}
            </button>
          </div>
        </div>
      </div>

      <aside className="popover" aria-label={t('菜单栏弹窗', 'Menubar popover')}>
        <div className="popover-head">
          <span className="popover-brand">
            <i className={`status-dot ${captureEnabled ? '' : 'paused'}`} aria-hidden="true" />
            RiC
          </span>
          <div className="popover-switches">
            <button
              type="button"
              className={`mini-switch ${autoPronounce ? 'on' : ''}`}
              onClick={() => setAutoPronounce(!autoPronounce)}
              aria-label={t('切换自动朗读', 'Toggle auto-pronounce')}
              aria-pressed={autoPronounce}
            >
              {autoPronounce ? <Volume2 size={13} /> : <VolumeX size={13} />}
            </button>
            <button
              type="button"
              className={`mini-switch with-label ${captureEnabled ? 'on' : ''}`}
              onClick={() => setCaptureEnabled(!captureEnabled)}
              aria-pressed={captureEnabled}
            >
              {captureEnabled ? t('捕获中', 'Capturing') : t('已暂停', 'Paused')}
            </button>
          </div>
        </div>
        <div className="popover-stats">
          <div><strong>{todayNewCount}</strong><span>{t('今日捕获', 'Today')}</span></div>
          <div><strong>{dueCount}</strong><span>{t('待复习', 'Due')}</span></div>
          <div><strong>{vocab.length}</strong><span>{t('总词汇', 'Total')}</span></div>
        </div>
        <label className="popover-search">
          <Search size={14} aria-hidden="true" />
          <input
            type="search"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder={t('搜索最近捕获…', 'Search recent captures…')}
            aria-label={t('搜索最近捕获', 'Search recent captures')}
          />
        </label>
        <ul className="popover-list">
          {recent.slice(0, 6).map((item) => (
            <li key={item.id}>
              <button
                type="button"
                className="popover-item"
                onClick={() => {
                  setSelectedWordId(item.id);
                  onNext();
                }}
              >
                <span className="popover-item-head">
                  <strong>{item.word}</strong>
                  <em>{item.sourceApp}</em>
                </span>
                <span className="popover-item-sentence">{item.sentence}</span>
              </button>
            </li>
          ))}
        </ul>
        <div className="popover-foot">
          <span>{t('点击条目查看词条', 'Click an entry to inspect')}</span>
          <button type="button" className="text-link" onClick={onNext}>
            {t('进入复习 →', 'Go to review →')}
          </button>
        </div>
      </aside>
    </div>
  );
};

/* ------------------------------------------------------------------ */
/* Stage 2 — understand                                                 */
/* ------------------------------------------------------------------ */

const UnderstandStage: React.FC<{ onNext: () => void }> = ({ onNext }) => {
  const { lang, t } = useLang();
  const { vocab, selectedWordId, setSelectedWordId, speakWord } = useAppState();
  const word = vocab.find((v) => v.id === selectedWordId) || vocab[0];

  return (
    <div className="exp-understand">
      <div className="word-strip" role="group" aria-label={t('最近词条', 'Recent words')}>
        {vocab.slice(0, 8).map((item) => (
          <button
            key={item.id}
            type="button"
            className={`word-chip ${word?.id === item.id ? 'active' : ''}`}
            onClick={() => setSelectedWordId(item.id)}
            aria-pressed={word?.id === item.id}
          >
            {item.word}
          </button>
        ))}
      </div>

      {word && (
        <article className="word-card">
          <div className="word-card-head">
            <div>
              <div className="word-card-title">
                <h3>{word.word}</h3>
                <span>{word.phonetic}</span>
              </div>
              <div className="word-card-tags">
                <span>{word.pos}</span>
                {word.lexiconTags.map((tag) => <span key={tag}>{tag}</span>)}
                <span className="muted">{word.sourceApp}</span>
              </div>
            </div>
            <button
              type="button"
              className="btn btn-quiet btn-small"
              onClick={() => speakWord(word.word)}
            >
              <Volume2 size={14} aria-hidden="true" />
              {t('朗读', 'Speak')}
            </button>
          </div>

          <p className="word-card-meaning">{lang === 'zh' ? word.meaningZh : word.meaningEn}</p>

          <div className="word-card-sentence">
            <p lang="en">{highlight(word.sentence, word.word)}</p>
            <p>{word.sentenceZh}</p>
          </div>

          <div className="word-card-grid">
            <div>
              <h4>{t('逐词解释', 'Word gloss')}</h4>
              <div className="gloss-rows">
                {word.wordBreakdown.map((row) => (
                  <div key={row.token} className={row.isTarget ? 'target' : ''}>
                    <strong>{row.token}</strong>
                    <span><em>{row.pos}</em> {lang === 'zh' ? row.glossZh : row.glossEn}</span>
                  </div>
                ))}
              </div>
            </div>
            <div>
              <h4>{t('语境笔记', 'Context note')}</h4>
              <p className="context-note">{lang === 'zh' ? word.memoryNoteZh : word.memoryNoteEn}</p>
              <p className="context-source">{word.sourceApp} · {word.sourceTitle}</p>
            </div>
          </div>

          <div className="word-card-foot">
            <span className="queued-note">
              <Check size={14} aria-hidden="true" />
              {t('捕获时已保留原句，并自动进入 FSRS 复习队列', 'Captured with its sentence and added to the FSRS queue')}
            </span>
            <button type="button" className="btn btn-primary btn-small" onClick={onNext}>
              {t('开始原句复习 →', 'Start sentence review →')}
            </button>
          </div>
        </article>
      )}
    </div>
  );
};

/* ------------------------------------------------------------------ */
/* Stage 3 — review                                                     */
/* ------------------------------------------------------------------ */

const ReviewStage: React.FC = () => {
  const { lang, t } = useLang();
  const { vocab, rateWordFsrs, markMastered, resetReviewQueue, speakWord, showToast } = useAppState();
  const [deck, setDeck] = useState<'all' | 'daily' | 'book'>('all');
  const [flipped, setFlipped] = useState(false);
  const [done, setDone] = useState(0);
  const studioRef = useRef<HTMLDivElement>(null);

  const queue = useMemo(
    () => vocab.filter((v) => v.fsrs.dueNow && (deck === 'all' || v.deck === deck)),
    [vocab, deck]
  );
  const current = queue[0] || null;
  const total = done + queue.length;
  const progress = total > 0 ? Math.min(100, Math.round((done / total) * 100)) : 100;

  const rate = (rating: 1 | 2 | 3 | 4) => {
    if (!current) return;
    const days = rateWordFsrs(current.id, rating);
    setFlipped(false);
    setDone((n) => n + 1);
    showToast(
      rating === 1
        ? `「${current.word}」将在 10 分钟后再次出现`
        : `FSRS 已安排「${current.word}」${days} 天后复习`,
      rating === 1
        ? `"${current.word}" returns in 10 min`
        : `FSRS scheduled "${current.word}" in ${days} days`
    );
  };

  const master = () => {
    if (!current) return;
    markMastered(current.id);
    setFlipped(false);
    setDone((n) => n + 1);
    showToast(
      `已将「${current.word}」标记为已掌握`,
      `Marked "${current.word}" as mastered`
    );
  };

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const studio = studioRef.current;
      const activeEl = document.activeElement;
      if (!studio || !activeEl || !studio.contains(activeEl)) return;
      const target = e.target as HTMLElement | null;
      if (target && ['INPUT', 'TEXTAREA', 'SELECT'].includes(target.tagName)) return;
      if (!current) return;
      if (e.code === 'Space') {
        e.preventDefault();
        setFlipped((f) => !f);
      } else if (e.key >= '1' && e.key <= '4') {
        rate(Number(e.key) as 1 | 2 | 3 | 4);
      } else if (e.key.toLowerCase() === 'p') {
        speakWord(current.word);
      } else if (e.key.toLowerCase() === 'm') {
        master();
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  });

  const previews = current
    ? ([1, 2, 3, 4] as const).map((r) => {
        const res = computeFsrsIntervalDays(current.fsrs.stability, current.fsrs.difficulty, r);
        return res.nextDays === 0 ? t('10 分钟', '10 min') : t(`${res.nextDays} 天`, `${res.nextDays} d`);
      })
    : [];

  return (
    <div className="exp-review" ref={studioRef} tabIndex={-1} aria-label={t('FSRS 复习演示', 'FSRS review demo')}>
      <div className="review-bar">
        <span className="review-progress-text">
          {current
            ? t(`待复习 ${queue.length} 词 · 本轮已完成 ${done}`, `${queue.length} due · ${done} completed`)
            : t(`本轮已完成（共 ${done} 词）`, `Session complete (${done} reviewed)`)}
        </span>
        <div className="segmented" role="group" aria-label={t('卡组筛选', 'Deck filter')}>
          {(
            [
              ['all', t('全部', 'All')],
              ['daily', t('日常捕获', 'Daily')],
              ['book', t('词书', 'Lexicon')],
            ] as const
          ).map(([id, label]) => (
            <button
              key={id}
              type="button"
              className={deck === id ? 'active' : ''}
              aria-pressed={deck === id}
              onClick={() => { setDeck(id); setFlipped(false); }}
            >
              {label}
            </button>
          ))}
        </div>
      </div>

      <div className="progress-track" aria-hidden="true">
        <div className="progress-fill" style={{ width: `${progress}%` }} />
      </div>

      {current ? (
        <>
          <div className="flashcard-scene">
            <div className={`flashcard-inner ${flipped ? 'flipped' : ''}`}>
              <div className="flashcard-face">
                <div className="flashcard-top">
                  <span className="fc-pill">{current.sourceApp}</span>
                  <button
                    type="button"
                    className="btn btn-quiet btn-small"
                    onClick={() => speakWord(current.word)}
                    aria-label={t('朗读', 'Pronounce')}
                  >
                    <Volume2 size={14} aria-hidden="true" />
                  </button>
                </div>
                <div>
                  <h3 className="fc-word">{current.word}<small>{current.pos}</small></h3>
                  <p className="fc-sentence" lang="en">{highlight(current.sentence, current.word)}</p>
                </div>
                <div className="flashcard-bottom">
                  <span>{t('来源', 'From')} · {current.sourceTitle}</span>
                  <button type="button" className="btn btn-primary btn-small" onClick={() => setFlipped(true)}>
                    {t('显示释义', 'Show answer')}
                  </button>
                </div>
              </div>
              <div className="flashcard-face flashcard-back">
                <div className="flashcard-top">
                  <span className="fc-pill">{current.phonetic}</span>
                  <button type="button" className="mini-switch with-label" onClick={() => setFlipped(false)}>
                    {t('返回原句', 'Back to sentence')}
                  </button>
                </div>
                <div>
                  <p className="fc-meaning">{current.pos} {lang === 'zh' ? current.meaningZh : current.meaningEn}</p>
                  <p className="fc-note">{lang === 'zh' ? current.memoryNoteZh : current.memoryNoteEn}</p>
                  <p className="fc-translation">{current.sentenceZh}</p>
                </div>
                <div className="fc-fsrs">
                  <span>Stability {current.fsrs.stability}d</span>
                  <span>Difficulty {current.fsrs.difficulty}</span>
                  <span>Reps {current.fsrs.reps}</span>
                </div>
              </div>
            </div>
          </div>

          <p className="demo-disclaimer">
            {t('演示数据：间隔与统计为示例，用于说明 FSRS 的工作方式。', 'Illustrative demo: intervals and stats are simulated to show how FSRS works.')}
          </p>

          <div className="rating-grid">
            {([
              [1, t('忘记', 'Again'), 'r1'],
              [2, t('困难', 'Hard'), 'r2'],
              [3, t('记得', 'Good'), 'r3'],
              [4, t('简单', 'Easy'), 'r4'],
            ] as const).map(([value, label, cls], idx) => (
              <button key={value} type="button" className={`rating-btn ${cls}`} onClick={() => rate(value)}>
                <kbd>{value}</kbd>
                <strong>{label}</strong>
                <small>{previews[idx]}</small>
              </button>
            ))}
          </div>

          <div className="review-foot">
            <span>
              {t('快捷键（点击或 Tab 进入本区后生效）：Space 翻面 · 1–4 评分 · P 发音 · M 已掌握', 'Keys (after clicking or tabbing in): Space flip · 1–4 rate · P speak · M mastered')}
            </span>
            <button type="button" className="btn btn-quiet btn-small" onClick={master}>
              {t('标记已掌握 (M)', 'Mark mastered (M)')}
            </button>
          </div>
        </>
      ) : (
        <div className="review-empty">
          <CheckCircle2 size={36} aria-hidden="true" />
          <h3>{t('当前队列已清空', 'Review queue cleared')}</h3>
          <p>{t('回到上方捕获新词，或重置本轮演示队列。', 'Capture more words above, or reset this demo queue.')}</p>
          <button
            type="button"
            className="btn btn-primary btn-small"
            onClick={() => { resetReviewQueue(); setDone(0); }}
          >
            <RotateCcw size={14} aria-hidden="true" />
            {t('重置复习队列', 'Reset review queue')}
          </button>
        </div>
      )}
    </div>
  );
};

/* ------------------------------------------------------------------ */
/* Independent mobile layout                                            */
/* ------------------------------------------------------------------ */

const MobileExperience: React.FC = () => {
  const { lang, t } = useLang();
  const {
    vocab,
    selectedWordId,
    setSelectedWordId,
    captureCandidate,
    rateWordFsrs,
    speakWord,
    showToast,
  } = useAppState();
  const [flipped, setFlipped] = useState(false);
  const sample = READING_SAMPLES[0];
  const capturedSet = useMemo(() => new Set(vocab.map((v) => v.word.toLowerCase())), [vocab]);
  const word = vocab.find((v) => v.id === selectedWordId) || vocab[0];
  const due = vocab.filter((v) => v.fsrs.dueNow);

  const renderProse = (text: string, idx: number) => {
    const parts = text.split(new RegExp(`\\b(${Object.keys(sample.candidates).join('|')})\\b`, 'gi'));
    return (
      <p key={idx} lang="en">
        {parts.map((part, i) => {
          const candidate = sample.candidates[part.toLowerCase()];
          if (!candidate) return <React.Fragment key={i}>{part}</React.Fragment>;
          const isSaved = capturedSet.has(part.toLowerCase());
          return (
            <button
              key={i}
              type="button"
              className={`touch-word ${isSaved ? 'saved' : ''}`}
              onClick={() => captureCandidate(candidate)}
            >
              {part}{isSaved && <Check size={13} aria-hidden="true" />}
            </button>
          );
        })}
      </p>
    );
  };

  const rate = (rating: 1 | 2 | 3 | 4) => {
    if (!word) return;
    const days = rateWordFsrs(word.id, rating);
    setFlipped(false);
    showToast(
      rating === 1 ? '10 分钟后再见' : `FSRS：${days} 天后复习`,
      rating === 1 ? 'Again in 10 min' : `FSRS: review in ${days} days`
    );
  };

  return (
    <div className="mobile-experience">
      <div className="mobile-card">
        <span className="mobile-step">{t('01 / 轻触捕获', '01 / Tap to capture')}</span>
        <h3>{t('读一句话，点一个词。', 'Read a line, tap a word.')}</h3>
        <div className="mobile-prose">{sample.paragraphs.slice(0, 2).map(renderProse)}</div>
        <p className="mobile-hint">{t('轻触高亮词即可收录原句；绿色表示已收录。', 'Tap a highlighted word to save it with its sentence.')}</p>
      </div>

      <div className="mobile-card">
        <span className="mobile-step">{t('02 / 即时理解', '02 / Understand')}</span>
        {word ? (
          <>
            <div className="mobile-word-head">
              <h3>{word.word}</h3>
              <button type="button" className="btn btn-quiet btn-small" onClick={() => speakWord(word.word)}>
                <Volume2 size={14} aria-hidden="true" />{t('朗读', 'Speak')}
              </button>
            </div>
            <p className="mobile-meaning">{word.phonetic} · {lang === 'zh' ? word.meaningZh : word.meaningEn}</p>
            <p className="mobile-sentence" lang="en">{highlight(word.sentence, word.word)}</p>
            <p className="mobile-translation">{word.sentenceZh}</p>
            <div className="mobile-chips" role="group" aria-label={t('切换词条', 'Switch word')}>
              {vocab.slice(0, 5).map((item) => (
                <button
                  key={item.id}
                  type="button"
                  className={item.id === word.id ? 'active' : ''}
                  onClick={() => { setSelectedWordId(item.id); setFlipped(false); }}
                >
                  {item.word}
                </button>
              ))}
            </div>
          </>
        ) : (
          <p className="mobile-hint">{t('先在上方捕获一个词。', 'Capture a word above first.')}</p>
        )}
      </div>

      <div className="mobile-card">
        <span className="mobile-step">{t('03 / 原句复习', '03 / Review')}</span>
        {word ? (
          <>
            <button
              type="button"
              className={`mobile-flipcard ${flipped ? 'flipped' : ''}`}
              onClick={() => setFlipped((f) => !f)}
              aria-label={flipped ? t('显示原句', 'Show sentence') : t('显示释义', 'Show answer')}
            >
              {flipped ? (
                <span>{lang === 'zh' ? word.meaningZh : word.meaningEn}</span>
              ) : (
                <span lang="en">{word.sentence}</span>
              )}
            </button>
            <div className="mobile-ratings">
              {([
                [1, t('忘记', 'Again')],
                [2, t('困难', 'Hard')],
                [3, t('记得', 'Good')],
                [4, t('简单', 'Easy')],
              ] as const).map(([value, label]) => (
                <button key={value} type="button" onClick={() => rate(value)}>{label}</button>
              ))}
            </div>
            <p className="mobile-hint">{t('待复习', 'Due')} · {due.length} · {t('点击卡片翻面，再评分。', 'Tap the card to flip, then rate.')}</p>
          </>
        ) : (
          <p className="mobile-hint">{t('捕获一个词后即可复习。', 'Capture a word to start reviewing.')}</p>
        )}
      </div>
    </div>
  );
};

/* ------------------------------------------------------------------ */

export const ExperienceSection: React.FC = () => {
  const { lang, t } = useLang();
  const [phase, setPhase] = useState<Phase>('capture');

  const steps: { id: Phase; no: string; zh: string; en: string }[] = [
    { id: 'capture', no: '01', zh: '实时捕获', en: 'Capture' },
    { id: 'understand', no: '02', zh: '词汇理解', en: 'Understand' },
    { id: 'review', no: '03', zh: 'FSRS 原句复习', en: 'Sentence review' },
  ];

  return (
    <section className="section experience" id="experience">
      <div className="container">
        <div className="section-head centered">
          <p className="eyebrow">{t('一段连续的交互体验', 'ONE CONTINUOUS EXPERIENCE')}</p>
          <h2>
            {lang === 'zh' ? (
              <>从捕获，到理解，<br /><em>再到记住。</em></>
            ) : (
              <>Capture, understand,<br /><em>then remember.</em></>
            )}
          </h2>
          <p className="section-lead">
            {t(
              '三个步骤共享同一份状态：在文章里点下的词，会进入词条档案，也会进入 FSRS 复习队列。下面的每个组件都可以真实操作。',
              'All three steps share one state: a word you tap in the reader becomes a word-card entry and joins the FSRS queue. Every component below is live and interactive.'
            )}
          </p>
        </div>

        <div className="exp-stepper" role="tablist" aria-label={t('体验步骤', 'Experience steps')}>
          {steps.map((step) => (
            <button
              key={step.id}
              id={`exp-step-${step.id}`}
              type="button"
              role="tab"
              aria-selected={phase === step.id}
              aria-controls="exp-panel"
              className={`exp-step ${phase === step.id ? 'active' : ''}`}
              onClick={() => setPhase(step.id)}
            >
              <span className="exp-step-no">{step.no}</span>
              <span>{lang === 'zh' ? step.zh : step.en}</span>
            </button>
          ))}
        </div>

        <div className="exp-desktop">
          <div
            className="exp-panel"
            id="exp-panel"
            role="tabpanel"
            aria-labelledby={`exp-step-${phase}`}
          >
            {phase === 'capture' && <CaptureStage onNext={() => setPhase('understand')} />}
            {phase === 'understand' && <UnderstandStage onNext={() => setPhase('review')} />}
            {phase === 'review' && <ReviewStage />}
          </div>
        </div>

        <div className="exp-mobile">
          <MobileExperience />
        </div>
      </div>
    </section>
  );
};
