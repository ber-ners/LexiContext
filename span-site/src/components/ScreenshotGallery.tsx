import React from 'react';
import { useLang } from '../context/LangContext';

type ScreenshotName = 'vocabulary-workbench' | 'review-session';

// Literal paths (rather than a computed helper) let the standalone build
// inline these assets as data URIs, while hosted builds serve them as files.
const SCREENSHOTS: Record<
  ScreenshotName,
  { avif: string[]; webp: string[]; fallback: string }
> = {
  'vocabulary-workbench': {
    avif: [
      './screenshots/vocabulary-workbench-800.avif',
      './screenshots/vocabulary-workbench-1600.avif',
    ],
    webp: [
      './screenshots/vocabulary-workbench-800.webp',
      './screenshots/vocabulary-workbench-1600.webp',
    ],
    fallback: './screenshots/vocabulary-workbench-800.webp',
  },
  'review-session': {
    avif: [
      './screenshots/review-session-800.avif',
      './screenshots/review-session-1600.avif',
    ],
    webp: [
      './screenshots/review-session-800.webp',
      './screenshots/review-session-1600.webp',
    ],
    fallback: './screenshots/review-session-800.webp',
  },
};

interface ScreenshotProps {
  name: ScreenshotName;
  altZh: string;
  altEn: string;
  captionZh: string;
  captionEn: string;
  eager?: boolean;
}

const Screenshot: React.FC<ScreenshotProps> = ({
  name,
  altZh,
  altEn,
  captionZh,
  captionEn,
  eager = false,
}) => {
  const { lang } = useLang();
  const sources = SCREENSHOTS[name];
  const sizes = '(max-width: 980px) 92vw, 560px';

  return (
    <figure className="screenshot-card">
      <picture>
        <source
          type="image/avif"
          srcSet={`${sources.avif[0]} 800w, ${sources.avif[1]} 1600w`}
          sizes={sizes}
        />
        <source
          type="image/webp"
          srcSet={`${sources.webp[0]} 800w, ${sources.webp[1]} 1600w`}
          sizes={sizes}
        />
        {/* Intrinsic dimensions reserve space and prevent layout shift. */}
        <img
          src={sources.fallback}
          width={800}
          height={520}
          alt={lang === 'zh' ? altZh : altEn}
          loading={eager ? 'eager' : 'lazy'}
          decoding={eager ? 'sync' : 'async'}
        />
      </picture>
      <figcaption>{lang === 'zh' ? captionZh : captionEn}</figcaption>
    </figure>
  );
};

export const ScreenshotGallery: React.FC = () => {
  const { lang, t } = useLang();
  return (
    <section className="section screenshot-section" id="screenshots">
      <div className="container">
        <div className="section-head-split">
          <div>
            <div className="eyebrow">{t('真实界面', 'THE REAL INTERFACE')}</div>
            <h2>
              {lang === 'zh' ? (
                <>
                  不是示意图，
                  <br />
                  <em>是真实的工作台。</em>
                </>
              ) : (
                <>
                  Not a mockup.
                  <br />
                  <em>The actual workbench.</em>
                </>
              )}
            </h2>
          </div>
          <p className="section-lead">
            {t(
              '词汇工作台保留捕获时的原句与来源；FSRS 复习在原句中回忆单词。下方为应用截图，页面其他交互组件均可直接操作。',
              'The vocabulary workbench keeps the original sentence and source; FSRS review recalls words in context. These are app screenshots — the other demos on this page are live and interactive.'
            )}
          </p>
        </div>

        <div className="screenshot-grid">
          {/* Lead screenshot stays eager; the rest load lazily below the fold. */}
          <Screenshot
            name="vocabulary-workbench"
            altZh="RiC 词汇工作台，粉雾玻璃主题"
            altEn="RiC vocabulary workbench in Aurora Glass theme"
            captionZh="词汇工作台 · 粉雾玻璃主题"
            captionEn="Vocabulary workbench · Aurora Glass"
            eager
          />
          <Screenshot
            name="review-session"
            altZh="RiC FSRS 原句复习界面"
            altEn="RiC FSRS sentence review session"
            captionZh="FSRS 原句复习 · 四档评分"
            captionEn="FSRS sentence review · four ratings"
          />
        </div>
      </div>
    </section>
  );
};
