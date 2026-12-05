import React from 'react';
import { Database, KeyRound, ShieldCheck, Sparkles } from 'lucide-react';
import { useLang } from '../context/LangContext';

export const PhilosophySection: React.FC = () => {
  const { lang, t } = useLang();

  return (
    <section className="section philosophy" id="philosophy">
      <div className="container">
        <div className="philosophy-intro">
          <p className="eyebrow">{t('理念与隐私', 'PHILOSOPHY & PRIVACY')}</p>
          <blockquote className="philosophy-quote">
            {lang === 'zh' ? (
              <>
                一个脱离句子的词，只是一条释义。<br />
                <em>一个留在语境里的词，才是一段记忆。</em>
              </>
            ) : (
              <>
                A word without its sentence is only a definition.<br />
                <em>A word kept in context becomes a memory.</em>
              </>
            )}
          </blockquote>
          <p className="section-lead philosophy-lead">
            {t(
              'RiC 从你正在读的内容出发，把捕获、理解与复习连成一条线。学习记录留在你的 Mac 上；核心功能不需要账号，也不依赖网络。',
              'RiC starts with what you are reading and connects capture, understanding and review. Learning records stay on your Mac; the core flow needs no account and no network.'
            )}
          </p>
        </div>

        <div className="principles">
          <article className="principle">
            <span className="principle-icon"><Sparkles size={18} aria-hidden="true" /></span>
            <h3>{t('原句记忆', 'Remember in context')}</h3>
            <p>
              {t(
                '每条词汇都保留捕获时的完整原句与来源应用。复习时先回到句子，再看释义——记忆有可依附的上下文。',
                'Every entry keeps the original sentence and source app. Review returns to the sentence before the definition, so memory has an anchor.'
              )}
            </p>
          </article>
          <article className="principle">
            <span className="principle-icon"><Database size={18} aria-hidden="true" /></span>
            <h3>{t('本地优先', 'Local-first')}</h3>
            <p>
              {t(
                '学习记录（Learning.sqlite）与词库索引（Lexicon.sqlite）保存在 Mac 的 Application Support 目录。捕获、词库匹配与 FSRS 复习均可离线使用。',
                'Learning records (Learning.sqlite) and lexicon indexes (Lexicon.sqlite) live in your Mac’s Application Support directory. Capture, matching and FSRS review work offline.'
              )}
            </p>
          </article>
          <article className="principle">
            <span className="principle-icon"><KeyRound size={18} aria-hidden="true" /></span>
            <h3>{t('数据属于你', 'Your data, yours')}</h3>
            <p>
              {t(
                'API 密钥由 macOS 钥匙串管理，不写入明文配置。只有主动触发 AI 释义或拆词时，相关文本才会发送到你配置的服务端。',
                'API keys are managed by macOS Keychain, never written to plaintext config. Text is sent to your configured endpoint only when you explicitly trigger AI enrichment.'
              )}
            </p>
          </article>
        </div>

        <div className="privacy-note">
          <span className="privacy-note-icon"><ShieldCheck size={18} aria-hidden="true" /></span>
          <p>
            <strong>{t('更新检查只访问 GitHub。', 'Update checks only contact GitHub.')}</strong>{' '}
            {t(
              '手动或可选的自动检查（默认关闭）仅通过 HTTPS 访问 api.github.com 与 GitHub Releases；安装包须通过 SHA-256 摘要与 macOS 代码签名校验才会替换当前版本，安装目录不可写时转为手动下载，不请求管理员密码。',
              'Manual or optional automatic checks (off by default) contact api.github.com and GitHub Releases over HTTPS only. Installers must pass SHA-256 and code-signature verification before replacing the app; an unwritable install folder falls back to manual download with no administrator password.'
            )}
          </p>
        </div>
      </div>
    </section>
  );
};
