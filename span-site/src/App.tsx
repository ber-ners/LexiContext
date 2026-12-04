import React from 'react';
import { Sparkles } from 'lucide-react';
import { LangProvider, useLang } from './context/LangContext';
import { AppStateProvider, useAppState } from './context/AppStateContext';
import { useScrollEffects } from './hooks/useScrollEffects';
import { Navbar } from './components/Navbar';
import { HeroWorkbench } from './components/HeroWorkbench';
import { InteractiveCaptureSection } from './components/InteractiveCaptureSection';
import { FsrsReviewDemo } from './components/FsrsReviewDemo';
import { LexiconExplorer } from './components/LexiconExplorer';
import { StatsDashboardDemo } from './components/StatsDashboardDemo';
import { ScreenshotGallery } from './components/ScreenshotGallery';
import {
  DownloadAndFooter,
  FaqSection,
  PrivacySection,
  TickerAndManifesto,
  WhatsNewSection,
  WorkflowSection,
} from './components/LandingSections';

const LiveToast: React.FC = () => {
  const { lang } = useLang();
  const { toast } = useAppState();
  if (!toast) return null;
  return (
    <div className="live-toast" role="status" aria-live="polite">
      <Sparkles size={15} color="#f5a5ce" />
      <span>{lang === 'zh' ? toast.zh : toast.en}</span>
    </div>
  );
};

export const App: React.FC = () => {
  useScrollEffects();

  return (
    <LangProvider>
      <AppStateProvider>
        <div className="scroll-progress-bar" aria-hidden="true" />
        <Navbar />
        <main>
          <HeroWorkbench />
          <ScreenshotGallery />
          <TickerAndManifesto />
          <InteractiveCaptureSection />
          <FsrsReviewDemo />
          <LexiconExplorer />
          <StatsDashboardDemo />
          <WorkflowSection />
          <WhatsNewSection />
          <PrivacySection />
          <FaqSection />
          <DownloadAndFooter />
        </main>
        <LiveToast />
      </AppStateProvider>
    </LangProvider>
  );
};

export default App;
