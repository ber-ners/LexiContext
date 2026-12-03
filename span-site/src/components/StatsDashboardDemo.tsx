import React, { useMemo, useState } from 'react';
import {
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Compass,
  Code2,
  FileText,
  Globe,
  Pause,
  Play,
  Terminal,
} from 'lucide-react';
import { useLang } from '../context/LangContext';
import { useAppState } from '../context/AppStateContext';
import { HEATMAP_CELLS, HeatmapCell, TREND_DATA } from '../data/vocabData';

/** Convert points into a smooth cubic-bezier SVG path. */
function buildSmoothPath(pts: { x: number; y: number }[]): string {
  if (pts.length === 0) return '';
  if (pts.length === 1) return `M ${pts[0].x} ${pts[0].y}`;
  let d = `M ${pts[0].x.toFixed(1)} ${pts[0].y.toFixed(1)}`;
  for (let i = 0; i < pts.length - 1; i++) {
    const p0 = pts[Math.max(0, i - 1)];
    const p1 = pts[i];
    const p2 = pts[i + 1];
    const p3 = pts[Math.min(pts.length - 1, i + 2)];
    const cp1x = p1.x + (p2.x - p0.x) / 6;
    const cp1y = p1.y + (p2.y - p0.y) / 6;
    const cp2x = p2.x - (p3.x - p1.x) / 6;
    const cp2y = p2.y - (p3.y - p1.y) / 6;
    d += ` C ${cp1x.toFixed(1)} ${cp1y.toFixed(1)}, ${cp2x.toFixed(1)} ${cp2y.toFixed(1)}, ${p2.x.toFixed(1)} ${p2.y.toFixed(1)}`;
  }
  return d;
}

function renderSourceIcon(app: string) {
  const lower = app.toLowerCase();
  if (lower.includes('safari')) {
    return (
      <span className="source-app-badge safari" aria-hidden="true">
        <Compass size={11} />
      </span>
    );
  }
  if (lower.includes('code')) {
    return (
      <span className="source-app-badge vscode" aria-hidden="true">
        <Code2 size={11} />
      </span>
    );
  }
  if (lower.includes('chrome')) {
    return (
      <span className="source-app-badge chrome" aria-hidden="true">
        <Globe size={11} />
      </span>
    );
  }
  if (lower.includes('terminal') || lower.includes('iterm')) {
    return (
      <span className="source-app-badge terminal" aria-hidden="true">
        <Terminal size={11} />
      </span>
    );
  }
  return (
    <span className="source-app-badge preview" aria-hidden="true">
      <FileText size={11} />
    </span>
  );
}

