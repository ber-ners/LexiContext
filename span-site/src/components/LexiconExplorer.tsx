import React, { useMemo, useState } from 'react';
import { ArrowDown, ArrowUp, Check, Download, Plus, Search } from 'lucide-react';
import { useLang } from '../context/LangContext';
import { useAppState } from '../context/AppStateContext';

export const LexiconPanel: React.FC = () => {
  const { lang, t } = useLang();
  const {
    lexicons,
    toggleLexiconEnabled,
    installLexicon,
    moveLexicon,
    importCustomLexicon,
  } = useAppState();

  const [query, setQuery] = useState('');
  const [cat, setCat] = useState<'all' | 'exam' | 'frequency' | 'domain'>('all');
  const [showImporter, setShowImporter] = useState(false);
  const [customName, setCustomName] = useState('My Reading Notes');
  const [customRaw, setCustomRaw] = useState('ephemeral, serendipity, cadence\nsalient\tamortize\nidempotent');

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

  const parsed = useMemo(
    () => Array.from(new Set(customRaw.split(/[\n,;\t]+/).map((s) => s.trim()).filter(Boolean))),
    [customRaw]
  );

  const enabledCount = lexicons.filter((l) => l.enabled).length;
  const totalWords = lexicons.filter((l) => l.enabled).reduce((acc, l) => acc + l.wordCount, 0);

  return (
    <div className="lexicon-panel">
      <div className="lex-toolbar">
        <label className="lex-search">
          <Search size={15} aria-hidden="true" />
          <input
            type="search"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder={t('搜索词库或示例词…', 'Search lexicons or sample words…')}
            aria-label={t('搜索词库', 'Search lexicons')}
          />
        </label>
        <div className="segmented" role="group" aria-label={t('词库分类', 'Lexicon category')}>
          {(
            [
              ['all', t('全部', 'All')],
              ['exam', t('考试', 'Exams')],
              ['frequency', t('词频', 'Freq')],
              ['domain', t('专业', 'Domain')],
            ] as const
          ).map(([id, label]) => (
            <button
              key={id}
              type="button"
              className={cat === id ? 'active' : ''}
              aria-pressed={cat === id}
              onClick={() => setCat(id)}
            >
              {label}
            </button>
          ))}
        </div>
      </div>

      <div className="lex-list">
        {filtered.map((lex) => (
          <div key={lex.id} className={`lex-row ${lex.enabled ? 'enabled' : ''}`}>
            <div className="lex-info">
              <h4>
                <span>{lang === 'zh' ? lex.nameZh : lex.nameEn}</span>
                <span className="lex-count">{lex.wordCount.toLocaleString()} {t('词', 'words')}</span>
              </h4>
              <div className="lex-samples">
                {lex.sampleWords.slice(0, 5).map((w) => <span key={w}>{w}</span>)}
              </div>
            </div>
            <div className="lex-actions">
              <button
                type="button"
                className="icon-btn"
                onClick={() => moveLexicon(lex.id, -1)}
                aria-label={t('提高优先级', 'Move up')}
              >
                <ArrowUp size={14} aria-hidden="true" />
              </button>
              <button
                type="button"
                className="icon-btn"
                onClick={() => moveLexicon(lex.id, 1)}
                aria-label={t('降低优先级', 'Move down')}
              >
                <ArrowDown size={14} aria-hidden="true" />
              </button>
              {lex.installed ? (
                <button
                  type="button"
                  className={`btn btn-small ${lex.enabled ? 'btn-primary' : 'btn-quiet'}`}
                  onClick={() => toggleLexiconEnabled(lex.id)}
                  aria-pressed={lex.enabled}
                >
                  {lex.enabled ? <Check size={13} aria-hidden="true" /> : null}
                  <span>{lex.enabled ? t('已启用', 'Active') : t('启用', 'Enable')}</span>
                </button>
              ) : (
                <button
                  type="button"
                  className="btn btn-quiet btn-small"
                  onClick={() => installLexicon(lex.id)}
                >
                  <Download size={13} aria-hidden="true" />
                  <span>{t('安装', 'Install')}</span>
                </button>
              )}
            </div>
          </div>
        ))}
      </div>

      <div className="lex-importer">
        <div className="lex-importer-head">
          <span>{t('导入自定义 CSV / TSV / JSON / 纯文本词表', 'Import custom CSV / TSV / JSON / TXT lists')}</span>
          <button type="button" className="btn btn-quiet btn-small" onClick={() => setShowImporter((s) => !s)}>
            <Plus size={13} aria-hidden="true" />
            <span>{showImporter ? t('收起', 'Close') : t('试一试', 'Try it')}</span>
          </button>
        </div>
        {showImporter && (
          <div className="lex-importer-body">
            <input
              type="text"
              value={customName}
              onChange={(e) => setCustomName(e.target.value)}
              placeholder={t('词库名称', 'Lexicon name')}
              aria-label={t('词库名称', 'Lexicon name')}
            />
            <textarea
              value={customRaw}
              onChange={(e) => setCustomRaw(e.target.value)}
              placeholder={t('输入英文词，逗号 / 制表符 / 换行分隔…', 'Paste words separated by comma, tab or newline…')}
              aria-label={t('词表内容', 'Word list')}
            />
            <div className="lex-importer-foot">
              <span>
                {t(`已识别 ${parsed.length} 个词条`, `Parsed ${parsed.length} unique entries`)}
              </span>
              <button
                type="button"
                className="btn btn-primary btn-small"
                onClick={() => { importCustomLexicon(customName || 'Custom List', parsed); setShowImporter(false); }}
              >
                {t('导入到词库列表', 'Import lexicon')}
              </button>
            </div>
          </div>
        )}
      </div>

      <div className="lex-summary">
        <div>
          <span>{t('当前已启用词库', 'Active lexicons')}</span>
          <strong>{enabledCount} / {lexicons.length}</strong>
        </div>
        <div>
          <span>{t('离线索引总词量', 'Indexed entries')}</span>
          <strong>{totalWords.toLocaleString()}</strong>
        </div>
      </div>
    </div>
  );
};
