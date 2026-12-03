import React, { useEffect, useMemo, useRef, useState } from 'react';
import { CheckCircle2, RotateCcw, Volume2 } from 'lucide-react';
import { useLang } from '../context/LangContext';
import { computeFsrsIntervalDays, useAppState } from '../context/AppStateContext';

function highlightWord(sentence: string, word: string) {
  const escaped = word.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  return sentence.split(new RegExp(`(${escaped})`, 'gi')).map((part, idx) =>
    part.toLowerCase() === word.toLowerCase() ? <mark key={idx}>{part}</mark> : part
  );
}

export const FsrsReviewDemo: React.FC = () => {
  const { lang, t } = useLang();
  const { vocab, rateWordFsrs, markMastered, resetReviewQueue, speakWord, showToast } =
    useAppState();

  const [deck, setDeck] = useState<'all' | 'daily' | 'book'>('all');
  const [flipped, setFlipped] = useState(false);
  const [sessionDone, setSessionDone] = useState(0);
  const studioRef = useRef<HTMLDivElement>(null);

  const queue = useMemo(() => {
    return vocab.filter((v) => {
      if (!v.fsrs.dueNow) return false;
      if (deck === 'all') return true;
      return v.deck === deck;
    });
  }, [vocab, deck]);

  const current = queue[0] || null;
  const totalInRun = sessionDone + queue.length;
  const progressPct =
    totalInRun > 0 ? Math.min(100, Math.round((sessionDone / totalInRun) * 100)) : 100;

  const handleRate = (rating: 1 | 2 | 3 | 4) => {
    if (!current) return;
    const days = rateWordFsrs(current.id, rating);
    setFlipped(false);
    setSessionDone((n) => n + 1);
    if (rating === 1) {
      showToast(
        `「${current.word}」将在 10 分钟后再次出现`,
        `"${current.word}" scheduled again in 10 min`
      );
    } else {
      showToast(
        `FSRS 已安排「${current.word}」于 ${days} 天后复习`,
        `FSRS scheduled "${current.word}" in ${days} days`
      );
    }
  };

  const handleMaster = () => {
    if (!current) return;
    markMastered(current.id);
    setFlipped(false);
    setSessionDone((n) => n + 1);
    showToast(`已将「${current.word}」标记为已掌握`, `Marked "${current.word}" as mastered`);
  };

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      // Shortcuts are scoped to this demo: the studio (or one of its controls)
      // must hold focus, so page scrolling and typing elsewhere are untouched.
      const studio = studioRef.current;
      const active = document.activeElement;
      if (!studio || !active || !studio.contains(active)) return;
      const target = e.target as HTMLElement | null;
      if (target && ['INPUT', 'TEXTAREA', 'SELECT'].includes(target.tagName)) return;
      if (!current) return;

      if (e.code === 'Space') {
        e.preventDefault();
        setFlipped((f) => !f);
      } else if (e.key === '1') {
        handleRate(1);
      } else if (e.key === '2') {
        handleRate(2);
      } else if (e.key === '3') {
        handleRate(3);
      } else if (e.key === '4') {
        handleRate(4);
      } else if (e.key.toLowerCase() === 'p') {
        speakWord(current.word);
      } else if (e.key.toLowerCase() === 'm') {
        handleMaster();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  });

  const intervalPreviews = current
    ? ([1, 2, 3, 4] as const).map((r) => {
        const res = computeFsrsIntervalDays(
          current.fsrs.stability,
          current.fsrs.difficulty,
          r
        );
        return res.nextDays === 0
          ? t('10 分钟', '10 min')
          : t(`${res.nextDays} 天`, `${res.nextDays} d`);
      })
    : [];

  return (
    <section className="section showcase" id="review">
      <div className="container showcase-grid">
        <div className="showcase-copy">
          <div className="eyebrow">{t('02 / FSRS 原句复习', '02 / SENTENCE REVIEW')}</div>
          <h2>
            {lang === 'zh' ? (
              <>
                复习时，
                <br />
                <em>重新遇见那个句子。</em>
              </>
            ) : (
              <>
                Meet the sentence
                <br />
                <em>one more time.</em>
              </>
            )}
          </h2>
          <p className="section-lead">
            {t(
              '复习卡片呈现你捕获单词时的原句、来源应用与发音控制。右侧是一个实时运转的 FSRS 复习台：支持 3D 翻面、四档间隔预测与键盘快捷键。',
              'Review cards bring back the original sentence, source app, and audio. Try the live FSRS studio on the right with 3D card flip, dynamic interval previews, and keyboard shortcuts.'
            )}
          </p>

          <div className="bullet-list">
            <div className="bullet">
              <span className="bullet-mark">✓</span>
              <span>
                {t(
                  '保留捕获时的完整原句与来源应用，记忆有上下文锚点',
                  'Preserves the exact original sentence and source app as memory anchors'
                )}
              </span>
            </div>
            <div className="bullet">
              <span className="bullet-mark">✓</span>
              <span>
                {t(
                  'FSRS 根据 Stability / Difficulty 动态计算下次复习间隔',
                  'FSRS calculates the next interval dynamically from stability and difficulty'
                )}
              </span>
            </div>
            <div className="bullet">
              <span className="bullet-mark">✓</span>
              <span>
                {t(
                  '支持空格翻面、1–4 评分、P 键发音、M 键标记已掌握',
                  'Keyboard-first: Space to flip, 1–4 to rate, P to speak, M to master'
                )}
              </span>
            </div>
          </div>
        </div>

        <div
          className="review-studio"
          ref={studioRef}
          tabIndex={-1}
          aria-label={t('FSRS 复习演示台', 'FSRS review demo studio')}
        >
          <div className="review-top">
            <span className="review-progress-text">
              {current
                ? t(
                    `待复习 ${queue.length} 词 · 本轮已完成 ${sessionDone}`,
                    `${queue.length} due · ${sessionDone} completed`
                  )
                : t(`本轮复习已全部完成（共 ${sessionDone} 词）`, `All done (${sessionDone} reviewed)`)}
            </span>

            <div className="seg-control" role="group" aria-label="Deck filter">
              {(
                [
                  { id: 'all', zh: '全部', en: 'All' },
                  { id: 'daily', zh: '日常捕获', en: 'Daily' },
                  { id: 'book', zh: '词书', en: 'Lexicon' },
                ] as const
              ).map((d) => (
                <button
                  key={d.id}
                  type="button"
                  className={`seg-btn ${deck === d.id ? 'active' : ''}`}
                  aria-pressed={deck === d.id}
                  onClick={() => {
                    setDeck(d.id);
                    setFlipped(false);
                  }}
                >
                  {lang === 'zh' ? d.zh : d.en}
                </button>
              ))}
            </div>
          </div>

          <div className="progress-track">
            <div className="progress-fill" style={{ width: `${progressPct}%` }} />
          </div>

          {current ? (
            <>
              <div className="flashcard-scene">
                <div className={`flashcard-inner ${flipped ? 'flipped' : ''}`}>
                  {/* Front */}
                  <div className="flashcard-face">
                    <div className="flashcard-meta">
                      <div className="flashcard-pills">
                        <span className="fc-pill">{current.sourceApp}</span>
                        {current.lexiconTags.slice(0, 2).map((tag) => (
                          <span key={tag} className="fc-pill">
                            {tag}
                          </span>
                        ))}
                      </div>
                      <div style={{ display: 'flex', gap: 6 }}>
                        <button
                          type="button"
                          className="button button-line button-sm"
                          onClick={() => speakWord(current.word)}
                          aria-label="Pronounce"
                        >
                          <Volume2 size={13} />
                        </button>
                        <button
                          type="button"
                          className="button button-dark button-sm"
                          onClick={() => setFlipped(true)}
                        >
                          {t('显示释义', 'Show answer')}
                        </button>
                      </div>
                    </div>

                    <div>
                      <h3 className="fc-word">
                        {current.word}
                        <small>{current.pos}</small>
                      </h3>
                      <p className="fc-sentence" lang="en">
                        {highlightWord(current.sentence, current.word)}
                      </p>
                    </div>

                    <div style={{ fontSize: 11, color: '#948695' }}>
                      {t('来源：', 'From: ')}
                      {current.sourceTitle}
                    </div>
                  </div>

                  {/* Back */}
                  <div className="flashcard-face flashcard-back">
                    <div className="flashcard-meta">
                      <div className="flashcard-pills">
                        <span className="fc-pill">{current.phonetic}</span>
                        <span className="fc-pill">{current.sourceApp}</span>
                      </div>
                      <button
                        type="button"
                        className="toggle-switch on"
                        onClick={() => setFlipped(false)}
                      >
                        {t('返回原句', 'Back to sentence')}
                      </button>
                    </div>

                    <div>
                      <p className="fc-meaning">
                        {current.pos}{' '}
                        {lang === 'zh' ? current.meaningZh : current.meaningEn}
                      </p>
                      <p className="fc-note">
                        {lang === 'zh' ? current.memoryNoteZh : current.memoryNoteEn}
                      </p>
                      <p
                        className="fc-note"
                        style={{ marginTop: 8, color: '#f1c6dc', fontStyle: 'italic' }}
                      >
                        {current.sentenceZh}
                      </p>
                    </div>

                    <div className="fc-fsrs-bar">
                      <span>Stability: {current.fsrs.stability}d</span>
                      <span>Difficulty: {current.fsrs.difficulty}</span>
                      <span>Reps: {current.fsrs.reps}</span>
                    </div>
                  </div>
                </div>
              </div>

              <p className="demo-note">
                {t(
                  '演示数据：间隔与统计均为示例，仅用于说明 FSRS 的工作方式。',
                  'Illustrative demo: intervals and stats are simulated to show how FSRS works.'
                )}
              </p>

              <div className="rating-grid">
                <button
                  type="button"
                  className="rating-btn r1"
                  onClick={() => handleRate(1)}
                >
                  <kbd>1</kbd>
                  <strong>{t('忘记', 'Again')}</strong>
                  <small>{intervalPreviews[0]}</small>
                </button>
                <button
                  type="button"
                  className="rating-btn r2"
                  onClick={() => handleRate(2)}
                >
                  <kbd>2</kbd>
                  <strong>{t('困难', 'Hard')}</strong>
                  <small>{intervalPreviews[1]}</small>
                </button>
                <button
                  type="button"
                  className="rating-btn r3"
                  onClick={() => handleRate(3)}
                >
                  <kbd>3</kbd>
                  <strong>{t('记得', 'Good')}</strong>
                  <small>{intervalPreviews[2]}</small>
                </button>
                <button
                  type="button"
                  className="rating-btn r4"
                  onClick={() => handleRate(4)}
                >
                  <kbd>4</kbd>
                  <strong>{t('简单', 'Easy')}</strong>
                  <small>{intervalPreviews[3]}</small>
                </button>
              </div>

              <div className="review-foot">
                <span>
                  {t(
                    '快捷键（点击或 Tab 进入本演示区后生效）：Space 翻面 · 1–4 评分 · P 发音 · M 已掌握',
                    'Keys (after clicking or tabbing into this demo): Space flip · 1–4 rate · P speak · M mastered'
                  )}
                </span>
                <button
                  type="button"
                  className="button button-line button-sm"
                  onClick={handleMaster}
                >
                  {t('标记已掌握 (M)', 'Mark mastered (M)')}
                </button>
              </div>
            </>
          ) : (
            <div style={{ textAlign: 'center', padding: '42px 16px' }}>
              <CheckCircle2 size={40} color="#bd719c" style={{ marginBottom: 10 }} />
              <h3 style={{ margin: '0 0 8px' }}>
                {t('当前队列已清空！', 'Review queue cleared!')}
              </h3>
              <p style={{ margin: '0 0 18px', fontSize: 13, color: '#7a6f7c' }}>
                {t(
                  '你可以回到上方“实时捕获”再收录几个新词，或重新开始一轮 FSRS 演练。',
                  'Capture more words in the studio above, or reset the demo queue to review again.'
                )}
              </p>
              <button
                type="button"
                className="button button-dark button-sm"
                onClick={() => {
                  resetReviewQueue();
                  setSessionDone(0);
                }}
              >
                <RotateCcw size={14} />
                <span>{t('重置复习队列', 'Reset review queue')}</span>
              </button>
            </div>
          )}
        </div>
      </div>
    </section>
  );
};
