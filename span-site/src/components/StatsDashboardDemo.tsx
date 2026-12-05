import React, { useMemo, useState } from 'react';
import {
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Code2,
  Compass,
  FileText,
  Globe,
  Pause,
  Play,
  Terminal,
} from 'lucide-react';
import { useLang } from '../context/LangContext';
import { useAppState } from '../context/AppStateContext';
import { HEATMAP_CELLS, HeatmapCell, TREND_DATA } from '../data/vocabData';

const MINUTES_COLOR = '#A65D82';
const WORDS_COLOR = '#6F9E86';

function smoothPath(pts: { x: number; y: number }[]): string {
  if (pts.length === 0) return '';
  if (pts.length === 1) return `M ${pts[0].x} ${pts[0].y}`;
  let d = `M ${pts[0].x.toFixed(1)} ${pts[0].y.toFixed(1)}`;
  for (let i = 0; i < pts.length - 1; i++) {
    const p0 = pts[Math.max(0, i - 1)];
    const p1 = pts[i];
    const p2 = pts[i + 1];
    const p3 = pts[Math.min(pts.length - 1, i + 2)];
    d += ` C ${(p1.x + (p2.x - p0.x) / 6).toFixed(1)} ${(p1.y + (p2.y - p0.y) / 6).toFixed(1)}, ${(p2.x - (p3.x - p1.x) / 6).toFixed(1)} ${(p2.y - (p3.y - p1.y) / 6).toFixed(1)}, ${p2.x.toFixed(1)} ${p2.y.toFixed(1)}`;
  }
  return d;
}

function sourceIcon(app: string) {
  const lower = app.toLowerCase();
  if (lower.includes('safari')) return <span className="source-badge safari"><Compass size={11} /></span>;
  if (lower.includes('code')) return <span className="source-badge vscode"><Code2 size={11} /></span>;
  if (lower.includes('chrome')) return <span className="source-badge chrome"><Globe size={11} /></span>;
  if (lower.includes('terminal')) return <span className="source-badge terminal"><Terminal size={11} /></span>;
  return <span className="source-badge preview"><FileText size={11} /></span>;
}

