import React, { createContext, useContext, useState } from 'react';
import {
  CaptureCandidate,
  INITIAL_LEXICONS,
  INITIAL_VOCAB,
  LexiconItem,
  VisualTheme,
  VocabItem,
} from '../data/vocabData';

export interface ToastNotice {
  id: number;
  zh: string;
  en: string;
}

interface AppStateContextValue {
  vocab: VocabItem[];
  selectedWordId: string;
  setSelectedWordId: (id: string) => void;
  visualTheme: VisualTheme;
  setVisualTheme: (theme: VisualTheme) => void;
  captureEnabled: boolean;
  setCaptureEnabled: (v: boolean) => void;
  autoPronounce: boolean;
  setAutoPronounce: (v: boolean) => void;
  captureCandidate: (candidate: CaptureCandidate) => { added: boolean; item: VocabItem };
  rateWordFsrs: (id: string, rating: 1 | 2 | 3 | 4) => number;
  markMastered: (id: string) => void;
  resetReviewQueue: () => void;
  lexicons: LexiconItem[];
  toggleLexiconEnabled: (id: string) => void;
  installLexicon: (id: string) => void;
  moveLexicon: (id: string, dir: -1 | 1) => void;
  importCustomLexicon: (name: string, words: string[]) => void;
  todayNewCount: number;
  todayReviewCount: number;
  studySeconds: number;
  timerRunning: boolean;
  toggleTimer: () => void;
  speakWord: (text: string) => void;
  toast: ToastNotice | null;
  showToast: (zh: string, en: string) => void;
}

const AppStateContext = createContext<AppStateContextValue | null>(null);

export function computeFsrsIntervalDays(
  currentStability: number,
  currentDifficulty: number,
  rating: 1 | 2 | 3 | 4
): { nextDays: number; nextStability: number; nextDifficulty: number } {
  if (rating === 1) {
    return {
      nextDays: 0, // 10 min
      nextStability: Math.max(0.5, Number((currentStability * 0.35).toFixed(1))),
      nextDifficulty: Math.min(10, Number((currentDifficulty + 0.9).toFixed(1))),
    };
  }
  const mult = rating === 2 ? 1.15 : rating === 3 ? 1.75 : 2.35;
  const nextStability = Math.max(1, Number((currentStability * mult).toFixed(1)));
  const diffDelta = rating === 2 ? 0.3 : rating === 3 ? -0.15 : -0.5;
  const nextDifficulty = Math.min(10, Math.max(1, Number((currentDifficulty + diffDelta).toFixed(1))));
  return {
    nextDays: Math.max(1, Math.round(nextStability)),
    nextStability,
    nextDifficulty,
  };
}

