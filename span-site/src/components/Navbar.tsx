import React, { useState } from 'react';
import { Download, Menu, X } from 'lucide-react';
import { RiCLogo } from './RiCLogo';
import { useLang } from '../context/LangContext';
import { useAppState } from '../context/AppStateContext';
import { REPO_RELEASES } from '../data/links';

export const Navbar: React.FC = () => {
  const { lang, toggleLang, t } = useLang();
  const { vocab } = useAppState();
  const [menuOpen, setMenuOpen] = useState(false);

  const dueCount = vocab.filter((v) => v.fsrs.dueNow).length;

  return (
    <>
      <div className="topline">
        <span>
          {t('为 macOS 14+ 打造 · 本地优先 · ', 'Made for macOS 14+ · Local-first · ')}
          <b>{t('在语境中学习', 'Learn in context')}</b>
        </span>
        <a href={REPO_RELEASES} target="_blank" rel="noopener noreferrer">
          {t('查看 Release ↗', 'View releases ↗')}
        </a>
      </div>

      <header className="header">
        <nav className="nav container" aria-label="Main navigation">
          <a className="brand" href="#top">
            <span className="brand-icon" aria-hidden="true">
              <RiCLogo size={34} />
            </span>
            <span className="brand-name">RiC</span>
          </a>

          <div
            id="mobile-nav"
            className={`nav-center ${menuOpen ? 'open' : ''}`}
          >
            <a href="#capture" onClick={() => setMenuOpen(false)}>
              {t('实时捕获', 'Capture')}
            </a>
            <a href="#review" onClick={() => setMenuOpen(false)}>
              {t('FSRS 复习', 'FSRS Review')}
              <span className="nav-badge">{dueCount}</span>
            </a>
            <a href="#lexicons" onClick={() => setMenuOpen(false)}>
              {t('本地词库', 'Lexicons')}
            </a>
            <a href="#statistics" onClick={() => setMenuOpen(false)}>
              {t('学习统计', 'Statistics')}
            </a>
            <a href="#whats-new" onClick={() => setMenuOpen(false)}>
              {t('更新亮点', "What's new")}
            </a>
            <a href="#privacy" onClick={() => setMenuOpen(false)}>
              {t('隐私', 'Privacy')}
            </a>
            <a href="#faq" onClick={() => setMenuOpen(false)}>
              {t('常见问题', 'FAQ')}
            </a>
          </div>

          <div className="nav-right">
            <button className="language" type="button" onClick={toggleLang}>
              {lang === 'zh' ? 'EN' : '中文'}
            </button>
            <a className="button button-dark button-sm" href="#download">
              <span>{t('获取应用', 'Get the app')}</span>
              <Download size={14} />
            </a>
            <button
              className="menu-toggle"
              type="button"
              aria-label="Toggle menu"
              aria-expanded={menuOpen}
              aria-controls="mobile-nav"
              onClick={() => setMenuOpen((o) => !o)}
            >
              {menuOpen ? <X size={16} /> : <Menu size={16} />}
            </button>
          </div>
        </nav>
      </header>
    </>
  );
};
