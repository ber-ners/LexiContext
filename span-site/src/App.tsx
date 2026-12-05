import React from 'react';
import { Sparkles } from 'lucide-react';
import { LangProvider, useLang } from './context/LangContext';
import { AppStateProvider, useAppState } from './context/AppStateContext';
import { useScrollEffects } from './hooks/useScrollEffects';
import { Navbar } from './components/Navbar';
import { HeroWorkbench } from './components/HeroWorkbench';
import { ExperienceSection } from './components/ExperienceSection';
import { FeaturesSection } from './components/FeaturesSection';
import { PhilosophySection } from './components/PhilosophySection';
import { DownloadAndFooter, FaqSection } from './components/LandingSections';

const LiveToast: React.FC = () => {
  const { lang } = useLang();
  const { toast } = useAppState();
  if (!toast) return null;
  return (
    <div className="toast" role="status" aria-live="polite">
      <Sparkles size={15} aria-hidden="true" />
      <span>{lang === 'zh' ? toast.zh : toast.en}</span>
    </div>
  );
};

export const App: React.FC = () => {
  useScrollEffects();

  return (
    <LangProvider>
      <AppStateProvider>
        <Navbar />
        <main id="main">
          <HeroWorkbench />
          <ExperienceSection />
          <FeaturesSection />
          <PhilosophySection />
          <FaqSection />
          <DownloadAndFooter />
        </main>
        <LiveToast />
      </AppStateProvider>
    </LangProvider>
  );
};

export default App;