export const AppStateProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [vocab, setVocab] = useState<VocabItem[]>(INITIAL_VOCAB);
  const [selectedWordId, setSelectedWordId] = useState<string>(INITIAL_VOCAB[0].id);
  const [visualTheme, setVisualTheme] = useState<VisualTheme>('auroraPinkGlass');
  const [captureEnabled, setCaptureEnabled] = useState(true);
  const [autoPronounce, setAutoPronounce] = useState(true);
  const [lexicons, setLexicons] = useState<LexiconItem[]>(INITIAL_LEXICONS);
  const [todayNewCount, setTodayNewCount] = useState(5);
  const [todayReviewCount, setTodayReviewCount] = useState(5);
  const [studySeconds, setStudySeconds] = useState(27 * 60);
  const [timerRunning, setTimerRunning] = useState(false);
  const [toast, setToast] = useState<ToastNotice | null>(null);

  React.useEffect(() => {
    if (!timerRunning) return;
    const timer = window.setInterval(() => {
      setStudySeconds((s) => s + 1);
    }, 1000);
    return () => window.clearInterval(timer);
  }, [timerRunning]);

  const showToast = (zh: string, en: string) => {
    const id = Date.now();
    setToast({ id, zh, en });
    window.setTimeout(() => {
      setToast((prev) => (prev?.id === id ? null : prev));
    }, 2800);
  };

  const speakWord = (text: string) => {
    try {
      if ('speechSynthesis' in window) {
        window.speechSynthesis.cancel();
        const utter = new SpeechSynthesisUtterance(text);
        utter.lang = 'en-US';
        utter.rate = 0.94;
        window.speechSynthesis.speak(utter);
      }
    } catch {
      // ignore speech errors in headless browsers
    }
  };

  const captureCandidate = (candidate: CaptureCandidate) => {
    const existing = vocab.find(
      (v) => v.word.toLowerCase() === candidate.word.toLowerCase()
    );
    if (existing) {
      setSelectedWordId(existing.id);
      if (autoPronounce) speakWord(existing.word);
      showToast(
        `「${existing.word}」已在词汇库中，已定位到原句档案`,
        `"${existing.word}" is already in your workbench — focused`
      );
      return { added: false, item: existing };
    }

    const now = new Date();
    const hh = String(now.getHours()).padStart(2, '0');
    const mm = String(now.getMinutes()).padStart(2, '0');

    const newItem: VocabItem = {
      id: `v-${candidate.word.toLowerCase()}-${Date.now()}`,
      word: candidate.word,
      phonetic: candidate.phonetic,
      pos: candidate.pos,
      meaningZh: candidate.meaningZh,
      meaningEn: candidate.meaningEn,
      sentence: candidate.sentence,
      sentenceZh: candidate.sentenceZh,
      sourceApp: candidate.sourceApp,
      sourceTitle: candidate.sourceTitle,
      lexiconTags: candidate.lexiconTags,
      capturedTime: `${hh}:${mm}`,
      dayOffset: 0,
      deck: 'daily',
      status: 'new',
      memoryNoteZh: candidate.memoryNoteZh,
      memoryNoteEn: candidate.memoryNoteEn,
      wordBreakdown: [
        {
          token: candidate.word,
          lemma: candidate.word,
          pos: candidate.pos,
          glossZh: candidate.meaningZh,
          glossEn: candidate.meaningEn,
          isTarget: true,
        },
      ],
      wordFamily: [
        {
          form: candidate.word,
          pos: candidate.pos,
          glossZh: candidate.meaningZh,
          glossEn: candidate.meaningEn,
        },
      ],
      fsrs: {
        stability: 1.8,
        difficulty: 5.0,
        reps: 0,
        lapses: 0,
        dueNow: true,
      },
    };

    setVocab((prev) => [newItem, ...prev]);
    setSelectedWordId(newItem.id);
    setTodayNewCount((c) => c + 1);
    if (autoPronounce) speakWord(newItem.word);
    showToast(
      `已捕获「${newItem.word}」并保留 ${newItem.sourceApp} 原句`,
      `Captured "${newItem.word}" with ${newItem.sourceApp} context`
    );
    return { added: true, item: newItem };
  };

  const rateWordFsrs = (id: string, rating: 1 | 2 | 3 | 4) => {
    let scheduledDays = 1;
    setVocab((prev) =>
      prev.map((item) => {
        if (item.id !== id) return item;
        const { nextDays, nextStability, nextDifficulty } = computeFsrsIntervalDays(
          item.fsrs.stability,
          item.fsrs.difficulty,
          rating
        );
        scheduledDays = nextDays;
        return {
          ...item,
          status: rating === 1 ? 'learning' : nextStability >= 28 ? 'mastered' : 'review',
          fsrs: {
            stability: nextStability,
            difficulty: nextDifficulty,
            reps: item.fsrs.reps + 1,
            lapses: rating === 1 ? item.fsrs.lapses + 1 : item.fsrs.lapses,
            dueNow: rating === 1, // stays in queue if forgotten
            lastRating: rating,
          },
        };
      })
    );
    setTodayReviewCount((c) => c + 1);
    return scheduledDays;
  };

  const markMastered = (id: string) => {
    setVocab((prev) =>
      prev.map((item) =>
        item.id === id
          ? {
              ...item,
              status: 'mastered',
              fsrs: { ...item.fsrs, dueNow: false, stability: Math.max(45, item.fsrs.stability) },
            }
          : item
      )
    );
    setTodayReviewCount((c) => c + 1);
  };

  const resetReviewQueue = () => {
    setVocab((prev) =>
      prev.map((item, idx) => ({
        ...item,
        fsrs: { ...item.fsrs, dueNow: idx < 5 },
      }))
    );
    showToast('已重置本轮 FSRS 复习队列', 'Reset FSRS review queue');
  };

  const toggleLexiconEnabled = (id: string) => {
    setLexicons((prev) =>
      prev.map((lex) => (lex.id === id ? { ...lex, enabled: !lex.enabled } : lex))
    );
  };

  const installLexicon = (id: string) => {
    setLexicons((prev) =>
      prev.map((lex) =>
        lex.id === id ? { ...lex, installed: true, enabled: true } : lex
      )
    );
  };

  const moveLexicon = (id: string, dir: -1 | 1) => {
    setLexicons((prev) => {
      const idx = prev.findIndex((l) => l.id === id);
      if (idx < 0) return prev;
      const target = idx + dir;
      if (target < 0 || target >= prev.length) return prev;
      const copy = [...prev];
      const [moved] = copy.splice(idx, 1);
      copy.splice(target, 0, moved);
      return copy;
    });
  };

  const importCustomLexicon = (name: string, words: string[]) => {
    const clean = Array.from(new Set(words.map((w) => w.trim()).filter(Boolean)));
    if (!clean.length) return;
    const newLex: LexiconItem = {
      id: `custom-${Date.now()}`,
      code: name.slice(0, 12),
      nameZh: name,
      nameEn: name,
      category: 'custom',
      wordCount: clean.length,
      installed: true,
      enabled: true,
      sampleWords: clean.slice(0, 6),
      descriptionZh: `用户自定义导入词表，包含 ${clean.length} 个词条。`,
      descriptionEn: `Custom imported list with ${clean.length} entries.`,
    };
    setLexicons((prev) => [newLex, ...prev]);
    showToast(
      `已导入自定义词库「${name}」（${clean.length} 词）`,
      `Imported custom lexicon "${name}" (${clean.length} words)`
    );
  };

  const toggleTimer = () => setTimerRunning((r) => !r);

  return (
    <AppStateContext.Provider
      value={{
        vocab,
        selectedWordId,
        setSelectedWordId,
        visualTheme,
        setVisualTheme,
        captureEnabled,
        setCaptureEnabled,
        autoPronounce,
        setAutoPronounce,
        captureCandidate,
        rateWordFsrs,
        markMastered,
        resetReviewQueue,
        lexicons,
        toggleLexiconEnabled,
        installLexicon,
        moveLexicon,
        importCustomLexicon,
        todayNewCount,
        todayReviewCount,
        studySeconds,
        timerRunning,
        toggleTimer,
        speakWord,
        toast,
        showToast,
      }}
    >
      {children}
    </AppStateContext.Provider>
  );
};

export function useAppState() {
  const ctx = useContext(AppStateContext);
  if (!ctx) throw new Error('useAppState must be used inside AppStateProvider');
  return ctx;
}
