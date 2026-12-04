import React, { useState } from 'react';
import {
  ChevronDown,
  ChevronUp,
  Database,
  Download,
  ExternalLink,
  Gauge,
  KeyRound,
  ShieldCheck,
  SlidersHorizontal,
  Sparkles,
} from 'lucide-react';
import { RiCLogo } from './RiCLogo';
import { useLang } from '../context/LangContext';
import {
  REPO_BASE,
  REPO_BUILD_SOURCE,
  REPO_CHANGELOG,
  REPO_ISSUES,
  REPO_LICENSE,
  REPO_RELEASES,
  REPO_RELEASES_LATEST,
} from '../data/links';

export const TickerAndManifesto: React.FC = () => {
  const { lang, t } = useLang();
  const marqueeItems = [
    'GLOBAL CAPTURE',
    'OFFLINE LEXICONS',
    'FSRS SPACED REPETITION',
    'LOCAL-FIRST SQLITE',
    'MENU BAR WORKBENCH',
    'CONTEXTUAL RECALL',
    'VERIFIED SELF-UPDATE',
    'FASTER ON LARGE LEXICONS',
    'SMOOTHER ANIMATIONS',
  ];

  return (
    <>
      <div className="ticker" aria-label={t('核心特性跑马灯', 'Key capabilities')}>
        <div className="ticker-marquee">
          <div className="ticker-track">
            {[...marqueeItems, ...marqueeItems].map((item, idx) => (
              <span key={`${item}-${idx}`} className="ticker-chip">
                <i />
                {item}
              </span>
            ))}
          </div>
        </div>
      </div>

      <section className="manifesto">
        <div className="container manifesto-inner">
          <div className="eyebrow">{t('为什么是语境', 'WHY CONTEXT MATTERS')}</div>
          <div>
            <div className="manifesto-quote">
              {lang === 'zh' ? (
                <>
                  一个脱离句子的单词，
                  <br />
                  只是一条释义。
                  <br />
                  <span>一个留在语境里的词，</span>
                  <br />
                  才是一段记忆。
                </>
              ) : (
                <>
                  A word without its sentence
                  <br />
                  is only a definition.
                  <br />
                  <span>A word kept in context</span>
                  <br />
                  becomes a memory.
                </>
              )}
            </div>
            <p className="manifesto-sub">
              {t(
                'RiC 从你正在读的内容出发。把捕获、理解与复习连接起来，让词汇不再是孤立的清单，而是你真实阅读经历的一部分。',
                "RiC starts with what you're already reading. It connects capture, understanding and review — so vocabulary becomes part of your reading history, not another isolated list."
              )}
            </p>
          </div>
        </div>
      </section>
    </>
  );
};

