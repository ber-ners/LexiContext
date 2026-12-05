import React, { useState } from 'react';
import { Download, Menu, X } from 'lucide-react';
import { RiCLogo } from './RiCLogo';
import { useLang } from '../context/LangContext';
import { REPO_RELEASES_LATEST } from '../data/links';

const LINKS = [
  { href: '#experience', zh: '交互体验', en: 'Experience' },
  { href: '#features', zh: '功能一览', en: 'Features' },
  { href: '#philosophy', zh: '理念与隐私', en: 'Philosophy' },
  { href: '#faq', zh: '常见问题', en: 'FAQ' },
  { href: '#download', zh: '下载', en: 'Download' },
] as const;

export const Navbar: React.FC = () => {
  const { lang, toggleLang, t } = useLang();
  const [menuOpen, setMenuOpen] = useState(false);

  return (
    <header className="site-header">
      <nav className="nav container" aria-label={t('主导航', 'Main navigation')}>
        <a className="brand" href="#top" aria-label="RiC — Recall in Context">
          <span className="brand-mark" aria-hidden="true">
            <RiCLogo size={32} />
          </span>
          <span className="brand-word">RiC</span>
          <span className="brand-sub">Recall in Context</span>
        </a>

        <div id="site-nav" className={`nav-links ${menuOpen ? 'open' : ''}`}>
          {LINKS.map((link) => (
            <a
              key={link.href}
              href={link.href}
              onClick={() => setMenuOpen(false)}
            >
              {lang === 'zh' ? link.zh : link.en}
            </a>
          ))}
          <a
            className="nav-link-mobile-only"
            href={REPO_RELEASES_LATEST}
            target="_blank"
            rel="noopener noreferrer"
            onClick={() => setMenuOpen(false)}
          >
            {t('GitHub Release ↗', 'GitHub Release ↗')}
          </a>
        </div>

        <div className="nav-actions">
          <button
            className="lang-button"
            type="button"
            onClick={toggleLang}
            aria-label={t('切换语言', 'Switch language')}
          >
            {lang === 'zh' ? 'EN' : '中文'}
          </button>
          <a
            className="btn btn-primary btn-small nav-download"
            href="#download"
          >
            <Download size={14} aria-hidden="true" />
            <span>{t('获取应用', 'Get RiC')}</span>
          </a>
          <button
            className="menu-button"
            type="button"
            aria-label={t('打开菜单', 'Toggle menu')}
            aria-expanded={menuOpen}
            aria-controls="site-nav"
            onClick={() => setMenuOpen((open) => !open)}
          >
            {menuOpen ? <X size={18} /> : <Menu size={18} />}
          </button>
        </div>
      </nav>
    </header>
  );
};