export const StatsDashboardDemo: React.FC = () => {
  const { lang, t } = useLang();
  const {
    vocab,
    todayNewCount,
    todayReviewCount,
    studySeconds,
    timerRunning,
    toggleTimer,
  } = useAppState();

  const [range, setRange] = useState<'5' | '30' | '90'>('5');
  const [showMinutes, setShowMinutes] = useState(true);
  const [showWords, setShowWords] = useState(true);
  const [hoveredIdx, setHoveredIdx] = useState<number | null>(null);
  const [donutPeriod, setDonutPeriod] = useState<'today' | 'month' | '7d'>('today');
  const [heroDayOffset, setHeroDayOffset] = useState<0 | 1>(0);
  const [heatmapMetric, setHeatmapMetric] = useState<'activity' | 'minutes'>('activity');
  const [selectedCell, setSelectedCell] = useState<HeatmapCell>(
    HEATMAP_CELLS[HEATMAP_CELLS.length - 1]
  );

  const dueCount = vocab.filter((v) => v.fsrs.dueNow).length;
  const studyMins = Math.floor(studySeconds / 60);
  const studyRemSec = studySeconds % 60;
  const formattedTimer = `${studyMins}:${String(studyRemSec).padStart(2, '0')}`;

  // Build live trend series
  const trendPoints = useMemo(() => {
    const base = TREND_DATA[range];
    if (range !== '5') return base;
    return base.map((pt, idx) =>
      idx === base.length - 1
        ? {
            ...pt,
            label: t('今天', 'Today'),
            minutes: studyMins,
            words: todayNewCount,
            reviews: todayReviewCount,
          }
        : pt
    );
  }, [range, studyMins, todayNewCount, todayReviewCount, lang]);

  // Source app breakdown from live vocab
  const sourceBreakdown = useMemo(() => {
    const counts: Record<string, number> = {};
    vocab.forEach((v) => {
      counts[v.sourceApp] = (counts[v.sourceApp] || 0) + 1;
    });
    const total = Math.max(1, vocab.length);
    return Object.entries(counts)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 4)
      .map(([app, count]) => ({
        app,
        count,
        pct: Math.round((count / total) * 100),
      }));
  }, [vocab]);

  // Lexicon tag chips from live vocab
  const lexiconTags = useMemo(() => {
    const counts: Record<string, number> = {};
    vocab.forEach((v) => {
      v.lexiconTags.forEach((tag) => {
        counts[tag] = (counts[tag] || 0) + 1;
      });
    });
    return Object.entries(counts).sort((a, b) => b[1] - a[1]);
  }, [vocab]);

  // Full 24-week heatmap grid (matching app's 7 rows x 24 columns)
  const heatmapWeeks = useMemo(() => {
    const cols: HeatmapCell[][] = [];
    for (let w = 0; w < 24; w++) {
      cols.push(HEATMAP_CELLS.filter((c) => c.weekIndex === w));
    }
    return cols;
  }, []);

  // Donut segments matching app's Today / Month / 7 Days pill
  const donutData = useMemo(() => {
    if (donutPeriod === 'today') {
      const captured = vocab.length;
      return {
        total: todayNewCount + todayReviewCount + captured,
        segments: [
          { label: t('新词', 'New'), value: todayNewCount, color: '#f177af' },
          { label: t('复习', 'Reviewed'), value: todayReviewCount, color: '#c45b95' },
          { label: t('捕获', 'Captured'), value: captured, color: '#5c314e' },
        ],
        fourthMetric: {
          label: t('学习时长', 'Study Time'),
          value: `${studyMins} ${t('分钟', 'min')}`,
        },
      };
    }
    if (donutPeriod === '7d') {
      return {
        total: 68 + todayNewCount + todayReviewCount,
        segments: [
          { label: t('新词', 'New'), value: 24 + todayNewCount, color: '#f177af' },
          { label: t('复习', 'Reviewed'), value: 32 + todayReviewCount, color: '#c45b95' },
          { label: t('捕获', 'Captured'), value: 12 + vocab.length, color: '#5c314e' },
        ],
        fourthMetric: {
          label: t('学习时长', 'Study Time'),
          value: `2h ${40 + Math.max(0, studyMins - 27)}m`,
        },
      };
    }
    return {
      total: 245 + todayNewCount + todayReviewCount,
      segments: [
        { label: t('新词', 'New'), value: 86 + todayNewCount, color: '#f177af' },
        { label: t('复习', 'Reviewed'), value: 118 + todayReviewCount, color: '#c45b95' },
        { label: t('捕获', 'Captured'), value: 41 + vocab.length, color: '#5c314e' },
      ],
      fourthMetric: {
        label: t('学习时长', 'Study Time'),
        value: `5h ${10 + Math.max(0, studyMins - 27)}m`,
      },
    };
  }, [donutPeriod, todayNewCount, todayReviewCount, vocab.length, studyMins, lang]);

  const donutSum = Math.max(
    1,
    donutData.segments.reduce((sum, s) => sum + s.value, 0)
  );

  // Smooth SVG Trend chart coordinates with right Y-axis (0..40)
  const chartW = 440;
  const chartH = 166;
  const padL = 22;
  const padR = 32;
  const padT = 22;
  const padB = 24;
  const plotW = chartW - padL - padR;
  const plotH = chartH - padT - padB;

  const yMax = Math.max(40, Math.ceil(Math.max(...trendPoints.map((p) => p.minutes)) / 10) * 10);
  const yTicks = [0, 10, 20, 30, 40];

  const getX = (i: number) =>
    padL +
    (trendPoints.length > 1 ? (i / (trendPoints.length - 1)) * plotW : plotW / 2);

  const minCoords = trendPoints.map((p, i) => ({
    x: getX(i),
    y: padT + plotH - (p.minutes / yMax) * plotH,
    val: p.minutes,
  }));

  const wordCoords = trendPoints.map((p, i) => ({
    x: getX(i),
    y: padT + plotH - (p.words / yMax) * plotH,
    val: p.words,
  }));

  const minLinePath = buildSmoothPath(minCoords);
  const minAreaPath =
    minCoords.length > 0
      ? `${minLinePath} L ${minCoords[minCoords.length - 1].x.toFixed(1)} ${(padT + plotH).toFixed(1)} L ${minCoords[0].x.toFixed(1)} ${(padT + plotH).toFixed(1)} Z`
      : '';

  const wordLinePath = buildSmoothPath(wordCoords);
  const wordAreaPath =
    wordCoords.length > 0
      ? `${wordLinePath} L ${wordCoords[wordCoords.length - 1].x.toFixed(1)} ${(padT + plotH).toFixed(1)} L ${wordCoords[0].x.toFixed(1)} ${(padT + plotH).toFixed(1)} Z`
      : '';

  // Peak minute index & last word index for floating value callouts like the app
  const peakMinIdx = minCoords.reduce(
    (best, pt, i) => (pt.val > minCoords[best].val ? i : best),
    0
  );
  const lastWordIdx = wordCoords.length - 1;

  // Donut stroke math
  const radius = 42;
  const circumference = 2 * Math.PI * radius;
  let cumulative = 0;

  const weekdayLabels =
    lang === 'zh'
      ? ['周日', '周一', '周二', '周三', '周四', '周五', '周六']
      : ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const monthLabels =
    lang === 'zh'
      ? ['6月', '7月', '8月', '9月', '10月', '11月']
      : ['Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov'];

  return (
    <section className="section stats-section" id="statistics">
      <div className="container">
        <div className="section-head-split">
          <div>
            <div className="eyebrow">
              {t('04 / 学习统计中心', '04 / PROGRESS, OVER TIME')}
            </div>
            <h2>
              {lang === 'zh' ? (
                <>
                  每一次认真阅读，
                  <br />
                  <em>都算数。</em>
                </>
              ) : (
                <>
                  Every focused session
                  <br />
                  <em>counts.</em>
                </>
              )}
            </h2>
          </div>
          <p className="section-lead">
            {t(
              '下方仪表盘与本页的捕获和 FSRS 复习实时同步：每捕获一个新词或完成一次评分，今日指标、趋势曲线与分布环图都会即时更新。你还可以点击计时器与热力图日期格。',
              'This dashboard syncs live with your captures and FSRS reviews on this page. Try starting the study timer, switching time ranges, or clicking any day on the activity heatmap.'
            )}
          </p>
        </div>

        <div className="stats-dashboard">
          {/* Top bar: live badge + Timer & Log capsule */}
          <div className="stats-top-bar">
            <div className="stats-live-meta">
              <span className="stats-live-dot" aria-hidden="true" />
              <span>{t('演示数据实时联动本页交互', 'Illustrative metrics synced with page demos')}</span>
            </div>

            <button
              type="button"
              className={`timer-capsule ${timerRunning ? 'running' : ''}`}
              onClick={toggleTimer}
            >
              {timerRunning ? <Pause size={12} /> : <Play size={12} />}
              <span>
                {timerRunning
                  ? t(`计时中 · ${formattedTimer}`, `Timer · ${formattedTimer}`)
                  : t(`计时与记录 (${formattedTimer})`, `Timer & Log (${formattedTimer})`)}
              </span>
            </button>
          </div>

          {/* Hero Summary Strip matching Maccy StatisticsDashboardView */}
          <div className="today-hero-card">
            <div className="today-hero-title">
              {heroDayOffset === 0 ? t('今天', 'Today') : t('昨天', 'Yesterday')}
            </div>
            <div className="today-hero-row">
              <button
                type="button"
                className="icon-mini-btn stats-arrow-btn"
                onClick={() => setHeroDayOffset((d) => (d === 0 ? 1 : 0))}
                aria-label={t('前一天', 'Previous day')}
              >
                <ChevronLeft size={14} />
              </button>

              <div className="today-strip-open">
                <div className="today-metric-open">
                  <span>{t('新词', 'New')}</span>
                  <strong>
                    {heroDayOffset === 0 ? todayNewCount : 6} <small>/ 30</small>
                  </strong>
                </div>
                <div className="today-metric-open">
                  <span>{t('复习', 'Reviewed')}</span>
                  <strong>
                    {heroDayOffset === 0 ? todayReviewCount : 14} <small>/ 150</small>
                  </strong>
                </div>
                <div className="today-metric-open">
                  <span>{t('学习时长', 'Study Time')}</span>
                  <strong>
                    {heroDayOffset === 0 ? studyMins : 32} <small>{t('分钟', 'min')}</small>
                  </strong>
                </div>
                <div className="today-metric-open">
                  <span>{t('本月学习时间', 'This Month')}</span>
                  <strong>
                    5 {t('小时', 'h')} {10 + Math.max(0, studyMins - 27)} {t('分', 'm')}
                  </strong>
                </div>
                <div className="today-metric-open">
                  <span>{t('今日待复习', 'Due Today')}</span>
                  <strong>
                    {dueCount} <small>{t('词', 'words')}</small>
                  </strong>
                </div>
              </div>

              <button
                type="button"
                className="icon-mini-btn stats-arrow-btn"
                onClick={() => setHeroDayOffset(0)}
                disabled={heroDayOffset === 0}
                aria-label={t('后一天', 'Next day')}
              >
                <ChevronRight size={14} />
              </button>
            </div>
          </div>

          {/* Middle row: Smooth Trend Area Chart + Source & Lexicons */}
          <div className="stats-bento">
            <div className="stats-panel">
              <div className="stats-panel-head">
                <div>
                  <h3>
                    {range === '5'
                      ? t('近 5 天学习趋势', '5-Day Learning Trend')
                      : range === '30'
                      ? t('近 30 天学习趋势', '30-Day Learning Trend')
                      : t('近 90 天学习趋势', '90-Day Learning Trend')}
                  </h3>
                  <div className="trend-legend-row">
                    <button
                      type="button"
                      className={`trend-legend-btn ${showMinutes ? 'active' : ''}`}
                      onClick={() => setShowMinutes((v) => !v)}
                    >
                      <i style={{ background: '#8fa8f8' }} />
                      <span>{t('时长 (分)', 'Minutes')}</span>
                    </button>
                    <button
                      type="button"
                      className={`trend-legend-btn ${showWords ? 'active' : ''}`}
                      onClick={() => setShowWords((v) => !v)}
                    >
                      <i style={{ background: '#f177af' }} />
                      <span>{t('单词数', 'Words')}</span>
                    </button>
                  </div>
                </div>

                <div className="dark-seg">
                  {(['5', '30', '90'] as const).map((r) => (
                    <button
                      key={r}
                      type="button"
                      className={range === r ? 'active' : ''}
                      onClick={() => {
                        setRange(r);
                        setHoveredIdx(null);
                      }}
                    >
                      {r}d
                    </button>
                  ))}
                </div>
              </div>

              <svg
                viewBox={`0 0 ${chartW} ${chartH}`}
                style={{ width: '100%', height: 'auto', display: 'block' }}
                role="img"
                aria-label="Learning trend chart"
              >
                <defs>
                  <linearGradient id="trendMinArea" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stopColor="#8fa8f8" stopOpacity="0.28" />
                    <stop offset="100%" stopColor="#8fa8f8" stopOpacity="0.01" />
                  </linearGradient>
                  <linearGradient id="trendWordArea" x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0%" stopColor="#f177af" stopOpacity="0.24" />
                    <stop offset="100%" stopColor="#f177af" stopOpacity="0.01" />
                  </linearGradient>
                </defs>

                {yTicks.map((tick) => {
                  const y = padT + plotH - (tick / yMax) * plotH;
                  return (
                    <g key={tick}>
                      <line
                        x1={padL}
                        x2={chartW - padR}
                        y1={y}
                        y2={y}
                        stroke="rgba(255,255,255,0.06)"
                      />
                      <text
                        x={chartW - padR + 8}
                        y={y + 3}
                        fill="#8f7d8b"
                        fontSize="9.5"
                      >
                        {tick}
                      </text>
                    </g>
                  );
                })}

                {showMinutes && minAreaPath && (
                  <>
                    <path d={minAreaPath} fill="url(#trendMinArea)" />
                    <path
                      d={minLinePath}
                      fill="none"
                      stroke="#8fa8f8"
                      strokeWidth="2.2"
                      strokeLinecap="round"
                    />
                  </>
                )}

                {showWords && wordAreaPath && (
                  <>
                    <path d={wordAreaPath} fill="url(#trendWordArea)" />
                    <path
                      d={wordLinePath}
                      fill="none"
                      stroke="#f177af"
                      strokeWidth="2.2"
                      strokeLinecap="round"
                    />
                  </>
                )}

                {trendPoints.map((pt, i) => {
                  const mPt = minCoords[i];
                  const wPt = wordCoords[i];
                  const isHovered = hoveredIdx === i;
                  const showMinLabel = showMinutes && (isHovered || i === peakMinIdx);
                  const showWordLabel = showWords && (isHovered || i === lastWordIdx);

                  return (
                    <g
                      key={pt.label}
                      onMouseEnter={() => setHoveredIdx(i)}
                      onMouseLeave={() => setHoveredIdx(null)}
                      style={{ cursor: 'pointer' }}
                    >
                      <line
                        x1={mPt.x}
                        x2={mPt.x}
                        y1={padT}
                        y2={padT + plotH}
                        stroke={isHovered ? 'rgba(255,255,255,0.16)' : 'rgba(255,255,255,0.03)'}
                      />
                      {showMinutes && (
                        <>
                          <circle
                            cx={mPt.x}
                            cy={mPt.y}
                            r={isHovered || i === peakMinIdx ? 4.2 : 2.5}
                            fill="#8fa8f8"
                            stroke="#211622"
                            strokeWidth="1.5"
                          />
                          {showMinLabel && (
                            <text
                              x={mPt.x}
                              y={mPt.y - 8}
                              textAnchor="middle"
                              fill="#f8eff4"
                              fontSize="10"
                              fontWeight="600"
                            >
                              {pt.minutes}
                            </text>
                          )}
                        </>
                      )}
                      {showWords && (
                        <>
                          <circle
                            cx={wPt.x}
                            cy={wPt.y}
                            r={isHovered || i === lastWordIdx ? 4.2 : 2.5}
                            fill="#f177af"
                            stroke="#211622"
                            strokeWidth="1.5"
                          />
                          {showWordLabel && (
                            <text
                              x={wPt.x}
                              y={wPt.y - 8}
                              textAnchor="middle"
                              fill="#ffd3e8"
                              fontSize="10"
                              fontWeight="600"
                            >
                              {pt.words}
                            </text>
                          )}
                        </>
                      )}
                      <text
                        x={mPt.x}
                        y={chartH - 5}
                        textAnchor="middle"
                        fill="#a796a4"
                        fontSize="10"
                      >
                        {pt.label}
                      </text>
                    </g>
                  );
                })}
              </svg>

              {hoveredIdx !== null && trendPoints[hoveredIdx] && (
                <div className="trend-hover-note">
                  {t(
                    `${trendPoints[hoveredIdx].label}：学习 ${trendPoints[hoveredIdx].minutes} 分钟 · 新词 ${trendPoints[hoveredIdx].words} · 复习 ${trendPoints[hoveredIdx].reviews}`,
                    `${trendPoints[hoveredIdx].label}: ${trendPoints[hoveredIdx].minutes} min · ${trendPoints[hoveredIdx].words} new · ${trendPoints[hoveredIdx].reviews} reviews`
                  )}
                </div>
              )}
            </div>

            <div className="stats-panel stats-source-panel">
              <div className="stats-panel-head">
                <div>
                  <h3>{t('来源与词库', 'Sources & Lexicons')}</h3>
                  <div className="stats-panel-sub">
                    {t('匹配 100% · 原句 100%', '100% Matched · 100% Context')}
                  </div>
                </div>
                <span className="source-day-pill">{t('今天', 'Today')}</span>
              </div>

              <div className="source-list-stacked">
                {sourceBreakdown.map((row) => (
                  <div key={row.app} className="source-stacked-item">
                    <div className="source-stacked-top">
                      <span className="source-stacked-name">
                        {renderSourceIcon(row.app)}
                        <span>{row.app}</span>
                      </span>
                      <span className="source-stacked-count">
                        {row.count} ({row.pct}%)
                      </span>
                    </div>
                    <div className="source-bar-track">
                      <div
                        className="source-bar-fill"
                        style={{ width: `${row.pct}%` }}
                      />
                    </div>
                  </div>
                ))}
              </div>

              <div className="lexicon-tags-block">
                <div className="lexicon-tags-title">{t('词库标签', 'Lexicon Tags')}</div>
                <div className="lexicon-tags-list">
                  {lexiconTags.map(([tag, count], idx) => (
                    <span
                      key={tag}
                      className={`lexicon-tag-pill ${idx === 0 ? 'primary' : ''}`}
                    >
                      {tag} <strong>{count}</strong>
                    </span>
                  ))}
                </div>
              </div>
            </div>
          </div>

          {/* Bottom row: 24-week Heatmap + Today/Month/7d Donut */}
          <div className="stats-bento-bottom">
            <div className="stats-panel">
              <div className="stats-panel-head">
                <div>
                  <h3>{t('学习活动', 'Learning Activity')}</h3>
                  <div className="stats-panel-sub">
                    {t('6月7日 – 11月29日', 'Jun 7 – Nov 29')}
                  </div>
                </div>
                <button
                  type="button"
                  className="heatmap-mode-pill"
                  onClick={() =>
                    setHeatmapMetric((m) => (m === 'activity' ? 'minutes' : 'activity'))
                  }
                >
                  <span>
                    {heatmapMetric === 'activity'
                      ? t('综合活跃', 'Combined Activity')
                      : t('学习时长', 'Study Minutes')}
                  </span>
                  <ChevronDown size={12} />
                </button>
              </div>

              <div className="heatmap-matrix-wrap">
                <div className="heatmap-months-row">
                  {monthLabels.map((m) => (
                    <span key={m}>{m}</span>
                  ))}
                </div>
                <div className="heatmap-matrix-body">
                  <div className="heatmap-weekdays" aria-hidden="true">
                    {weekdayLabels.map((wd) => (
                      <span key={wd}>{wd}</span>
                    ))}
                  </div>
                  <div className="heatmap-grid-24">
                    {heatmapWeeks.map((col, wIdx) => (
                      <div key={wIdx} className="heatmap-col-7">
                        {col.map((cell) => {
                          const lvl =
                            heatmapMetric === 'minutes'
                              ? Math.min(4, Math.ceil(cell.minutes / 10))
                              : cell.level;
                          return (
                            <button
                              key={cell.date}
                              type="button"
                              className={`heatmap-cell hm-${lvl} ${
                                selectedCell.date === cell.date ? 'selected' : ''
                              }`}
                              onClick={() => setSelectedCell(cell)}
                              title={`${cell.date}: ${cell.newWords} new, ${cell.reviews} reviews, ${cell.minutes} min`}
                              aria-label={`${cell.date} activity`}
                            />
                          );
                        })}
                      </div>
                    ))}
                  </div>
                </div>
              </div>

              <div className="heatmap-footer-row">
                <div className="heatmap-selected-summary">
                  <strong>{selectedCell.date}</strong>
                  <span>
                    {t(
                      `新词 ${selectedCell.newWords} · 复习 ${selectedCell.reviews} · 时长 ${selectedCell.minutes} 分钟`,
                      `${selectedCell.newWords} new · ${selectedCell.reviews} reviews · ${selectedCell.minutes} min`
                    )}
                  </span>
                </div>
                <div className="heatmap-scale-legend" aria-hidden="true">
                  <span>{t('少', 'Less')}</span>
                  <i className="hm-0" />
                  <i className="hm-1" />
                  <i className="hm-2" />
                  <i className="hm-3" />
                  <i className="hm-4" />
                  <span>{t('多', 'More')}</span>
                </div>
              </div>
            </div>

            <div className="stats-panel stats-donut-panel">
              <div className="stats-donut-seg-wrap">
                <div className="dark-seg">
                  {(
                    [
                      ['today', 'Today'],
                      ['month', 'Month'],
                      ['7d', '7 Days'],
                    ] as const
                  ).map(([key, label]) => (
                    <button
                      key={key}
                      type="button"
                      className={donutPeriod === key ? 'active' : ''}
                      onClick={() => setDonutPeriod(key)}
                    >
                      {label}
                    </button>
                  ))}
                </div>
              </div>

              <div className="donut-wrap">
                <svg width="138" height="138" viewBox="0 0 120 120">
                  <circle
                    cx="60"
                    cy="60"
                    r={radius}
                    fill="none"
                    stroke="rgba(255,255,255,0.06)"
                    strokeWidth="15"
                  />
                  {donutData.segments.map((seg) => {
                    const frac = seg.value / donutSum;
                    const dash = Math.max(0, frac * circumference - 4);
                    const offset = -cumulative * circumference;
                    cumulative += frac;
                    return (
                      <circle
                        key={seg.label}
                        cx="60"
                        cy="60"
                        r={radius}
                        fill="none"
                        stroke={seg.color}
                        strokeWidth="15"
                        strokeLinecap="round"
                        strokeDasharray={`${dash} ${circumference - dash}`}
                        strokeDashoffset={offset}
                        transform="rotate(-90 60 60)"
                      />
                    );
                  })}
                  <text
                    x="60"
                    y="66"
                    textAnchor="middle"
                    fill="#fff"
                    fontSize="20"
                    fontWeight="700"
                  >
                    {donutData.total}
                  </text>
                </svg>

                <div className="donut-legend">
                  {donutData.segments.map((seg) => (
                    <div key={seg.label} className="donut-legend-item">
                      <span className="donut-legend-label">
                        <i style={{ background: seg.color }} />
                        {seg.label}
                      </span>
                      <strong>{seg.value}</strong>
                    </div>
                  ))}
                  <div className="donut-legend-item">
                    <span className="donut-legend-label">
                      <i style={{ background: '#8fa8f8' }} />
                      {donutData.fourthMetric.label}
                    </span>
                    <strong>{donutData.fourthMetric.value}</strong>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
};