export const WorkflowSection: React.FC = () => {
  const { lang, t } = useLang();
  const steps = [
    {
      no: '01',
      target: '#capture',
      titleZh: '阅读与捕获',
      titleEn: 'Read & capture',
      descZh: '选中英文文本，按 ⌘⇧L 收录并保留原句；RiC 不轮询剪贴板。',
      descEn: 'Select English text and press ⌘⇧L to capture it with its sentence; RiC never polls the clipboard.',
      ctaZh: '体验捕获 →',
      ctaEn: 'Try capture →',
    },
    {
      no: '02',
      target: '#lexicons',
      titleZh: '即时理解',
      titleEn: 'Understand',
      descZh: '用本地词库匹配释义、音标与词性，保留原句和来源。',
      descEn: 'Match definitions, phonetics and parts of speech; keep the sentence and source.',
      ctaZh: '探索词库 →',
      ctaEn: 'Explore lexicons →',
    },
    {
      no: '03',
      target: '#review',
      titleZh: '间隔复习',
      titleEn: 'Review',
      descZh: '在原句里回忆单词，根据难度评分，由 FSRS 安排下次复习。',
      descEn: 'Recall the word in its sentence, rate difficulty and let FSRS schedule the next review.',
      ctaZh: '开始复习 →',
      ctaEn: 'Try FSRS →',
    },
    {
      no: '04',
      target: '#statistics',
      titleZh: '回看积累',
      titleEn: 'Reflect',
      descZh: '通过学习统计与热力图，观察自己的长期阅读与词汇积累。',
      descEn: 'See your reading and vocabulary journey through statistics and the heatmap.',
      ctaZh: '查看统计 →',
      ctaEn: 'View stats →',
    },
  ];

  return (
    <section className="section steps-section" id="workflow">
      <div className="container">
        <div style={{ marginBottom: 38 }}>
          <div className="eyebrow">{t('一个完整的闭环', 'THE LEARNING LOOP')}</div>
          <h2>
            {lang === 'zh' ? (
              <>
                从遇见一个词，
                <br />
                <em>到真正记住它。</em>
              </>
            ) : (
              <>
                From meeting a word
                <br />
                <em>to making it yours.</em>
              </>
            )}
          </h2>
        </div>

        <div className="steps-grid">
          {steps.map((s) => (
            <button
              key={s.no}
              type="button"
              className="step-card"
              onClick={() => {
                const el = document.querySelector(s.target);
                const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
                el?.scrollIntoView({ behavior: reduceMotion ? 'auto' : 'smooth' });
              }}
            >
              <div className="step-no">{s.no}</div>
              <h3>{lang === 'zh' ? s.titleZh : s.titleEn}</h3>
              <p>{lang === 'zh' ? s.descZh : s.descEn}</p>
              <span className="step-jump">{lang === 'zh' ? s.ctaZh : s.ctaEn}</span>
            </button>
          ))}
        </div>
      </div>
    </section>
  );
};

export const WhatsNewSection: React.FC = () => {
  const { lang, t } = useLang();
  const items = [
    {
      icon: ShieldCheck,
      titleZh: '经过校验的自更新',
      titleEn: 'Verified self-update',
      descZh:
        '手动或可选自动检查更新（默认关闭），按 GitHub Release 公布的 SHA-256 摘要校验安装包，再通过 macOS 代码签名校验后才原子替换，支持回滚且从不提权。',
      descEn:
        'Manual or optional automatic update checks (off by default). Installers are verified against the SHA-256 digest published on GitHub and must pass macOS code-signature validation before an atomic, rollback-safe replace — with no privilege escalation.',
    },
    {
      icon: SlidersHorizontal,
      titleZh: '纵向设置与界面打磨',
      titleEn: 'Vertical settings & UI polish',
      descZh:
        '四页签图标导航、各页独立滚动；每日词书进度移至独立页并统一收进「词书设置」菜单；学习档案标题栏整行可点；月度柱状图基于完整词汇历史统计。',
      descEn:
        'A four-tab icon rail with independently scrolling pages, daily wordbook progress on its own tab with a consolidated settings menu, a whole-row-tappable learning profile header, and a monthly chart built from full vocabulary history.',
    },
    {
      icon: Gauge,
      titleZh: '存储与捕获提速',
      titleEn: 'Faster storage & capture',
      descZh:
        '有上限并按内存成本回收的图标缓存、更轻量的备份校验与清理、有界正则缓存及预计算排序键，覆盖划词过滤、词库匹配、每日词书选词与学习统计。',
      descEn:
        'A bounded, cost-capped icon cache, cheaper backup validation and pruning, plus a bounded regex cache and precomputed sort keys across capture filtering, lexicon matching, daily wordbook selection and analytics.',
    },
    {
      icon: Sparkles,
      titleZh: '更流畅的界面',
      titleEn: 'Smoother UI',
      descZh:
        '复习评分延迟并合并到切卡动画后落盘；菜单栏弹窗复用宿主视图；统一动画签名与更轻量的合成方式，并全程遵循「减弱动态效果」。',
      descEn:
        'Review saves deferred and coalesced until after the card transition, a persistent menu-bar popover host, unified animation signatures with cheaper compositing, and Reduce Motion respected throughout.',
    },
  ];

  return (
    <section className="section whatsnew-section" id="whats-new">
      <div className="container">
        <div className="section-head-split">
          <div>
            <div className="eyebrow">{t('持续打磨', 'RECENT IMPROVEMENTS')}</div>
            <h2>
              {lang === 'zh' ? (
                <>
                  v0.2.2 之后，
                  <br />
                  <em>又做了这些事。</em>
                </>
              ) : (
                <>
                  Since v0.2.2,
                  <br />
                  <em>here's what's new.</em>
                </>
              )}
            </h2>
          </div>
          <p className="section-lead">
            {t(
              '更新更安心、设置更顺手、大词库更快、动画更流畅。以下改动均已合入 master，完整列表见更新日志。',
              'Safer updates, tidier settings, faster work on large lexicons, and smoother animations. All landed on master — see the changelog for the full list.'
            )}
          </p>
        </div>

        <div className="whatsnew-grid">
          {items.map((item) => {
            const Icon = item.icon;
            return (
              <article className="whatsnew-card" key={item.titleEn}>
                <span className="whatsnew-icon" aria-hidden="true">
                  <Icon size={17} />
                </span>
                <h3>{lang === 'zh' ? item.titleZh : item.titleEn}</h3>
                <p>{lang === 'zh' ? item.descZh : item.descEn}</p>
              </article>
            );
          })}
        </div>

        <a
          className="button button-line whatsnew-more"
          href={REPO_CHANGELOG}
          target="_blank"
          rel="noopener noreferrer"
        >
          <span>{t('查看完整更新日志', 'Read the full changelog')}</span>
          <ExternalLink size={14} />
        </a>
      </div>
    </section>
  );
};

