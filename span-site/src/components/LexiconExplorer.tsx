import React, { useMemo, useState } from 'react';
import { ArrowDown, ArrowUp, Check, Download, Plus, Search } from 'lucide-react';
import { useLang } from '../context/LangContext';
import { useAppState } from '../context/AppStateContext';

export const LexiconExplorer: React.FC = () => {
  const { lang, t } = useLang();
  const {
    lexicons,
    toggleLexiconEnabled,
    installLexicon,
    moveLexicon,
    importCustomLexicon,
  } = useAppState();

  const [query, setQuery] = useState('');
  const [cat, setCat] = useState<'all' | 'exam' | 'frequency' | 'domain' | 'custom'>('all');
  const [showImporter, setShowImporter] = useState(false);
  const [customName, setCustomName] = useState('My Reading Notes');
  const [customRaw, setCustomRaw] = useState(
    'ephemeral, serendipity, cadence\nsalient\tamortize\nidempotent'
  );

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return lexicons.filter((l) => {
      if (cat !== 'all' && l.category !== cat) return false;
      if (!q) return true;
      return (
        l.nameZh.toLowerCase().includes(q) ||
        l.nameEn.toLowerCase().includes(q) ||
        l.code.toLowerCase().includes(q) ||
        l.sampleWords.some((w) => w.toLowerCase().includes(q))
      );
    });
  }, [lexicons, query, cat]);

  const parsedPreview = useMemo(() => {
    return Array.from(
      new Set(
        customRaw
          .split(/[\n,;\t]+/)
          .map((s) => s.trim())
          .filter(Boolean)
      )
    );
  }, [customRaw]);

  const enabledCount = lexicons.filter((l) => l.enabled).length;
  const totalWords = lexicons
    .filter((l) => l.enabled)
    .reduce((acc, l) => acc + l.wordCount, 0);

  return (
    <section className="section" id="lexicons">
      <div className="container lexicon-grid">
        <div className="lexicon-studio">
          <div className="lexicon-toolbar">
            <label className="lexicon-search">
              <Search size={13} color="#8c7f8d" />
              <input
                type="search"
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder={t('搜索 13 套内置词库或示例词…', 'Search 13 lexicons or sample words…')}
              />
            </label>

            <div className="seg-control">
              {(
                [
                  { id: 'all', zh: '全部', en: 'All' },
                  { id: 'exam', zh: '考试', en: 'Exams' },
                  { id: 'frequency', zh: '词频', en: 'Freq' },
                  { id: 'domain', zh: '专业', en: 'Domain' },
                ] as const
              ).map((c) => (
                <button
                  key={c.id}
                  type="button"
                  className={`seg-btn ${cat === c.id ? 'active' : ''}`}
                  aria-pressed={cat === c.id}
                  onClick={() => setCat(c.id)}
                >
                  {lang === 'zh' ? c.zh : c.en}
                </button>
              ))}
            </div>
          </div>

          <div className="lexicon-list">
            {filtered.map((lex) => (
              <div
                key={lex.id}
                className={`lexicon-card ${lex.enabled ? 'enabled' : ''}`}
              >
                <div className="lexicon-info">
                  <h4>
                    <span>{lang === 'zh' ? lex.nameZh : lex.nameEn}</span>
                    <span className="lex-count">
                      {lex.wordCount.toLocaleString()} {t('词', 'words')}
                    </span>
                  </h4>
                  <div className="lex-samples">
                    {lex.sampleWords.slice(0, 5).map((w) => (
                      <span key={w} className="lex-sample-chip">
                        {w}
                      </span>
                    ))}
                  </div>
                </div>

                <div className="lex-actions">
                  <button
                    type="button"
                    className="icon-mini-btn"
                    onClick={() => moveLexicon(lex.id, -1)}
                    title={t('提高匹配优先级', 'Move priority up')}
                    aria-label="Move up"
                  >
                    <ArrowUp size={13} />
                  </button>
                  <button
                    type="button"
                    className="icon-mini-btn"
                    onClick={() => moveLexicon(lex.id, 1)}
                    title={t('降低匹配优先级', 'Move priority down')}
                    aria-label="Move down"
                  >
                    <ArrowDown size={13} />
                  </button>

                  {lex.installed ? (
                    <button
                      type="button"
                      className={`button button-sm ${
                        lex.enabled ? 'button-dark' : 'button-line'
                      }`}
                      onClick={() => toggleLexiconEnabled(lex.id)}
                    >
                      {lex.enabled ? (
                        <>
                          <Check size={13} />
                          <span>{t('已启用', 'Active')}</span>
                        </>
                      ) : (
                        <span>{t('启用', 'Enable')}</span>
                      )}
                    </button>
                  ) : (
                    <button
                      type="button"
                      className="button button-line button-sm"
                      onClick={() => installLexicon(lex.id)}
                    >
                      <Download size={13} />
                      <span>{t('安装', 'Install')}</span>
                    </button>
                  )}
                </div>
              </div>
            ))}
          </div>

          <div className="importer-box">
            <div
              style={{
                display: 'flex',
                justifyContent: 'space-between',
                alignItems: 'center',
                gap: 8,
              }}
            >
              <span style={{ fontSize: 12, fontWeight: 650 }}>
                {t('支持导入自定义 CSV / TSV / JSON / 纯文本词表', 'Import custom CSV / TSV / JSON / TXT lists')}
              </span>
              <button
                type="button"
                className="button button-line button-sm"
                onClick={() => setShowImporter((s) => !s)}
              >
                <Plus size={13} />
                <span>{showImporter ? t('收起', 'Close') : t('试一试导入', 'Try importer')}</span>
              </button>
            </div>

            {showImporter && (
              <div style={{ marginTop: 10 }}>
                <input
                  type="text"
                  value={customName}
                  onChange={(e) => setCustomName(e.target.value)}
                  placeholder={t('词库名称', 'Lexicon name')}
                  style={{
                    width: '100%',
                    padding: '7px 10px',
                    borderRadius: 7,
                    border: '1px solid var(--line)',
                    fontSize: 12,
                  }}
                />
                <textarea
                  className="importer-textarea"
                  value={customRaw}
                  onChange={(e) => setCustomRaw(e.target.value)}
                  placeholder={t('输入逗号、制表符或换行分隔的英文词…', 'Paste comma, tab, or newline separated words…')}
                />
                <div
                  style={{
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    marginTop: 8,
                    fontSize: 11,
                    color: '#7a6e7c',
                  }}
                >
                  <span>
                    {t(
                      `已识别 ${parsedPreview.length} 个词条`,
                      `Parsed ${parsedPreview.length} unique entries`
                    )}
                  </span>
                  <button
                    type="button"
                    className="button button-dark button-sm"
                    onClick={() => {
                      importCustomLexicon(customName || 'Custom List', parsedPreview);
                      setShowImporter(false);
                    }}
                  >
                    {t('导入到词库列表', 'Import lexicon')}
                  </button>
                </div>
              </div>
            )}
          </div>
        </div>

        <div className="lexicon-copy">
          <div className="eyebrow">{t('03 / 离线词库管理', '03 / YOUR LEXICONS')}</div>
          <h2>
            {lang === 'zh' ? (
              <>
                从考试词汇，
                <br />
                <em>到真正感兴趣的领域。</em>
              </>
            ) : (
              <>
                From exam prep
                <br />
                <em>to what you're curious about.</em>
              </>
            )}
          </h2>
          <p className="section-lead">
            {t(
              '13 套基于 ECDICT 的本地 SQLite 词库覆盖中高考、四六级、考研、雅思、托福、GRE、牛津 3000、柯林斯星级、医学与计算机英语。你可以自由调整匹配优先级、按需安装或导入个人词表。',
              '13 bundled ECDICT-based local SQLite lexicons cover exams, high-frequency corpora, medical, and computing English. Reorder matching priority, install packs on demand, or import your own lists.'
            )}
          </p>

          <div
            style={{
              display: 'grid',
              gridTemplateColumns: '1fr 1fr',
              gap: 12,
              marginTop: 24,
            }}
          >
            <div
              style={{
                background: '#fffdfd',
                border: '1px solid var(--line)',
                borderRadius: 10,
                padding: '14px 16px',
              }}
            >
              <div style={{ fontSize: 11, color: '#8f8190' }}>
                {t('当前已启用词库', 'Active Lexicons')}
              </div>
              <div
                style={{
                  fontFamily: 'var(--serif)',
                  fontSize: 28,
                  color: 'var(--pink-deep)',
                  marginTop: 4,
                }}
              >
                {enabledCount} / {lexicons.length}
              </div>
            </div>
            <div
              style={{
                background: '#fffdfd',
                border: '1px solid var(--line)',
                borderRadius: 10,
                padding: '14px 16px',
              }}
            >
              <div style={{ fontSize: 11, color: '#8f8190' }}>
                {t('离线索引总词量', 'Indexed Entries')}
              </div>
              <div
                style={{
                  fontFamily: 'var(--serif)',
                  fontSize: 28,
                  color: 'var(--plum)',
                  marginTop: 4,
                }}
              >
                {totalWords.toLocaleString()}
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
};
