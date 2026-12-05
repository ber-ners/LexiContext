import React from 'react';
import { useLang } from '../context/LangContext';
import { useAppState } from '../context/AppStateContext';
import { VisualTheme } from '../data/vocabData';
import { LexiconPanel } from './LexiconExplorer';
import { StatsPanel } from './StatsDashboardDemo';

const THEME_CARDS: { id: VisualTheme; zh: string; en: string; descZh: string; descEn: string; swatch: string[] }[] = [
  {
    id: 'darkPink',
    zh: '黑粉工作台',
    en: 'Dark Pink',
    descZh: '深色底、粉色重点色，长时间阅读更安静。',
    descEn: 'Dark surface with pink accents, quiet for long sessions.',
    swatch: ['#171519', '#241F27', '#F177AF'],
  },
  {
    id: 'auroraPinkGlass',
    zh: '粉雾玻璃',
    en: 'Aurora Glass',
    descZh: '柔和粉雾层次，贴近应用内的玻璃质感。',
    descEn: "Soft rose haze, matching the app's glass-like theme.",
    swatch: ['#241926', '#3A2838', '#F59BC4'],
  },
  {
    id: 'integratedReading',
    zh: '精读一体',
    en: 'Light Reading',
    descZh: '浅色纸面与墨绿重点，适合集中精读。',
    descEn: 'Light paper surface with a green accent for close reading.',
    swatch: ['#FFFFFF', '#F7F4F6', '#2C6E63'],
  },
];

export const FeaturesSection: React.FC = () => {
  const { lang, t } = useLang();
  const { visualTheme, setVisualTheme } = useAppState();

  return (
    <section className="section features" id="features">
      <div className="container">
        <div className="section-head">
          <div>
            <p className="eyebrow">{t('功能一览', 'WHAT IS INSIDE')}</p>
            <h2>
              {lang === 'zh' ? (
                <>该有的能力，<br /><em>都放在顺手的位置。</em></>
              ) : (
                <>The essentials,<br /><em>right where you need them.</em></>
              )}
            </h2>
          </div>
          <p className="section-lead">
            {t(
              '词库、学习统计与三套应用内主题都可以直接操作。下面的卡片与页面其他部分共享同一份状态。',
              'Lexicons, learning statistics and the three in-app themes are all interactive. Every card shares state with the rest of the page.'
            )}
          </p>
        </div>

        <div className="bento">
          <article className="bento-card bento-lexicons">
            <div className="bento-head">
              <div>
                <h3>{t('离线词库', 'Local lexicons')}</h3>
                <p>{t('13 套内置词库 · 可调整匹配优先级 · 支持导入个人词表', '13 bundled lexicons · reorderable · custom import')}</p>
              </div>
            </div>
            <LexiconPanel />
          </article>

          <article className="bento-card bento-themes">
            <div className="bento-head">
              <div>
                <h3>{t('三套应用主题', 'Three app themes')}</h3>
                <p>{t('来自真实软件，点击切换上方工作台', 'From the real app — switch the workbench above')}</p>
              </div>
            </div>
            <div className="theme-list" role="group" aria-label={t('应用主题', 'App themes')}>
              {THEME_CARDS.map((theme) => (
                <button
                  key={theme.id}
                  type="button"
                  className={`theme-card ${visualTheme === theme.id ? 'active' : ''}`}
                  aria-pressed={visualTheme === theme.id}
                  onClick={() => setVisualTheme(theme.id)}
                >
                  <span className="theme-swatch" aria-hidden="true">
                    {theme.swatch.map((color) => <i key={color} style={{ background: color }} />)}
                  </span>
                  <span className="theme-text">
                    <strong>{lang === 'zh' ? theme.zh : theme.en}</strong>
                    <small>{lang === 'zh' ? theme.descZh : theme.descEn}</small>
                  </span>
                </button>
              ))}
            </div>
          </article>

          <article className="bento-card bento-screens">
            <div className="bento-head">
              <div>
                <h3>{t('真实界面', 'The real interface')}</h3>
                <p>{t('来自应用的界面截图，其他演示组件均可交互', 'Actual app screenshots; the other demos are interactive')}</p>
              </div>
            </div>
            <div className="screen-pair">
              <figure>
                <picture>
                  <source type="image/avif" srcSet="./screenshots/vocabulary-workbench-800.avif 800w, ./screenshots/vocabulary-workbench-1600.avif 1600w" sizes="(max-width: 768px) 92vw, 420px" />
                  <source type="image/webp" srcSet="./screenshots/vocabulary-workbench-800.webp 800w, ./screenshots/vocabulary-workbench-1600.webp 1600w" sizes="(max-width: 768px) 92vw, 420px" />
                  <img src="./screenshots/vocabulary-workbench-800.webp" width={800} height={520} loading="lazy" decoding="async" alt={lang === 'zh' ? 'RiC 词汇工作台' : 'RiC vocabulary workbench'} />
                </picture>
                <figcaption>{t('词汇工作台', 'Vocabulary workbench')}</figcaption>
              </figure>
              <figure>
                <picture>
                  <source type="image/avif" srcSet="./screenshots/review-session-800.avif 800w, ./screenshots/review-session-1600.avif 1600w" sizes="(max-width: 768px) 92vw, 420px" />
                  <source type="image/webp" srcSet="./screenshots/review-session-800.webp 800w, ./screenshots/review-session-1600.webp 1600w" sizes="(max-width: 768px) 92vw, 420px" />
                  <img src="./screenshots/review-session-800.webp" width={800} height={520} loading="lazy" decoding="async" alt={lang === 'zh' ? 'RiC FSRS 原句复习' : 'RiC FSRS sentence review'} />
                </picture>
                <figcaption>{t('FSRS 原句复习', 'FSRS sentence review')}</figcaption>
              </figure>
            </div>
          </article>

          <article className="bento-card bento-stats">
            <div className="bento-head">
              <div>
                <h3>{t('学习统计', 'Learning statistics')}</h3>
                <p>{t('计时器、趋势、热力图与分布环图均可点击，并与本页捕获 / 复习联动', 'Timer, trend, heatmap and donut are clickable and synced with capture / review')}</p>
              </div>
            </div>
            <StatsPanel />
          </article>
        </div>
      </div>
    </section>
  );
};