export const PrivacySection: React.FC = () => {
  const { lang, t } = useLang();
  return (
    <section className="privacy" id="privacy">
      <div className="container privacy-grid">
        <div>
          <div className="eyebrow">{t('本地优先', 'LOCAL-FIRST BY DESIGN')}</div>
          <h2>
            {lang === 'zh' ? (
              <>
                你的词汇，
                <br />
                首先属于<em>你自己。</em>
              </>
            ) : (
              <>
                Your words
                <br />
                belong to <em>you.</em>
              </>
            )}
          </h2>
          <p className="section-lead">
            {t(
              '核心捕获、词库匹配与 FSRS 复习无需账号或 API。学习记录保存在本机；可选 AI 功能由你主动触发。',
              'Core capture, lexicon matching and FSRS review need no account or API. Learning records stay on your Mac; optional AI features are triggered by you.'
            )}
          </p>
        </div>

        <div className="privacy-list">
          <div className="privacy-row">
            <span className="privacy-icon">
              <Database size={16} />
            </span>
            <div>
              <h3>{t('本地 SQLite 存储', 'Local SQLite storage')}</h3>
              <p>
                {t(
                  '学习记录（Learning.sqlite）和词库索引（Lexicon.sqlite）保存在 Mac 的 Application Support 目录。',
                  "Learning records (Learning.sqlite) and lexicon indexes (Lexicon.sqlite) stay in your Mac's Application Support directory."
                )}
              </p>
            </div>
          </div>

          <div className="privacy-row">
            <span className="privacy-icon">
              <KeyRound size={16} />
            </span>
            <div>
              <h3>{t('API 密钥存入 Keychain', 'API keys in Keychain')}</h3>
              <p>
                {t(
                  '配置的 DeepSeek API 密钥由 macOS 钥匙串安全管理，不写入明文配置文件。',
                  'Configured DeepSeek API keys are managed by macOS Keychain rather than plaintext files.'
                )}
              </p>
            </div>
          </div>

          <div className="privacy-row">
            <span className="privacy-icon">
              <Sparkles size={16} />
            </span>
            <div>
              <h3>
                {t(
                  'AI 功能可选且默认不自动补充',
                  'Optional AI, no automatic enrichment'
                )}
              </h3>
              <p>
                {t(
                  '只有主动触发 AI 释义或拆词时，相关文本及可用上下文才会发送到你配置的接口。',
                  'Relevant text and available context are sent to your configured endpoint only when you explicitly trigger AI enrichment or extraction.'
                )}
              </p>
            </div>
          </div>

          <div className="privacy-row">
            <span className="privacy-icon">
              <ShieldCheck size={16} />
            </span>
            <div>
              <h3>{t('更新检查只访问 GitHub', 'Update checks only contact GitHub')}</h3>
              <p>
                {t(
                  '手动或可选的自动检查（默认关闭）仅通过 HTTPS 访问 api.github.com 与 GitHub Releases；安装包须通过 SHA-256 与代码签名校验才会替换当前版本，安装目录不可写时转为手动下载，不请求管理员密码。',
                  'Manual or optional automatic checks (off by default) contact api.github.com and GitHub Releases over HTTPS only. Installers must pass SHA-256 and code-signature verification before replacing the app; an unwritable install folder falls back to manual download with no administrator password.'
                )}
              </p>
            </div>
          </div>
        </div>
      </div>
    </section>
  );
};