export const StatsPanel: React.FC = () => {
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
  const [hovered, setHovered] = useState<number | null>(null);
  const [donutPeriod, setDonutPeriod] = useState<'today' | 'month' | '7d'>('today');
  const [dayOffset, setDayOffset] = useState<0 | 1>(0);
  const [metric, setMetric] = useState<'activity' | 'minutes'>('activity');
  const [selected, setSelected] = useState<HeatmapCell>(HEATMAP_CELLS[HEATMAP_CELLS.length - 1]);

  const dueCount = vocab.filter((v) => v.fsrs.dueNow).length;
  const studyMins = Math.floor(studySeconds / 60);
  const timer = `${studyMins}:${String(studySeconds % 60).padStart(2, '0')}`;

  const trend = useMemo(() => {
    const base = TREND_DATA[range];
    if (range !== '5') return base;
    return base.map((pt, idx) =>
      idx === base.length - 1
        ? { ...pt, label: t('今天', 'Today'), minutes: studyMins, words: todayNewCount, reviews: todayReviewCount }
        : pt
    );
  }, [range, studyMins, todayNewCount, todayReviewCount, lang]);

  const sources = useMemo(() => {
    const counts: Record<string, number> = {};
    vocab.forEach((v) => { counts[v.sourceApp] = (counts[v.sourceApp] || 0) + 1; });
    const total = Math.max(1, vocab.length);
    return Object.entries(counts)
      .sort((a, b) => b[1] - a[1])
      .slice(0, 4)
      .map(([app, count]) => ({ app, count, pct: Math.round((count / total) * 100) }));
  }, [vocab]);

  const tags = useMemo(() => {
    const counts: Record<string, number> = {};
    vocab.forEach((v) => v.lexiconTags.forEach((tag) => { counts[tag] = (counts[tag] || 0) + 1; }));
    return Object.entries(counts).sort((a, b) => b[1] - a[1]);
  }, [vocab]);

  const weeks = useMemo(() => {
    const cols: HeatmapCell[][] = [];
    for (let w = 0; w < 24; w++) cols.push(HEATMAP_CELLS.filter((c) => c.weekIndex === w));
    return cols;
  }, []);

  const donut = useMemo(() => {
    if (donutPeriod === 'today') {
      return {
        total: todayNewCount + todayReviewCount + vocab.length,
        segments: [
          { label: t('新词', 'New'), value: todayNewCount, color: MINUTES_COLOR },
          { label: t('复习', 'Reviewed'), value: todayReviewCount, color: '#C98BA9' },
          { label: t('捕获', 'Captured'), value: vocab.length, color: '#7C6B75' },
        ],
        extra: { label: t('学习时长', 'Study time'), value: `${studyMins} ${t('分钟', 'min')}` },
      };
    }
    if (donutPeriod === '7d') {
      return {
        total: 68 + todayNewCount + todayReviewCount,
        segments: [
          { label: t('新词', 'New'), value: 24 + todayNewCount, color: MINUTES_COLOR },
          { label: t('复习', 'Reviewed'), value: 32 + todayReviewCount, color: '#C98BA9' },
          { label: t('捕获', 'Captured'), value: 12 + vocab.length, color: '#7C6B75' },
        ],
        extra: { label: t('学习时长', 'Study time'), value: `2h ${40 + Math.max(0, studyMins - 27)}m` },
      };
    }
    return {
      total: 245 + todayNewCount + todayReviewCount,
      segments: [
        { label: t('新词', 'New'), value: 86 + todayNewCount, color: MINUTES_COLOR },
        { label: t('复习', 'Reviewed'), value: 118 + todayReviewCount, color: '#C98BA9' },
        { label: t('捕获', 'Captured'), value: 41 + vocab.length, color: '#7C6B75' },
      ],
      extra: { label: t('学习时长', 'Study time'), value: `5h ${10 + Math.max(0, studyMins - 27)}m` },
    };
  }, [donutPeriod, todayNewCount, todayReviewCount, vocab.length, studyMins, lang]);

  const weekdays = lang === 'zh'
    ? ['周日', '周一', '周二', '周三', '周四', '周五', '周六']
    : ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const months = lang === 'zh'
    ? ['6月', '7月', '8月', '9月', '10月', '11月']
    : ['Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov'];

  const chartW = 480;
  const chartH = 180;
  const padL = 26;
  const padR = 34;
  const padT = 20;
  const padB = 26;
  const plotW = chartW - padL - padR;
  const plotH = chartH - padT - padB;
  const yMax = Math.max(40, Math.ceil(Math.max(...trend.map((p) => p.minutes)) / 10) * 10);
  const getX = (i: number) => padL + (trend.length > 1 ? (i / (trend.length - 1)) * plotW : plotW / 2);
  const minPts = trend.map((p, i) => ({ x: getX(i), y: padT + plotH - (p.minutes / yMax) * plotH, val: p.minutes }));
  const wordPts = trend.map((p, i) => ({ x: getX(i), y: padT + plotH - (p.words / yMax) * plotH, val: p.words }));
  const minLine = smoothPath(minPts);
  const wordLine = smoothPath(wordPts);
  const area = (pts: { x: number; y: number }[], line: string) =>
    `${line} L ${pts[pts.length - 1].x.toFixed(1)} ${(padT + plotH).toFixed(1)} L ${pts[0].x.toFixed(1)} ${(padT + plotH).toFixed(1)} Z`;
  const peakMin = minPts.reduce((b, p, i) => (p.val > minPts[b].val ? i : b), 0);
  const lastWord = wordPts.length - 1;

  const radius = 42;
  const circumference = 2 * Math.PI * radius;
  let cumulative = 0;

  return (
    <div className="stats-dashboard">
      <div className="stats-top">
        <span className="stats-live">
          <i className="live-dot" aria-hidden="true" />
          {t('演示数据实时联动本页交互', 'Illustrative metrics synced with page demos')}
        </span>
        <button
          type="button"
          className={`timer-pill ${timerRunning ? 'running' : ''}`}
          onClick={toggleTimer}
          aria-pressed={timerRunning}
        >
          {timerRunning ? <Pause size={13} aria-hidden="true" /> : <Play size={13} aria-hidden="true" />}
          <span>
            {timerRunning
              ? t(`计时中 · ${timer}`, `Timer · ${timer}`)
              : t(`计时与记录 (${timer})`, `Timer & Log (${timer})`)}
          </span>
        </button>
      </div>

      <div className="today-card">
        <div className="today-title">{dayOffset === 0 ? t('今天', 'Today') : t('昨天', 'Yesterday')}</div>
        <div className="today-row">
          <button
            type="button"
            className="icon-btn"
            onClick={() => setDayOffset((d) => (d === 0 ? 1 : 0))}
            aria-label={t('前一天', 'Previous day')}
          >
            <ChevronLeft size={15} aria-hidden="true" />
          </button>
          <div className="today-metrics">
            <div><span>{t('新词', 'New')}</span><strong>{dayOffset === 0 ? todayNewCount : 6}<small> / 30</small></strong></div>
            <div><span>{t('复习', 'Reviewed')}</span><strong>{dayOffset === 0 ? todayReviewCount : 14}<small> / 150</small></strong></div>
            <div><span>{t('学习时长', 'Study time')}</span><strong>{dayOffset === 0 ? studyMins : 32}<small> {t('分钟', 'min')}</small></strong></div>
            <div><span>{t('本月学习时间', 'This month')}</span><strong>5 {t('小时', 'h')} {10 + Math.max(0, studyMins - 27)} {t('分', 'm')}</strong></div>
            <div><span>{t('今日待复习', 'Due today')}</span><strong>{dueCount}<small> {t('词', 'words')}</small></strong></div>
          </div>
          <button
            type="button"
            className="icon-btn"
            onClick={() => setDayOffset(0)}
            disabled={dayOffset === 0}
            aria-label={t('后一天', 'Next day')}
          >
            <ChevronRight size={15} aria-hidden="true" />
          </button>
        </div>
      </div>

      <div className="stats-grid-top">
        <div className="stats-panel">
          <div className="panel-head">
            <div>
              <h3>
                {range === '5' ? t('近 5 天学习趋势', '5-day trend') : range === '30' ? t('近 30 天学习趋势', '30-day trend') : t('近 90 天学习趋势', '90-day trend')}
              </h3>
              <div className="legend-row">
                <button type="button" className={`legend-btn ${showMinutes ? 'active' : ''}`} onClick={() => setShowMinutes((v) => !v)} aria-pressed={showMinutes}>
                  <i style={{ background: MINUTES_COLOR }} />{t('时长 (分)', 'Minutes')}
                </button>
                <button type="button" className={`legend-btn ${showWords ? 'active' : ''}`} onClick={() => setShowWords((v) => !v)} aria-pressed={showWords}>
                  <i style={{ background: WORDS_COLOR }} />{t('单词数', 'Words')}
                </button>
              </div>
            </div>
            <div className="segmented">
              {(['5', '30', '90'] as const).map((r) => (
                <button key={r} type="button" className={range === r ? 'active' : ''} onClick={() => { setRange(r); setHovered(null); }} aria-pressed={range === r}>{r}d</button>
              ))}
            </div>
          </div>

          <svg viewBox={`0 0 ${chartW} ${chartH}`} role="img" aria-label={t('学习趋势图', 'Learning trend chart')} className="trend-svg">
            {[0, 10, 20, 30, 40].map((tick) => {
              const y = padT + plotH - (tick / yMax) * plotH;
              return (
                <g key={tick}>
                  <line x1={padL} x2={chartW - padR} y1={y} y2={y} stroke="rgba(51,51,51,0.07)" />
                  <text x={chartW - padR + 8} y={y + 3} fill="#9A9298" fontSize="9.5">{tick}</text>
                </g>
              );
            })}
            {showMinutes && minLine && (
              <>
                <path d={area(minPts, minLine)} fill="rgba(166,93,130,0.10)" />
                <path d={minLine} fill="none" stroke={MINUTES_COLOR} strokeWidth="2.2" strokeLinecap="round" />
              </>
            )}
            {showWords && wordLine && (
              <>
                <path d={area(wordPts, wordLine)} fill="rgba(111,158,134,0.12)" />
                <path d={wordLine} fill="none" stroke={WORDS_COLOR} strokeWidth="2.2" strokeLinecap="round" />
              </>
            )}
            {trend.map((pt, i) => {
              const m = minPts[i];
              const w = wordPts[i];
              const isHover = hovered === i;
              return (
                <g key={pt.label} onMouseEnter={() => setHovered(i)} onMouseLeave={() => setHovered(null)} style={{ cursor: 'pointer' }}>
                  <line x1={m.x} x2={m.x} y1={padT} y2={padT + plotH} stroke={isHover ? 'rgba(51,51,51,0.12)' : 'rgba(51,51,51,0.03)'} />
                  {showMinutes && (
                    <>
                      <circle cx={m.x} cy={m.y} r={isHover || i === peakMin ? 4 : 2.5} fill={MINUTES_COLOR} stroke="#fff" strokeWidth="1.5" />
                      {(isHover || i === peakMin) && <text x={m.x} y={m.y - 8} textAnchor="middle" fill="#333" fontSize="10" fontWeight="600">{pt.minutes}</text>}
                    </>
                  )}
                  {showWords && (
                    <>
                      <circle cx={w.x} cy={w.y} r={isHover || i === lastWord ? 4 : 2.5} fill={WORDS_COLOR} stroke="#fff" strokeWidth="1.5" />
                      {(isHover || i === lastWord) && <text x={w.x} y={w.y - 8} textAnchor="middle" fill="#333" fontSize="10" fontWeight="600">{pt.words}</text>}
                    </>
                  )}
                  <text x={m.x} y={chartH - 5} textAnchor="middle" fill="#8B8389" fontSize="10">{pt.label}</text>
                </g>
              );
            })}
          </svg>

          {hovered !== null && trend[hovered] && (
            <p className="trend-note">
              {t(`${trend[hovered].label}：学习 ${trend[hovered].minutes} 分钟 · 新词 ${trend[hovered].words} · 复习 ${trend[hovered].reviews}`, `${trend[hovered].label}: ${trend[hovered].minutes} min · ${trend[hovered].words} new · ${trend[hovered].reviews} reviews`)}
            </p>
          )}
        </div>

        <div className="stats-panel source-panel">
          <div className="panel-head">
            <div>
              <h3>{t('来源与词库', 'Sources & lexicons')}</h3>
              <p className="panel-sub">{t('匹配 100% · 原句 100%', '100% matched · 100% context')}</p>
            </div>
            <span className="day-pill">{t('今天', 'Today')}</span>
          </div>
          <div className="source-list">
            {sources.map((row) => (
              <div key={row.app} className="source-item">
                <div className="source-top">
                  <span className="source-name">{sourceIcon(row.app)}{row.app}</span>
                  <span className="source-count">{row.count} ({row.pct}%)</span>
                </div>
                <div className="bar-track"><div className="bar-fill" style={{ width: `${row.pct}%` }} /></div>
              </div>
            ))}
          </div>
          <div className="tag-block">
            <span className="tag-title">{t('词库标签', 'Lexicon tags')}</span>
            <div className="tag-list">
              {tags.map(([tag, count], idx) => (
                <span key={tag} className={`tag-pill ${idx === 0 ? 'primary' : ''}`}>{tag} <b>{count}</b></span>
              ))}
            </div>
          </div>
        </div>
      </div>

      <div className="stats-grid-bottom">
        <div className="stats-panel">
          <div className="panel-head">
            <div>
              <h3>{t('学习活动', 'Learning activity')}</h3>
              <p className="panel-sub">{t('6月7日 – 11月29日', 'Jun 7 – Nov 29')}</p>
            </div>
            <button
              type="button"
              className="mode-pill"
              onClick={() => setMetric((m) => (m === 'activity' ? 'minutes' : 'activity'))}
              aria-pressed={metric === 'minutes'}
            >
              {metric === 'activity' ? t('综合活跃', 'Combined activity') : t('学习时长', 'Study minutes')}
              <ChevronDown size={13} aria-hidden="true" />
            </button>
          </div>
          <div className="heatmap-wrap">
            <div className="heatmap-months">{months.map((m) => <span key={m}>{m}</span>)}</div>
            <div className="heatmap-body">
              <div className="heatmap-weekdays" aria-hidden="true">{weekdays.map((d) => <span key={d}>{d}</span>)}</div>
              <div className="heatmap-weeks">
                {weeks.map((col, wIdx) => (
                  <div key={wIdx} className="heatmap-week">
                    {col.map((cell) => {
                      const lvl = metric === 'minutes' ? Math.min(4, Math.ceil(cell.minutes / 10)) : cell.level;
                      return (
                        <button
                          key={cell.date}
                          type="button"
                          className={`heatmap-cell hm-${lvl} ${selected.date === cell.date ? 'selected' : ''}`}
                          onClick={() => setSelected(cell)}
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
          <div className="heatmap-foot">
            <div className="heatmap-summary">
              <strong>{selected.date}</strong>
              <span>{t(`新词 ${selected.newWords} · 复习 ${selected.reviews} · 时长 ${selected.minutes} 分钟`, `${selected.newWords} new · ${selected.reviews} reviews · ${selected.minutes} min`)}</span>
            </div>
            <div className="heatmap-scale" aria-hidden="true">
              <span>{t('少', 'Less')}</span>
              {[0, 1, 2, 3, 4].map((l) => <i key={l} className={`hm-${l}`} />)}
              <span>{t('多', 'More')}</span>
            </div>
          </div>
        </div>

        <div className="stats-panel donut-panel">
          <div className="donut-seg">
            <div className="segmented">
              {([['today', 'Today'], ['month', 'Month'], ['7d', '7 Days']] as const).map(([key, label]) => (
                <button key={key} type="button" className={donutPeriod === key ? 'active' : ''} onClick={() => setDonutPeriod(key)} aria-pressed={donutPeriod === key}>{label}</button>
              ))}
            </div>
          </div>
          <div className="donut-wrap">
            <svg width="132" height="132" viewBox="0 0 120 120" role="img" aria-label={t('学习分布环图', 'Study distribution')}>
              <circle cx="60" cy="60" r={radius} fill="none" stroke="rgba(51,51,51,0.06)" strokeWidth="14" />
              {donut.segments.map((seg) => {
                const frac = seg.value / Math.max(1, donut.segments.reduce((s, x) => s + x.value, 0));
                const dash = Math.max(0, frac * circumference - 4);
                const offset = -cumulative * circumference;
                cumulative += frac;
                return (
                  <circle
                    key={seg.label}
                    cx="60" cy="60" r={radius} fill="none" stroke={seg.color} strokeWidth="14"
                    strokeLinecap="round" strokeDasharray={`${dash} ${circumference - dash}`}
                    strokeDashoffset={offset} transform="rotate(-90 60 60)"
                  />
                );
              })}
              <text x="60" y="66" textAnchor="middle" fill="#333" fontSize="20" fontWeight="700">{donut.total}</text>
            </svg>
            <div className="donut-legend">
              {donut.segments.map((seg) => (
                <div key={seg.label} className="donut-item">
                  <span className="donut-label"><i style={{ background: seg.color }} />{seg.label}</span>
                  <strong>{seg.value}</strong>
                </div>
              ))}
              <div className="donut-item">
                <span className="donut-label"><i style={{ background: WORDS_COLOR }} />{donut.extra.label}</span>
                <strong>{donut.extra.value}</strong>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