export const FaqSection: React.FC = () => {
  const { lang, t } = useLang();
  const [openIdx, setOpenIdx] = useState<number | null>(0);

  const items = [
    {
      qZh: '如何获取 RiC.app？',
      qEn: 'How do I get RiC.app?',
      aZh: '两条路径：从 GitHub Releases 下载最新 .dmg / .zip 安装包（内含 RiC.app），或按 README 说明用 Xcode 从源码构建。当前 v0.2.2 的产物名为 RiC.app，旧版本（v0.1.0 及更早）安装包仍以旧名 LexiContext 发布。',
      aEn: 'Two options: download the latest .dmg / .zip installer from GitHub Releases (it contains RiC.app), or build from source with Xcode following the README. The current v0.2.2 build is RiC.app; older installers (v0.1.0 and earlier) still use the former name LexiContext.',
    },
    {
      qZh: '支持哪些 macOS 版本？',
      qEn: 'Which macOS versions are supported?',
      aZh: 'RiC（Recall in Context）面向 macOS 14（Sonoma）及以上版本。从源码构建需要 Xcode 和 macOS 26 或更新的 SDK。',
      aEn: 'RiC (Recall in Context) targets macOS 14 (Sonoma) and later. Building from source requires Xcode and the macOS 26 SDK or newer.',
    },
    {
      qZh: '默认快捷键和辅助功能权限是什么？',
      qEn: 'What are the default shortcuts and Accessibility requirement?',
      aZh: '⌘⇧L 捕获选中文本，⌘⇧E 打开学习窗口。全局划词需要读取其他应用中的选中文本，首次使用请在「系统设置 → 隐私与安全性 → 辅助功能」中授权；未授权时 ⌘⇧L 仍可走模拟复制并还原剪贴板的降级路径，但单纯复制文本不会触发收录。',
      aEn: '⌘⇧L captures the selected text and ⌘⇧E opens the learning window. Global capture needs to read selections from other apps, so grant Accessibility access in System Settings → Privacy & Security → Accessibility on first launch. Without it, ⌘⇧L can still fall back to a transient copy-and-restore; plain copies never trigger capture.',
    },
    {
      qZh: '没有网络可以使用吗？',
      qEn: 'Can I use it offline?',
      aZh: '核心捕获、本地词库匹配与 FSRS 复习无需网络。可选 AI 释义和拆词需要访问你配置的服务端。',
      aEn: 'Core capture, local lexicon matching and FSRS review work offline. Optional AI enrichment needs access to your configured endpoint.',
    },
    {
      qZh: 'RiC 和 Maccy 是什么关系？',
      qEn: 'What is the relationship with Maccy?',
      aZh: 'RiC（Recall in Context，原名 LexiContext）是当前 v0.2.2 的品牌名称，构建产物为 RiC.app。仓库包含两个独立的 macOS 菜单栏应用：RiC 用于情境词汇学习；原版 Maccy 用于剪贴板历史管理。两者可分别启动，数据和设置独立。Maccy 是独立上游项目，本网站不是 Maccy 官方网站。',
      aEn: 'RiC (Recall in Context, formerly LexiContext) is the brand for the current v0.2.2 release, which builds as RiC.app. The repository contains two independent macOS menu bar apps: RiC for contextual vocabulary learning, and original Maccy for clipboard history. Maccy is an independent upstream project; this is not its official website.',
    },
    {
      qZh: '当前下载包是否已经通过 Apple 公证？',
      qEn: 'Is the current download notarized by Apple?',
      aZh: '安装包的签名与公证状态请以对应版本的 Release 说明为准。下载和运行时可能遇到 macOS Gatekeeper 提示；旧版本（v0.1.0 及更早）安装包仍以 LexiContext 名称发布。',
      aEn: 'Check the release notes for the signing and notarization status of each installer. Gatekeeper warnings may appear when downloading or running; older installers (v0.1.0 and earlier) were published under the former LexiContext name.',
    },
    {
      qZh: '应用内更新会校验下载的安装包吗？',
      qEn: 'How does in-app update verify downloads?',
      aZh: '会。手动检查或开启可选的自动检查（默认关闭）后，RiC 按 GitHub Release 公布的 SHA-256 摘要校验安装包，解压后的 app 还必须通过 macOS 代码签名校验才会原子替换当前版本，并支持回滚。安装目录不可写时转为手动下载，不请求管理员密码。',
      aEn: 'Yes. After a manual check or if you enable optional automatic checks (off by default), RiC verifies the archive against the SHA-256 digest published on the GitHub Release, then requires the extracted app to pass macOS code-signature validation before an atomic replace with rollback. If the install folder is not writable, it offers a manual download instead of asking for an administrator password.',
    },
  ];

  return (
    <section className="section" id="faq">
      <div className="container faq-grid">
        <div>
          <div className="eyebrow">{t('常见问题', 'GOOD TO KNOW')}</div>
          <h2>
            {lang === 'zh' ? (
              <>
                开始之前，
                <br />
                你可能想知道。
              </>
            ) : (
              <>
                Before you
                <br />
                get started.
              </>
            )}
          </h2>
          <p className="section-lead">
            {t(
              '关于系统权限、离线使用，以及当前版本的一些说明。',
              'A few notes about permissions, offline use and the current release.'
            )}
          </p>
        </div>

        <div className="faq-list">
          {items.map((item, idx) => {
            const isOpen = openIdx === idx;
            return (
              <div key={idx} className="faq-item">
                <h3 className="faq-heading">
                  <button
                    id={`faq-trigger-${idx}`}
                    type="button"
                    className="faq-trigger"
                    aria-expanded={isOpen}
                    aria-controls={`faq-panel-${idx}`}
                    onClick={() => setOpenIdx(isOpen ? null : idx)}
                  >
                    <span>{lang === 'zh' ? item.qZh : item.qEn}</span>
                    {isOpen ? (
                      <ChevronUp size={18} color="#bd719c" aria-hidden="true" />
                    ) : (
                      <ChevronDown size={18} color="#bd719c" aria-hidden="true" />
                    )}
                  </button>
                </h3>
                <div
                  id={`faq-panel-${idx}`}
                  className="faq-answer"
                  role="region"
                  aria-labelledby={`faq-trigger-${idx}`}
                  hidden={!isOpen}
                >
                  {lang === 'zh' ? item.aZh : item.aEn}
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </section>
  );
};

export const DownloadAndFooter: React.FC = () => {
  const { lang, t } = useLang();
  return (
    <>
      <section className="download" id="download">
        <div className="container">
          <div className="download-panel">
            <div className="download-content">
              <div className="eyebrow" style={{ justifyContent: 'center' }}>
                {t('从下一次阅读开始', 'START WITH YOUR NEXT READ')}
              </div>
              <h2>
                {lang === 'zh' ? (
                  <>
                    让每一次阅读，
                    <br />
                    都留下值得记住的东西。
                  </>
                ) : (
                  <>
                    Let every reading session
                    <br />
                    leave something worth keeping.
                  </>
                )}
              </h2>
              <p className="section-lead" style={{ marginInline: 'auto' }}>
                {t(
                  'RiC.app 为 macOS 14+ 打造。可直接下载安装包，也可以用 Xcode 从源码自行构建。',
                  'RiC.app is built for macOS 14+. Download a ready-to-run installer, or build it yourself from source with Xcode.'
                )}
              </p>

              <div className="download-actions">
                <a
                  className="button button-dark"
                  href={REPO_RELEASES_LATEST}
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  <Download size={15} />
                  <span>{t('下载安装包（DMG / ZIP）', 'Download installer (DMG / ZIP)')}</span>
                </a>
                <a
                  className="button button-line"
                  href={REPO_BUILD_SOURCE}
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  <span>{t('从源码构建', 'Build from source')}</span>
                  <ExternalLink size={14} />
                </a>
                <a
                  className="button button-line"
                  href={REPO_RELEASES}
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  <span>{t('所有版本', 'All releases')}</span>
                  <ExternalLink size={14} />
                </a>
              </div>

              <div className="download-quickstart">
                <span>
                  <kbd>⌘⇧L</kbd> {t('捕获选中文本', 'Capture selection')}
                </span>
                <span>
                  <kbd>⌘⇧E</kbd> {t('打开学习窗口', 'Open learning window')}
                </span>
                <span>
                  {t(
                    '需授予 macOS 辅助功能权限（首次启动时）',
                    'macOS Accessibility permission required on first launch'
                  )}
                </span>
              </div>

              <div className="release-status">
                <strong>{t('安装提示：', 'Installation note:')}</strong>{' '}
                {t(
                  '当前 v0.2.2 产物名为 RiC.app，ZIP 同时包含独立的上游 Maccy；旧版本（v0.1.0 及更早）安装包使用旧名 LexiContext。Release 附带 SHA256SUMS.txt，可在下载目录运行 shasum -a 256 -c SHA256SUMS.txt 校验；签名与公证状态以对应版本的 Release 说明为准。',
                  'The current v0.2.2 build is RiC.app; the ZIP also contains the independent upstream Maccy. Older installers (v0.1.0 and earlier) use the former name LexiContext. Releases include SHA256SUMS.txt — run shasum -a 256 -c SHA256SUMS.txt in the download folder to verify. Check the release notes for signing and notarization status.'
                )}
              </div>
            </div>
          </div>
        </div>
      </section>

      <footer className="footer">
        <div className="container">
          <div className="footer-top">
            <a className="brand" href="#top">
              <span className="brand-icon" aria-hidden="true">
                <RiCLogo size={34} />
              </span>
              <span className="brand-name">RiC</span>
            </a>
            <div className="footer-links">
              <a href={REPO_BASE} target="_blank" rel="noopener noreferrer">
                GitHub
              </a>
              <a href={REPO_RELEASES} target="_blank" rel="noopener noreferrer">
                Releases
              </a>
              <a href={REPO_ISSUES} target="_blank" rel="noopener noreferrer">
                Issues &amp; Feedback
              </a>
              <a href={REPO_LICENSE} target="_blank" rel="noopener noreferrer">
                MIT License
              </a>
            </div>
          </div>
          <div className="footer-bottom">
            <p>
              {t(
                'RiC（Recall in Context，原名 LexiContext）是独立开源项目，基于 Maccy 开发。原版 Maccy 为独立上游项目，本页面不代表 Maccy 官方。词库及第三方组件遵循各自许可协议。',
                'RiC (Recall in Context, formerly LexiContext) is an independent open-source project based on Maccy. Original Maccy remains a separate upstream project; this page is not its official website. Lexicons and third-party components remain subject to their respective licenses.'
              )}
            </p>
            <span>© {new Date().getFullYear()} RiC</span>
          </div>
        </div>
      </footer>
    </>
  );
};
